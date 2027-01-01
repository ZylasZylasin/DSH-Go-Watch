// 直连（WebRTC DataChannel）适配层：移植自 dsh-go app/lib/remote/relay/webrtc_peer.dart，
// 只做数据通道，不开麦克风/摄像头。
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dsh_remote/dsh_remote.dart' as remote;
import 'package:flutter_webrtc/flutter_webrtc.dart';

/// [remote.RemotePeerConnector] over flutter_webrtc (libwebrtc): the
/// DataChannel that carries DSH Remote's direct path (LAN / P2P / TURN).
/// Data only: no microphone or camera tracks. The native factory still creates
/// an audio device module, configured below before its first initialization.
Future<remote.RemotePeerConnection> flutterPeerConnector(
  List<remote.RemoteIceServer> iceServers,
  remote.RemotePeerHandlers handlers,
) async {
  await (_webRtcInitialization ??= _initializeWebRtc());
  // 过滤 loopback 的 STUN/TURN 地址（不应把 127.0.0.1 / localhost 当服务器）。
  final filteredServers = <remote.RemoteIceServer>[
    for (final server in iceServers)
      if (!server.urls.any((String u) => u.contains('127.0.0.1') || u.contains('localhost') || u.contains('[::1]')))
        server,
  ];
  final pc = await createPeerConnection({
    'iceServers': [for (final server in filteredServers) server.toJson()],
    'sdpSemantics': 'unified-plan',
    'iceTransportPolicy': handlers.iceTransportPolicy.name,
  });
  return _FlutterPeer(pc, handlers);
}

/// 候选地址是否 loopback（127.x / ::1）。
/// 手表侧不应把 loopback 候选发给主机；主机也不应对 loopback 地址做 TURN CreatePermission（会被 403）。
bool isLoopbackCandidate(Map<Object?, Object?> candidate) {
  final String text = '${candidate['candidate'] ?? ''}'.trim();
  final List<String> parts = text.split(RegExp(r'\s+'));
  if (parts.length < 5) return false;
  final String addr = parts[4];
  return addr.startsWith('127.') || addr == '::1' || addr == '0:0:0:0:0:0:0:1';
}

Future<void>? _webRtcInitialization;

/// 手动直连地址（主机在虚拟局域网里的 IPv4，如 100.x）。非空时把远端（主机）的
/// `typ host` 候选地址统一改写成这个 IP，让手表经虚拟局域网直连；空表示不改写。
String? _directHostOverride;

/// 由 AppState 在启动与保存设置时调用；传空/`null` 清除。
void setDirectHostOverride(String? host) {
  final String? h = host?.trim();
  _directHostOverride = (h == null || h.isEmpty) ? null : h;
}

/// 把一条候选字符串（`candidate:...` 或 `a=candidate:...`）里的 host 候选地址改成 [host]。
/// 非 host 候选原样返回。
String _rewriteHostCandidateText(String text, String host) {
  final bool attr = text.startsWith('a=candidate:');
  final String prefix = attr ? 'a=candidate:' : (text.startsWith('candidate:') ? 'candidate:' : '');
  final String body = text.substring(prefix.length);
  final List<String> parts = body.split(' ');
  // foundation component transport priority address port typ host ...
  if (parts.length < 8 || parts[6] != 'typ' || parts[7].trim() != 'host') return text;
  // 只改写 IPv4 的 host 候选（直连地址是 IPv4）；IPv6 候选原样保留，避免把两种格式混写坏。
  if (!parts[4].contains('.')) return text;
  parts[4] = host;
  return '$prefix${parts.join(' ')}';
}

/// 改写 SDP 里所有 host 候选的地址；保留候选的端口、优先级等其余字段。
String _rewriteSdpHostCandidates(String sdp, String host) {
  return sdp
      .split('\n')
      .map((String line) {
        final String trimmed = line.trimRight();
        if (!trimmed.startsWith('a=candidate:')) return line;
        return _rewriteHostCandidateText(trimmed, host);
      })
      .join('\n');
}

Future<void> _initializeWebRtc() async {
  try {
    // The factory keeps the first configuration for the process. Even a data-only
    // peer can start its playout track; never classify it as a phone call. These
    // attributes configure the device module, not AudioSwitch or audio focus.
    await WebRTC.initialize(
      options: {
        'androidAudioConfiguration': AndroidAudioConfiguration(
          androidAudioAttributesUsageType: AndroidAudioAttributesUsageType.media,
          androidAudioAttributesContentType: AndroidAudioAttributesContentType.music,
        ).toMap(),
      },
    );
  } catch (_) {
    // Share in-flight initialization, but let a later connection retry failures.
    _webRtcInitialization = null;
    rethrow;
  }
}

