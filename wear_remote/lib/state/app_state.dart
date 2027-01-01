import 'dart:async';

import 'package:dsh_remote/dsh_remote.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

import '../net/lan_bridge.dart';
import '../net/haptics.dart';
import '../net/translate.dart';
import 'download_manager.dart';
import '../remote/direct_peer.dart';
import '../diag/crash_report.dart';
import '../diag/keep_alive.dart';
import '../theme/dsh_theme.dart';
import '../wear/metrics.dart';
import '../wear/shape.dart';

/// 手表版只有一条主线：登录 → 选主机 → 连上 → 看会话/发指令/批审批。
enum RemotePhase { booting, needLogin, loggingIn, hostPick, connecting, ready, failed }

class SecureSecretStore implements SecretStore {
  /// resetOnError: false —— 默认 true 时密钥不匹配会 deleteAll 把登录令牌静默清空
  /// （OPPO Watch 上 KeyStore RSA-OAEP 初始化失败过，真机实证会掉登录）。
  SecureSecretStore([FlutterSecureStorage? storage])
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(resetOnError: false),
            );

  final FlutterSecureStorage _storage;

  static String _key(String key) => 'wear.$key';

  @override
  Future<String?> read(String key) => _storage.read(key: _key(key));

  @override
  Future<void> write(String key, String value) => _storage.write(key: _key(key), value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: _key(key));
}

class AppState extends ChangeNotifier {
  AppState(this._prefs, this.shape)
      : _serverUrl = _prefs.getString(_kServer) ?? defaultServer,
        _deviceName = _prefs.getString(_kDevice) ?? 'DSH Go Watch',
        _accentId = _prefs.getString(_kAccent) ?? AppAccent.mist.id,
        _dark = _prefs.getBool(_kDark) ?? true,
        _direct = _prefs.getBool(_kDirect) ?? false,
        _textScale = _prefs.getDouble(_kTextScale) ?? 1.0,
        _uiScale = _prefs.getDouble(_kUiScale) ?? 1.0,
        _translatePreferred = translateProviderByName(_prefs.getString(_kTranslatePreferred)),
        _deepSeekKey = _prefs.getString(_kDeepSeekKey) ?? '',
        _microsoftKey = _prefs.getString(_kMicrosoftKey) ?? '',
        _microsoftRegion = _prefs.getString(_kMicrosoftRegion) ?? '',
        _hostTranslate = _prefs.getBool(_kHostTranslate) ?? false,
        _disconnectOnExit = _prefs.getBool(_kDisconnectOnExit) ?? false,
        _keepAlive = _prefs.getBool(_kKeepAlive) ?? false,
        _downloadDirect = _prefs.getBool(_kDownloadDirect) ?? false,
        _animations = _prefs.getBool(_kAnimations) ?? false,
        _streaming = _prefs.getBool(_kStreaming) ?? true,
        _onboarded = _prefs.getBool(_kOnboarded) ?? false,
        _showSessionImages = _prefs.getBool(_kShowSessionImages) ?? false,
        _imagesExpandedByDefault = _prefs.getBool(_kImagesExpanded) ?? false,
        _haptics = _prefs.getBool(_kHaptics) ?? true,
        _hapticStrength = hapticStrengthByName(_prefs.getString(_kHapticStrength)),
        _directHost = _prefs.getString(_kDirectHost) ?? '' {
    for (final HapticEvent e in HapticEvent.values) {
      _hapticEvents[e] = _prefs.getBool(e.prefsKey) ?? true;
    }
    WearMetrics.textScale = _textScale;
    WearMetrics.ui = _uiScale;
    TranslateConfig.preferred = _translatePreferred;
    TranslateConfig.deepSeekKey = _deepSeekKey;
    TranslateConfig.microsoftKey = _microsoftKey;
    TranslateConfig.microsoftRegion = _microsoftRegion;
    TranslateConfig.deepSeekLoggedIn = _deepSeekKey.isNotEmpty;
    TranslateConfig.hostEnabled = _hostTranslate;
  }

  static const String defaultServer = 'https://dsh.r2049.cn';

  static const String _kServer = 'wear.serverUrl';
  static const String _kDevice = 'wear.deviceName';
  static const String _kAccent = 'wear.accent';
  static const String _kDark = 'wear.dark';
  static const String _kShape = 'wear.shapeMode';
  static const String _kDirectHost = 'wear.directHost';
  static const String _kDirect = 'wear.direct';
  static const String _kTextScale = 'wear.textScale';
  static const String _kUiScale = 'wear.uiScale';
  static const String _kTranslatePreferred = 'wear.translatePreferred';
  static const String _kDeepSeekKey = 'wear.deepseekKey';
  static const String _kMicrosoftKey = 'wear.microsoftKey';
  static const String _kMicrosoftRegion = 'wear.microsoftRegion';
  static const String _kHostTranslate = 'wear.hostTranslate';
  static const String _kDisconnectOnExit = 'wear.disconnectOnExit';
  static const String _kKeepAlive = 'wear.keepAlive';
  static const String _kDownloadDirect = 'wear.downloadDirect';
  static const String _kAnimations = 'wear.animations';
  static const String _kStreaming = 'wear.streaming';
  static const String _kOnboarded = 'wear.onboarded';
  static const String _kShowSessionImages = 'wear.showSessionImages';
  static const String _kImagesExpanded = 'wear.sessionImagesExpanded';
  static const String _kHaptics = 'wear.haptics';
  static const String _kHapticStrength = 'wear.haptics.intensity';

  final SharedPreferences _prefs;
  final ShapeController shape;
  final SecureSecretStore _secrets = SecureSecretStore();
  final LanBridge lan = LanBridge();
  final DownloadManager downloadManager = DownloadManager();

  RemoteAccount? _account;
  RemoteUser? _user;
  RemoteLogin? _login;
  DshClient? _client;
  RemoteHost? _host;
  StreamSubscription<HostEvent>? _hostEvents;
  StreamSubscription<RemoteConnectionState>? _connSub;
  StreamSubscription<WorkspaceUpdate>? _workspaceSub;
  RemotePairing? _pairing;
  String? _pairCode;
  String? _pairHost;
  bool _pairDone = false;
  String? _pairError;

