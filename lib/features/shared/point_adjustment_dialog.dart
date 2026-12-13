import 'dart:math';

import 'package:flutter/material.dart';
import '../../core/errors/app_error.dart';

import '../../models/point_adjustment.dart';

class PointAdjustmentDialog extends StatefulWidget {
  const PointAdjustmentDialog({
    super.key,
    required this.balance,
    required this.submit,
  });

  final num balance;
  final Future<void> Function(PointAdjustmentRequest) submit;

  @override
  State<PointAdjustmentDialog> createState() => _PointAdjustmentDialogState();
}

class _PointAdjustmentDialogState extends State<PointAdjustmentDialog> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  bool _deduct = false;
  bool _saving = false;
  String? _error;
  PointAdjustmentRequest? _request;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  String _requestId() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex =
        bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  num? get _magnitude => PointAdjustmentRequest.parseMagnitude(_amount.text);

  void _step(int delta) {
    final cents = (((_magnitude ?? 0) * 100).round() + delta * 100)
        .clamp(0, PointAdjustmentRequest.maximum * 100);
    final text = cents % 100 == 0
        ? (cents ~/ 100).toString()
        : (cents / 100).toStringAsFixed(2);
    setState(() => _amount.text = text);
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final amount = _magnitude!;
    final request = _request ??= PointAdjustmentRequest(
      _deduct ? -amount : amount,
      _reason.text.trim(),
      _requestId(),
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.submit(request);
      if (mounted) Navigator.of(context).pop(true);
    } on PointAdjustmentRejection catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _request = null;
        _error = error == PointAdjustmentRejection.permission
            ? 'لا يمكن تعديل النقاط لهذا الطالب في هذه الحلقة.'
            : 'تعذّر قبول التعديل. تحقّق من القيمة والسبب.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        final failure = AppError.from(error);
        _error = failure == AppError.unexpected
            ? 'تعذّر تأكيد الحفظ. أعد المحاولة لإرسال الطلب نفسه.'
            : failure.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final magnitude = _magnitude;
    final balance = widget.balance + (magnitude ?? 0) * (_deduct ? -1 : 1);
    final locked = _saving || _request != null;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: !_saving && _request == null,
        child: AlertDialog(
          scrollable: true,
          title: const Text('تعديل النقاط'),
          content: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                        value: false,
                        icon: Icon(Icons.add),
                        label: Text('إضافة')),
                    ButtonSegment(
                        value: true,
                        icon: Icon(Icons.remove),
                        label: Text('خصم')),
                  ],
                  selected: {_deduct},
                  onSelectionChanged: locked
                      ? null
                      : (values) => setState(() => _deduct = values.single),
                ),
                const SizedBox(height: 12),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  IconButton(
                      onPressed: locked ? null : () => _step(1),
                      icon: const Icon(Icons.add),
                      tooltip: 'زيادة القيمة'),
                  Expanded(
                      child: TextFormField(
                    controller: _amount,
                    readOnly: locked,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                        labelText: 'النقاط', border: OutlineInputBorder()),
                    onChanged: (_) => setState(() {}),
                    validator: (value) =>
                        _magnitude == null ? 'من ٠٫٠١ إلى ١٠٬٠٠٠' : null,
                  )),
                  IconButton(
                      onPressed: locked ? null : () => _step(-1),
                      icon: const Icon(Icons.remove),
                      tooltip: 'تقليل القيمة'),
                ]),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _reason,
                  readOnly: locked,
                  maxLength: 300,
                  maxLines: 2,
                  decoration: const InputDecoration(
                      labelText: 'السبب', border: OutlineInputBorder()),
                  validator: (value) =>
                      (value ?? '').trim().isEmpty ? 'أدخل سبب التعديل' : null,
                ),
                Text('الرصيد المتوقع في الحلقة: ${balance.toStringAsFixed(2)}',
                    style: Theme.of(context).textTheme.titleSmall),
                if (_error case final error?)
                  Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(error,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error))),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: _saving
                    ? null
                    : () => Navigator.pop(context, _request != null),
                child: const Text('إغلاق')),
            FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving
                    ? 'جارٍ الحفظ…'
                    : _request == null
                        ? 'حفظ التعديل'
                        : 'إعادة المحاولة')),
          ],
        ),
      ),
    );
  }
}
