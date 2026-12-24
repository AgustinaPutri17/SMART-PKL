import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_service.dart';

class TeacherService {
  static SupabaseClient get _db => AuthService.client;

  static Future<int?> _getTeacherId() async {
    final user = await AuthService.getUser();
    final t = user?['teacher'] as Map<String, dynamic>?;
    if (t != null && t['id'] != null) return t['id'] as int;
    final uid = user?['id'];
    if (uid == null) return null;
    final row = await _db.from('teachers').select('id').eq('user_id', uid).maybeSingle();
    return row?['id'] as int?;
  }

  static Future<List<Map<String, dynamic>>> _getPlacements() async {
    final tid = await _getTeacherId();
    if (tid == null) return [];
    final rows = await _db
        .from('placements')
        .select('*, student:students(*, user:users(*)), location:locations(*), period:periods(*), field_supervisor:field_supervisors(*, user:users(*))')
        .eq('teacher_id', tid)
        .eq('status', 'active');
    return List<Map<String, dynamic>>.from(rows);
  }

  static Future<Map<String, dynamic>?> getDashboard() async {
    try {
      final placements = await _getPlacements();
      final pIds = placements.map((p) => p['id'] as int).toList();
      if (pIds.isEmpty) {
        return {
          'total_students': 0,
          'dudi_count': 0,
          'attendance_today': 0,
          'leave_today': 0,
          'unattended_today': 0,
          'leave_pending': 0,
          'journals_pending': 0,
          'monthly_attendance_rate': 0,
          'weekly_attendance': [],
          'recent_activities': [],
          'student_logbook_progress': [],
        };
      }

      final nowWib = DateTime.now().toUtc().add(const Duration(hours: 7));
      final todayStr =
          '${nowWib.year.toString().padLeft(4, '0')}-${nowWib.month.toString().padLeft(2, '0')}-${nowWib.day.toString().padLeft(2, '0')}';

      final attToday = await _db
          .from('attendances')
          .select()
          .inFilter('placement_id', pIds)
          .eq('attendance_date', todayStr);

      final presentToday = attToday.where((a) => a['status'] == 'present' || a['status'] == 'late').length;
      final leaveToday = attToday.where((a) => a['status'] == 'excused').length;
      final unattended = (pIds.length - presentToday - leaveToday).clamp(0, pIds.length);

      final journals = await _db.from('journals').select().inFilter('placement_id', pIds);
      final journalsPending = journals.where((j) => j['status'] == 'submitted').length;

      final leaves = await _db.from('leave_requests').select().inFilter('placement_id', pIds);
      final leavePending = leaves.where((l) => l['status'] == 'pending').length;

      final allAtt = await _db.from('attendances').select('status').inFilter('placement_id', pIds);
      final totalAtt = allAtt.length;
      final presentAll = allAtt.where((a) => a['status'] == 'present' || a['status'] == 'late').length;
      final rate = totalAtt > 0 ? ((presentAll / totalAtt) * 100).round() : 0;

      final dudiIds = placements.map((p) => p['location_id']).toSet().length;

      final progress = placements.map((p) {
        final pid = p['id'];
        final pJournals = journals.where((j) => j['placement_id'] == pid).toList();
        return {
          'student_name': p['student']?['name'] ?? 'Siswa',
          'total': pJournals.length,
          'approved': pJournals.where((j) => j['status'] == 'approved').length,
          'rejected': pJournals.where((j) => j['status'] == 'rejected' || j['status'] == 'revision').length,
        };
      }).toList();

      return {
        'total_students': placements.length,
        'dudi_count': dudiIds,
        'attendance_today': presentToday,
        'leave_today': leaveToday,
        'unattended_today': unattended,
        'leave_pending': leavePending,
        'journals_pending': journalsPending,
        'monthly_attendance_rate': rate,
        'weekly_attendance': [],
        'recent_activities': [],
        'student_logbook_progress': progress,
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
        s['placement_id'] = p['id'];
        s['placement'] = p;
        return s;
      }).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<Map<String, dynamic>?> getAttendances({String? date, String? status}) async {
    try {
      final placements = await _getPlacements();
      final pIds = placements.map((p) => p['id'] as int).toList();
      if (pIds.isEmpty) return {'attendances': []};
      var q = _db
          .from('attendances')
          .select('*, placement:placements(*, student:students(*), location:locations(*))')
          .inFilter('placement_id', pIds);
      if (date != null && date.isNotEmpty) q = q.eq('attendance_date', date);
      if (status != null && status.isNotEmpty && status != 'all') q = q.eq('status', status);
      final rows = await q.order('attendance_date', ascending: false);
      return {'attendances': rows};
    } catch (_) {
      return null;
    }
  }

  static Future<List<Map<String, dynamic>>> getLogbooksList({String? status}) async {
    try {
      final placements = await _getPlacements();
      final pIds = placements.map((p) => p['id'] as int).toList();
      if (pIds.isEmpty) return [];
      var q = _db
          .from('journals')
          .select('*, placement:placements(*, student:students(*), location:locations(*)), comments:logbook_comments(*, user:users(id, name, role))')
          .inFilter('placement_id', pIds);
      if (status != null && status.isNotEmpty && status != 'all') {
        q = q.eq('status', status);
      }
      final rows = await q.order('logbook_date', ascending: false);
      return rows.map((j) {
        final m = Map<String, dynamic>.from(j);
        m['photo_url'] = AuthService.formatImageUrl(j['photo_path']?.toString());
        m['verification_comment'] = j['verification_note'];
        m['dudi_note'] = j['verification_note'];
        final comments = (j['comments'] as List<dynamic>?) ?? [];
        final teacherComments = comments.where((c) => c['user']?['role'] == 'teacher').toList();
        if (teacherComments.isNotEmpty) {
          m['teacher_note'] = teacherComments.last['comment'];
          m['teacher_name'] = teacherComments.last['user']?['name'];
          m['has_teacher_note'] = true;
        }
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
          .select('*, placement:placements(*, student:students(*), location:locations(*)), comments:logbook_comments(*, user:users(id, name, role))')
          .eq('id', id)
          .maybeSingle();
      if (row == null) return null;
      final m = Map<String, dynamic>.from(row);
      m['photo_url'] = AuthService.formatImageUrl(row['photo_path']?.toString());
      m['verification_comment'] = row['verification_note'];
      final comments = (row['comments'] as List<dynamic>?) ?? [];
      final teacherComments = comments.where((c) => c['user']?['role'] == 'teacher').toList();
      if (teacherComments.isNotEmpty) {
        m['teacher_note'] = teacherComments.last['comment'];
        m['teacher_name'] = teacherComments.last['user']?['name'];
        m['has_teacher_note'] = true;
      }
      return m;
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>> addComment({required int id, required String comment}) async {
    try {
      final user = await AuthService.getUser();
      final uid = user?['id'];
      if (uid == null) return {'success': false, 'message': 'Sesi pengguna tidak ditemukan.'};
      await _db.from('logbook_comments').insert({
        'logbook_id': id,
        'user_id': uid,
        'comment': comment,
      });
      return {'success': true, 'message': 'Catatan bimbingan berhasil dikirim ke siswa.'};
    } catch (e) {
      return {'success': false, 'message': 'Gagal mengirim komentar: $e'};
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

  static Future<Map<String, dynamic>> addProjectNote({
    required int projectId,
    required String note,
    String? decision,
  }) async {
    try {
      final user = await AuthService.getUser();
      final uid = user?['id'];
      if (uid == null) return {'success': false, 'message': 'Sesi pengguna tidak ditemukan.'};
      final dec = (decision != null && (decision == 'approved' || decision == 'revision')) ? decision : 'noted';

      await _db.from('project_reviews').insert({
        'project_submission_id': projectId,
        'reviewer_id': uid,
        'decision': dec,
        'note': note,
      });

      if (dec == 'approved' || dec == 'revision') {
        await _db
            .from('project_submissions')
            .update({'teacher_guidance_status': dec, 'updated_at': DateTime.now().toIso8601String()})
            .eq('id', projectId);
      }

      return {'success': true, 'message': 'Catatan bimbingan projek berhasil dikirim ke siswa.'};
    } catch (e) {
      return {'success': false, 'message': 'Gagal mengirim catatan bimbingan: $e'};
    }
  }

  static Future<List<Map<String, dynamic>>> getAssessments() async {
    try {
      final tid = await _getTeacherId();
      if (tid == null) return [];
      final rows = await _db
          .from('placements')
          .select('*, student:students(*), location:locations(*), period:periods(*), assessment:assessments(*), attendances(status)')
          .eq('teacher_id', tid)
          .eq('status', 'active');

      return rows.map((p) {
        final m = Map<String, dynamic>.from(p);
        final attList = (p['attendances'] as List<dynamic>?) ?? [];
        final present = attList.where((a) => a['status'] == 'present' || a['status'] == 'late').length;
        final total = attList.isNotEmpty ? attList.length : 60;
        final attScore = total > 0 ? (present / total) * 100.0 : 0.0;
        final ass = p['assessment'] is List
            ? ((p['assessment'] as List).isNotEmpty ? (p['assessment'] as List).first : null)
            : p['assessment'];
        final dudiScore = ass != null && ass['dudi_score'] != null ? double.tryParse(ass['dudi_score'].toString()) : null;
        m['dudi_score'] = dudiScore;
        m['attendance_score'] = double.parse(attScore.toStringAsFixed(1));
        m['final_score'] = dudiScore != null ? double.parse(((dudiScore * 0.5) + (attScore * 0.5)).toStringAsFixed(1)) : null;
        return m;
      }).toList();
    } catch (_) {
      return [];
    }
  }
}
