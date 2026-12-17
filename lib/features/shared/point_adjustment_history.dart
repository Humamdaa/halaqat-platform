import 'package:flutter/material.dart';
import '../../core/errors/app_error.dart';

import '../../models/point_adjustment.dart';
import '../../services/point_adjustment_service.dart';

class PointAdjustmentHistory extends StatefulWidget {
  const PointAdjustmentHistory(
      {super.key, required this.load, this.expandable = false});

  final bool expandable;
  final Future<List<PointAdjustment>> Function(int) load;

  @override
  State<PointAdjustmentHistory> createState() => _PointAdjustmentHistoryState();
}

class _PointAdjustmentHistoryState extends State<PointAdjustmentHistory> {
  final _entries = <PointAdjustment>[];
  bool _loading = true;
  String? _error;
  bool _hasMore = false;

  @override
  void initState() {
    super.initState();
    _nextPage();
  }

  Future<void> _nextPage() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.load(_entries.length);
      if (!mounted) return;
      setState(() {
        _entries.addAll(page.take(PointAdjustmentService.pageSize));
        _hasMore = page.length > PointAdjustmentService.pageSize;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = AppError.from(error).message;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('سجل تعديلات النقاط',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          if (_entries.isEmpty && !_loading && _error == null)
            const Text('لا توجد تعديلات خارج الجلسات.'),
          for (final entry in _entries)
            if (widget.expandable)
              Card(
                  child: ExpansionTile(
                shape: const Border(),
                title: Text(
                    entry.amount > 0 ? '+${entry.amount}' : '${entry.amount}',
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.end,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: entry.amount > 0
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.error,
                        fontWeight: FontWeight.bold)),
                subtitle: Text(MaterialLocalizations.of(context)
                    .formatCompactDate(entry.createdAt.toLocal())),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Divider(),
                  Text(entry.reason,
                      style: Theme.of(context).textTheme.bodyLarge),
                  const SizedBox(height: 8),
                  Text(entry.teacher,
                      style: Theme.of(context).textTheme.labelLarge),
                ],
              ))
            else
              Card(
                  child: ListTile(
                title: Text(entry.reason),
                subtitle: Text(
                  '${entry.teacher} • ${MaterialLocalizations.of(context).formatCompactDate(entry.createdAt.toLocal())}',
                ),
                trailing: Text(
                  entry.amount > 0 ? '+${entry.amount}' : '${entry.amount}',
                  textDirection: TextDirection.ltr,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              )),
          if (_loading) const LinearProgressIndicator(),
          if (_error case final message?)
            TextButton(onPressed: _nextPage, child: Text(message))
          else if (_hasMore && !_loading)
            TextButton(
                onPressed: _nextPage, child: const Text('عرض تعديلات أقدم')),
        ],
      );
}
