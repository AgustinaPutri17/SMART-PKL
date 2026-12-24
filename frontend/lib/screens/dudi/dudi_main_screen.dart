import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/supervisor_service.dart';
import '../../routes/app_routes.dart';
import '../common/ganti_password_screen.dart';
import 'dudi_lokasi_screen.dart';

/// Portal Utama Pembimbing DU/DI — Iterasi 1 (Beranda, Lokasi & Jadwal Geofencing 50m, Profil)
class DudiMainScreen extends StatefulWidget {
  final int initialIndex;
  const DudiMainScreen({super.key, this.initialIndex = 0});

  @override
  State<DudiMainScreen> createState() => _DudiMainScreenState();
}

class _DudiMainScreenState extends State<DudiMainScreen> {
  late int _currentIndex;
  Map<String, dynamic>? _user;
  List<Map<String, dynamic>> _students = [];
  List<Map<String, dynamic>> _locations = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, 2);
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final user = await AuthService.getUser();
    final students = await SupervisorService.getStudents();
    final locations = await SupervisorService.getLocations();
    if (mounted) {
      setState(() {
        _user = user;
        _students = students;
        _locations = locations;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _buildBeranda(),
      DudiLokasiScreen(
        initialLocation: _locations.isNotEmpty ? _locations.first : null,
        onLocationSaved: _loadData,
      ),
      _buildProfil(),
    ];

    return Scaffold(
      body: IndexedStack(index: _currentIndex, children: pages),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (i) => setState(() => _currentIndex = i),
        backgroundColor: Colors.white,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: const Color(0xFF64748B),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.dashboard_outlined), activeIcon: Icon(Icons.dashboard_rounded), label: 'Beranda'),
          BottomNavigationBarItem(icon: Icon(Icons.location_on_outlined), activeIcon: Icon(Icons.location_on_rounded), label: 'Lokasi PKL'),
          BottomNavigationBarItem(icon: Icon(Icons.person_outline_rounded), activeIcon: Icon(Icons.person_rounded), label: 'Profil'),
        ],
      ),
    );
  }

  Widget _buildBeranda() {
    return Scaffold(
      appBar: AppBar(title: const Text('SMART PKL — Pembimbing DU/DI')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text('Selamat datang, ${_user?['name'] ?? 'Pembimbing DU/DI'}',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  Text('Siswa Bimbingan: ${_students.length} siswa | Lokasi Terdaftar: ${_locations.length}'),
                ],
              ),
            ),
    );
  }

  Widget _buildProfil() {
    return Scaffold(
      appBar: AppBar(title: const Text('Profil Pembimbing DU/DI')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            leading: const Icon(Icons.person),
            title: Text(_user?['name']?.toString() ?? '-'),
            subtitle: Text(_user?['username']?.toString() ?? '-'),
          ),
          ListTile(
            leading: const Icon(Icons.lock_outline),
            title: const Text('Ubah Password'),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GantiPasswordScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.logout, color: Colors.red),
            title: const Text('Keluar', style: TextStyle(color: Colors.red)),
            onTap: () async {
              await AuthService.logout();
              if (mounted) Navigator.pushNamedAndRemoveUntil(context, AppRoutes.login, (_) => false);
            },
          ),
        ],
      ),
    );
  }
}
