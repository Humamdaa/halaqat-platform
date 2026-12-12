import 'package:flutter/material.dart';
import '../../services/supabase_service.dart';

class SessionEditorScreen extends StatefulWidget {
  const SessionEditorScreen(
      {super.key, required this.circle, required this.session});
  final Map<String, dynamic> circle, session;
  @override
  State<SessionEditorScreen> createState() => _SessionEditorScreenState();
}

class _SessionEditorScreenState extends State<SessionEditorScreen> {
  final service = SupabaseService.instance;
  late DateTime date;
  @override
  void initState() {
    super.initState();
    date = DateTime.tryParse(widget.session['session_date'].toString()) ??
        DateTime.now();
  }

  Future<List<Map<String, dynamic>>> loadStudents() async {
    return service.studentsForCircle(
        widget.circle['id'].toString(), widget.session['term_id'].toString());
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
            title: Text(widget.circle['name'].toString()),
            actions: [
              IconButton(
                  icon: const Icon(Icons.edit_calendar),
                  onPressed: () async {
                    final d = await showDatePicker(
                        context: context,
                        initialDate: date,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035));
                    if (d != null) {
                      await service.updateSessionDate(
                          widget.session['id'].toString(), d);
                      setState(() => date = d);
                    }
                  })
            ],
          ),
          body: FutureBuilder<List<Map<String, dynamic>>>(
              future: loadStudents(),
              builder: (context, snap) {
                final students = snap.data ?? [];
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                return ListView(padding: const EdgeInsets.all(16), children: [
                  Text('${date.year}-${date.month}-${date.day}',
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  for (final s in students)
                    _StudentEditor(
                      sessionId: widget.session['id'].toString(),
                      circleId: widget.circle['id'].toString(),
                      date: date,
                      studentId: s['student_id'].toString(),
                      studentName: s['full_name'].toString(),
                    )
                ]);
              }),
        ));
  }
}

class _StudentEditor extends StatefulWidget {
  const _StudentEditor(
      {required this.sessionId,
      required this.circleId,
      required this.date,
      required this.studentId,
      required this.studentName});
  final String sessionId, circleId, studentId, studentName;
  final DateTime date;
  @override
  State<_StudentEditor> createState() => _StudentEditorState();
}