  String _serverUrl;
  String _deviceName;
  String _accentId;
  bool _dark;
  bool _direct;
  /// 手动直连地址（主机虚拟局域网 IP）；空串表示自动。
  String _directHost;
  double _textScale;
  double _uiScale;
  TranslateProvider _translatePreferred;
  String _deepSeekKey;
  String _microsoftKey;
  String _microsoftRegion;
  bool _hostTranslate;
  bool _browsingHosts = false;
  bool _disconnectOnExit;
  bool _keepAlive;
  bool _downloadDirect;
  bool _animations;
  bool _streaming;
  bool _onboarded;
  bool _showSessionImages;
  bool _imagesExpandedByDefault;
  /// 77：震动反馈总开关（默认开）、强度档、6 类事件各自开关（默认都开）。
  bool _haptics;
  HapticStrength _hapticStrength;
  final Map<HapticEvent, bool> _hapticEvents = <HapticEvent, bool>{};
  /// 直连回落的最近原因码（`RemoteNetworkFallbackReason.name`，由协议层回调）。
  String? _directFallback;
  Timer? _sessionsRefreshTimer;
  bool _sessionsRefreshing = false;
  bool _sessionsRefreshQueued = false;
  List<String> _hostProviders = const <String>[];
  String? _hostTranslateError;
  int _hostMaxChars = 4000;
  RemotePhase _phase = RemotePhase.booting;
  String? _error;
  DateTime? _errorAt;
  String? _loginUrl;
  RemoteConnectionState? _connection;
  List<RemoteHost> _hosts = const <RemoteHost>[];
  List<SessionSummary> _sessions = const <SessionSummary>[];
  /// 会话运行状态的实时覆盖（来自 SessionStatusEvent / 会话页的 watch 流），
  /// 列表快照回来时以它为准，避免旧快照把「运行中」盖回去。
  final Map<String, bool> _runningOverrides = <String, bool>{};
  List<Workspace> _workspaces = const <Workspace>[];
  Set<String> _pinnedIds = <String>{};
  Set<String> _archivedIds = <String>{};
  List<({String value, String name, String? description})> _permissionOptions = const [];
  final List<ApprovalRequest> _approvals = <ApprovalRequest>[];
  /// 79：刚切换成功的模型选择（宿主投影还没刷到时先用它显示）。
  final Map<String, ModelSelection> _modelOverrides = <String, ModelSelection>{};

  String get serverUrl => _serverUrl;
  String get deviceName => _deviceName;
  String get accentId => _accentId;
  AppAccent get accent => accentById(_accentId);
  bool get dark => _dark;
  /// 直连开关：开了才在 WebRTC 上试 LAN/P2P/TURN，失败自动回落 Relay。
  bool get directEnabled => _direct;
  double get textScale => _textScale;
  double get uiScale => _uiScale;

  // ---- 翻译设置 ----
  TranslateProvider get translatePreferred => _translatePreferred;
  bool get deepSeekLoggedIn => _deepSeekKey.isNotEmpty;
  bool get hostTranslateEnabled => _hostTranslate;
  /// 会话页点返回只是回到主机列表，不断开连接。
  bool get browsingHosts => _browsingHosts;
  /// 退出应用时是否断开连接（默认否，保持连接）。
  bool get disconnectOnExit => _disconnectOnExit;
  /// 后台保活（前台服务 + WifiLock），默认关，打开会提示耗电高。
  bool get keepAlive => _keepAlive;
  /// 下载优先直连（默认中继）。传输是整条隧道共用的，切换会影响所有请求。
  bool get downloadDirect => _downloadDirect;
  /// 界面动画与过渡动画（默认关）。
  bool get animationsEnabled => _animations;
  /// 流式输出（实时显示回复与思维链），默认开。
  bool get streamingEnabled => _streaming;

  Future<void> setStreaming(bool value) async {
    _streaming = value;
    await _prefs.setBool(_kStreaming, value);
    notifyListeners();
  }

  /// 是否已看过首次启动教程。
  bool get onboarded => _onboarded;

  Future<void> completeOnboarding() async {
    _onboarded = true;
    await _prefs.setBool(_kOnboarded, true);
    notifyListeners();
  }

  /// 会话内是否显示 AI 阅读的图片（默认关）。
  bool get showSessionImages => _showSessionImages;

  Future<void> setShowSessionImages(bool value) async {
    _showSessionImages = value;
    await _prefs.setBool(_kShowSessionImages, value);
    notifyListeners();
  }

  /// 会话内图片块默认是否展开（默认关＝折叠成「图片 N 张 · 点开」）。
  bool get imagesExpandedByDefault => _imagesExpandedByDefault;

  Future<void> setImagesExpandedByDefault(bool value) async {
    if (value == _imagesExpandedByDefault) return;
    _imagesExpandedByDefault = value;
    await _prefs.setBool(_kImagesExpanded, value);
    notifyListeners();
  }

  // ---- 震动反馈（77）----

  bool get hapticsEnabled => _haptics;
  HapticStrength get hapticStrength => _hapticStrength;
  bool hapticEventEnabled(HapticEvent e) => _hapticEvents[e] ?? true;

  Future<void> setHaptics(bool value) async {
    _haptics = value;
    await _prefs.setBool(_kHaptics, value);
    notifyListeners();
  }

  Future<void> setHapticStrength(HapticStrength value) async {
    _hapticStrength = value;
    await _prefs.setString(_kHapticStrength, value.id);
    notifyListeners();
  }

  Future<void> setHapticEvent(HapticEvent e, bool value) async {
    _hapticEvents[e] = value;
    await _prefs.setBool(e.prefsKey, value);
    notifyListeners();
  }

  /// 触发一次震动：总开关与该事件开关都开才震；失败静默。
  void haptic(HapticEvent e) {
    if (!_haptics) return;
    if (!(_hapticEvents[e] ?? true)) return;
    unawaited(HapticsBridge.vibrate(_hapticStrength));
  }

