import 'package:flutter/material.dart';

import '../../../models/teacher_models.dart';

class StudentSessionCard extends StatefulWidget {
  const StudentSessionCard({
    super.key,
    required this.record,
    required this.pointSettings,
    required this.isSaving,
    required this.onChanged,
    required this.onSave,
  });

  final StudentSessionRecord record;
  final TeacherPointSettings pointSettings;
  final bool isSaving;
  final ValueChanged<StudentSessionRecord> onChanged;
  final Future<void> Function() onSave;

  @override
  State<StudentSessionCard> createState() => _StudentSessionCardState();
}

class _StudentSessionCardState extends State<StudentSessionCard> {
  late StudentSessionRecord _draft;
  late final TextEditingController _memorizationController;
  late final TextEditingController _pagesController;
  late final TextEditingController _nextMemorizationController;
  late final TextEditingController _notesController;

  @override
  void initState() {
    super.initState();

    _draft = widget.record;

    _memorizationController = TextEditingController(
      text: _draft.memorizationText,
    );

    _pagesController = TextEditingController(
      text: _formatNumber(
        _draft.memorizedPages,
      ),
    );

    _nextMemorizationController = TextEditingController(
      text: _draft.nextMemorizationText,
    );

    _notesController = TextEditingController(
      text: _draft.notes,
    );
  }

  @override
  void didUpdateWidget(
    covariant StudentSessionCard oldWidget,
  ) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.record != widget.record) {
      _draft = widget.record;
      _syncTextControllers();
    }
  }

  @override
  void dispose() {
    _memorizationController.dispose();
    _pagesController.dispose();
    _nextMemorizationController.dispose();
    _notesController.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: false,
        leading: CircleAvatar(
          child: Text(
            _firstLetter(
              _draft.fullName,
            ),
          ),
        ),
        title: Text(
          _draft.fullName,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
          ),
        ),
        subtitle: Text(
          _summaryText(),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(
          14,
          0,
          14,
          16,
        ),
        children: [
          const Divider(),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              'التفقد',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ),
          const SizedBox(height: 8),
          _AttendanceSelector(
            value: _draft.attendanceStatus,
            onChanged: (value) {
              if (value == null) {
                return;
              }

              final attendancePoints = widget.pointSettings.attendancePointsFor(
                value,
              );

              _update(
                _draft.copyWith(
                  attendanceStatus: value,
                  attendancePoints: attendancePoints,
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          _AutomaticPointsInfo(
            label: 'نقاط التفقد',
            value: _draft.attendancePoints,
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _memorizationController,
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'ما سمعه الطالب في الجلسة',
              hintText: 'مثال: سورة الملك من الآية 1 إلى 10',
              border: OutlineInputBorder(),
            ),
            onChanged: (value) {
              _update(
                _draft.copyWith(
                  memorizationText: value,
                ),
                rebuild: false,
              );
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pagesController,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
            ),
            decoration: const InputDecoration(
              labelText: 'عدد الصفحات التي سمعها',
              hintText: '0.5 أو 1 أو 1.5 أو 10',
              border: OutlineInputBorder(),
            ),
            onChanged: (value) {
              final parsed = _parseNonNegative(
                value,
              );

              if (parsed == null) {
                return;
              }

              final memorizationPoints =
                  widget.pointSettings.memorizationPointsFor(
                parsed,
              );

              _update(
                _draft.copyWith(
                  memorizedPages: parsed,
                  memorizationPoints: memorizationPoints,
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          _AutomaticPointsInfo(
            label: 'نقاط التسميع',
            value: _draft.memorizationPoints,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _nextMemorizationController,
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'المطلوب للدرس القادم',
              hintText: 'اكتب المطلوب من الطالب للجلسة القادمة',
              border: OutlineInputBorder(),
            ),
            onChanged: (value) {
              _update(
                _draft.copyWith(
                  nextMemorizationText: value,
                ),
                rebuild: false,
              );
            },
          ),
          const SizedBox(height: 22),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              'النقاط',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              SizedBox(
                width: 220,
                child: _PointsEditor(
                  label: 'نقاط المشاركة',
                  value: _draft.participationPoints,
                  onChanged: (value) {
                    _update(
                      _draft.copyWith(
                        participationPoints: value,
                      ),
                    );
                  },
                ),
              ),
              SizedBox(
                width: 220,
                child: _PointsEditor(
                  label: 'نقاط الدعاء',
                  value: _draft.duaPoints,
                  onChanged: (value) {
                    _update(
                      _draft.copyWith(
                        duaPoints: value,
                      ),
                    );
                  },
                ),
              ),
              SizedBox(
                width: 220,
                child: _PointsEditor(
                  label: 'نقاط اللباس',
                  value: _draft.clothingPoints,
                  onChanged: (value) {
                    _update(_draft.copyWith(clothingPoints: value));
                  },
                ),
              ),
              SizedBox(
                width: 220,
                child: _PointsEditor(
                  label: 'نقاط عامة',
                  value: _draft.bonusPoints,
                  onChanged: (value) {
                    _update(
                      _draft.copyWith(
                        bonusPoints: value,
                      ),
                    );
                  },
                ),
              ),
              SizedBox(
                width: 220,
                child: _PointsEditor(
                  label: 'خصم النقاط',
                  value: _draft.deductionPoints,
                  onChanged: (value) {
                    _update(
                      _draft.copyWith(
                        deductionPoints: value,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.calculate_outlined,
                ),
                const SizedBox(width: 8),
                const Text(
                  'المجموع الحالي',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  _formatNumber(
                    _draft.totalPoints,
                  ),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _notesController,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'ملاحظات',
              hintText: 'ملاحظة إيجابية أو سلبية تخص الطالب',
              border: OutlineInputBorder(),
            ),
            onChanged: (value) {
              _update(
                _draft.copyWith(
                  notes: value,
                ),
                rebuild: false,
              );
            },
          ),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: widget.isSaving ? null : widget.onSave,
              icon: widget.isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(
                      Icons.save_outlined,
                    ),
              label: const Text('حفظ الطالب'),
            ),
          ),
        ],
      ),
    );
  }

  void _update(
    StudentSessionRecord value, {
    bool rebuild = true,
  }) {
    _draft = value;
    widget.onChanged(_draft);

    if (rebuild && mounted) {
      setState(() {});
    }
  }

  void _syncTextControllers() {
    _setControllerText(
      _memorizationController,
      _draft.memorizationText,
    );

    _setControllerText(
      _pagesController,
      _formatNumber(
        _draft.memorizedPages,
      ),
    );

    _setControllerText(
      _nextMemorizationController,
      _draft.nextMemorizationText,
    );

    _setControllerText(
      _notesController,
      _draft.notes,
    );
  }

  String _summaryText() {
    final attendance = switch (_draft.attendanceStatus) {
      AttendanceStatus.present => 'حاضر',
      AttendanceStatus.late => 'متأخر',
      AttendanceStatus.absent => 'غائب',
      AttendanceStatus.excused => 'بعذر',
      null => 'لم يؤخذ التفقد بعد',
    };

    return '$attendance • ${_formatNumber(_draft.totalPoints)} نقطة';
  }
}

class _AttendanceSelector extends StatelessWidget {
  const _AttendanceSelector({
    required this.value,
    required this.onChanged,
  });

  final AttendanceStatus? value;
  final ValueChanged<AttendanceStatus?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ChoiceChip(
          label: const Text('حاضر'),
          selected: value == AttendanceStatus.present,
          onSelected: (_) {
            onChanged(
              AttendanceStatus.present,
            );
          },
        ),
        ChoiceChip(
          label: const Text('متأخر'),
          selected: value == AttendanceStatus.late,
          onSelected: (_) {
            onChanged(
              AttendanceStatus.late,
            );
          },
        ),
        ChoiceChip(
          label: const Text('غائب'),
          selected: value == AttendanceStatus.absent,
          onSelected: (_) {
            onChanged(
              AttendanceStatus.absent,
            );
          },
        ),
        ChoiceChip(
          label: const Text('بعذر'),
          selected: value == AttendanceStatus.excused,
          onSelected: (_) {
            onChanged(
              AttendanceStatus.excused,
            );
          },
        ),
      ],
    );
  }
}