class _StudentEditorState extends State<_StudentEditor> {
  final service = SupabaseService.instance;
  final memorization = TextEditingController(),
      pages = TextEditingController(text: '0'),
      next = TextEditingController(),
      dua = TextEditingController(text: '0'),
      participation = TextEditingController(text: '0'),
      clothing = TextEditingController(text: '0'),
      bonus = TextEditingController(text: '0'),
      deduction = TextEditingController(text: '0'),
      notes = TextEditingController();
  String attendance = 'present';
  Map<String, dynamic> settings = {};
  Map<String, dynamic>? previous;
  bool loaded = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final m = await service.currentMembership();
    final res = await Future.wait([
      service.sessionRecord(widget.sessionId, widget.studentId),
      service.previousRecord(widget.studentId, widget.circleId, widget.date),
      service.mosqueSettings(m!.mosqueId),
    ]);
    final r = res[0];
    previous = res[1];
    settings = res[2] ?? {};
    if (r != null) {
      attendance = r['attendance_status']?.toString() ?? 'present';
      memorization.text = r['memorization_text']?.toString() ?? '';
      pages.text = r['memorized_pages']?.toString() ?? '0';
      next.text = r['next_memorization_text']?.toString() ?? '';
      dua.text = r['dua_points']?.toString() ?? '0';
      participation.text = r['participation_points']?.toString() ?? '0';
      clothing.text = r['clothing_points']?.toString() ?? '0';
      bonus.text = r['bonus_points']?.toString() ?? '0';
      deduction.text = r['deduction_points']?.toString() ?? '0';
      notes.text = r['notes']?.toString() ?? '';
    }
    if (mounted) setState(() => loaded = true);
  }

  double n(TextEditingController c) => double.tryParse(c.text) ?? 0;
  double val(String k) => (settings[k] as num?)?.toDouble() ?? 0;
  double attendancePoints() => switch (attendance) {
        'present' => val('present_points'),
        'absent' => val('absent_points'),
        'late' => val('late_points'),
        'excused' => val('excused_points'),
        _ => 0,
      };

  void err(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  Future<void> save() async {
    if (n(dua) > val('max_dua_points')) {
      return err('الدعاء أكبر من الحد المسموح');
    }
    if (n(participation) > val('max_participation_points')) {
      return err('المشاركة أكبر من الحد المسموح');
    }
    if (n(clothing) > val('max_clothing_points')) {
      return err('اللباس أكبر من الحد المسموح');
    }
    await service.upsertRecord({
      'session_id': widget.sessionId,
      'student_id': widget.studentId,
      'attendance_status': attendance,
      'memorization_text': memorization.text.trim(),
      'memorized_pages': n(pages),
      'next_memorization_text': next.text.trim(),
      'attendance_points': attendancePoints(),
      'memorization_points': n(pages) * val('points_per_memorized_page'),
      'dua_points': n(dua),
      'participation_points': n(participation),
      'clothing_points': n(clothing),
      'bonus_points': n(bonus),
      'deduction_points': n(deduction),
      'notes': notes.text.trim(),
      'updated_by': service.userId,
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم حفظ ${widget.studentName}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!loaded) {
      return const Card(
          child: Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator())));
    }
    final prev = previous?['next_memorization_text']?.toString();
    return Card(
        child: ExpansionTile(
      title: Text(widget.studentName),
      subtitle: Text(
          'المطلوب السابق: ${prev?.isNotEmpty == true ? prev : 'لا يوجد'}'),
      childrenPadding: const EdgeInsets.all(12),
      children: [
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'present', label: Text('حاضر')),
            ButtonSegment(value: 'absent', label: Text('غائب')),
            ButtonSegment(value: 'late', label: Text('متأخر')),
            ButtonSegment(value: 'excused', label: Text('بعذر')),
          ],
          selected: {attendance},
          onSelectionChanged: (v) => setState(() => attendance = v.first),
        ),
        const SizedBox(height: 8),
        TextField(
            controller: memorization,
            decoration: const InputDecoration(labelText: 'ماذا سمّع؟')),
        const SizedBox(height: 8),
        TextField(
            controller: pages,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
                labelText: 'عدد الصفحات',
                helperText:
                    'قيمة الصفحة: ${val('points_per_memorized_page')}')),
        const SizedBox(height: 8),
        TextField(
            controller: next,
            decoration:
                const InputDecoration(labelText: 'المطلوب للجلسة القادمة')),
        const SizedBox(height: 8),
        _Score(controller: dua, label: 'الدعاء', max: val('max_dua_points')),
        const SizedBox(height: 8),
        _Score(
            controller: participation,
            label: 'المشاركة',
            max: val('max_participation_points')),
        const SizedBox(height: 8),
        _Score(
            controller: clothing,
            label: 'اللباس',
            max: val('max_clothing_points')),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
              child: TextField(
                  controller: bonus,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'إضافي'))),
          const SizedBox(width: 8),
          Expanded(
              child: TextField(
                  controller: deduction,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'خصم'))),
        ]),
        const SizedBox(height: 8),
        TextField(
            controller: notes,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'ملاحظات')),
        const SizedBox(height: 10),
        FilledButton(onPressed: save, child: const Text('حفظ الطالب')),
      ],
    ));
  }
}

class _Score extends StatefulWidget {
  const _Score(
      {required this.controller, required this.label, required this.max});
  final TextEditingController controller;
  final String label;
  final double max;
  @override
  State<_Score> createState() => _ScoreState();
}

class _ScoreState extends State<_Score> {
  double get value => double.tryParse(widget.controller.text) ?? 0;
  void setV(double v) {
    final x = v.clamp(0, widget.max);
    widget.controller.text = x.toStringAsFixed(x % 1 == 0 ? 0 : 1);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
            child: TextField(
                controller: widget.controller,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                    labelText: '${widget.label} (0-${widget.max})'))),
        IconButton(
            onPressed: value < widget.max ? () => setV(value + 1) : null,
            icon: const Icon(Icons.add_circle_outline)),
        IconButton(
            onPressed: value > 0 ? () => setV(value - 1) : null,
            icon: const Icon(Icons.remove_circle_outline)),
      ]);
}