  /// 会话可用的一键指令（`commands/list`，Host 注册的 slash 命令）。
  Future<List<SessionCommand>> loadSessionCommands(String sessionId) async {
    final DshClient? client = _client;
    if (client == null) return const <SessionCommand>[];
    try {
      final Object? raw = await client.rpc.call('commands/list', <String, Object?>{'agentId': sessionId});
      final List<SessionCommand> out = <SessionCommand>[];
      if (raw is List) {
        for (final Object? item in raw) {
          if (item is Map) {
            final String name = '${item['name'] ?? ''}'.trim();
            if (name.isEmpty) continue;
            final Object? input = item['input'];
            final String? hint = input is Map && input['hint'] is String ? input['hint'] as String : null;
            out.add(SessionCommand(
              name: name,
              description: '${item['description'] ?? ''}'.trim(),
              hint: hint,
            ));
          }
        }
      }
      return out;
    } on Object catch (error) {
      _error = _describe(error);
      _errorAt = DateTime.now();
      notifyListeners();
      return const <SessionCommand>[];
    }
  }

  /// 执行一条 slash 指令（`commands/execute`），返回结果或 null（失败）。
  Future<CommandResult?> executeSessionCommand(String sessionId, String line) async {
    final DshClient? client = _client;
    if (client == null) return null;
    try {
      final CommandResult result = await client.executeCommand(sessionId, line);
      _error = null;
      notifyListeners();
      return result;
    } on Object catch (error) {
      _error = _describe(error);
      _errorAt = DateTime.now();
      notifyListeners();
      return null;
    }
  }

  Future<void> setDownloadDirect(bool value) async {
    if (value == _downloadDirect) return;
    _downloadDirect = value;
    await _prefs.setBool(_kDownloadDirect, value);
    final RemoteAccount? account = _account;
    if (account != null) {
      account.peerConnector = (_direct || _downloadDirect) ? flutterPeerConnector : null;
    }
    notifyListeners();
  }

  Future<void> setAnimations(bool value) async {
    _animations = value;
    await _prefs.setBool(_kAnimations, value);
    notifyListeners();
  }

  Future<void> setKeepAlive(bool value) async {
    _keepAlive = value;
    await _prefs.setBool(_kKeepAlive, value);
    final bool ok = await KeepAliveBridge.set(value);
    if (!ok && value) {
      // 原生侧没起来：回滚开关，避免状态与实际不一致。
      _keepAlive = false;
      await _prefs.setBool(_kKeepAlive, false);
      _error = '未授予所需权限，后台保活未开启';
      _errorAt = DateTime.now();
    }
    notifyListeners();
  }

  void openHostList() {
    if (_phase != RemotePhase.ready) return;
    _browsingHosts = true;
    notifyListeners();
  }

  void closeHostList() {
    if (!_browsingHosts) return;
    _browsingHosts = false;
    notifyListeners();
  }

  Future<void> setDisconnectOnExit(bool value) async {
    _disconnectOnExit = value;
    await _prefs.setBool(_kDisconnectOnExit, value);
    notifyListeners();
  }
  List<String> get hostProviders => List<String>.unmodifiable(_hostProviders);
  String? get hostTranslateError => _hostTranslateError;
  int get hostMaxChars => _hostMaxChars;
  bool get hostDeepSeekLoggedIn => _hostProviders.contains('deepseek-account');
  String get microsoftKey => _microsoftKey;
  String get microsoftRegion => _microsoftRegion;
  String get deepSeekKeyMasked {
    if (_deepSeekKey.isEmpty) return '';
    return _deepSeekKey.length <= 8 ? '已设置' : '...${_deepSeekKey.substring(_deepSeekKey.length - 4)}';
  }
  Brightness get brightness => _dark ? Brightness.dark : Brightness.light;
  RemotePhase get phase => _phase;
  String? get error => _error;

  /// 旧错误不该一直挂在界面上：超过 20 秒自动不再返回。
  String? get freshError {
    final String? text = _error;
    final DateTime? at = _errorAt;
    if (text == null) return null;
    if (at != null && DateTime.now().difference(at) > const Duration(seconds: 20)) return null;
    return text;
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    _errorAt = null;
    notifyListeners();
  }
  String? get loginUrl => _loginUrl;
  RemoteUser? get user => _user;
  RemoteHost? get host => _host;
  DshClient? get client => _client;
  RemoteConnectionState? get connection => _connection;
  List<RemoteHost> get hosts => List<RemoteHost>.unmodifiable(_hosts);
  List<SessionSummary> get sessions => List<SessionSummary>.unmodifiable(_sessions);
  bool isSessionRunning(SessionSummary session) => _runningOverrides[session.sessionId] ?? session.running;

  /// 记录某会话的最新运行状态（会话页 watch 流的 running 变化时也调用）。
  void noteSessionRunning(String sessionId, bool running) {
    if (_runningOverrides[sessionId] == running) return;
    _runningOverrides[sessionId] = running;
    notifyListeners();
  }

  static SessionSummary _copySession(SessionSummary s, {bool? running, DateTime? updatedAt}) => SessionSummary(
        sessionId: s.sessionId,
        updatedAt: updatedAt ?? s.updatedAt,
        running: running ?? s.running,
        blank: s.blank,
        agentAvailable: s.agentAvailable,
        cwd: s.cwd,
        parentSessionId: s.parentSessionId,
        origin: s.origin,
        projections: s.projections,
        projectionsKind: s.projectionsKind,
        raw: s.raw,
      );
  List<Workspace> get workspaces => List<Workspace>.unmodifiable(_workspaces);
  bool isPinned(String sessionId) => _pinnedIds.contains(sessionId);
  bool isArchived(String sessionId) => _archivedIds.contains(sessionId);
  List<({String value, String name, String? description})> get permissionOptions =>
      List<({String value, String name, String? description})>.unmodifiable(_permissionOptions);
  List<ApprovalRequest> get approvals => List<ApprovalRequest>.unmodifiable(_approvals);
  String? get pairCode => _pairCode;
  String? get pairHost => _pairHost;
  bool get pairDone => _pairDone;
  String? get pairError => _pairError;
  /// 手机上要打开的「添加电脑」网页地址（手表局域网 IP）。
  String? get pairUrl => lan.pairUrl;
  String? get lanUrl => lan.url;

