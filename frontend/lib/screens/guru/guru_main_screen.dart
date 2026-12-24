import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import 'guru_beranda_tab.dart';
import 'guru_profil_tab.dart';

/// Portal Utama Guru Pembimbing — Iterasi 1 (Beranda & Profil)
class GuruMainScreen extends StatefulWidget {
  final int initialIndex;
  const GuruMainScreen({super.key, this.initialIndex = 0});

  @override
  State<GuruMainScreen> createState() => _GuruMainScreenState();
}

class _GuruMainScreenState extends State<GuruMainScreen> {
  late int _currentIndex;
  Key _berandaKey = UniqueKey();

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, 1);
  }

  void _onTabTapped(int index) {
    setState(() {
      _currentIndex = index.clamp(0, 1);
      if (_currentIndex == 0) _berandaKey = UniqueKey();
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      GuruBerandaTab(key: _berandaKey, onNavigateTab: _onTabTapped),
      const GuruProfilTab(),
    ];

    return Scaffold(
      body: IndexedStack(index: _currentIndex, children: pages),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: _onTabTapped,
        backgroundColor: Colors.white,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: const Color(0xFF64748B),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.dashboard_outlined), activeIcon: Icon(Icons.dashboard_rounded), label: 'Beranda'),
          BottomNavigationBarItem(icon: Icon(Icons.person_outline_rounded), activeIcon: Icon(Icons.person_rounded), label: 'Profil'),
        ],
      ),
    );
  }
}
