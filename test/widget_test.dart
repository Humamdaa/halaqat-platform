import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halaqat_real_app/main.dart';

void main() {
  testWidgets('renders the startup error screen without a database connection',
      (tester) async {
    await tester.pumpWidget(
      const StartupErrorApp(error: 'Configuration unavailable', stackTrace: ''),
    );

    expect(find.text('Startup Error'), findsOneWidget);
    expect(find.byType(SelectableText), findsWidgets);
    expect(find.text('Configuration unavailable'), findsOneWidget);
  });
}