  List<ApprovalRequest> approvalsFor(String sessionId) =>
      _approvals.where((ApprovalRequest a) => a.sessionId == sessionId).toList(growable: false);

  Future<void> boot() async {
    shape.setMode(ShapeModeLabel.parse(_prefs.getString(_kShape)));
    setDirectHostOverride(_directHost);
    _phase = RemotePhase.booting;
    _error = null;
    notifyListeners();
    await _ensureBridge();
    // 上次开启过后台保活：启动时恢复前台服务。
    if (_keepAlive) unawaited(KeepAliveBridge.set(true));
    try {
      final RemoteAccount account = _account ??= RemoteAccount(
        secrets: _secrets,
        serverUrl: _serverUrl,
        deviceName: _deviceName,
        platform: 'dsh-go-wear',
        clientVersion: '1.0.0',
        peerConnector: (_direct || _downloadDirect) ? flutterPeerConnector : null,
        preferredTransports: _transportPreference,
        // V27（70 剩余项）：直连预算从上游默认 8 s 缩到 5 s —— 直连/TURN 不通时更快回落中继，
        // 不再每轮干等 8 s + 8 s；宿主插件那侧上限 8 s，调大无意义。（若服务器下发 webrtcFallbackTimeoutMs，以服务器为准）
        directTimeout: const Duration(seconds: 5),
        onDirectFallback: _onDirectFallback,
      );
      _user = await account.currentUser();
      if (_user == null) {
        _phase = RemotePhase.needLogin;
        notifyListeners();
        return;
      }
      await refreshHosts();
      _phase = RemotePhase.hostPick;
    } catch (error) {
      _error = _describe(error);
      _phase = RemotePhase.needLogin;
    }
    notifyListeners();
  }

  /// 局域网网页常驻：登录页与「添加电脑」页都靠它，不再随登录开关。
  Future<void> _ensureBridge() async {
    if (lan.running) return;
    String jsQr = '';
    try {
      jsQr = await rootBundle.loadString('assets/jsqr.js');
    } on Object {
      jsQr = '';
    }
    lan.configurePairing(onClaim: _claimPairing, onStatus: _pairStatus);
    await lan.start(
      loginUrl: () => _loginUrl ?? '',
      deviceName: () => _deviceName,
      jsQr: jsQr,
    );
    notifyListeners();
  }

  /// 手机网页识别出电脑的配对二维码后，把文本交到这里。
  Future<Map<String, Object?>> _claimPairing(String raw) async {
    final RemoteAccount? account = _account;
    if (account == null) {
      return <String, Object?>{'error': 'PAIRING_UNAVAILABLE', 'message': '账号还没初始化'};
    }
    final String text = raw.trim();
    if (text.isEmpty) {
      return <String, Object?>{'error': 'PAIRING_SCAN_INVALID', 'message': '没有拿到二维码内容'};
    }
    try {
      final PairingScan scan = parsePairingScan(text);
      final PairingOffer offer = await account.resolvePairing(scan);
      final RemotePairing pairing = await account.claimPairing(offer);
      _pairing = pairing;
      _pairCode = pairing.verificationCode;
      _pairHost = offer.host.name;
      _pairDone = false;
      _pairError = null;
      notifyListeners();
      unawaited(
        pairing.result.then((RemotePairedHost paired) async {
          _pairDone = true;
          _pairHost = paired.host.name;
          _pairError = null;
          _user = paired.user;
          await refreshHosts();
          _phase = RemotePhase.hostPick;
          notifyListeners();
        }).catchError((Object error) {
          _pairError = _describe(error);
          notifyListeners();
        }),
      );
      return <String, Object?>{
        'code': _pairCode,
        'host': _pairHost,
        'expiresAt': pairing.codeExpiresAt.toIso8601String(),
      };
    } on Object catch (error) {
      _pairError = _describe(error);
      notifyListeners();
      return <String, Object?>{'error': 'PAIRING_FAILED', 'message': _pairError};
    }
  }

  Map<String, Object?> _pairStatus() => <String, Object?>{
        'done': _pairDone,
        'host': _pairHost,
        if (_pairError != null) 'error': _pairError,
      };

  Future<void> cancelPairing() async {
    await _pairing?.cancel();
    _pairing = null;
    _pairCode = null;
    _pairHost = null;
    _pairDone = false;
    _pairError = null;
    notifyListeners();
  }

  Future<void> refreshHosts() async {
    final RemoteAccount? account = _account;
    if (account == null) return;
    _hosts = await account.listHosts();
    _error = null;
    notifyListeners();
  }

  /// 二维码 + 局域网网页两条路：手机扫码或打开手表上的网页，都能完成授权。
  Future<void> startLogin() async {
    final RemoteAccount? account = _account;
    if (account == null) return;
    _phase = RemotePhase.loggingIn;
    _error = null;
    notifyListeners();
    try {
      final RemoteLogin login = await account.startLogin();
      _login = login;
      _loginUrl = login.loginUrl.toString();
      await lan.start(loginUrl: () => _loginUrl ?? '', deviceName: () => _deviceName);
      notifyListeners();
      final RemoteUser user = await login.result;
      _user = user;
      _login = null;
      _loginUrl = null;
      await refreshHosts();
      _phase = RemotePhase.hostPick;
    } catch (error) {
      _error = _describe(error);
      _phase = RemotePhase.needLogin;
    }
    notifyListeners();
  }

  Future<void> cancelLogin() async {
    _login?.cancel();
    _login = null;
    _loginUrl = null;
    _phase = RemotePhase.needLogin;
    notifyListeners();
  }

