import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anyvids/app/theme.dart';

void main() {
  testWidgets('theme builds MaterialApp scaffold', (tester) async {
    final theme = buildTheme(Brightness.dark, const Color(0xFFE25B2A));
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          appBar: AppBar(title: const Text('ANYVIDS')),
          body: const Center(child: Text('ready')),
        ),
      ),
    );
    expect(find.text('ANYVIDS'), findsOneWidget);
    expect(find.text('ready'), findsOneWidget);
  });
}
