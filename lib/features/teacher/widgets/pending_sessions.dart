import 'package:flutter/material.dart';

import '../../../models/offline_session.dart';
import '../../../models/teacher_models.dart';
import '../offline_controller.dart';
import '../teacher_date_format.dart';
import '../teacher_session_screen.dart';

Future<void> openPending(BuildContext context, OfflineController offline,
    PendingSession draft) async {
  if (!offline.begin(draft)) return;
  try {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: TeacherSessionScreen(
          circle: draft.roster.circle,
          session: draft.session,
          local: draft,
          offline: offline,
        ),
      ),
    ));
  } finally {
    offline.end(draft.id);
  }
}

class PendingSessions extends StatelessWidget {
  const PendingSessions({super.key, required this.offline, this.circle});

  final OfflineController offline;
  final TeacherCircle? circle;

  @override
  Widget build(BuildContext context) {
    final status = switch (offline.online) {
      true => 'متصل',
      false => 'غير متصل',
      null => 'جارٍ التحقق من الاتصال',
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(offline.online == true ? Icons.cloud_done : Icons.cloud_off),
        title: Text('$status • بانتظار المزامنة: ${offline.pending.length}'),
        subtitle: offline.warning == null ? null : Text(offline.warning!),
        trailing: IconButton(
          tooltip: 'إعادة محاولة المزامنة',
          icon: const Icon(Icons.sync),
          onPressed: offline.refresh,
        ),
      ),
      for (final draft in offline.pending)
        if (circle == null ||
            (circle!.id == draft.session.circleId &&
                circle!.termId == draft.session.termId))
          Card(
            child: ListTile(
              title: Text([
                draft.roster.circle.name,
                if (draft.session.title?.isNotEmpty == true) draft.session.title!,
                formatTeacherDate(draft.session.sessionDate),
              ].join(' • ')),
              subtitle: Text(offline.sending == draft.id
                  ? 'جارٍ رفع الجلسة…'
                  : offline.failure(draft.id) ?? 'محفوظة محلياً • اضغط للتعديل'),
              onTap: offline.busy(draft.id)
                  ? null
                  : () => openPending(context, offline, draft),
              trailing: IconButton(
                tooltip: 'حذف النسخة المحلية',
                icon: const Icon(Icons.delete_outline),
                onPressed: offline.busy(draft.id)
                    ? null
                    : () => _delete(context, draft),
              ),
            ),
          ),
    ]);
  }

  Future<void> _delete(BuildContext context, PendingSession draft) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الجلسة من هذا الجهاز؟'),
        content: const Text('ستفقد البيانات المحلية. لن تُحذف أي نسخة وصلت إلى الخادم.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await offline.delete(draft);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر حذف النسخة المحلية. راجع حالة المزامنة.')),
        );
      }
    }
  }
}
