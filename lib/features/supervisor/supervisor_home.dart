import 'package:flutter/material.dart';
import '../../models/domain.dart';
import '../shared/profile_screen.dart';
import 'supervisor_dashboard.dart';
import 'join_requests_screen.dart';
import 'mosque_admin_screen.dart';

class SupervisorHome extends StatefulWidget {
  const SupervisorHome({super.key, required this.membership});
  final Membership membership;
  @override
  State<SupervisorHome> createState() => _SupervisorHomeState();
}

class _SupervisorHomeState extends State<SupervisorHome> {
  int index = 0;
  @override
  Widget build(BuildContext context) {
    final pages = [
      SupervisorDashboard(membership: widget.membership),
      JoinRequestsScreen(membership: widget.membership),
      MosqueAdminScreen(membership: widget.membership),
      const ProfileScreen(),
    ];
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: SafeArea(child: pages[index]),
          bottomNavigationBar: NavigationBar(
            selectedIndex: index,
            onDestinationSelected: (v) => setState(() => index = v),
            destinations: const [
              NavigationDestination(
                  icon: Icon(Icons.leaderboard), label: 'الطلاب'),
              NavigationDestination(
                  icon: Icon(Icons.how_to_reg), label: 'الطلبات'),
              NavigationDestination(
                  icon: Icon(Icons.settings), label: 'إدارة المسجد'),
              NavigationDestination(icon: Icon(Icons.person), label: 'حسابي'),
            ],
          ),
        ));
  }
}
