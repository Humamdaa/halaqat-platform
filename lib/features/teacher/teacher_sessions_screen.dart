import 'package:flutter/material.dart';
import '../../services/supabase_service.dart';
import 'session_editor_screen.dart';

class TeacherSessionsScreen extends StatefulWidget {
  const TeacherSessionsScreen({super.key});
  @override
  State<TeacherSessionsScreen> createState() => _TeacherSessionsScreenState();
}

class _TeacherSessionsScreenState extends State<TeacherSessionsScreen> {
  final service = SupabaseService.instance;
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
        future: service.teacherCircles(),
        builder: (context, snap) {
          final circles = snap.data ?? [];
          return ListView(padding: const EdgeInsets.all(18), children: [
            const Text('جلساتي',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            if (snap.connectionState != ConnectionState.done)
              const Center(child: CircularProgressIndicator())
            else if (circles.isEmpty)
              const Card(
                  child: Padding(
                      padding: EdgeInsets.all(18),
                      child: Text('لم يتم إسنادك إلى حلقة بعد')))
            else
              for (final c in circles) _CircleSessions(circle: c),
          ]);
        });
  }
}

class _CircleSessions extends StatefulWidget {
  const _CircleSessions({required this.circle});
  final Map<String, dynamic> circle;
  @override
  State<_CircleSessions> createState() => _CircleSessionsState();
}

class _CircleSessionsState extends State<_CircleSessions> {
  final service = SupabaseService.instance;
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
        future: service.sessionsForCircle(widget.circle['id'].toString()),
        builder: (context, snap) {
          final sessions = snap.data ?? [];
          return Card(
              child: ExpansionTile(
            initiallyExpanded: true,
            title: Text(widget.circle['name'].toString()),
            children: [
              for (final s in sessions)
                ListTile(
                  title: Text(s['session_date'].toString()),
                  trailing: PopupMenuButton<String>(
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('تعديل')),
                      PopupMenuItem(value: 'delete', child: Text('حذف')),
                    ],
                    onSelected: (v) async {
                      if (v == 'delete') {
                        await service.deleteSession(s['id'].toString());
                        setState(() {});
                      } else {
                        await Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => SessionEditorScreen(
                                    circle: widget.circle, session: s)));
                        setState(() {});
                      }
                    },
                  ),
                  onTap: () async {
                    await Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => SessionEditorScreen(
                                circle: widget.circle, session: s)));
                    setState(() {});
                  },
                ),
              ListTile(
                leading: const Icon(Icons.add_circle_outline),
                title: const Text('جلسة جديدة'),
                onTap: () async {
                  final m = await service.currentMembership();
                  if (m == null || !context.mounted) return;
                  final terms = await service.activeTerms(m.mosqueId);
                  if (!context.mounted) return;
                  if (terms.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('لا توجد دورة فعالة')));
                    return;
                  }
                  final s = await service.createSession(
                      widget.circle['id'].toString(),
                      terms.first['id'].toString());
                  if (!context.mounted) return;
                  await Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => SessionEditorScreen(
                              circle: widget.circle, session: s)));
                  setState(() {});
                },
              )
            ],
          ));
        });
  }
}