class _AutomaticPointsInfo extends StatelessWidget {
  const _AutomaticPointsInfo({
    required this.label,
    required this.value,
  });

  final String label;
  final double value;

  @override
  Widget build(BuildContext context) {
    final sign = value > 0 ? '+' : '';

    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 7,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        child: Text(
          '$label: $sign${_formatNumber(value)}',
          style: const TextStyle(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _PointsEditor extends StatefulWidget {
  const _PointsEditor({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  State<_PointsEditor> createState() => _PointsEditorState();
}

class _PointsEditorState extends State<_PointsEditor> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();

    _controller = TextEditingController(
      text: _formatNumber(
        widget.value,
      ),
    );
  }

  @override
  void didUpdateWidget(
    covariant _PointsEditor oldWidget,
  ) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.value != widget.value) {
      _setControllerText(
        _controller,
        _formatNumber(
          widget.value,
        ),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: widget.label,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 8,
          vertical: 5,
        ),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'إنقاص',
            onPressed: () {
              _changeBy(-1);
            },
            icon: const Icon(
              Icons.remove_circle_outline,
            ),
          ),
          Expanded(
            child: TextField(
              controller: _controller,
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                border: InputBorder.none,
                isDense: true,
              ),
              onChanged: (value) {
                final parsed = _parseNonNegative(
                  value,
                );

                if (parsed != null) {
                  widget.onChanged(
                    parsed,
                  );
                }
              },
            ),
          ),
          IconButton(
            tooltip: 'زيادة',
            onPressed: () {
              _changeBy(1);
            },
            icon: const Icon(
              Icons.add_circle_outline,
            ),
          ),
        ],
      ),
    );
  }

  void _changeBy(double amount) {
    final current = _parseNonNegative(
          _controller.text,
        ) ??
        0;

    final next = (current + amount).clamp(0, double.infinity).toDouble();

    _setControllerText(
      _controller,
      _formatNumber(next),
    );

    widget.onChanged(next);
  }
}

double? _parseNonNegative(
  String value,
) {
  final normalized = value.trim().replaceAll(',', '.');

  if (normalized.isEmpty) {
    return 0;
  }

  final parsed = double.tryParse(normalized);

  if (parsed == null || parsed < 0) {
    return null;
  }

  return parsed;
}

String _formatNumber(double value) {
  if (value == value.roundToDouble()) {
    return value.toInt().toString();
  }

  return value
      .toStringAsFixed(2)
      .replaceFirst(
        RegExp(r'0+$'),
        '',
      )
      .replaceFirst(
        RegExp(r'\.$'),
        '',
      );
}

void _setControllerText(
  TextEditingController controller,
  String value,
) {
  if (controller.text == value) {
    return;
  }

  controller.value = controller.value.copyWith(
    text: value,
    selection: TextSelection.collapsed(
      offset: value.length,
    ),
    composing: TextRange.empty,
  );
}

String _firstLetter(String value) {
  final clean = value.trim();

  if (clean.isEmpty) {
    return '?';
  }

  return clean.substring(0, 1);
}
