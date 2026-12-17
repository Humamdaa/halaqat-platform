part of 'student_home.dart';

class _HistoryController {
  String attendance = '';
  bool oldestFirst = false;

  void reset() {
    attendance = '';
    oldestFirst = false;
  }

  List<_Entry> select(List<_Entry> entries) {
    final result = entries
        .where((e) => (attendance.isEmpty || e.status == attendance))
        .toList();
    result.sort((a, b) {
      final left = a.date, right = b.date;
      if (left == null && right != null) return 1;
      if (right == null && left != null) return -1;
      final order = left?.compareTo(right!) ?? 0;
      return order == 0
          ? a.index.compareTo(b.index)
          : oldestFirst
              ? order
              : -order;
    });
    return result;
  }
}

class _Entry {
  _Entry(this.index, this.row) {
    final session = row['sessions'] as Map?;
    date = DateTime.tryParse(session?['session_date']?.toString() ?? '');
    termName = (session?['terms'] as Map?)?['name']?.toString();
  }
  final int index;
  final ReportMap row;
  late final DateTime? date;
  late final String? termName;
  late final String status = _status(row);

  String get dateLabel {
    final day = date;
    if (day == null) return 'تاريخ غير مسجّل';
    const months = [
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر'
    ];
    return '${day.day} ${months[day.month - 1]} ${day.year}';
  }

  String get points {
    final total = StudentSessionRecord.fromDatabase(
            studentId: row['student_id'] as String,
            fullName: '',
            username: '',
            record: row)
        .totalPoints;
    return num.parse(total.toStringAsPrecision(15))
        .toString()
        .replaceFirst(RegExp(r'\.0$'), '');
  }
}

class _SessionHistory extends StatefulWidget {
  _SessionHistory(this.rows) : super(key: ObjectKey(rows));
  final List<ReportMap> rows;
  @override
  State<_SessionHistory> createState() => _SessionHistoryState();
}

class _SessionHistoryState extends State<_SessionHistory> {
  final filters = _HistoryController();
  late final entries = [
    for (final (index, row) in widget.rows.indexed) _Entry(index, row)
  ];
  Widget _menu(String label, String current, Map<String, String> options,
      ValueChanged<String> change) {
    return Semantics(
        label: label,
        child: DropdownButton<String>(
          value: current,
          isExpanded: true,
          borderRadius: BorderRadius.circular(16),
          items: [
            for (final item in options.entries)
              DropdownMenuItem(
                  value: item.key,
                  child: Text(item.value, overflow: TextOverflow.ellipsis))
          ],
          onChanged: (value) {
            if (value != null) setState(() => change(value));
          },
        ));
  }

  @override
  Widget build(BuildContext context) {
    final visible = filters.select(entries);
    final changed = filters.attendance.isNotEmpty || filters.oldestFirst;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('سجل الجلسات (${visible.length})',
                style: Theme.of(context).textTheme.titleLarge),
            if (entries.isNotEmpty)
              TextButton.icon(
                  onPressed: changed ? () => setState(filters.reset) : null,
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('إعادة ضبط')),
          ]),
      if (entries.isNotEmpty) ...[
        _Pair(
            _menu(
                'الحضور',
                filters.attendance,
                {
                  '': 'كل الحالات',
                  for (final s in _statuses.entries) s.key: s.value.$1
                },
                (v) => filters.attendance = v),
            Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                    onPressed: () => setState(
                        () => filters.oldestFirst = !filters.oldestFirst),
                    icon: Icon(filters.oldestFirst
                        ? Icons.arrow_upward
                        : Icons.arrow_downward),
                    label: Text(filters.oldestFirst
                        ? 'الأقدم أولًا'
                        : 'الأحدث أولًا')))),
      ],
      if (visible.isEmpty)
        Card(
            child: ListTile(
                leading: const Icon(Icons.event_note_outlined),
                title: Text(entries.isEmpty
                    ? 'ستظهر تفاصيل جلساتك هنا بعد تسجيلها.'
                    : 'لا توجد جلسات مطابقة. جرّب تغيير الفلاتر أو إعادة ضبطها.'))),
      for (final entry in visible) _Session(entry, key: ObjectKey(entry)),
    ]);
  }
}

class _Session extends StatelessWidget {
  const _Session(this.entry, {super.key});
  final _Entry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (label, color) = _statuses[entry.status]!;
    final row = entry.row;
    Widget iconLabel(IconData icon, String text) =>
        Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 19, color: colors.primary),
          const SizedBox(width: 6),
          Flexible(child: Text(text, style: theme.textTheme.labelLarge)),
        ]);
    return Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: ExpansionTile(
          shape: const Border(),
          tilePadding: const EdgeInsetsDirectional.fromSTEB(14, 6, 10, 6),
          title: Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(entry.dateLabel, style: theme.textTheme.titleMedium),
                DecoratedBox(
                    decoration: BoxDecoration(
                        color: color.withAlpha(32),
                        borderRadius: BorderRadius.circular(16)),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.circle, size: 9, color: color),
                          const SizedBox(width: 6),
                          Flexible(
                              child: Text(label,
                                  style: theme.textTheme.labelMedium)),
                        ]))),
              ]),
          subtitle: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Wrap(spacing: 16, runSpacing: 8, children: [
                iconLabel(
                    Icons.stars_rounded, '\u2066${entry.points}\u2069 نقطة'),
                iconLabel(Icons.auto_stories_outlined,
                    'الصفحات ${_display(row['memorized_pages'], '—')}'),
              ])),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Divider(),
            for (final (icon, title, value) in [
              (Icons.calendar_month_outlined, 'الفصل', entry.termName),
              (Icons.menu_book_rounded, 'التسميع', row['memorization_text']),
              (
                Icons.bookmark_outline,
                'المطلوب القادم',
                row['next_memorization_text']
              ),
              (Icons.notes_rounded, 'ملاحظات', row['notes']),
            ])
              Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(icon, size: 21, color: colors.primary),
                        const SizedBox(width: 10),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text(title,
                                  style: theme.textTheme.labelLarge
                                      ?.copyWith(color: colors.primary)),
                              const SizedBox(height: 4),
                              Text(_display(value),
                                  style: theme.textTheme.bodyLarge),
                            ])),
                      ])),
          ],
        ));
  }
}