  Future<void> connect(RemoteHost host) async {
    final RemoteAccount? account = _account;
    if (account == null) return;
    _phase = RemotePhase.connecting;
    _error = null;
    _connection = null;
    _host = host;
    notifyListeners();
    try {
      final DshClient client = await account.connectHost(
        host,
        onState: (RemoteConnectionState state) {
          _connection = state;
          notifyListeners();
        },
        confirmNewHost: (RemoteHost candidate) async => true,
      );
      _client = client;
      TranslateConfig.hostClient = client;
      unawaited(loadHostTranslation());
      await _connSub?.cancel();
      _connSub = account.connectionStates.listen((RemoteConnectionState state) {
        _connection = state;
        notifyListeners();
      });
      await _hostEvents?.cancel();
      _hostEvents = client.hostEvents.listen(_onHostEvent);
      _sessions = await client.listSessions();
      await _workspaceSub?.cancel();
      _workspaceSub = client.watchWorkspaces().listen(
        _onWorkspaceUpdate,
        onError: (Object _) {},
      );
      _browsingHosts = false;
      _phase = RemotePhase.ready;
    } catch (error) {
      _error = _describe(error);
      _phase = RemotePhase.hostPick;
    }
    notifyListeners();
  }

  void _onHostEvent(HostEvent event) {
    switch (event) {
      case ApprovalRequestedEvent(:final ApprovalRequest request):
        if (!_approvals.any((ApprovalRequest a) => a.eventId == request.eventId)) {
          _approvals.add(request);
          haptic(HapticEvent.approval);
        }
      case UserQuestionRequestedEvent(:final UserQuestionRequest request):
        if (!_questions.any((UserQuestionRequest q) => q.eventId == request.eventId)) {
          _questions.add(request);
          haptic(HapticEvent.question);
        }
      case HostRequestCancelledEvent(:final String eventId):
        _approvals.removeWhere((ApprovalRequest a) => a.eventId == eventId);
        _questions.removeWhere((UserQuestionRequest q) => q.eventId == eventId);
      case SessionStatusEvent():
        // 先把事件里的 running 就地写入覆盖表，再异步刷新列表（避免等列表回来）。
        final SessionStatusEvent status = event;
        _runningOverrides[status.sessionId] = status.running;
        _scheduleSessionsRefresh();
      case SessionAddedEvent(:final SessionSummary summary):
        _sessions = <SessionSummary>[
          summary,
          ..._sessions.where((SessionSummary s) => s.sessionId != summary.sessionId),
        ];
      case SessionRemovedEvent(:final String sessionId):
        _sessions = _sessions.where((SessionSummary s) => s.sessionId != sessionId).toList();
        _runningOverrides.remove(sessionId);
      case SessionActivityEvent(:final String sessionId, :final DateTime updatedAt):
        _sessions = <SessionSummary>[
          for (final SessionSummary s in _sessions)
            s.sessionId == sessionId ? _copySession(s, updatedAt: updatedAt) : s,
        ];
      case _:
        return;
    }
    notifyListeners();
  }

  /// 工作区基线里带 pinnedSessionIds：置顶、工作区列表都从这里来。
  void _onWorkspaceUpdate(WorkspaceUpdate update) {
    switch (update) {
      case WorkspaceBaseline(
          :final List<Workspace> workspaces,
          :final List<String> pinnedSessionIds,
          :final List<String> archivedSessionIds,
        ):
        _workspaces = workspaces;
        _pinnedIds = pinnedSessionIds.toSet();
        _archivedIds = archivedSessionIds.toSet();
      case WorkspacePinnedUpdate(:final List<String> pinnedSessionIds):
        _pinnedIds = pinnedSessionIds.toSet();
      case WorkspaceArchivedUpdate(:final List<String> archivedSessionIds):
        _archivedIds = archivedSessionIds.toSet();
      case _:
        return;
    }
    notifyListeners();
  }

  /// 新建会话；[workspaceId] 为空就让主机用它自己的当前目录。
  Future<String?> createSession({String? workspaceId}) async {
    final DshClient? client = _client;
    if (client == null) return null;
    try {
      final SessionCreated created = await client.createSession(workspaceId: workspaceId);
      await refreshSessions();
      return created.sessionId;
    } on Object catch (error) {
      _error = _describe(error);
      notifyListeners();
      return null;
    }
  }

  Future<void> togglePin(String sessionId) async {
    final DshClient? client = _client;
    if (client == null) return;
    try {
      final List<String> ids = isPinned(sessionId)
          ? await client.unpinSession(sessionId)
          : await client.pinSession(sessionId);
      _pinnedIds = ids.toSet();
      notifyListeners();
    } on Object catch (error) {
      _error = _describe(error);
      notifyListeners();
    }
  }

  /// 归档会话（返回完整归档集合）；正在运行的可同时停止其工作。
  Future<bool> archiveSession(String sessionId, {bool stopActivity = true}) async {
    final DshClient? client = _client;
    if (client == null) return false;
    try {
      final List<String> ids = await client.archiveSession(sessionId, stopActivity: stopActivity);
      _archivedIds = ids.toSet();
      _error = null;
      _errorAt = null;
      notifyListeners();
      return true;
    } on Object catch (error) {
      _error = _describe(error);
      _errorAt = DateTime.now();
      notifyListeners();
      return false;
    }
  }

  /// 取消归档（返回完整归档集合）。
  Future<bool> unarchiveSession(String sessionId) async {
    final DshClient? client = _client;
    if (client == null) return false;
    try {
      final List<String> ids = await client.unarchiveSession(sessionId);
      _archivedIds = ids.toSet();
      _error = null;
      _errorAt = null;
      notifyListeners();
      return true;
    } on Object catch (error) {
      _error = _describe(error);
      _errorAt = DateTime.now();
      notifyListeners();
      return false;
    }
  }

  /// 重命名会话：调 `session/rename`（宿主会钉住标题、停止自动命名）。
  /// 成功返回宿主确认后的标题，并把本地列表的标题即时更新；失败写 `_error` 返回 null。
  Future<String?> renameSession(String sessionId, String title) async {
    final DshClient? client = _client;
    if (client == null) return null;
    final String trimmed = title.trim();
    if (trimmed.isEmpty) return null;
    try {
      final String returned = await client.renameSession(sessionId, trimmed);
      final String applied = returned.trim().isEmpty ? trimmed : returned.trim();
      _sessions = <SessionSummary>[
        for (final SessionSummary s in _sessions)
          if (s.sessionId == sessionId)
            s.copyWith(
              projections: s.projections.withValue('title', applied, s.projections.asOfSeq),
            )
          else
            s,
      ];
      _error = null;
      _errorAt = null;
      notifyListeners();
      return applied;
    } on Object catch (error) {
      _error = _describe(error);
      _errorAt = DateTime.now();
      notifyListeners();
      return null;
    }
  }

