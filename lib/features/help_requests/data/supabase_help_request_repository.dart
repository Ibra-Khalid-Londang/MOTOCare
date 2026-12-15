import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/errors/app_exception.dart';
import '../domain/help_request_repository.dart';
import '../domain/mechanic.dart';
import '../domain/request_status.dart';
import '../domain/service_request.dart';

/// Implementasi Supabase PostgreSQL terintegrasi penuh dengan tabel `assistance_requests`,
/// `mechanics`, `reviews`, dan RPC atomik bertransaksi (`advance_request`, `cancel_request`).
class SupabaseHelpRequestRepository implements HelpRequestRepository {
  final SupabaseClient _client;

  SupabaseHelpRequestRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  static const List<String> _liveActiveStatuses = <String>[
    'MENUNGGU',
    'DITERIMA',
    'DALAM_PERJALANAN',
    'TIBA',
    'SEDANG_DITANGANI',
  ];

  @override
  Future<List<ServiceRequest>> getMyRequests({bool? activeOnly}) async {
    await expireStaleRequests();
    final currentUserId = _client.auth.currentUser?.id;
    if (currentUserId == null) return <ServiceRequest>[];

    try {
      var dbQuery = _client
          .from('assistance_requests')
          .select('*')
          .eq('user_id', currentUserId);

      if (activeOnly == true) {
        dbQuery = dbQuery.eq('is_simulation', false).inFilter('status', _liveActiveStatuses);
      }

      final response = await dbQuery
          .order('requested_at', ascending: false)
          .limit(50);
      final List<Map<String, dynamic>> rows = (response as List<dynamic>)
          .map((e) => Map<String, dynamic>.from(e as Map<String, dynamic>))
          .toList();

      await _hydrateAssignedMechanics(rows);
      return rows.map(ServiceRequest.fromJson).toList();
    } on PostgrestException catch (e) {
      throw ServerException(
        'Gagal memuat riwayat permintaan.',
        e,
      );
    } catch (e) {
      throw ServerException('Gagal memuat riwayat permintaan.', e);
    }
  }

