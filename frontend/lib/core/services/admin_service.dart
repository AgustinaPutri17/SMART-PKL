import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_service.dart';

class AdminService {
  static SupabaseClient get _db => AuthService.client;

  static Future<Map<String, dynamic>?> getDashboard() async {
    try {
      final nowWib = DateTime.now().toUtc().add(const Duration(hours: 7));
      final todayStr =
          '${nowWib.year.toString().padLeft(4, '0')}-${nowWib.month.toString().padLeft(2, '0')}-${nowWib.day.toString().padLeft(2, '0')}';

      final activePeriod = await _db.from('periods').select().eq('status', 'active').maybeSingle();
      final students = await _db.from('students').select('id');
      final teachers = await _db.from('teachers').select('id');
      final supervisors = await _db.from('field_supervisors').select('id');
      final locations = await _db.from('locations').select('id');
      final periods = await _db.from('periods').select('id');
      final placements = await _db.from('placements').select('status');
      final attToday = await _db.from('attendances').select('id').eq('attendance_date', todayStr);
      final journalsPending = await _db.from('journals').select('id').eq('status', 'submitted');

      return {
        'active_period': activePeriod,
        'total_students': students.length,
        'total_active_placements': placements.where((p) => p['status'] == 'active').length,
        'total_inactive_placements': placements.where((p) => p['status'] == 'inactive').length,
        'total_locations': locations.length,
        'total_teachers': teachers.length,
        'total_field_supervisors': supervisors.length,
        'total_periods': periods.length,
        'attendance_today': attToday.length,
        'journals_pending': journalsPending.length,
      };
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> getUsers({String? role, String? search}) async {
    try {
      var q = _db.from('users').select();
      if (role != null && role.isNotEmpty && role != 'all') q = q.eq('role', role);
      final rows = await q.order('id', ascending: false);
      var list = List<Map<String, dynamic>>.from(rows);
      if (search != null && search.trim().isNotEmpty) {
        final s = search.trim().toLowerCase();
        list = list.where((u) =>
            (u['name'] ?? '').toString().toLowerCase().contains(s) ||
            (u['username'] ?? '').toString().toLowerCase().contains(s)).toList();
      }
      return {'users': list};
    } catch (_) {
      return null;
    }
  }

  static int _toInt(dynamic v) => v is int ? v : (int.tryParse(v?.toString() ?? '0') ?? 0);

  static Future<Map<String, dynamic>> resetPassword({
    required dynamic userId,
    required String newPassword,
    String? passwordConfirmation,
  }) async {
    try {
      final res = await _db.rpc('admin_reset_password', params: {
        'p_user_id': _toInt(userId),
        'p_new_password': newPassword,
      });
      return Map<String, dynamic>.from(res as Map);
    } catch (e) {
      return {'success': false, 'message': 'Gagal mereset password: $e'};
    }
  }

  static Future<Map<String, dynamic>?> getStudents({String? search, int? perPage}) async {
    try {
      final rows = await _db.from('students').select('*, user:users(*)').order('id', ascending: false);
      var list = List<Map<String, dynamic>>.from(rows);
      if (search != null && search.trim().isNotEmpty) {
        final s = search.trim().toLowerCase();
        list = list.where((x) =>
            (x['name'] ?? '').toString().toLowerCase().contains(s) ||
            (x['nis'] ?? '').toString().toLowerCase().contains(s)).toList();
      }
      return {'students': list};
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>> createStudent({
    required String nis,
    required String name,
    String? studentClass,
    String? className,
    String? major,
    String? phone,
    String? address,
    required String username,
    required String password,
    String? email,
  }) async {
    try {
      final rpcRes = await _db.rpc('admin_create_user', params: {
        'p_name': name,
        'p_username': username,
        'p_password': password,
        'p_role': 'student',
        'p_email': email,
      });
      final resMap = Map<String, dynamic>.from(rpcRes as Map);
      if (resMap['success'] != true) return resMap;

      final userData = resMap['data'] as Map<String, dynamic>;
      final inserted = await _db.from('students').insert({
        'user_id': userData['id'],
        'nis': nis,
        'name': name,
        'class': className ?? studentClass ?? '',
        'major': major ?? '',
        'phone': phone,
        'address': address,
      }).select().single();

      return {'success': true, 'message': 'Siswa berhasil ditambahkan.', 'data': inserted};
    } catch (e) {
      return {'success': false, 'message': 'Gagal menambah siswa: $e'};
    }
  }

  static Future<Map<String, dynamic>> updateStudent({
    required dynamic id,
    String? nis,
    String? name,
    String? studentClass,
    String? className,
    String? major,
    String? phone,
    String? address,
  }) async {
    try {
      final sid = _toInt(id);
      final cls = className ?? studentClass;
      final payload = <String, dynamic>{
        if (nis != null) 'nis': nis,
        if (name != null) 'name': name,
        if (cls != null) 'class': cls,
        if (major != null) 'major': major,
        if (phone != null) 'phone': phone,
        if (address != null) 'address': address,
        'updated_at': DateTime.now().toIso8601String(),
      };
      final updated = await _db.from('students').update(payload).eq('id', sid).select().single();
      if (name != null) {
        await _db.from('users').update({'name': name}).eq('id', updated['user_id']);
      }
      return {'success': true, 'message': 'Data siswa berhasil diperbarui.', 'data': updated};
    } catch (e) {
      return {'success': false, 'message': 'Gagal memperbarui siswa: $e'};
    }
  }

  static Future<Map<String, dynamic>> deleteStudent(dynamic id) async {
    try {
      final sid = _toInt(id);
      final row = await _db.from('students').select('user_id').eq('id', sid).maybeSingle();
      await _db.from('students').delete().eq('id', sid);
      if (row != null && row['user_id'] != null) {
        await _db.from('users').delete().eq('id', row['user_id']);
      }
      return {'success': true, 'message': 'Siswa berhasil dihapus.'};
    } catch (e) {
      return {'success': false, 'message': 'Gagal menghapus siswa: $e'};
    }
  }

  static Future<Map<String, dynamic>?> getTeachers({String? search, int? perPage}) async {
    try {
      final rows = await _db.from('teachers').select('*, user:users(*), placements(id)').order('id', ascending: false);
      var list = rows.map((t) {
        final m = Map<String, dynamic>.from(t);
        final pls = (t['placements'] as List<dynamic>?) ?? [];
        m['student_count'] = pls.length;
        return m;
      }).toList();
      if (search != null && search.trim().isNotEmpty) {
        final s = search.trim().toLowerCase();
        list = list.where((x) => (x['name'] ?? '').toString().toLowerCase().contains(s)).toList();
      }
      return {'teachers': list};
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>> createTeacher({
    required String teacherCode,
    required String name,
    String? phone,
    String? schoolName,
    required String username,
    required String password,
    String? email,
  }) async {
    try {
      final rpcRes = await _db.rpc('admin_create_user', params: {
        'p_name': name,
        'p_username': username,
        'p_password': password,
        'p_role': 'teacher',
        'p_email': email,
      });
      final resMap = Map<String, dynamic>.from(rpcRes as Map);
      if (resMap['success'] != true) return resMap;

      final userData = resMap['data'] as Map<String, dynamic>;
      final inserted = await _db.from('teachers').insert({
        'user_id': userData['id'],
        'teacher_code': teacherCode,
        'name': name,
        'phone': phone,
        'school_name': schoolName ?? 'SMKN 2 Bandar Lampung',
      }).select().single();

      return {'success': true, 'message': 'Guru pembimbing berhasil ditambahkan.', 'data': inserted};
    } catch (e) {
      return {'success': false, 'message': 'Gagal menambah guru: $e'};
    }
  }

  static Future<Map<String, dynamic>> updateTeacher({
    required dynamic id,
    String? teacherCode,
    String? name,
    String? phone,
    String? schoolName,
  }) async {
    try {
      final tid = _toInt(id);
      final payload = <String, dynamic>{
        if (teacherCode != null) 'teacher_code': teacherCode,
        if (name != null) 'name': name,
        if (phone != null) 'phone': phone,
        if (schoolName != null) 'school_name': schoolName,
        'updated_at': DateTime.now().toIso8601String(),
      };
      final updated = await _db.from('teachers').update(payload).eq('id', tid).select().single();
      if (name != null) {
        await _db.from('users').update({'name': name}).eq('id', updated['user_id']);
      }
      return {'success': true, 'message': 'Data guru berhasil diperbarui.', 'data': updated};
    } catch (e) {
      return {'success': false, 'message': 'Gagal memperbarui guru: $e'};
    }
  }

  static Future<Map<String, dynamic>> deleteTeacher(dynamic id) async {
    try {
      final tid = _toInt(id);
      final row = await _db.from('teachers').select('user_id').eq('id', tid).maybeSingle();
      await _db.from('teachers').delete().eq('id', tid);
      if (row != null && row['user_id'] != null) {
        await _db.from('users').delete().eq('id', row['user_id']);
      }
      return {'success': true, 'message': 'Guru pembimbing berhasil dihapus.'};
    } catch (e) {
      return {'success': false, 'message': 'Gagal menghapus guru: $e'};
    }
  }

  static Future<Map<String, dynamic>?> getLocations({String? search, int? perPage}) async {
    try {
      final rows = await _db
          .from('locations')
          .select('*, field_supervisors:location_field_supervisor(field_supervisor:field_supervisors(*, user:users(*)))')
          .order('id', ascending: false);
      var list = rows.map((l) {
        final m = Map<String, dynamic>.from(l);
        final links = (l['field_supervisors'] as List<dynamic>?) ?? [];
        m['field_supervisors'] = links
            .where((lk) => lk['field_supervisor'] != null)
            .map((lk) => lk['field_supervisor'])
            .toList();
        return m;
      }).toList();
      if (search != null && search.trim().isNotEmpty) {
        final s = search.trim().toLowerCase();
        list = list.where((x) => (x['name'] ?? '').toString().toLowerCase().contains(s)).toList();
      }
      return {'locations': list};
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>> createLocation({
    required String name,
    required String address,
    double? latitude,
    double? longitude,
    int radius = 50,
    List<int>? fieldSupervisorIds,
  }) async {
    try {
      final inserted = await _db.from('locations').insert({
        'name': name,
        'address': address,
        'latitude': latitude,
        'longitude': longitude,
        'radius': 50,
        'status': 'active',
      }).select().single();

      if (fieldSupervisorIds != null) {
        for (final fsid in fieldSupervisorIds) {
          await _db.from('location_field_supervisor').upsert({
            'location_id': inserted['id'],
            'field_supervisor_id': fsid,
          });
        }
      }
      return {'success': true, 'message': 'Mitra DU/DI berhasil ditambahkan.', 'data': inserted};
    } catch (e) {
      return {'success': false, 'message': 'Gagal menambah lokasi: $e'};
    }
  }

  static Future<Map<String, dynamic>> updateLocation({
    required dynamic id,
    String? name,
    String? address,
    double? latitude,
    double? longitude,
    int? radius,
    String? status,
    List<int>? fieldSupervisorIds,
  }) async {
    try {
      final lid = _toInt(id);
      final payload = <String, dynamic>{
        if (name != null) 'name': name,
        if (address != null) 'address': address,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
        'radius': 50,
        if (status != null) 'status': status,
        'updated_at': DateTime.now().toIso8601String(),
      };
      final updated = await _db.from('locations').update(payload).eq('id', lid).select().single();
      if (fieldSupervisorIds != null) {
        await _db.from('location_field_supervisor').delete().eq('location_id', lid);
        for (final fsid in fieldSupervisorIds) {
          await _db.from('location_field_supervisor').insert({
            'location_id': lid,
            'field_supervisor_id': fsid,
          });
        }
      }
      return {'success': true, 'message': 'Data Mitra DU/DI berhasil diperbarui.', 'data': updated};
    } catch (e) {
      return {'success': false, 'message': 'Gagal memperbarui lokasi: $e'};
    }
  }

  static Future<Map<String, dynamic>> deleteLocation(dynamic id) async {
    try {
      await _db.from('locations').delete().eq('id', _toInt(id));
      return {'success': true, 'message': 'Mitra DU/DI berhasil dihapus.'};
    } catch (e) {
      return {'success': false, 'message': 'Gagal menghapus lokasi: $e'};
    }
  }

  static Future<Map<String, dynamic>?> getFieldSupervisors({String? search}) async {
    try {
      final rows = await _db.from('field_supervisors').select('*, user:users(*)').order('id', ascending: false);
      var list = List<Map<String, dynamic>>.from(rows);
      if (search != null && search.trim().isNotEmpty) {
        final s = search.trim().toLowerCase();
        list = list.where((x) => (x['name'] ?? '').toString().toLowerCase().contains(s)).toList();
      }
      return {'field_supervisors': list};
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>> createFieldSupervisor({
    required String name,
    String? phone,
    String? organization,
    required String username,
    required String password,
    String? email,
  }) async {
    try {
      final rpcRes = await _db.rpc('admin_create_user', params: {
        'p_name': name,
        'p_username': username,
        'p_password': password,
        'p_role': 'field_supervisor',
        'p_email': email,
      });
      final resMap = Map<String, dynamic>.from(rpcRes as Map);
      if (resMap['success'] != true) return resMap;

      final userData = resMap['data'] as Map<String, dynamic>;
      final inserted = await _db.from('field_supervisors').insert({
        'user_id': userData['id'],
        'name': name,
        'phone': phone,
        'organization': organization,
      }).select().single();

      return {'success': true, 'message': 'Pembimbing DU/DI berhasil ditambahkan.', 'data': inserted};
    } catch (e) {
      return {'success': false, 'message': 'Gagal menambah pembimbing DU/DI: $e'};
    }
  }

  static Future<Map<String, dynamic>> deleteFieldSupervisor(dynamic id) async {
    try {
      final fsid = _toInt(id);
      final row = await _db.from('field_supervisors').select('user_id').eq('id', fsid).maybeSingle();
      await _db.from('field_supervisors').delete().eq('id', fsid);
      if (row != null && row['user_id'] != null) {
        await _db.from('users').delete().eq('id', row['user_id']);
      }
      return {'success': true, 'message': 'Pembimbing DU/DI berhasil dihapus.'};
    } catch (e) {
      return {'success': false, 'message': 'Gagal menghapus pembimbing DU/DI: $e'};
    }
  }

  static Future<Map<String, dynamic>?> getPeriods({int? perPage}) async {
    try {
      final rows = await _db.from('periods').select().order('id', ascending: false);
      return {'periods': List<Map<String, dynamic>>.from(rows)};
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>> createPeriod({
    required String name,
    required String startDate,
    required String endDate,
    String status = 'inactive',
  }) async {
    try {
      if (status == 'active') {
        await _db.from('periods').update({'status': 'inactive'}).neq('id', 0);
      }
      final inserted = await _db.from('periods').insert({
        'name': name,
        'start_date': startDate,
        'end_date': endDate,
        'status': status,
      }).select().single();
      return {'success': true, 'message': 'Periode PKL berhasil ditambahkan.', 'data': inserted};
    } catch (e) {
      return {'success': false, 'message': 'Gagal menambah periode: $e'};
    }
  }

  static Future<Map<String, dynamic>> activatePeriod(dynamic id) async {
    try {
      final pid = _toInt(id);
      await _db.from('periods').update({'status': 'inactive'}).neq('id', pid);
      await _db.from('periods').update({'status': 'active'}).eq('id', pid);
      return {'success': true, 'message': 'Periode PKL berhasil diaktifkan.'};
    } catch (e) {
      return {'success': false, 'message': 'Gagal mengaktifkan periode: $e'};
    }
  }

  static Future<Map<String, dynamic>> deletePeriod(dynamic id) async {
    try {
      await _db.from('periods').delete().eq('id', _toInt(id));
      return {'success': true, 'message': 'Periode PKL berhasil dihapus.'};
    } catch (e) {
      return {'success': false, 'message': 'Gagal menghapus periode: $e'};
    }
  }

  static Future<List<Map<String, dynamic>>> getPlacements({String? status, int? perPage}) async {
    try {
      var q = _db.from('placements').select(
          '*, student:students(*), location:locations(*), period:periods(*), teacher:teachers(*), field_supervisor:field_supervisors(*), assessment:assessments(*), attendances(status)');
      if (status != null && status.isNotEmpty && status != 'all') q = q.eq('status', status);
      final rows = await q.order('id', ascending: false);
      return rows.map((p) {
        final m = Map<String, dynamic>.from(p);
        final ass = p['assessment'] is List
            ? ((p['assessment'] as List).isNotEmpty ? (p['assessment'] as List).first : null)
            : p['assessment'];
        m['assessment'] = ass;
        m['dudi_score'] = ass != null && ass['dudi_score'] != null ? double.tryParse(ass['dudi_score'].toString()) : null;
        return m;
      }).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> createPlacement({
    int? studentId,
    List<int>? studentIds,
    required int locationId,
    required int periodId,
    required int teacherId,
    int? fieldSupervisorId,
    required String startDate,
    required String endDate,
    String status = 'active',
  }) async {
    try {
      final ids = <int>[
        if (studentId != null) studentId,
        ...?studentIds,
      ];
      for (final sid in ids) {
        await _db.from('placements').insert({
          'student_id': sid,
          'location_id': locationId,
          'period_id': periodId,
          'teacher_id': teacherId,
          'field_supervisor_id': fieldSupervisorId,
          'start_date': startDate,
          'end_date': endDate,
          'status': status,
        });
      }
      return {'success': true, 'message': 'Penempatan siswa berhasil disimpan!'};
    } catch (e) {
      return {'success': false, 'message': 'Gagal menyimpan penempatan: $e'};
    }
  }

  static Future<Map<String, dynamic>> updatePlacement({
    required int id,
    int? locationId,
    int? teacherId,
    int? fieldSupervisorId,
    String? startDate,
    String? endDate,
    String? status,
  }) async {
    try {
      await _db.from('placements').update({
        if (locationId != null) 'location_id': locationId,
        if (teacherId != null) 'teacher_id': teacherId,
        'field_supervisor_id': fieldSupervisorId,
        if (startDate != null) 'start_date': startDate,
        if (endDate != null) 'end_date': endDate,
        if (status != null) 'status': status,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', id);
      return {'success': true, 'message': 'Penempatan berhasil diperbarui!'};
    } catch (e) {
      return {'success': false, 'message': 'Gagal memperbarui penempatan: $e'};
    }
  }

  static Future<Map<String, dynamic>> deletePlacementAssessment(int placementId) async {
    try {
      await _db.from('assessments').delete().eq('placement_id', placementId);
      return {'success': true, 'message': 'Nilai penempatan berhasil dihapus.'};
    } catch (e) {
      return {'success': false, 'message': 'Gagal menghapus nilai: $e'};
    }
  }

  static Future<Map<String, dynamic>?> getAttendances({
    String? date,
    int? locationId,
    String? status,
    int page = 1,
    int? perPage,
  }) async {
    try {
      var q = _db
          .from('attendances')
          .select('*, placement:placements(*, student:students(*), location:locations(*))');
      if (date != null && date.isNotEmpty) q = q.eq('attendance_date', date);
      if (status != null && status.isNotEmpty && status != 'all') q = q.eq('status', status);
      final rows = await q.order('attendance_date', ascending: false);
      var list = List<Map<String, dynamic>>.from(rows);
      if (locationId != null) {
        list = list.where((a) => a['placement']?['location_id'] == locationId).toList();
      }
      return {
        'attendances': list,
        'summary': {'total': list.length},
      };
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>> deleteAttendance(int id) async {
    try {
      await _db.from('attendances').delete().eq('id', id);
      return {'success': true, 'message': 'Data presensi berhasil dihapus.'};
    } catch (e) {
      return {'success': false, 'message': 'Gagal menghapus presensi: $e'};
    }
  }

  static Future<String?> exportAttendancesCsv({String? date, int? locationId, String? status}) async {
    return null;
  }

  static Future<Map<String, dynamic>?> getLogbooks({
    String? date,
    int? locationId,
    String? status,
    int page = 1,
  }) async {
    try {
      var q = _db
          .from('journals')
          .select('*, verifier:users!verified_by(id, name), placement:placements(*, student:students(*), location:locations(*))');
      if (date != null && date.isNotEmpty) q = q.eq('logbook_date', date);
      if (status != null && status.isNotEmpty && status != 'all') q = q.eq('status', status);
      final rows = await q.order('logbook_date', ascending: false);
      var list = rows.map((j) {
        final m = Map<String, dynamic>.from(j);
        m['photo_url'] = AuthService.formatImageUrl(j['photo_path']?.toString());
        return m;
      }).toList();
      if (locationId != null) {
        list = list.where((j) => j['placement']?['location_id'] == locationId).toList();
      }
      return {
        'logbooks': list,
        'summary': {'total': list.length},
      };
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>> deleteLogbook(int id) async {
    try {
      await _db.from('journals').delete().eq('id', id);
      return {'success': true, 'message': 'Jurnal berhasil dihapus.'};
    } catch (e) {
      return {'success': false, 'message': 'Gagal menghapus jurnal: $e'};
    }
  }
}
