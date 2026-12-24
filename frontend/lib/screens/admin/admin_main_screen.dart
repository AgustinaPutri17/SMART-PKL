import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import 'admin_dashboard_tab.dart';
import 'admin_master_tab.dart';
import 'admin_profil_tab.dart';

/// Portal Utama Admin — Iterasi 1 (Beranda, Master Data & Penempatan, Profil)
class AdminMainScreen extends StatefulWidget {
  final int initialIndex;
  const AdminMainScreen({super.key, this.initialIndex = 0});

  @override
  State<AdminMainScreen> createState() => _AdminMainScreenState();
}

class _AdminMainScreenState extends State<AdminMainScreen> {
  late int _currentIndex;
  final GlobalKey<AdminMasterTabState> _masterTabKey = GlobalKey<AdminMasterTabState>();

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, 2);
  }

  void _onTabTapped(int index, {int? subIndex}) {
    final safeIndex = index.clamp(0, 2);
    setState(() => _currentIndex = safeIndex);
    if (safeIndex == 1 && subIndex != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _masterTabKey.currentState?.setSubTab(subIndex);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      AdminDashboardTab(onNavigateTab: _onTabTapped),
      AdminMasterTab(key: _masterTabKey, onNavigateTab: _onTabTapped),
      const AdminProfilTab(),
    ];

    return Scaffold(
      body: IndexedStack(index: _currentIndex, children: pages),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (idx) => _onTabTapped(idx),
        backgroundColor: Colors.white,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: const Color(0xFF64748B),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.dashboard_outlined), activeIcon: Icon(Icons.dashboard_rounded), label: 'Beranda'),
          BottomNavigationBarItem(icon: Icon(Icons.storage_outlined), activeIcon: Icon(Icons.storage_rounded), label: 'Master'),
          BottomNavigationBarItem(icon: Icon(Icons.person_outline_rounded), activeIcon: Icon(Icons.person_rounded), label: 'Profil'),
        ],
      ),
    );
  }
}