  /// 权限预设清单（含 `auto`：会话级自动放行，用于「自动批准」）。
  Future<void> loadPermissionPresets() async {
    final DshClient? client = _client;
    if (client == null) return;
    try {
      final ({List<({String value, String name, String? description})> options, List<({String value, String name, String? description})> defaultOptions, String defaultPreset}) catalog =
          await client.permissionPresets();
      _permissionOptions = catalog.options;
      _error = null;
      notifyListeners();
    } on Object catch (error) {
      _error = _describe(error);
      notifyListeners();
    }
  }

  /// 切权限预设（`/permission <preset>`）。`auto` 就是会话内自动批准。
  /// 检查 `CommandResult.success`：宿主拒绝（命令未注册/预设不识别等）不再当成功。
  Future<({bool ok, String? message})> setPermissionPreset(String sessionId, String preset) async {
    final DshClient? client = _client;
    if (client == null) return (ok: false, message: '未连接');
    try {
      final CommandResult result = await client.setPermissionPreset(sessionId, preset);
      if (!result.success) {
        final String message = (result.text ?? '').trim().isEmpty ? '宿主拒绝了切换' : (result.text ?? '').trim();
        _error = message;
        _errorAt = DateTime.now();
        notifyListeners();
        return (ok: false, message: message);
      }
      _error = null;
      notifyListeners();
      final String text = (result.text ?? '').trim();
      return (ok: true, message: text.isEmpty ? null : text);
    } on Object catch (error) {
      final String message = _describe(error);
      _error = message;
      _errorAt = DateTime.now();
      notifyListeners();
      return (ok: false, message: message);
    }
  }

  // ---------------------------------------------------------------- 模型

  ModelCatalog? _catalog;
  ModelCatalog? get modelCatalog => _catalog;

  Future<void> loadModels() async {
    final DshClient? client = _client;
    if (client == null) return;
    try {
      _catalog = await client.listModels();
      _error = null;
    } on Object catch (error) {
      _error = _describe(error);
    }
    notifyListeners();
  }

  /// 切会话的模型与思考强度。`reasoningEffort == null` 表示用模型默认。
  Future<bool> setSessionModel(String sessionId, String provider, String model, {String? reasoningEffort}) async {
    final DshClient? client = _client;
    if (client == null) return false;
    try {
      final ModelSelection selected = await client.setModel(
        sessionId,
        provider: provider,
        model: model,
        reasoningEffort: reasoningEffort,
      );
      // 79：用宿主返回的选中结果就地更新本地覆盖，副标题/选中态不必等投影刷新。
      _modelOverrides[sessionId] = selected;
      _error = null;
      notifyListeners();
      return true;
    } on Object catch (error) {
      _error = _describe(error);
      notifyListeners();
      return false;
    }
  }

  /// 本地刚切换成功、宿主投影还没追上的模型选择（没有则 null）。
  ModelSelection? modelOverrideFor(String sessionId) => _modelOverrides[sessionId];

  /// 宿主投影已与本地选择一致时清掉覆盖，之后以宿主投影为准。
  void noteSessionProjections(String sessionId, SessionProjections projections) {
    final ModelSelection? local = _modelOverrides[sessionId];
    if (local == null) return;
    final ModelSelection? host = projections.nextModel;
    if (host != null &&
        host.provider == local.provider &&
        host.model == local.model &&
        host.reasoningEffort == local.reasoningEffort) {
      _modelOverrides.remove(sessionId);
    }
  }

  // ---------------------------------------------------------------- 提问

  final List<UserQuestionRequest> _questions = <UserQuestionRequest>[];
  List<UserQuestionRequest> questionsFor(String sessionId) =>
      _questions.where((UserQuestionRequest q) => q.sessionId == sessionId).toList(growable: false);

  Future<void> answerQuestion(UserQuestionRequest request, List<QuestionAnswer> answers) async {
    final DshClient? client = _client;
    if (client == null) return;
    try {
      await client.answerQuestion(request, answers);
      _questions.removeWhere((UserQuestionRequest q) => q.eventId == request.eventId);
      _error = null;
    } on Object catch (error) {
      _error = _describe(error);
    }
    notifyListeners();
  }

