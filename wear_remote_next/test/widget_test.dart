import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wear_remote/theme/dsh_theme.dart';
import 'package:wear_remote/wear/shape.dart';

void main() {
  test('六套配色都在，且能按 id 取回', () {
    expect(dshAccents.length, 6);
    expect(accentById('dusk').label, '暮紫');
    expect(accentById('nope').id, AppAccent.mist.id);
  });

  test('形状档位：自动跟随设备，圆形/方形强制覆盖', () {
    final ShapeController round = ShapeController(ShapeMode.auto, deviceIsRound: true);
    expect(round.isRound, isTrue);
    round.setMode(ShapeMode.square);
    expect(round.isRound, isFalse);
    final ShapeController square = ShapeController(ShapeMode.auto, deviceIsRound: false);
    expect(square.isRound, isFalse);
    square.setMode(ShapeMode.round);
    expect(square.isRound, isTrue);
  });

  test('主题两个印次都能构建', () {
    expect(dshTheme(brightness: Brightness.dark, accent: AppAccent.mist).brightness, Brightness.dark);
    expect(dshTheme(brightness: Brightness.light, accent: AppAccent.dusk).brightness, Brightness.light);
  });
}
