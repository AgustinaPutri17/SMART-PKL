import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthService {
  static const String _keyUser = 'auth_user';

  static const String supabaseUrl = 'https://mgbikaqalcqavyapztcc.supabase.co';
  static const String supabaseAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im1nYmlrYXFhbGNxYXZ5YXB6dGNjIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTMwNjYzMTgsImV4cCI6MjEwODY0MjMxOH0.SXOZjr4LwFCvFR_IjaMOhThtLZRPZMpFcNWk3rWbDWE';

  static SupabaseClient get client => Supabase.instance.client;

  static Future<void> init() async {}

  /// Base URL kompatibilitas untuk helper lama
  static String get baseUrl => supabaseUrl;
  static String get defaultBaseUrl => supabaseUrl;
  static Future<void> setBaseUrl(String _) async {}

  static Future<bool> testConnection([String? _]) async {
    try {
      await client.from('periods').select('id').limit(1);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, dynamic>> resetPassword({
    required dynamic userId,
    required String newPassword,
    String? passwordConfirmation,
  }) async {
    if (passwordConfirmation != null && newPassword != passwordConfirmation) {
      return {'success': false, 'message': 'Konfirmasi password tidak cocok.'};
    }
    try {
      final uid = userId is int ? userId : int.tryParse(userId.toString()) ?? 0;
      final res = await client.rpc('admin_reset_password', params: {
        'p_user_id': uid,
        'p_new_password': newPassword,
      });
      return Map<String, dynamic>.from(res as Map);
    } catch (e) {
      return {'success': false, 'message': 'Gagal mereset password: $e'};
    }
  }

  static Future<String?> getToken() async {
    return client.auth.currentSession?.accessToken;
  }

  static Future<Map<String, dynamic>?> getUser() async {
    final prefs = await SharedPreferences.getInstance();
    final userStr = prefs.getString(_keyUser);
    if (userStr != null) {
      return jsonDecode(userStr) as Map<String, dynamic>;
    }
    return null;
  }

  /// Memformat URL gambar/PDF dari Supabase Storage
  static String formatImageUrl(String? pathOrUrl) {
    if (pathOrUrl == null || pathOrUrl.trim().isEmpty) return '';
    final trimmed = pathOrUrl.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    final clean = trimmed.startsWith('/') ? trimmed.substring(1) : trimmed;
    return client.storage.from('pkl-files').getPublicUrl(clean);
  }

  /// Login menggunakan username & password via Supabase Auth
  static Future<Map<String, dynamic>> login({
    required String username,
    required String password,
    String? role,
  }) async {
    final cleanUsername = username.trim();
    final cleanPassword = password.trim();
    final email = '${cleanUsername.toLowerCase()}@smartpkl.local';

    try {
      final authRes = await client.auth.signInWithPassword(
        email: email,
        password: cleanPassword,
      );

      if (authRes.user == null) {
        return {
          'success': false,
          'message': 'Username atau password salah.',
        };
      }

      final profileRow = await client
          .from('users')
          .select('*, students(*), teachers(*), field_supervisors(*)')
          .eq('auth_id', authRes.user!.id)
          .maybeSingle();

      if (profileRow == null) {
        await client.auth.signOut();
        return {
          'success': false,
          'message': 'Profil pengguna tidak ditemukan di database.',
        };
      }

      if (profileRow['is_active'] == false) {
        await client.auth.signOut();
        return {
          'success': false,
          'message': 'Akun ini sedang dinonaktifkan oleh Admin.',
        };
      }

      final actualRole = profileRow['role']?.toString();
      if (role != null && role.isNotEmpty && actualRole != null && actualRole != role) {
        await client.auth.signOut();
        const roleLabels = {
          'student': 'Siswa',
          'teacher': 'Guru',
          'field_supervisor': 'DUDI',
          'admin': 'Admin',
        };
        final actualRoleLabel = roleLabels[actualRole] ?? actualRole;
        final expectedRoleLabel = roleLabels[role] ?? role;
        return {
          'success': false,
          'message':
              'Akun ini bukan akun $expectedRoleLabel. Akun ini terdaftar sebagai $actualRoleLabel. Silakan pilih peran $actualRoleLabel untuk masuk.',
          'detectedRole': actualRole,
        };
      }

      final userMap = Map<String, dynamic>.from(profileRow);
      if (profileRow['students'] is List && (profileRow['students'] as List).isNotEmpty) {
        userMap['student'] = (profileRow['students'] as List).first;
        userMap['profile'] = userMap['student'];
      } else if (profileRow['students'] is Map) {
        userMap['student'] = profileRow['students'];
        userMap['profile'] = userMap['student'];
      }
      if (profileRow['teachers'] is List && (profileRow['teachers'] as List).isNotEmpty) {
        userMap['teacher'] = (profileRow['teachers'] as List).first;
        userMap['profile'] = userMap['teacher'];
      } else if (profileRow['teachers'] is Map) {
        userMap['teacher'] = profileRow['teachers'];
        userMap['profile'] = userMap['teacher'];
      }
      if (profileRow['field_supervisors'] is List && (profileRow['field_supervisors'] as List).isNotEmpty) {
        userMap['field_supervisor'] = (profileRow['field_supervisors'] as List).first;
        userMap['profile'] = userMap['field_supervisor'];
      } else if (profileRow['field_supervisors'] is Map) {
        userMap['field_supervisor'] = profileRow['field_supervisors'];
        userMap['profile'] = userMap['field_supervisor'];
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyUser, jsonEncode(userMap));

      return {
        'success': true,
        'message': 'Login berhasil.',
        'user': userMap,
        'token': authRes.session?.accessToken,
      };
    } on AuthException catch (e) {
      return {
        'success': false,
        'message': e.message.contains('Invalid login credentials')
            ? 'Username atau password salah.'
            : e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Gagal terhubung ke Supabase: $e',
      };
    }
  }

  static Future<void> logout() async {
    try {
      await client.auth.signOut();
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyUser);
  }

  static Future<Map<String, dynamic>> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    if (newPassword != confirmPassword) {
      return {'success': false, 'message': 'Konfirmasi password tidak cocok.'};
    }
    try {
      await client.auth.updateUser(UserAttributes(password: newPassword));
      return {'success': true, 'message': 'Password berhasil diperbarui.'};
    } on AuthException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Gagal mengubah password: $e'};
    }
  }
}
