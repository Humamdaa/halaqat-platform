import 'package:flutter/material.dart';

import '../../models/domain.dart';
import '../../services/offline_session_service.dart';
import 'offline_controller.dart';
import '../shared/profile_screen.dart';
import 'teacher_screen.dart';

class TeacherHome extends StatefulWidget {
  const TeacherHome({
    super.key,
    required this.membership,
  });

  final Membership membership;

  @override
  State<TeacherHome> createState() => _TeacherHomeState();
}

class _TeacherHomeState extends State<TeacherHome> {
  int index = 0;
  late final OfflineController offline;

  @override
  void initState() {
    super.initState();
    offline = OfflineController(
      SessionStore(widget.membership),
      SessionRemote(widget.membership),
    )..start();
  }

  @override
  void dispose() {
    offline.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      TeacherScreen(offline: offline),
      const ProfileScreen(),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(
          child: pages[index],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: (value) {
            setState(() {
              index = value;
            });
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(
                Icons.event_note_rounded,
              ),
              selectedIcon: Icon(
                Icons.event_note,
              ),
              label: 'الجلسات',
            ),
            NavigationDestination(
              icon: Icon(
                Icons.person_outline,
              ),
              selectedIcon: Icon(
                Icons.person,
              ),
              label: 'حسابي',
            ),
          ],
        ),
      ),
    );
  }
}
