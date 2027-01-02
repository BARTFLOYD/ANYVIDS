import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anyvids/app/theme.dart';

void main() {
  test('buildTheme uses Material 3 dark scheme', () {
    final t = buildTheme(Brightness.dark, const Color(0xFFE25B2A));
    expect(t.useMaterial3, isTrue);
    expect(t.colorScheme.brightness, Brightness.dark);
  });

  test('buildTheme light', () {
    final t = buildTheme(Brightness.light, const Color(0xFFE25B2A));
    expect(t.colorScheme.brightness, Brightness.light);
  });
}
