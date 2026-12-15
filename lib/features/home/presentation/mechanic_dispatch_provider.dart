import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/env.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/services/live_tracking_service.dart';
import '../../../core/services/user_location_service.dart';
import '../../auth/presentation/auth_state_provider.dart';
import '../../help_requests/domain/request_status.dart';
import '../../help_requests/domain/service_request.dart';
import '../../help_requests/presentation/help_requests_providers.dart';

/// State order aktif & metrik nyata mekanik pada dashboard serta layar navigasi
class MechanicDispatchState {
  const MechanicDispatchState({
    this.activeOrder,
    this.isLoading = false,
    this.mechanicId = 'mech-01',
    this.mechanicLat,
    this.mechanicLng,
    this.isAvailable = true,
    this.isVerified = true,
    this.ratingAvg = 0.0,
    this.completedCount = 0,
    this.historyJobs = const <ServiceRequest>[],
    this.errorMessage,
  });

  final ServiceRequest? activeOrder;
  final bool isLoading;
  final String mechanicId;
  final double? mechanicLat;
  final double? mechanicLng;
  final bool isAvailable;
  final bool isVerified;
  final double ratingAvg;
  final int completedCount;
  final List<ServiceRequest> historyJobs;
  final String? errorMessage;

  MechanicDispatchState copyWith({
    ServiceRequest? activeOrder,
    bool clearOrder = false,
    bool? isLoading,
    String? mechanicId,
    double? mechanicLat,
    double? mechanicLng,
    bool? isAvailable,
    bool? isVerified,
    double? ratingAvg,
    int? completedCount,
    List<ServiceRequest>? historyJobs,
    String? errorMessage,
    bool clearError = false,
  }) {
    return MechanicDispatchState(
      activeOrder: clearOrder ? null : (activeOrder ?? this.activeOrder),
      isLoading: isLoading ?? this.isLoading,
      mechanicId: mechanicId ?? this.mechanicId,
      mechanicLat: mechanicLat ?? this.mechanicLat,
      mechanicLng: mechanicLng ?? this.mechanicLng,
      isAvailable: isAvailable ?? this.isAvailable,
      isVerified: isVerified ?? this.isVerified,
      ratingAvg: ratingAvg ?? this.ratingAvg,
      completedCount: completedCount ?? this.completedCount,
      historyJobs: historyJobs ?? this.historyJobs,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Notifier bersama antara MechanicHomeScreen dan MechanicNavigationScreen.
/// Terintegrasi real-time dengan Supabase `assistance_requests` dan `mechanics`.
class MechanicDispatchNotifier extends StateNotifier<MechanicDispatchState> {
  MechanicDispatchNotifier(this._ref)
    : super(
        MechanicDispatchState(
          activeOrder: (_isTestEnv || AppEnv.useMock)
              ? buildSampleOrder()
              : null,
        ),
      ) {
    if (!_isTestEnv) {
      Future.microtask(_initialize);
    }
  }

  final Ref _ref;
  StreamSubscription<List<Map<String, dynamic>>>? _liveRequestsSub;
  Timer? _fallbackPollTimer;

  @override
  void dispose() {
    _liveRequestsSub?.cancel();
    _fallbackPollTimer?.cancel();
    super.dispose();
  }

  static bool get _isTestEnv {
    try {
      return WidgetsBinding.instance.toString().contains(
        'TestWidgetsFlutterBinding',
      );
    } catch (_) {
      return true;
    }
  }

  static ServiceRequest buildSampleOrder({double? nearLat, double? nearLng}) {
    final destLat = nearLat != null ? nearLat - 0.0082 : 5.1782;
    final destLng = nearLng != null ? nearLng - 0.0074 : 97.1390;
    return ServiceRequest(
      id: 'req-live-demo-01',
      userId: 'user-001',
      motorcycleId: 'motor-001',
      motorcycleName: 'Honda Vario 160 (2023)',
      issueCategory: 'Mesin Mogok',
      issueDescription: 'Motor tiba-tiba mati mendadak saat melintas di dekat Simpang Elak. Tidak bisa distarter elektrik maupun engkol.',
      latitude: destLat,
      longitude: destLng,
      addressText: 'Jl. Merdeka Barat No. 45, Simpang Elak, Banda Sakti, Kota Lhokseumawe',
      cityRegency: 'Kota Lhokseumawe',
      landmark: 'Dekat Tugu Simpang Elak, samping toko kelontong',
      contactPhone: '081269112233',
      status: RequestStatus.pending,
      createdAt: DateTime.now().subtract(const Duration(minutes: 3)),
      expiresAt: DateTime.now().add(const Duration(minutes: 12)),
      isDemo: true,
    );
  }

  Future<void> _initialize() async {
    await detectMechanicGps();
    if (AppEnv.isSupabaseConfigured && !AppEnv.useMock) {
      await fetchLiveOrders();
      _subscribeToLiveRequests();
    }
  }

  void _subscribeToLiveRequests() {
    if (_isTestEnv || !AppEnv.isSupabaseConfigured || AppEnv.useMock) return;

    _liveRequestsSub?.cancel();
    _fallbackPollTimer?.cancel();

    try {
      final client = Supabase.instance.client;
      _liveRequestsSub = client
          .from('assistance_requests')
          .stream(primaryKey: const <String>['id'])
          .listen((_) {
            if (mounted) {
              fetchLiveOrders(silent: true);
            }
          }, onError: (_) {});

      // Polling fallback aman untuk antrean masuk (`get_pending_requests_for_mechanic`)
      _fallbackPollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
        if (mounted) {
          fetchLiveOrders(silent: true);
        }
      });
    } catch (_) {}
  }

  /// Mendeteksi posisi GPS asli perangkat mekanik sebagai titik asal rute
  Future<void> detectMechanicGps() async {
    if (_isTestEnv) return;

    final locState = _ref.read(globalUserLocationProvider);
    if (locState.hasLocation &&
        locState.latitude != null &&
        locState.longitude != null) {
      _applyDetectedMechanicCoords(locState.latitude!, locState.longitude!);
      return;
    }

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm != LocationPermission.always &&
          perm != LocationPermission.whileInUse) {
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 10),
      );
      _applyDetectedMechanicCoords(pos.latitude, pos.longitude);
    } catch (_) {
      // Tetap aman tanpa menghentikan layar bila GPS tidak tersedia
    }
  }

  void _applyDetectedMechanicCoords(double lat, double lng) {
    state = state.copyWith(mechanicLat: lat, mechanicLng: lng);
    final order = state.activeOrder;
    if (order != null &&
        (order.status == RequestStatus.accepted ||
            order.status == RequestStatus.onTheWay)) {
      _ref
          .read(liveTrackingServiceProvider)
          .updateMechanicOrigin(
            requestId: order.id,
            lat: lat,
            lng: lng,
            asRealGps: true,
          );
    }
    if (AppEnv.isSupabaseConfigured && !AppEnv.useMock && !_isTestEnv) {
      Supabase.instance.client
          .rpc(
            'update_mechanic_location',
            params: <String, dynamic>{'p_lat': lat, 'p_lng': lng},
          )
          .catchError((_) => null);
    }
  }

  /// Mengubah status Siaga / Istirahat mekanik ke database Supabase
  Future<bool> toggleAvailability(bool available) async {
    final prev = state.isAvailable;
    state = state.copyWith(isAvailable: available, clearError: true);

    if (_isTestEnv || AppEnv.useMock || !AppEnv.isSupabaseConfigured) {
      return true;
    }

    try {
      await Supabase.instance.client.rpc(
        'update_mechanic_availability',
        params: <String, dynamic>{'p_available': available},
      );
      await fetchLiveOrders(silent: true);
      return true;
    } catch (e) {
      state = state.copyWith(
        isAvailable: prev,
        errorMessage: 'Gagal memperbarui status ketersediaan: $e',
      );
      return false;
    }
  }

  /// Memuat order aktif, antrean masuk, riwayat selesai, & metrik mekanik dari Supabase
  Future<void> fetchLiveOrders({bool silent = false}) async {
    if (_isTestEnv || !AppEnv.isSupabaseConfigured || AppEnv.useMock) return;

    if (!silent) {
      state = state.copyWith(isLoading: true, clearError: true);
    }
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid == null) {
        state = state.copyWith(isLoading: false, clearOrder: true);
        return;
      }

      await _ref.read(helpRequestRepositoryProvider).expireStaleRequests();

      String resolvedMechId = state.mechanicId;
      double? dbLat;
      double? dbLng;
      bool isAvail = state.isAvailable;
      bool isVerif = state.isVerified;
      double ratingAvg = state.ratingAvg;

      final mechRow = await client
          .from('mechanics')
          .select(
            'id, latitude, longitude, is_available, is_verified, rating_avg',
          )
          .eq('user_id', uid)
          .maybeSingle();

      if (mechRow != null) {
        resolvedMechId = (mechRow['id'] as String?) ?? resolvedMechId;
        dbLat = (mechRow['latitude'] as num?)?.toDouble();
        dbLng = (mechRow['longitude'] as num?)?.toDouble();
        isAvail = (mechRow['is_available'] as bool?) ?? true;
        isVerif = (mechRow['is_verified'] as bool?) ?? false;
        ratingAvg = (mechRow['rating_avg'] as num?)?.toDouble() ?? 0.0;
      } else {
        isVerif = false;
      }

      // 1. Cari order aktif yang sedang ditugaskan ke mekanik ini (tabel mentah
      //    hanya membuka akses PII saat status aktif)
      ServiceRequest? chosen;
      if (resolvedMechId.isNotEmpty) {
        final activeRows = await client
            .from('assistance_requests')
            .select('*')
            .eq('mechanic_id', resolvedMechId)
            .inFilter('status', const <String>[
              'DITERIMA',
              'DALAM_PERJALANAN',
              'TIBA',
              'SEDANG_DITANGANI',
            ])
            .order('requested_at', ascending: false)
            .limit(1);

        final activeList = activeRows as List<dynamic>;
        if (activeList.isNotEmpty) {
          chosen = ServiceRequest.fromJson(
            Map<String, dynamic>.from(activeList.first as Map<String, dynamic>),
          );
        }
      }

      // 2. Jika belum ada tugas aktif & mekanik Siaga terverifikasi, ambil antrean
      //    MENUNGGU minim-data tanpa PII melalui RPC khusus mekanik
      if (chosen == null && isVerif && isAvail) {
        final pendingRows = await client.rpc(
          'get_pending_requests_for_mechanic',
        );
        if (pendingRows is List) {
          for (final item in pendingRows) {
            final req = ServiceRequest.fromJson(
              Map<String, dynamic>.from(item as Map<String, dynamic>),
            );
            if (req.status == RequestStatus.pending &&
                !req.isExpired &&
                !req.rejectedMechanicIds.contains(resolvedMechId)) {
              chosen = req;
              break;
            }
          }
        }
      }

      // 2. Ambil riwayat pekerjaan selesai milik mekanik ini
      final history = mechRow != null
          ? await _ref
                .read(helpRequestRepositoryProvider)
                .getMechanicHistory(resolvedMechId)
          : <ServiceRequest>[];

      state = state.copyWith(
        isLoading: false,
        mechanicId: resolvedMechId,
        mechanicLat: state.mechanicLat ?? dbLat,
        mechanicLng: state.mechanicLng ?? dbLng,
        isAvailable: isAvail,
        isVerified: isVerif,
        ratingAvg: ratingAvg,
        completedCount: history.length,
        historyJobs: history,
        activeOrder: chosen,
        clearOrder: chosen == null,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Gagal menyinkronkan order: $e',
      );
    }
  }

  void loadSampleOrder({bool nearCurrentLocation = false}) {
    if (!_isTestEnv && AppEnv.isSupabaseConfigured && !AppEnv.useMock) {
      return;
    }
    final sample = buildSampleOrder(
      nearLat: nearCurrentLocation ? state.mechanicLat : null,
      nearLng: nearCurrentLocation ? state.mechanicLng : null,
    );
    state = state.copyWith(activeOrder: sample);
  }

  Future<void> acceptOrder({double? estimatedCost}) async {
    final order = state.activeOrder;
    if (order == null) return;
    state = state.copyWith(clearError: true);

    if (!order.isDemo && AppEnv.isSupabaseConfigured && !_isTestEnv) {
      final serverUpdated = await _ref
          .read(helpRequestRepositoryProvider)
          .advanceRequest(
            order.id,
            RequestStatus.accepted,
            estimatedCost: estimatedCost,
          );
      if (serverUpdated.status == RequestStatus.expired) {
        state = state.copyWith(clearOrder: true);
        await fetchLiveOrders(silent: true);
        throw const ValidationException(
          'Permintaan bantuan telah melewati batas waktu tunggu (kedaluwarsa).',
        );
      }
      state = state.copyWith(activeOrder: serverUpdated);
    } else {
      final updated = order.copyWith(
        status: RequestStatus.accepted,
        mechanicId: state.mechanicId,
        estimatedCost: estimatedCost,
      );
      state = state.copyWith(activeOrder: updated);
    }

    await detectMechanicGps();
    await _ref
        .read(liveTrackingServiceProvider)
        .startBroadcastingLocation(
          requestId: order.id,
          mechanicId: state.mechanicId,
        );
  }

  Future<void> rejectOrder({String? reason}) async {
    final order = state.activeOrder;
    if (order == null) return;
    state = state.copyWith(clearError: true);

    if (!order.isDemo && AppEnv.isSupabaseConfigured && !_isTestEnv) {
      await _ref
          .read(helpRequestRepositoryProvider)
          .advanceRequest(
            order.id,
            RequestStatus.rejected,
            rejectionReason: reason,
          );
      state = state.copyWith(clearOrder: true);
      await fetchLiveOrders(silent: true);
    } else {
      state = state.copyWith(clearOrder: true);
    }
  }

  Future<void> advanceToOtw() async {
    final order = state.activeOrder;
    if (order == null) return;
    state = state.copyWith(clearError: true);

    if (!order.isDemo && AppEnv.isSupabaseConfigured && !_isTestEnv) {
      final serverUpdated = await _ref
          .read(helpRequestRepositoryProvider)
          .advanceRequest(order.id, RequestStatus.onTheWay);
      state = state.copyWith(activeOrder: serverUpdated);
    } else {
      final updated = order.copyWith(status: RequestStatus.onTheWay);
      state = state.copyWith(activeOrder: updated);
    }

    await detectMechanicGps();
    await _ref
        .read(liveTrackingServiceProvider)
        .startBroadcastingLocation(
          requestId: order.id,
          mechanicId: state.mechanicId,
        );
  }

  Future<void> advanceToWork() async {
    final order = state.activeOrder;
    if (order == null) return;
    state = state.copyWith(clearError: true);

    if (!order.isDemo && AppEnv.isSupabaseConfigured && !_isTestEnv) {
      final serverUpdated = await _ref
          .read(helpRequestRepositoryProvider)
          .advanceRequest(order.id, RequestStatus.inProgress);
      state = state.copyWith(activeOrder: serverUpdated);
    } else {
      final updated = order.copyWith(status: RequestStatus.inProgress);
      state = state.copyWith(activeOrder: updated);
    }

    _ref
        .read(liveTrackingServiceProvider)
        .setSimulationStepping(order.id, false);
  }

  Future<void> completeOrder({double? finalCost}) async {
    final order = state.activeOrder;
    if (order == null) return;
    state = state.copyWith(clearError: true);

    if (!order.isDemo && AppEnv.isSupabaseConfigured && !_isTestEnv) {
      await _ref
          .read(helpRequestRepositoryProvider)
          .advanceRequest(
            order.id,
            RequestStatus.completed,
            estimatedCost: finalCost,
          );
      _ref.read(liveTrackingServiceProvider).stopBroadcastingLocation(order.id);
      state = state.copyWith(clearOrder: true);
      await fetchLiveOrders(silent: true);
    } else {
      final updated = order.copyWith(
        status: RequestStatus.completed,
        completedAt: DateTime.now(),
        finalCost: finalCost,
      );
      state = state.copyWith(
        clearOrder: true,
        completedCount: state.completedCount + 1,
        historyJobs: [updated, ...state.historyJobs],
      );
      _ref
          .read(liveTrackingServiceProvider)
          .stopBroadcastingLocation(updated.id);
    }
  }

  String resolveDisplayMechanicName(WidgetRef ref) {
    return ref.read(currentUserProvider)?.fullName ?? 'Mekanik Mitra';
  }
}

final mechanicDispatchProvider =
    StateNotifierProvider<MechanicDispatchNotifier, MechanicDispatchState>((
      ref,
    ) {
      // Awasi authState agar dashboard mekanik otomatis reset / muat ulang saat ganti akun
      ref.watch(authStateProvider.select((s) => s.user?.id));
      return MechanicDispatchNotifier(ref);
    });