class _FlutterPeer implements remote.RemotePeerConnection {
  _FlutterPeer(this._pc, this._handlers) {
    _pc
      ..onIceCandidate = (candidate) {
        if (!_closed && candidate.candidate != null) {
          final Map<String, Object?> map = (candidate.toMap() as Map).cast<String, Object?>();
          // loopback 候选直接丢弃：对端不可达，且会让 TURN 对 127.0.0.1 做 CreatePermission 被拒。
          if (!isLoopbackCandidate(map)) _handlers.onIceCandidate(map);
        }
      }
      ..onConnectionState = (state) {
        if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
            state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
          _end('connection ${state.name}');
        }
      }
      ..onIceConnectionState = (state) {
        if (state == RTCIceConnectionState.RTCIceConnectionStateFailed ||
            state == RTCIceConnectionState.RTCIceConnectionStateClosed) {
          _end('ICE ${state.name}');
        }
      };
  }

  final RTCPeerConnection _pc;
  final remote.RemotePeerHandlers _handlers;
  RTCDataChannel? _channel;
  bool _closed = false;
  Future<void>? _releasing;

  void _end(String reason) {
    if (_closed) return;
    _closed = true;
    unawaited(_release());
    _handlers.onClosed(reason);
  }

  @override
  Future<String> createOffer(String channelLabel) async {
    _checkOpen();
    final channel = await _pc.createDataChannel(channelLabel, RTCDataChannelInit()..ordered = true);
    // Native creation can finish after dispose has already drained its channels.
    if (_closed) {
      try {
        await channel.close();
      } catch (_) {
        // The peer may already be gone on the platform side.
      }
      _checkOpen();
    }
    _channel = channel;
    channel
      ..onDataChannelState = (state) {
        if (_closed) return;
        if (state == RTCDataChannelState.RTCDataChannelOpen) _handlers.onOpen();
        if (state == RTCDataChannelState.RTCDataChannelClosed) _end('DataChannel closed');
      }
      ..onMessage = (message) {
        if (!_closed) _handlers.onMessage(message.isBinary ? message.binary : utf8.encode(message.text));
      };
    // flutter_webrtc otherwise offers to receive audio and video by default.
    final offer = await _pc.createOffer({
      'mandatory': {'OfferToReceiveAudio': false, 'OfferToReceiveVideo': false},
      'optional': [],
    });
    _checkOpen();
    await _pc.setLocalDescription(offer);
    _checkOpen();
    return offer.sdp!;
  }

  void _checkOpen() {
    if (_closed) throw StateError('The WebRTC peer is closed.');
  }

  @override
  Future<void> setAnswer(String sdp) {
    final String? host = _directHostOverride;
    final String effective = host == null ? sdp : _rewriteSdpHostCandidates(sdp, host);
    return _pc.setRemoteDescription(RTCSessionDescription(effective, 'answer'));
  }

  @override
  Future<void> addIceCandidate(Map<String, Object?> candidate) async {
    // 远端给的 loopback 候选（127.x / ::1）直接忽略，避免无效的 TURN 权限请求。
    if (isLoopbackCandidate(candidate)) return;
    String? text = candidate['candidate'] as String?;
    final String? host = _directHostOverride;
    if (host != null && text != null) {
      // signal.ice 发来的 host 候选同样改写成手动直连地址。
      text = _rewriteHostCandidateText(text, host);
    }
    await _pc.addCandidate(
      RTCIceCandidate(
        text,
        candidate['sdpMid'] as String?,
        (candidate['sdpMLineIndex'] as num?)?.toInt(),
      ),
    );
  }

  @override
  Future<void> send(Uint8List data) => _channel!.send(RTCDataChannelMessage.fromBinary(data));

  @override
  Future<List<Map<String, Object?>>> stats() async => [
    for (final report in await _pc.getStats())
      {...report.values.cast<String, Object?>(), 'id': report.id, 'type': report.type},
  ];

  @override
  Future<void> close() {
    _closed = true;
    return _release();
  }

  Future<void> _release() => _releasing ??= _disposePeer();

  Future<void> _disposePeer() async {
    _channel = null;
    try {
      await _pc.close();
    } catch (_) {
      // A failed close must not skip disposal of the native event subscriptions.
    }
    try {
      await _pc.dispose();
    } catch (_) {
      // Already gone on the platform side.
    }
  }
}