  Future<void> rejectQuestion(UserQuestionRequest request) async {
    final DshClient? client = _client;
    if (client == null) return;
    try {
      await client.rejectQuestion(request);
      _questions.removeWhere((UserQuestionRequest q) => q.eventId == request.eventId);
      _error = null;
    } on Object catch (error) {
      _error = _describe(error);
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------- 翻译

  Future<void> setTranslatePreferred(TranslateProvider provider) async {
    _translatePreferred = provider;
    TranslateConfig.preferred = provider;
    await _prefs.setString(_kTranslatePreferred, provider.name);
    notifyListeners();
  }

  /// DeepSeek 登录：验证 API Key（GET /models 200）后保存。
  Future<bool> loginDeepSeek(String key) async {
    final String k = key.trim();
    if (k.isEmpty) return false;
    final bool ok = await TranscriptTranslate.verifyDeepSeekKey(k);
    if (!ok) return false;
    _deepSeekKey = k;
    TranslateConfig.deepSeekKey = k;
    TranslateConfig.deepSeekLoggedIn = true;
    await _prefs.setString(_kDeepSeekKey, k);
    notifyListeners();
    return true;
  }

  Future<void> logoutDeepSeek() async {
    _deepSeekKey = '';
    TranslateConfig.deepSeekKey = '';
    TranslateConfig.deepSeekLoggedIn = false;
    await _prefs.remove(_kDeepSeekKey);
    notifyListeners();
  }

  Future<void> setMicrosoftKey(String key) async {
    _microsoftKey = key.trim();
    TranslateConfig.microsoftKey = _microsoftKey;
    await _prefs.setString(_kMicrosoftKey, _microsoftKey);
    notifyListeners();
  }

  Future<void> setMicrosoftRegion(String region) async {
    _microsoftRegion = region.trim();
    TranslateConfig.microsoftRegion = _microsoftRegion;
    await _prefs.setString(_kMicrosoftRegion, _microsoftRegion);
    notifyListeners();
  }

  /// 宿主（电脑上的 DSH）翻译能力：查询当前宿主可用的翻译 provider 列表。
  Future<void> loadHostTranslation() async {
    final DshClient? client = _client;
    if (client == null) {
      _hostProviders = const <String>[];
      _hostTranslateError = '未连接主机';
      _hostMaxChars = 4000;
      TranslateConfig.hostProviders = _hostProviders;
      TranslateConfig.hostMaxChars = _hostMaxChars;
      notifyListeners();
      return;
    }
    try {
      final CotTranslationLimits limits = await client.cotTranslationLimits();
      _hostProviders = limits.availableProviders;
      _hostMaxChars = limits.maxTextChars;
      _hostTranslateError = null;
    } on Object catch (error) {
      _hostProviders = const <String>[];
      _hostTranslateError = _describe(error);
    }
    TranslateConfig.hostProviders = _hostProviders;
    TranslateConfig.hostMaxChars = _hostMaxChars;
    notifyListeners();
  }

  /// 翻译引擎切换到宿主（电脑）：使用宿主可用的翻译服务，优先宿主登录的 DeepSeek 账号。
  Future<void> setHostTranslate(bool value) async {
    _hostTranslate = value;
    TranslateConfig.hostEnabled = value;
    await _prefs.setBool(_kHostTranslate, value);
    if (value) unawaited(loadHostTranslation());
    notifyListeners();
  }

  // ---------------------------------------------------------------- 缩放

  Future<void> setTextScale(double value) async {
    _textScale = value;
    WearMetrics.textScale = value;
    await _prefs.setDouble(_kTextScale, value);
    notifyListeners();
  }

  Future<void> setUiScale(double value) async {
    _uiScale = value;
    WearMetrics.ui = value;
    await _prefs.setDouble(_kUiScale, value);
    notifyListeners();
  }

  // ---------------------------------------------------------------- 存储

  /// 云端/本地存储占用与空间（原生侧给 StatFs）。失败返回空表。
  Future<Map<String, Object?>> storageInfo() async {
    return CrashReporter.storeInfo();
  }

  Future<void> respondApproval(ApprovalRequest request, {required bool allow}) async {
    final DshClient? client = _client;
    if (client == null) return;
    try {
      await client.respondApproval(request, allow ? ApprovalDecision.allowOnce : ApprovalDecision.reject);
      _approvals.removeWhere((ApprovalRequest a) => a.eventId == request.eventId);
    } catch (error) {
      _error = _describe(error);
    }
    notifyListeners();
  }

  /// 宿主事件（运行状态变化等）触发的列表刷新做 400 ms 防抖，避免连续事件各打一次慢接口。
  void _scheduleSessionsRefresh() {
    _sessionsRefreshTimer?.cancel();
    _sessionsRefreshTimer = Timer(const Duration(milliseconds: 400), () {
      _sessionsRefreshTimer = null;
      unawaited(refreshSessions());
    });
  }

  Future<void> refreshSessions() async {
    final DshClient? client = _client;
    if (client == null) return;
    if (_sessionsRefreshing) {
      // 已有一次在途：只记下「完了再刷一次」，不叠加请求（宿主 session/list 可能 60 秒才超时）。
      _sessionsRefreshQueued = true;
      return;
    }
    _sessionsRefreshing = true;
    try {
      final List<SessionSummary> fetched = await client.listSessions();
      // 应用实时的 running 覆盖，防止旧快照把事件带来的新状态盖回去。
      _sessions = <SessionSummary>[
        for (final SessionSummary s in fetched)
          if (_runningOverrides[s.sessionId] != null && _runningOverrides[s.sessionId] != s.running)
            _copySession(s, running: _runningOverrides[s.sessionId])
          else
            s,
      ];
      _error = null;
      notifyListeners();
    } catch (error) {
      _error = _describe(error);
      notifyListeners();
    } finally {
      _sessionsRefreshing = false;
      if (_sessionsRefreshQueued) {
        _sessionsRefreshQueued = false;
        unawaited(refreshSessions());
      }
    }
  }

  /// 发消息：支持图片（内联 base64）与文件（先传到会话工作区再引用路径），
  /// [mode] 决定投递方式（steer=立即/插话，queue=本轮结束后）。
  Future<String?> sendPrompt(
    String sessionId,
    String text, {
    PromptMode mode = PromptMode.queue,
    List<PromptImage> images = const <PromptImage>[],
    List<String> fileReceiptIds = const <String>[],
  }) async {
    final DshClient? client = _client;
    if (client == null) return null;
    try {
      final String id = await client.prompt(
        sessionId,
        text,
        images: images,
        fileReceiptIds: fileReceiptIds,
        mode: mode,
      );
      _error = null;
      await refreshSessions();
      return id;
    } catch (error) {
      _error = _describe(error);
      notifyListeners();
      return null;
    }
  }

  /// 把本地文件推到会话工作区，返回它在工作区里的相对路径（写进 prompt 文本即可）。
  Future<String?> uploadFileToWorkspace(
    String sessionId,
    Uint8List bytes,
    String name, {
    void Function(int sent, int total)? onProgress,
  }) async {
    final DshClient? client = _client;
    if (client == null) return null;
    try {
      final WorkspaceUploadedFile file =
          await client.uploadWorkspaceFile(sessionId, bytes, name: name, onProgress: onProgress);
      _error = null;
      return file.path;
    } on Object catch (error) {
      _error = _describe(error);
      notifyListeners();
      return null;
    }
  }

  /// 撤回一条还在排队的消息。
  Future<void> withdrawQueued(String sessionId, String itemId) async {
    final DshClient? client = _client;
    if (client == null) return;
    try {
      await client.updateQueue(sessionId, itemId, remove: true);
      _error = null;
      notifyListeners();
    } on Object catch (error) {
      _error = _describe(error);
      notifyListeners();
    }
  }

  Future<void> cancelTurn(String sessionId) async {
    try {
      await _client?.cancel(sessionId);
    } catch (error) {
      _error = _describe(error);
      notifyListeners();
    }
  }

  Future<void> disconnect() async {
    downloadManager.cancelAll();
    await _hostEvents?.cancel();
    _hostEvents = null;
    await _connSub?.cancel();
    _connSub = null;
    await _workspaceSub?.cancel();
    _workspaceSub = null;
    final DshClient? client = _client;
    _client = null;
    TranslateConfig.hostClient = null;
    _hostProviders = const <String>[];
    _hostTranslateError = null;
    _host = null;
    _sessions = const <SessionSummary>[];
    _runningOverrides.clear();
    _workspaces = const <Workspace>[];
    _pinnedIds = <String>{};
    _archivedIds = <String>{};
    _approvals.clear();
    _connection = null;
    _browsingHosts = false;
    try {
      await client?.close();
    } on Object {
      // 关闭失败不影响本地状态。
    }
    _phase = RemotePhase.hostPick;
    notifyListeners();
  }

  Future<void> forgetHost(RemoteHost host) async {
    try {
      await _account?.forgetHost(host.id);
      await refreshHosts();
    } catch (error) {
      _error = _describe(error);
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    await disconnect();
    try {
      await _account?.logout();
    } on Object {
      // 令牌已失效时也要能退出。
    }
    _account = null;
    _user = null;
    _hosts = const <RemoteHost>[];
    _phase = RemotePhase.needLogin;
    notifyListeners();
  }

  Future<void> setServerUrl(String value) async {
    final String next = value.trim();
    if (next.isEmpty || next == _serverUrl) return;
    _serverUrl = next;
    await _prefs.setString(_kServer, next);
    await disconnect();
    _account = null;
    await boot();
  }

  Future<void> setDeviceName(String value) async {
    _deviceName = value.trim().isEmpty ? 'DSH Go Watch' : value.trim();
    await _prefs.setString(_kDevice, _deviceName);
    notifyListeners();
  }

  Future<void> setAccent(AppAccent accent) async {
    _accentId = accent.id;
    await _prefs.setString(_kAccent, _accentId);
    notifyListeners();
  }

  Future<void> setDark(bool value) async {
    _dark = value;
    await _prefs.setBool(_kDark, value);
    notifyListeners();
  }

  /// 直连开关。关闭时连 WebRTC 都不初始化，纯 Relay（最省电最稳）。
  /// 打开后下一次（重）连接生效，失败由协议层自动回落 Relay。
  Future<void> setDirect(bool value) async {
    if (value == _direct) return;
    _direct = value;
    await _prefs.setBool(_kDirect, value);
    final RemoteAccount? account = _account;
    if (account != null) {
      account.peerConnector = (value || _downloadDirect) ? flutterPeerConnector : null;
    }
    notifyListeners();
  }

  /// 协议层的直连回落通知：记下原因码，界面显示「直连超时，已切中继」之类的说明。
  void _onDirectFallback(String reason) {
    _directFallback = reason;
    notifyListeners();
  }

  /// 直连回落原因的简短中文说明；没有回落过返回 null。
  String? get directFallbackLabel {
    final String? r = _directFallback;
    if (r == null || r.isEmpty) return null;
    return switch (r) {
      'directTimeout' => '直连超时',
      'directFailed' => '直连失败',
      'turnTimeout' => 'TURN 超时',
      'turnFailed' => 'TURN 失败',
      'turnUnavailable' => 'TURN 不可用',
      'directRecentlyFailed' => '直连刚失败',
      'webrtcUnavailable' => '直连不可用',
      _ => '直连不可用',
    };
  }

  /// 手动直连地址（主机在虚拟局域网里的 IP，如 100.x）。空串＝不用。
  String get directHost => _directHost;

  /// 保存直连地址：写入 prefs 并同步给 WebRTC 适配层；已在主界面时立即重连让新地址本轮生效。
  /// 填了非空地址而直连开关是关的：顺带打开直连开关。
  Future<void> setDirectHost(String value) async {
    final String next = value.trim();
    if (next == _directHost) return;
    _directHost = next;
    await _prefs.setString(_kDirectHost, next);
    setDirectHostOverride(next);
    if (next.isNotEmpty && !_direct) {
      await setDirect(true);
    }
    notifyListeners();
    // V27（71）：填了地址且当前已连上主机 → 立即重连一次，本轮就按新地址尝试直连，不用等下次冷启动。
    final RemoteHost? host = _host;
    if (next.isNotEmpty && host != null && _account != null && _phase == RemotePhase.ready) {
      unawaited(connect(host));
    }
  }

  Future<List<RemoteTransportMode>> _transportPreference() async =>
      (_direct || _downloadDirect)
          ? const <RemoteTransportMode>[
              RemoteTransportMode.lan,
              RemoteTransportMode.p2p,
              RemoteTransportMode.turn,
              RemoteTransportMode.relay,
            ]
          : const <RemoteTransportMode>[RemoteTransportMode.relay];

  Future<void> setShapeMode(ShapeMode mode) async {
    shape.setMode(mode);
    await _prefs.setString(_kShape, mode.wire);
    notifyListeners();
  }

  String _describe(Object error) {
    _errorAt = DateTime.now();
    if (error is RemoteConnectException) {
      return '${error.failure.code} · ${error.failure.message}';
    }
    if (error is DshRemoteException) {
      return '${error.code} · ${error.message}';
    }
    return '$error';
  }

  @override
  void dispose() {
    _sessionsRefreshTimer?.cancel();
    _hostEvents?.cancel();
    _connSub?.cancel();
    lan.stop();
    super.dispose();
  }
}

/// Host 注册的一条 slash 指令（commands/list 返回项）。
class SessionCommand {
  const SessionCommand({required this.name, this.description = '', this.hint});

  final String name;
  final String description;

  /// 需要参数时 Host 给的输入提示；null 表示直接执行。
  final String? hint;
}
