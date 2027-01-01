/// 全局显示缩放：textScale 走 MediaQuery 的 textScaler；ui 缩放影响内边距与卡片尺寸。
class WearMetrics {
  WearMetrics._();

  static double textScale = 1.0;
  static double ui = 1.0;

  /// 元素尺寸（padding / 行高等）统一乘这个系数。
  static double s(double value) => value * ui;
}