  @override
  Future<ServiceRequest?> getActiveRequest() async {
    try {
      await expireStaleRequests();
      final currentUserId = _client.auth.currentUser?.id;
      if (currentUserId == null) return null;

      final response = await _client
          .from('assistance_requests')
          .select('*')
          .eq('user_id', currentUserId)
          .eq('is_simulation', false)
          .inFilter('status', _liveActiveStatuses)
          .order('requested_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (response == null) return null;
      final row = Map<String, dynamic>.from(response);
      await _hydrateAssignedMechanics(<Map<String, dynamic>>[row]);
      return ServiceRequest.fromJson(row);
    } catch (e) {
      throw ServerException('Permintaan belum dapat dimuat. Coba lagi.', e);
    }
  }

  @override
  Future<ServiceRequest?> getRequestById(String id) async {
    try {
      await expireStaleRequests();

      final response = await _client
          .from('assistance_requests')
          .select('*')
          .eq('id', id)
          .maybeSingle();

      if (response == null) return null;
      final row = Map<String, dynamic>.from(response);
      await _hydrateAssignedMechanics(<Map<String, dynamic>>[row]);
      return ServiceRequest.fromJson(row);
    } catch (e) {
      throw ServerException('Permintaan belum dapat dimuat. Coba lagi.', e);
    }
  }

  static const Set<String> _assignedDispatchStatuses = <String>{
    'DITERIMA',
    'DALAM_PERJALANAN',
    'TIBA',
    'SEDANG_DITANGANI',
  };

  /// Menghidrasi informasi mekanik tanpa membuka tabel mentah `mechanics`:
  /// - Saat pesanan aktif (`DITERIMA`/`DALAM_PERJALANAN`/`TIBA`/`SEDANG_DITANGANI`):
  ///   ambil data operasional (termasuk kontak & GPS) lewat view aman `mechanic_active_dispatch_info`
  /// - Setelah selesai/riwayat: ambil profil publik non-PII lewat `mechanics_public_directory`
  Future<void> _hydrateAssignedMechanics(List<Map<String, dynamic>> rows) async {
    final activeIds = rows
        .where((r) =>
            r['mechanic'] == null &&
            r['mechanic_id'] != null &&
            _assignedDispatchStatuses.contains((r['status'] ?? '').toString().toUpperCase()))
        .map((r) => r['mechanic_id'].toString())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();

    if (activeIds.isNotEmpty) {
      try {
        final activeRows = await _client
            .from('mechanic_active_dispatch_info')
            .select('id, full_name, phone_number, specialties, service_area, latitude, longitude, is_available, rating_avg')
            .inFilter('id', activeIds);

        final byId = <String, Map<String, dynamic>>{};
        for (final raw in (activeRows as List<dynamic>)) {
          final m = Map<String, dynamic>.from(raw as Map<String, dynamic>);
          final id = (m['id'] ?? '').toString();
          if (id.isNotEmpty) {
            byId[id] = m;
          }
        }
        for (final row in rows) {
          if (row['mechanic'] == null &&
              row['mechanic_id'] != null &&
              _assignedDispatchStatuses.contains((row['status'] ?? '').toString().toUpperCase())) {
            final match = byId[row['mechanic_id'].toString()];
            if (match != null) {
              row['mechanic'] = match;
            }
          }
        }
      } catch (_) {
        // Non-fatal fallback ke directory publik di bawah
      }
    }

    final missingIds = rows
        .where((r) => r['mechanic'] == null && r['mechanic_id'] != null)
        .map((r) => r['mechanic_id'].toString())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    if (missingIds.isEmpty) return;

    try {
      final dirRows = await _client
          .from('mechanics_public_directory')
          .select('id, display_name, specialties, service_area, is_available, rating_avg')
          .inFilter('id', missingIds);

      final byId = <String, Map<String, dynamic>>{};
      for (final raw in (dirRows as List<dynamic>)) {
        final m = Map<String, dynamic>.from(raw as Map<String, dynamic>);
        final id = (m['id'] ?? '').toString();
        if (id.isNotEmpty) {
          byId[id] = m;
        }
      }

      for (final row in rows) {
        if (row['mechanic'] == null && row['mechanic_id'] != null) {
          final match = byId[row['mechanic_id'].toString()];
          if (match != null) {
            row['mechanic'] = match;
          }
        }
      }
    } catch (_) {
      // Non-fatal jika view riwayat sementara tidak tersedia
    }
  }

  @override
  Future<ServiceRequest> createRequest(ServiceRequest request) async {
    try {
      final currentUserId = _client.auth.currentUser?.id;
      if (currentUserId == null) {
        throw const ValidationException(
          'Sesi Anda telah berakhir. Silakan masuk kembali.',
        );
      }
      if (request.latitude == null || request.longitude == null) {
        throw const ValidationException(
          'Koordinat lokasi GPS aktual wajib tersedia sebelum memanggil montir.',
        );
      }

      String? vehicleId = request.motorcycleId;
      if (vehicleId == null || vehicleId.isEmpty) {
        final activeVehicle = await _client
            .from('vehicles')
            .select('id')
            .eq('owner_id', currentUserId)
            .order('is_active', ascending: false)
            .order('created_at', ascending: true)
            .limit(1)
            .maybeSingle();
        vehicleId = activeVehicle?['id'] as String?;
      }
      if (vehicleId == null || vehicleId.isEmpty) {
        throw const ValidationException(
          'Tambahkan minimal 1 sepeda motor di menu Motor Saya sebelum memanggil montir.',
        );
      }

      final livePayload = <String, dynamic>{
        'user_id': currentUserId,
        'vehicle_id': vehicleId,
        if (request.motorcycleName != null &&
            request.motorcycleName!.trim().isNotEmpty)
          'motorcycle_name': request.motorcycleName!.trim(),
        'issue_category': request.issueCategory,
        'issue_description': request.issueDescription.trim(),
        'latitude': request.latitude,
        'longitude': request.longitude,
        'manual_address': request.addressText.trim(),
        if (request.cityRegency.trim().isNotEmpty)
          'city_regency': request.cityRegency.trim(),
        if (request.landmark != null && request.landmark!.trim().isNotEmpty)
          'landmark': request.landmark!.trim(),
        if (request.contactPhone.trim().isNotEmpty)
          'contact_phone': request.contactPhone.trim(),
        'status': 'MENUNGGU',
        'expires_at': request.expiresAt.toUtc().toIso8601String(),
        if (request.idempotencyKey != null && request.idempotencyKey!.isNotEmpty)
          'idempotency_key': request.idempotencyKey,
        'is_simulation': false,
      };

      final response = await _client
          .from('assistance_requests')
          .insert(livePayload)
          .select('*')
          .single();

      return ServiceRequest.fromJson(response);
    } on ValidationException {
      rethrow;
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        throw ValidationException(
          'Anda masih memiliki permintaan aktif yang sedang diproses.',
          e,
        );
      }
      throw ValidationException(
        'Gagal membuat permintaan bantuan.',
        e,
      );
    } catch (e) {
      throw ServerException('Gagal menghubungi server: $e', e);
    }
  }

