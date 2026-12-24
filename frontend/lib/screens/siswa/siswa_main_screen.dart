import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import 'siswa_beranda_tab.dart';
import 'siswa_presensi_tab.dart';
import 'siswa_profil_tab.dart';

/// Portal Utama Siswa — Iterasi 1 (Beranda, Presensi Geofencing 50m & Riwayat, Profil)
class SiswaMainScreen extends StatefulWidget {
  final int initialIndex;
  const SiswaMainScreen({super.key, this.initialIndex = 0});

  @override
  State<SiswaMainScreen> createState() => _SiswaMainScreenState();
}

class _SiswaMainScreenState extends State<SiswaMainScreen> {
  late int _currentIndex;
  int _presensiSubTab = 0;
  Key _berandaKey = UniqueKey();
  Key _presensiKey = UniqueKey();

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, 2);
  }

  void _onTabTapped(int index, [int? subTab]) {
    setState(() {
      _currentIndex = index.clamp(0, 2);
      if (_currentIndex == 0) _berandaKey = UniqueKey();
      if (_currentIndex == 1) {
        if (subTab != null) _presensiSubTab = subTab;
        _presensiKey = UniqueKey();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      SiswaBerandaTab(key: _berandaKey, onNavigateTab: _onTabTapped),
      SiswaPresensiTab(key: _presensiKey, initialSubTab: _presensiSubTab, onNavigateTab: _onTabTapped),
      const SiswaProfilTab(),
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
          BottomNavigationBarItem(icon: Icon(Icons.home_outlined), activeIcon: Icon(Icons.home_rounded), label: 'Beranda'),
          BottomNavigationBarItem(icon: Icon(Icons.fingerprint_rounded), label: 'Presensi'),
          BottomNavigationBarItem(icon: Icon(Icons.person_outline_rounded), activeIcon: Icon(Icons.person_rounded), label: 'Profil'),
        ],
      ),
    );
  }
}
