import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_service.dart';

class StudentService {
  static SupabaseClient get _db => AuthService.client;

  static Future<int?> _getStudentId() async {
    final user = await AuthService.getUser();
    final s = user?['student'] as Map<String, dynamic>?;
    if (s != null && s['id'] != null) return s['id'] as int;
    final uid = user?['id'];
    if (uid == null) return null;
    final row = await _db.from('students').select('id').eq('user_id', uid).maybeSingle();
    return row?['id'] as int?;
  }

  static Future<Map<String, dynamic>?> _getActivePlacementRow() async {
    final studentId = await _getStudentId();
    if (studentId == null) return null;
    final row = await _db
        .from('placements')
        .select('*, location:locations(*), period:periods(*), teacher:teachers(*, user:users(*)), field_supervisor:field_supervisors(*, user:users(*))')
        .eq('student_id', studentId)
        .order('id', ascending: false)
        .limit(1)
        .maybeSingle();
    return row;
  }

  static Future<Map<String, dynamic>?> getDashboard() async {
    try {
      final placement = await _getActivePlacementRow();
      if (placement == null) return null;
      final pid = placement['id'] as int;

      final nowWib = DateTime.now().toUtc().add(const Duration(hours: 7));
      final todayStr =
          '${nowWib.year.toString().padLeft(4, '0')}-${nowWib.month.toString().padLeft(2, '0')}-${nowWib.day.toString().padLeft(2, '0')}';

      final attToday = await _db
          .from('attendances')
          .select()
          .eq('placement_id', pid)
          .eq('attendance_date', todayStr)
          .maybeSingle();

      final allAtt = await _db.from('attendances').select('status').eq('placement_id', pid);
      final totalRecorded = allAtt.length;
      final presentCount = allAtt.where((a) => a['status'] == 'present' || a['status'] == 'late').length;
      final pct = totalRecorded > 0 ? ((presentCount / totalRecorded) * 100).round() : 0;

      final journals = await _db.from('journals').select('status').eq('placement_id', pid);
      final approvedJournals = journals.where((j) => j['status'] == 'approved').length;

      Map<String, dynamic>? attTodayFormatted;
      if (attToday != null) {
        attTodayFormatted = Map<String, dynamic>.from(attToday);
        attTodayFormatted['check_in_photo_url'] = AuthService.formatImageUrl(attToday['check_in_photo_path']?.toString());
        attTodayFormatted['check_out_photo_url'] = AuthService.formatImageUrl(attToday['check_out_photo_path']?.toString());
      }

      return {
        'server_time': nowWib.toIso8601String(),
        'placement': placement,
        'attendance_today': attTodayFormatted,
        'attendance_stats': {
          'percentage': pct,
          'present': presentCount,
          'total': totalRecorded,
        },
        'journal_stats': {
          'approved': approvedJournals,
          'total': journals.length,
        },
      };
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> getProfile() async {
    try {
      final user = await AuthService.getUser();
      final uid = user?['id'];
      if (uid == null) return user;
      final row = await _db
          .from('users')
          .select('*, students(*)')
          .eq('id', uid)
          .maybeSingle();
      return row ?? user;
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> getPlacement() async {
    try {
      return await _getActivePlacementRow();
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> getAttendances({int page = 1, int perPage = 100}) async {
    try {
      final placement = await _getActivePlacementRow();
      if (placement == null) return {'attendances': []};
      final list = await _db
          .from('attendances')
          .select()
          .eq('placement_id', placement['id'])
          .order('attendance_date', ascending: false)
          .limit(perPage);
      return {'attendances': list};
    } catch (_) {
      return null;
    }
  }

  static Future<String?> _uploadXFile(XFile? file, String folder) async {
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    final ext = file.name.contains('.') ? file.name.split('.').last : 'jpg';
    final path = '$folder/${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _db.storage.from('pkl-files').uploadBinary(path, bytes, fileOptions: const FileOptions(upsert: true));
    return path;
  }

  static Future<Map<String, dynamic>> checkIn({
    required double latitude,
    required double longitude,
    required double accuracy,
    required String photoPath,
    XFile? photoFile,
  }) async {
    try {
      final placement = await _getActivePlacementRow();
      if (placement == null) {
        return {'success': false, 'message': 'Penempatan PKL aktif tidak ditemukan.'};
      }
      final file = photoFile ?? XFile(photoPath);
      final storedPath = await _uploadXFile(file, 'attendances/check-in');

      final res = await _db.rpc('student_check_in', params: {
        'p_placement_id': placement['id'],
        'p_latitude': latitude,
        'p_longitude': longitude,
        'p_accuracy': accuracy,
        'p_photo_path': storedPath,
      });

      return Map<String, dynamic>.from(res as Map);
    } catch (e) {
      return {'success': false, 'message': 'Check-in gagal: $e'};
    }
  }

  static Future<Map<String, dynamic>> checkOut({
    required double latitude,
    required double longitude,
    required double accuracy,
    required String photoPath,
    XFile? photoFile,
  }) async {
    try {
      final placement = await _getActivePlacementRow();
      if (placement == null) {
        return {'success': false, 'message': 'Penempatan PKL aktif tidak ditemukan.'};
      }
      final file = photoFile ?? XFile(photoPath);
      final storedPath = await _uploadXFile(file, 'attendances/check-out');

      final res = await _db.rpc('student_check_out', params: {
        'p_placement_id': placement['id'],
        'p_latitude': latitude,
        'p_longitude': longitude,
        'p_accuracy': accuracy,
        'p_photo_path': storedPath,
      });

      return Map<String, dynamic>.from(res as Map);
    } catch (e) {
      return {'success': false, 'message': 'Check-out gagal: $e'};
    }
  }

  static Future<Map<String, dynamic>?> getLogbooks({String? status, int page = 1}) async {
    try {
      final placement = await _getActivePlacementRow();
      if (placement == null) return {'journals': []};
      var query = _db
          .from('journals')
          .select('*, comments:logbook_comments(*, user:users(id, name, role))')
          .eq('placement_id', placement['id']);
      if (status != null && status.isNotEmpty && status != 'all') {
        query = query.eq('status', status);
      }
      final rows = await query.order('logbook_date', ascending: false);
      final formatted = rows.map((j) {
        final m = Map<String, dynamic>.from(j);
        m['photo_url'] = AuthService.formatImageUrl(j['photo_path']?.toString());
        m['verification_comment'] = j['verification_note'];
        final comments = (j['comments'] as List<dynamic>?) ?? [];
        final teacherComment = comments.where((c) => c['user']?['role'] == 'teacher').toList();
        if (teacherComment.isNotEmpty) {
          m['teacher_note'] = teacherComment.last['comment'];
          m['teacher_name'] = teacherComment.last['user']?['name'];
          m['has_teacher_note'] = true;
        }
        return m;
      }).toList();
      return {'journals': formatted};
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>> createLogbook({
    required String logbookDate,
    required String activity,
    String? description,
    String? startTime,
    String? endTime,
    String? result,
    String? obstacles,
    XFile? photo,
  }) async {
    try {
      if (photo == null) {
        return {'success': false, 'message': 'Dokumentasi foto kegiatan wajib dilampirkan.'};
      }
      final placement = await _getActivePlacementRow();
      if (placement == null) {
        return {'success': false, 'message': 'Penempatan PKL aktif tidak ditemukan.'};
      }
      final photoPath = await _uploadXFile(photo, 'journals');

      final inserted = await _db
          .from('journals')
          .insert({
            'placement_id': placement['id'],
            'logbook_date': logbookDate,
            'activity': activity,
            'description': description ?? activity,
            'start_time': startTime,
            'end_time': endTime,
            'result': result,
            'obstacles': obstacles,
            'photo_path': photoPath,
            'status': 'draft',
          })
          .select()
          .single();

      return {'success': true, 'message': 'Jurnal berhasil disimpan.', 'data': inserted};
    } catch (e) {
      return {'success': false, 'message': 'Gagal menyimpan jurnal: $e'};
    }
  }

  static Future<Map<String, dynamic>> updateLogbook({
    required int id,
    required String logbookDate,
    required String activity,
    String? description,
    String? startTime,
    String? endTime,
    String? result,
    String? obstacles,
    XFile? photo,
  }) async {
    try {
      final updateMap = <String, dynamic>{
        'logbook_date': logbookDate,
        'activity': activity,
        'description': description ?? activity,
        'start_time': startTime,
        'end_time': endTime,
        'result': result,
        'obstacles': obstacles,
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (photo != null) {
        updateMap['photo_path'] = await _uploadXFile(photo, 'journals');
      }
      final updated = await _db.from('journals').update(updateMap).eq('id', id).select().single();
      return {'success': true, 'message': 'Jurnal berhasil diperbarui.', 'data': updated};
    } catch (e) {
      return {'success': false, 'message': 'Gagal memperbarui jurnal: $e'};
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

  static Future<Map<String, dynamic>> submitLogbook(int id) async {
    try {
      final row = await _db.from('journals').select('photo_path').eq('id', id).single();
      if (row['photo_path'] == null || row['photo_path'].toString().isEmpty) {
        return {'success': false, 'message': 'Dokumentasi foto kegiatan wajib dilampirkan.'};
      }
      final updated = await _db
          .from('journals')
          .update({'status': 'submitted', 'submitted_at': DateTime.now().toIso8601String()})
          .eq('id', id)
          .select()
          .single();
      return {'success': true, 'message': 'Jurnal berhasil dikirim ke pembimbing.', 'data': updated};
    } catch (e) {
      return {'success': false, 'message': 'Gagal mengirim jurnal: $e'};
    }
  }

  static Future<Map<String, dynamic>?> getProjectSubmission() async {
    try {
      final placement = await _getActivePlacementRow();
      if (placement == null) return {'projects': []};
      final rows = await _db
          .from('project_submissions')
          .select('*, reviews:project_reviews(*, reviewer:users(id, name, role))')
          .eq('placement_id', placement['id'])
          .order('id', ascending: false);

      final formatted = rows.map((p) {
        final m = Map<String, dynamic>.from(p);
        m['document_url'] = AuthService.formatImageUrl(p['document_path']?.toString());
        return m;
      }).toList();

      return {
        'projects': formatted,
        'submission': formatted.isNotEmpty ? formatted.first : null,
      };
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>> saveProjectSubmission({
    int? id,
    required String title,
    String? description,
    String? plan,
    String? result,
    String? filePath,
    Uint8List? fileBytes,
    String? documentName,
    int documentSize = 0,
    String? googleDocsUrl,
    bool submitImmediately = true,
  }) async {
    try {
      final placement = await _getActivePlacementRow();
      if (placement == null) {
        return {'success': false, 'message': 'Penempatan PKL aktif tidak ditemukan.'};
      }

      String? storedPath;
      if (fileBytes != null && fileBytes.isNotEmpty) {
        final safeName = (documentName ?? 'dokumen_projek.pdf').replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
        storedPath = 'projects/${placement['id']}/${DateTime.now().millisecondsSinceEpoch}_$safeName';
        await _db.storage.from('pkl-files').uploadBinary(
              storedPath,
              fileBytes,
              fileOptions: const FileOptions(contentType: 'application/pdf', upsert: true),
            );
      } else if (filePath != null && filePath.isNotEmpty) {
        final xfile = XFile(filePath);
        final bytes = await xfile.readAsBytes();
        final safeName = (documentName ?? 'dokumen_projek.pdf').replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
        storedPath = 'projects/${placement['id']}/${DateTime.now().millisecondsSinceEpoch}_$safeName';
        await _db.storage.from('pkl-files').uploadBinary(
              storedPath,
              bytes,
              fileOptions: const FileOptions(contentType: 'application/pdf', upsert: true),
            );
      }

      if (storedPath == null && (id == null || id <= 0)) {
        return {'success': false, 'message': 'Dokumen pendukung projek (PDF) wajib dilampirkan.'};
      }

      final payload = <String, dynamic>{
        'placement_id': placement['id'],
        'title': title,
        'description': description ?? title,
        'plan': plan,
        'result': result,
        'google_docs_url': (googleDocsUrl != null && googleDocsUrl.trim().isNotEmpty) ? googleDocsUrl.trim() : null,
        'status': submitImmediately ? 'pending' : 'draft',
        'submitted_at': submitImmediately ? DateTime.now().toIso8601String() : null,
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (storedPath != null) {
        payload['document_path'] = storedPath;
        payload['document_name'] = documentName ?? 'dokumen_projek.pdf';
        payload['document_size'] = documentSize;
      }

      Map<String, dynamic> saved;
      if (id != null && id > 0) {
        saved = await _db.from('project_submissions').update(payload).eq('id', id).select().single();
      } else {
        saved = await _db.from('project_submissions').insert(payload).select().single();
      }

      saved['document_url'] = AuthService.formatImageUrl(saved['document_path']?.toString());
      return {
        'success': true,
        'message': submitImmediately
            ? 'Projek berhasil disimpan & diajukan untuk verifikasi!'
            : 'Draf projek berhasil disimpan.',
        'data': saved,
      };
    } catch (e) {
      return {'success': false, 'message': 'Gagal mengirim projek: $e'};
    }
  }

  static Future<Map<String, dynamic>> submitLeaveRequest({
    required String type,
    required String startDate,
    required String endDate,
    required String reason,
    String? attachmentPath,
    XFile? attachmentFile,
  }) async {
    try {
      final placement = await _getActivePlacementRow();
      if (placement == null) {
        return {'success': false, 'message': 'Penempatan PKL aktif tidak ditemukan.'};
      }
      final file = attachmentFile ?? (attachmentPath != null ? XFile(attachmentPath) : null);
      if (file == null) {
        return {'success': false, 'message': 'Bukti surat izin/sakit wajib dilampirkan.'};
      }
      final storedPath = await _uploadXFile(file, 'leave-attachments');

      final inserted = await _db
          .from('leave_requests')
          .insert({
            'placement_id': placement['id'],
            'type': type,
            'start_date': startDate,
            'end_date': endDate,
            'reason': reason,
            'attachment_path': storedPath,
            'attachment_name': file.name,
            'status': 'pending',
          })
          .select()
          .single();

      return {
        'success': true,
        'message': 'Pengajuan izin/sakit berhasil dikirim ke Pembimbing Lapangan.',
        'data': inserted,
      };
    } catch (e) {
      return {'success': false, 'message': 'Gagal mengirim pengajuan izin: $e'};
    }
  }

  static Future<List<Map<String, dynamic>>> getLeaveRequests() async {
    try {
      final placement = await _getActivePlacementRow();
      if (placement == null) return [];
      final rows = await _db
          .from('leave_requests')
          .select()
          .eq('placement_id', placement['id'])
          .order('created_at', ascending: false);
      return rows.map((r) {
        final m = Map<String, dynamic>.from(r);
        m['type_label'] = r['type'] == 'sick' ? 'Sakit / Medis' : 'Izin Mendesak';
        m['attachment_url'] = AuthService.formatImageUrl(r['attachment_path']?.toString());
        return m;
      }).toList();
    } catch (_) {
      return [];
    }
  }
}
