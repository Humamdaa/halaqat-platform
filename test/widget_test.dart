import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halaqat_real_app/core/errors/app_error.dart';
import 'package:halaqat_real_app/main.dart';

void main() {
  testWidgets('renders the startup error screen without a database connection',
      (tester) async {
    await tester.pumpWidget(
      StartupErrorApp(
        error: AppError.from(StateError('private configuration details')),
      ),
    );

    expect(find.text('تعذر تشغيل التطبيق'), findsOneWidget);
    expect(find.text(AppError.unexpected.message), findsOneWidget);
    expect(find.byType(SelectableText), findsNothing);
    expect(find.textContaining('private configuration details'), findsNothing);
  });
}
