import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halaqat_real_app/features/shared/point_adjustment_dialog.dart';
import 'package:halaqat_real_app/models/point_adjustment.dart';

void main() {
  test('validates decimal limits and accepts Arabic digits', () {
    expect(PointAdjustmentRequest.parseMagnitude('١٢٫٥٠'), 12.5);
    expect(PointAdjustmentRequest.parseMagnitude('۰٫۲۵'), 0.25);
    for (final value in ['', '0', '-1', '1e2', '1.001', '10000.01']) {
      expect(PointAdjustmentRequest.parseMagnitude(value), isNull);
    }
    expect(PointAdjustmentRequest.parseMagnitude('10000'), 10000);
  });

  testWidgets('deducts, previews the balance, and retries the same request',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final requests = <PointAdjustmentRequest>[];
    bool? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
          builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    result = await showDialog<bool>(
                      context: context,
                      barrierDismissible: false,
                      builder: (_) => PointAdjustmentDialog(
                        balance: 10,
                        submit: (request) async {
                          requests.add(request);
                          if (requests.length == 1) {
                            throw StateError('Connection lost');
                          }
                        },
                      ),
                    );
                  },
                  child: const Text('Open'),
                ),
              )),
    ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('خصم'));
    await tester.enterText(find.byType(TextFormField).first, '١٫١٤');
    await tester.tap(find.byTooltip('تقليل القيمة'));
    await tester.pumpAndSettle();
    expect(find.text('الرصيد المتوقع في الحلقة: 9.86'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, '');
    await tester.tap(find.byTooltip('زيادة القيمة'));
    await tester.pumpAndSettle();
    expect(find.text('الرصيد المتوقع في الحلقة: 9.00'), findsOneWidget);
    await tester.tap(find.text('حفظ التعديل'));
    await tester.pumpAndSettle();
    expect(find.text('أدخل سبب التعديل'), findsOneWidget);
    expect(requests, isEmpty);
    await tester.enterText(find.byType(TextFormField).last, 'تصحيح');
    await tester.tap(find.text('حفظ التعديل'));
    await tester.pumpAndSettle();
    expect(requests.single.amount, -1);
    expect(requests.single.reason, 'تصحيح');
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(requests, hasLength(2));
    expect(requests.last.id, requests.first.id);
    expect(result, isTrue);
    expect(tester.takeException(), isNull);
  });
}
