import 'package:dsh_remote/dsh_remote.dart';

/// 会话的 token 用量与上下文压力。
/// 数据来自宿主 `session/control` 投影：`tokenUsage` / `contextPressure` /
/// `sessionStats`（与上游 dsh-Go 的 usage_state.dart 同源）。
class SessionUsage {
  const SessionUsage({
    this.uncachedInput = 0,
    this.output = 0,
    this.cacheRead = 0,
    this.cacheWrite = 0,
    this.pressureTokens,
    this.projectedTokens,
    this.contextWindow,
    this.turns,
  });

  factory SessionUsage.fromProjections(SessionProjections projections) {
    int? n(Map<String, Object?> m, String key) {
      final Object? v = m[key];
      return v is num ? v.toInt() : null;
    }

    Map<String, Object?> map(String key) {
      final Object? raw = projections.values[key];
      return raw is Map ? raw.cast<String, Object?>() : const <String, Object?>{};
    }

    final Map<String, Object?> tokens = map('tokenUsage');
    final Map<String, Object?> pressure = map('contextPressure');
    final Map<String, Object?> stats = map('sessionStats');
    return SessionUsage(
      uncachedInput: n(tokens, 'uncachedInputTokens') ?? n(tokens, 'inputTokens') ?? 0,
      output: n(tokens, 'outputTokens') ?? 0,
      cacheRead: n(tokens, 'cacheReadTokens') ?? 0,
      cacheWrite: n(tokens, 'cacheWriteTokens') ?? 0,
      pressureTokens: n(pressure, 'pressureTokens'),
      projectedTokens: n(pressure, 'projectedTokens'),
      contextWindow: n(pressure, 'contextWindow'),
      turns: n(stats, 'turns'),
    );
  }

  final int uncachedInput;
  final int output;
  final int cacheRead;
  final int cacheWrite;
  final int? pressureTokens;
  final int? projectedTokens;
  final int? contextWindow;
  final int? turns;

  /// 计费输入 = 未缓存输入 + 缓存读 + 缓存写。
  int get input => uncachedInput + cacheRead + cacheWrite;

  /// 当前上下文里的 token 估算：优先用「下一次请求的投影值」。
  int? get contextTokens => projectedTokens ?? pressureTokens;

  /// 上下文窗口占用比例（0–1）；任一数值缺失返回 null（不显示）。
  double? get contextFraction {
    final int? window = contextWindow;
    final int? tokens = contextTokens;
    if (window == null || window <= 0 || tokens == null) return null;
    return (tokens / window).clamp(0.0, 1.0);
  }

  bool get hasData => contextWindow != null || input > 0 || output > 0;
}
