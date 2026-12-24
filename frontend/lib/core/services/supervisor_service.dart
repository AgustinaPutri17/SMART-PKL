import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_service.dart';

class SupervisorService {
  static SupabaseClient get _db => AuthService.client;

  static Future<int?> _getSupervisorId() async {
    final user = await AuthService.getUser();
    final fs = user?['field_supervisor'] as Map<String, dynamic>?;
    if (fs != null && fs['id'] != null) return fs['id'] as int;
    final uid = user?['id'];
    if (uid == null) return null;
    final row = await _db.from('field_supervisors').select('id').eq('user_id', uid).maybeSingle();
    return row?['id'] as int?;
  }

  static Future<List<Map<String, dynamic>>> _getPlacements() async {
    final sid = await _getSupervisorId();
    if (sid == null) return [];
    final rows = await _db
        .from('placements')
        .select('*, student:students(*, user:users(*)), location:locations(*), period:periods(*), assessment:assessments(*)')
        .eq('field_supervisor_id', sid)
        .eq('status', 'active');
    return List<Map<String, dynamic>>.from(rows);
  }

  static Future<Map<String, dynamic>?> getDashboard() async {
    try {
      final placements = await _getPlacements();
      final pIds = placements.map((p) => p['id'] as int).toList();
      final nowWib = DateTime.now().toUtc().add(const Duration(hours: 7));
      final todayStr =
          '${nowWib.year.toString().padLeft(4, '0')}-${nowWib.month.toString().padLeft(2, '0')}-${nowWib.day.toString().padLeft(2, '0')}';

      if (pIds.isEmpty) {
        return {
          'total_students': 0,
          'attendance_today': 0,
          'unattended_today_count': 0,
          'attendance_rate': 0,
          'on_time_rate': 100,
          'journals_pending': 0,
          'leave_pending': 0,
          'students_today': [],
          'assessment_summary': {'graded_count': 0, 'ungraded_count': 0, 'average_score': null},
        };
      }

      final attToday = await _db
          .from('attendances')
          .select()
          .inFilter('placement_id', pIds)
          .eq('attendance_date', todayStr);

      final journals = await _db.from('journals').select('status').inFilter('placement_id', pIds);
      final leaves = await _db.from('leave_requests').select('status').inFilter('placement_id', pIds);
      final allAtt = await _db.from('attendances').select('status').inFilter('placement_id', pIds);

      final presentToday = attToday.where((a) => a['status'] == 'present' || a['status'] == 'late').length;
      final onTimeAll = allAtt.where((a) => a['status'] == 'present').length;
      final presentAll = allAtt.where((a) => a['status'] == 'present' || a['status'] == 'late').length;
      final attRate = allAtt.isNotEmpty ? ((presentAll / allAtt.length) * 100).round() : 0;
      final onTimeRate = presentAll > 0 ? ((onTimeAll / presentAll) * 100).round() : 100;

      int graded = 0;
      double totalScore = 0;
      for (final p in placements) {
        final ass = p['assessment'] is List
            ? ((p['assessment'] as List).isNotEmpty ? (p['assessment'] as List).first : null)
            : p['assessment'];
        if (ass != null && ass['dudi_score'] != null) {
          graded++;
          totalScore += double.tryParse(ass['dudi_score'].toString()) ?? 0;
        }
      }

      final studentsToday = placements.map((p) {
        final pid = p['id'];
        final att = attToday.where((a) => a['placement_id'] == pid).toList();
        final a = att.isNotEmpty ? att.first : null;
        final st = a?['status']?.toString() ?? 'belum_hadir';
        return {
          'placement_id': pid,
          'student_id': p['student']?['id'],
          'name': p['student']?['name'] ?? 'Siswa',
          'nis': p['student']?['nis'] ?? '-',
          'class': p['student']?['class'] ?? '-',
          'is_present': a != null && (st == 'present' || st == 'late'),
          'status': st,
          'status_label': st == 'present'
              ? 'Hadir'
              : (st == 'late' ? 'Terlambat' : (st == 'excused' ? 'Izin/Sakit' : 'Belum Hadir')),
          'check_in_time': a?['check_in_at'],
          'check_out_time': a?['check_out_at'],
          'is_late': st == 'late',
        };
      }).toList();

      return {
        'total_students': placements.length,
        'attendance_today': presentToday,
        'unattended_today_count': (placements.length - presentToday).clamp(0, placements.length),
        'attendance_rate': attRate,
        'on_time_rate': onTimeRate,
        'journals_pending': journals.where((j) => j['status'] == 'submitted').length,
        'leave_pending': leaves.where((l) => l['status'] == 'pending').length,
        'students_today': studentsToday,
        'assessment_summary': {
          'graded_count': graded,
          'ungraded_count': placements.length - graded,
          'average_score': graded > 0 ? (totalScore / graded).toStringAsFixed(1) : null,
        },
      };
    } catch (_) {
      return null;
    }
  }