  @override
  Future<ServiceRequest> cancelRequest(String requestId) async {
    try {
      await _client.rpc(
        'cancel_request',
        params: <String, dynamic>{'p_id': requestId},
      );

      final updated = await getRequestById(requestId);
      if (updated == null) {
        throw const NotFoundException('Permintaan bantuan tidak ditemukan.');
      }
      return updated;
    } on PostgrestException catch (e) {
      throw ValidationException(
        'Gagal membatalkan permintaan.',
        e,
      );
    } catch (e) {
      if (e is AppException) rethrow;
      throw ServerException('Gagal membatalkan permintaan.', e);
    }
  }

  @override
  Future<ServiceRequest> advanceRequest(
    String requestId,
    RequestStatus nextStatus, {
    Mechanic? assignedMechanic,
    double? estimatedCost,
    String? rejectionReason,
  }) async {
    try {
      final params = <String, dynamic>{
        'p_id': requestId,
        'p_new': nextStatus.toLiveDbValue,
        'p_estimated_cost': ?estimatedCost,
        if (rejectionReason != null && rejectionReason.trim().isNotEmpty)
          'p_rejection_reason': rejectionReason.trim(),
      };

      await _client.rpc('advance_request', params: params);

      final updated = await getRequestById(requestId);
      if (updated == null) {
        throw const NotFoundException('Permintaan bantuan tidak ditemukan.');
      }
      return updated;
    } on PostgrestException catch (e) {
      throw ValidationException(
        'Gagal memperbarui status permintaan.',
        e,
      );
    } catch (e) {
      if (e is AppException) rethrow;
      throw ServerException('Gagal memperbarui status permintaan.', e);
    }
  }

  @override
  Future<void> submitReview({
    required String requestId,
    required int rating,
    required String comment,
    String? mechanicId,
    String? workshopId,
  }) async {
    try {
      final currentUserId = _client.auth.currentUser?.id;
      if (currentUserId == null) {
        throw const ValidationException('Sesi Anda telah berakhir.');
      }

      await _client.from('reviews').upsert(<String, dynamic>{
        'user_id': currentUserId,
        'request_id': requestId,
        if (mechanicId != null && mechanicId.isNotEmpty) 'mechanic_id': mechanicId,
        if (workshopId != null && workshopId.isNotEmpty) 'workshop_id': workshopId,
        'rating': rating.clamp(1, 5),
        'comment': comment.trim().isEmpty ? null : comment.trim(),
        'is_simulation': false,
      }, onConflict: 'request_id');
    } on PostgrestException catch (e) {
      throw ValidationException(
        'Gagal mengirim ulasan.',
        e,
      );
    } catch (e) {
      if (e is AppException) rethrow;
      throw ServerException('Gagal menyimpan ulasan ke server.', e);
    }
  }

  @override
  Future<List<ServiceRequest>> getMechanicHistory(String mechanicId) async {
    try {
      final response = await _client.rpc(
        'get_mechanic_completed_history',
        params: const <String, dynamic>{'p_limit': 20},
      );

      final list = response as List<dynamic>;
      return list
          .map(
            (json) => ServiceRequest.fromJson(
              Map<String, dynamic>.from(json as Map<String, dynamic>),
            ),
          )
          .toList();
    } catch (_) {
      return <ServiceRequest>[];
    }
  }

  @override
  Future<List<Map<String, dynamic>>> getPublicReviews({
    String? mechanicId,
    String? workshopId,
    int limit = 10,
  }) async {
    try {
      var query = _client
          .from('reviews_public_summary')
          .select('id, mechanic_id, workshop_id, rating, comment, is_comment_moderated, created_at');

      if (mechanicId != null && mechanicId.isNotEmpty) {
        query = query.eq('mechanic_id', mechanicId);
      } else if (workshopId != null && workshopId.isNotEmpty) {
        query = query.eq('workshop_id', workshopId);
      } else {
        return const <Map<String, dynamic>>[];
      }

      final response = await query
          .order('created_at', ascending: false)
          .limit(limit.clamp(1, 50));

      return (response as List<dynamic>)
          .map((e) => Map<String, dynamic>.from(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const <Map<String, dynamic>>[];
    }
  }

  @override
  Future<void> expireStaleRequests() async {
    try {
      await _client.rpc('expire_own_stale_requests');
    } catch (_) {
      // Non-fatal background call (hanya menandai pesanan kedaluwarsa milik pemanggil)
    }
  }

  @override
  Stream<ServiceRequest?> watchRequest(String requestId) {
    return _client
        .from('assistance_requests')
        .stream(primaryKey: const <String>['id'])
        .eq('id', requestId)
        .asyncMap((list) async {
          if (list.isEmpty) return null;
          final raw = list.first;
          // Ambil detail lengkap beserta relasi mechanic agar nama/HP/lokasi mekanik langsung sinkron
          if (raw['mechanic_id'] != null) {
            final enriched = await getRequestById(requestId);
            if (enriched != null) return enriched;
          }
          return ServiceRequest.fromJson(raw);
        });
  }
}