  static Future<List<Map<String, dynamic>>> getStudents() async {
    try {
      final placements = await _getPlacements();
      return placements.map((p) {
        final s = Map<String, dynamic>.from(p['student'] as Map? ?? {});
        final ass = p['assessment'] is List
            ? ((p['assessment'] as List).isNotEmpty ? (p['assessment'] as List).first : null)
            : p['assessment'];
        s['placement_id'] = p['id'];
        s['status'] = p['status'];
        s['assessment'] = ass;
        s['dudi_score'] = ass != null && ass['dudi_score'] != null ? double.tryParse(ass['dudi_score'].toString()) : null;
        return s;
      }).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<Map<String, dynamic>?> getAssessment(int studentId) async {
    try {
      final sid = await _getSupervisorId();
      if (sid == null) return null;
      final p = await _db
          .from('placements')
          .select('*, student:students(*), location:locations(*), period:periods(*), assessment:assessments(*)')
          .eq('field_supervisor_id', sid)
          .eq('student_id', studentId)
          .maybeSingle();
      if (p == null) return null;
      final ass = p['assessment'] is List
          ? ((p['assessment'] as List).isNotEmpty ? (p['assessment'] as List).first : null)
          : p['assessment'];
      return {
        'placement_id': p['id'],
        'student': p['student'],
        'location': p['location'],
        'period': p['period'],
        'assessment': ass,
      };
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>> saveAssessment({
    required int studentId,
    required double dudiScore,
    dynamic components,
    String? notes,
  }) async {
    try {
      final sid = await _getSupervisorId();
      final user = await AuthService.getUser();
      if (sid == null) return {'success': false, 'message': 'Data pembimbing tidak ditemukan.'};
      final p = await _db
          .from('placements')
          .select('id')
          .eq('field_supervisor_id', sid)
          .eq('student_id', studentId)
          .maybeSingle();
      if (p == null) return {'success': false, 'message': 'Penempatan siswa tidak ditemukan.'};

      await _db.from('assessments').upsert({
        'placement_id': p['id'],
        'dudi_score': dudiScore,
        'dudi_components': components,
        'dudi_notes': notes,
        'dudi_scored_by': user?['id'],
        'dudi_scored_at': DateTime.now().toIso8601String(),
        'status': 'finalized',
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'placement_id');

      return {'success': true, 'message': 'Nilai PKL siswa berhasil disimpan!'};
    } catch (e) {
      return {'success': false, 'message': 'Gagal menyimpan nilai: $e'};
    }
  }

  static Future<List<Map<String, dynamic>>> getLocations() async {
    try {
      final sid = await _getSupervisorId();
      if (sid == null) return [];
      final links = await _db
          .from('location_field_supervisor')
          .select('location:locations(*)')
          .eq('field_supervisor_id', sid);
      return links
          .where((l) => l['location'] != null)
          .map((l) => Map<String, dynamic>.from(l['location'] as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> createLocation({
    required String name,
    required String address,
    required double latitude,
    required double longitude,
    int radius = 50,
    String? checkInTime,
    String? checkOutTime,
    String? workDays,
    String? startDate,
    String? endDate,
  }) =>
      saveLocation(
        name: name,
        address: address,
        latitude: latitude,
        longitude: longitude,
        radius: radius,
        checkInTime: checkInTime,
        checkOutTime: checkOutTime,
        workDays: workDays,
      );

  static Future<Map<String, dynamic>> updateLocation({
    required int id,
    required String name,
    required String address,
    required double latitude,
    required double longitude,
    int radius = 50,
    String? checkInTime,
    String? checkOutTime,
    String? workDays,
    String? startDate,
    String? endDate,
  }) =>
      saveLocation(
        id: id,
        name: name,
        address: address,
        latitude: latitude,
        longitude: longitude,
        radius: radius,
        checkInTime: checkInTime,
        checkOutTime: checkOutTime,
        workDays: workDays,
      );

  static Future<Map<String, dynamic>> saveLocation({
    int? id,
    required String name,
    required String address,
    required double latitude,
    required double longitude,
    required int radius,
    String? checkInTime,
    String? checkOutTime,
    String? workDays,
  }) async {
    try {
      final sid = await _getSupervisorId();
      final payload = <String, dynamic>{
        'name': name,
        'address': address,
        'latitude': latitude,
        'longitude': longitude,
        'radius': 50,
        if (checkInTime != null) 'check_in_time': checkInTime,
        if (checkOutTime != null) 'check_out_time': checkOutTime,
        if (workDays != null) 'work_days': workDays,
        'updated_at': DateTime.now().toIso8601String(),
      };
      Map<String, dynamic> saved;
      if (id != null && id > 0) {
        saved = await _db.from('locations').update(payload).eq('id', id).select().single();
      } else {
        saved = await _db.from('locations').insert(payload).select().single();
        if (sid != null) {
          await _db.from('location_field_supervisor').upsert({
            'location_id': saved['id'],
            'field_supervisor_id': sid,
          });
        }
      }
      return {'success': true, 'message': 'Lokasi kantor berhasil disimpan.', 'data': saved};
    } catch (e) {
      return {'success': false, 'message': 'Gagal menyimpan lokasi: $e'};
    }
  }

  static Future<List<Map<String, dynamic>>> getLogbooks({String? status}) async {
    try {
      final placements = await _getPlacements();
      final pIds = placements.map((p) => p['id'] as int).toList();
      if (pIds.isEmpty) return [];
      var q = _db
          .from('journals')
          .select('*, placement:placements(*, student:students(*), location:locations(*))')
          .inFilter('placement_id', pIds);
      if (status != null && status.isNotEmpty && status != 'all') q = q.eq('status', status);
      final rows = await q.order('logbook_date', ascending: false);
      return rows.map((j) {
        final m = Map<String, dynamic>.from(j);
        m['photo_url'] = AuthService.formatImageUrl(j['photo_path']?.toString());
        m['verification_comment'] = j['verification_note'];
        return m;
      }).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<Map<String, dynamic>?> getLogbookDetail(int id) async {
    try {
      final row = await _db
          .from('journals')
          .select('*, placement:placements(*, student:students(*), location:locations(*))')
          .eq('id', id)
          .maybeSingle();
      if (row == null) return null;
      final m = Map<String, dynamic>.from(row);
      m['photo_url'] = AuthService.formatImageUrl(row['photo_path']?.toString());
      m['verification_comment'] = row['verification_note'];
      return m;
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>> approveLogbook({required int id, String comment = ''}) async {
    try {
      final user = await AuthService.getUser();
      await _db.from('journals').update({
        'status': 'approved',
        'verification_note': comment,
        'verified_by': user?['id'],
        'verified_at': DateTime.now().toIso8601String(),
      }).eq('id', id);
      return {'success': true, 'message': 'Logbook berhasil disetujui.'};
    } catch (e) {
      return {'success': false, 'message': 'Gagal menyetujui logbook: $e'};
    }
  }

  static Future<Map<String, dynamic>> rejectLogbook({required int id, required String comment}) async {
    try {
      final user = await AuthService.getUser();
      await _db.from('journals').update({
        'status': 'revision',
        'verification_note': comment,
        'verified_by': user?['id'],
        'verified_at': DateTime.now().toIso8601String(),
      }).eq('id', id);
      return {'success': true, 'message': 'Logbook dikembalikan untuk revisi.'};
    } catch (e) {
      return {'success': false, 'message': 'Gagal menolak logbook: $e'};
    }
  }

  static Future<List<Map<String, dynamic>>> getProjects() async {
    try {
      final placements = await _getPlacements();
      final pIds = placements.map((p) => p['id'] as int).toList();
      if (pIds.isEmpty) return [];
      final rows = await _db
          .from('project_submissions')
          .select('*, placement:placements(*, student:students(*), location:locations(*)), reviews:project_reviews(*, reviewer:users(id, name, role))')
          .inFilter('placement_id', pIds)
          .order('id', ascending: false);
      return rows.map((p) {
        final m = Map<String, dynamic>.from(p);
        m['student'] = p['placement']?['student'];
        m['document_url'] = AuthService.formatImageUrl(p['document_path']?.toString());
        return m;
      }).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<Map<String, dynamic>?> getProjectDetail(int id) async {
    try {
      final p = await _db
          .from('project_submissions')
          .select('*, placement:placements(*, student:students(*), location:locations(*)), reviews:project_reviews(*, reviewer:users(id, name, role))')
          .eq('id', id)
          .maybeSingle();
      if (p == null) return null;
      final m = Map<String, dynamic>.from(p);
      m['student'] = p['placement']?['student'];
      m['document_url'] = AuthService.formatImageUrl(p['document_path']?.toString());
      return m;
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>> verifyProject({
    required int id,
    required String decision,
    String? note,
  }) async {
    try {
      final user = await AuthService.getUser();
      await _db.from('project_reviews').insert({
        'project_submission_id': id,
        'reviewer_id': user?['id'],
        'decision': decision,
        'note': note ?? '',
      });
      await _db.from('project_submissions').update({
        'status': decision,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', id);
      return {
        'success': true,
        'message': decision == 'approved'
            ? 'Projek siswa berhasil disetujui (ACC).'
            : 'Projek siswa dikembalikan untuk revisi.',
      };
    } catch (e) {
      return {'success': false, 'message': 'Gagal memverifikasi projek: $e'};
    }
  }

  static Future<List<Map<String, dynamic>>> getAttendances({String? date}) async {
    try {
      final placements = await _getPlacements();
      final pIds = placements.map((p) => p['id'] as int).toList();
      if (pIds.isEmpty) return [];
      var q = _db
          .from('attendances')
          .select('*, placement:placements(*, student:students(*), location:locations(*))')
          .inFilter('placement_id', pIds);
      if (date != null && date.isNotEmpty) q = q.eq('attendance_date', date);
      final rows = await q.order('attendance_date', ascending: false);
      return List<Map<String, dynamic>>.from(rows);
    } catch (_) {
      return [];
    }
  }

  static Future<List<Map<String, dynamic>>> getLeaveRequests({String status = 'all'}) async {
    try {
      final placements = await _getPlacements();
      final pIds = placements.map((p) => p['id'] as int).toList();
      if (pIds.isEmpty) return [];
      var q = _db
          .from('leave_requests')
          .select('*, placement:placements(*, student:students(*), location:locations(*))')
          .inFilter('placement_id', pIds);
      if (status != 'all') q = q.eq('status', status);
      final rows = await q.order('created_at', ascending: false);
      return rows.map((r) {
        final m = Map<String, dynamic>.from(r);
        m['student'] = r['placement']?['student'];
        m['location'] = r['placement']?['location'];
        m['type_label'] = r['type'] == 'sick' ? 'Sakit / Medis' : 'Izin Mendesak';
        m['attachment_url'] = AuthService.formatImageUrl(r['attachment_path']?.toString());
        m['is_approved'] = r['status'] == 'approved';
        m['is_rejected'] = r['status'] == 'rejected';
        return m;
      }).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> verifyLeaveRequest({
    required int id,
    required String status,
    String? note,
  }) async {
    try {
      final user = await AuthService.getUser();
      final res = await _db.rpc('supervisor_verify_leave', params: {
        'p_leave_id': id,
        'p_status': status,
        'p_note': note ?? '',
        'p_reviewer_user_id': user?['id'],
      });
      return Map<String, dynamic>.from(res as Map);
    } catch (e) {
      return {'success': false, 'message': 'Gagal memverifikasi pengajuan izin: $e'};
    }
  }
}
