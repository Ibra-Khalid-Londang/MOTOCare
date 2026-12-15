import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/env.dart';
import '../../../core/services/live_tracking_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/animated_effects.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/motocare_osm_map.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/route_navigation_helpers.dart';
import '../../../core/widgets/secondary_button.dart';
import '../../auth/presentation/auth_state_provider.dart';
import '../../help_requests/domain/request_status.dart';
import '../../help_requests/domain/service_request.dart';
import '../../help_requests/presentation/widgets/mini_map_picker_preview.dart';
import 'mechanic_dispatch_provider.dart';

/// Provider status ketersediaan mekanik (Online / Siaga vs Offline / Istirahat)
final mechanicIsOnlineProvider = StateProvider<bool>((ref) => true);

/// Dashboard Khusus Peran Mekanik Mitra MotoCare (Sesuai UC-03 & Sequence Diagram)
class MechanicHomeScreen extends ConsumerStatefulWidget {
  const MechanicHomeScreen({super.key});

  @override
  ConsumerState<MechanicHomeScreen> createState() => _MechanicHomeScreenState();
}

class _MechanicHomeScreenState extends ConsumerState<MechanicHomeScreen> {
  bool _isSharingGps = true;

  bool get _isLiveSupabase =>
      AppEnv.isSupabaseConfigured &&
      !AppEnv.useMock &&
      !WidgetsBinding.instance.toString().contains('TestWidgetsFlutterBinding');

  String _cleanError(Object error) {
    return error
        .toString()
        .replaceFirst('ValidationException: ', '')
        .replaceFirst('ServerException: ', '')
        .replaceFirst('Exception: ', '');
  }

  Future<void> _handleAccept() async {
    final formKey = GlobalKey<FormState>();
    var cost = '75000';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        scrollable: true,
        title: const Text(
          'Terima Panggilan Montir',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Masukkan estimasi biaya jasa pemeriksaan & kedatangan ke lokasi (Rp):',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            Form(
              key: formKey,
              child: TextFormField(
                initialValue: cost,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                onChanged: (value) => cost = value,
                validator: (value) => value == null || value.isEmpty
                    ? 'Isi estimasi biaya.'
                    : null,
                decoration: InputDecoration(
                  prefixText: 'Rp ',
                  filled: true,
                  fillColor: AppColors.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.of(ctx).pop(true);
            },
            child: const Text('Konfirmasi Terima'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final parsedCost = double.parse(cost);
      try {
        await ref
            .read(mechanicDispatchProvider.notifier)
            .acceptOrder(estimatedCost: parsedCost);
        if (!mounted) return;
        HapticFeedback.heavyImpact();
        AppToast.showSuccess(
          context,
          'Panggilan diterima! Peta rute ke lokasi pelanggan sudah aktif.',
        );
      } catch (e) {
        if (!mounted) return;
        AppToast.showError(context, _cleanError(e));
        await ref.read(mechanicDispatchProvider.notifier).fetchLiveOrders();
      }
    }
  }

  Future<void> _handleReject() async {
    try {
      await ref.read(mechanicDispatchProvider.notifier).rejectOrder();
      if (mounted) {
        AppToast.showInfo(
          context,
          'Panggilan ditolak. Permintaan tetap tersedia untuk mekanik lain.',
        );
      }
    } catch (e) {
      if (mounted) {
        AppToast.showError(context, _cleanError(e));
      }
    }
  }

  Future<void> _advanceToOtw() async {
    try {
      await ref.read(mechanicDispatchProvider.notifier).advanceToOtw();
      if (mounted) {
        HapticFeedback.mediumImpact();
        AppToast.showSuccess(
          context,
          'Status: Sedang dalam perjalanan ke titik penjemputan.',
        );
      }
    } catch (e) {
      if (mounted) {
        AppToast.showError(context, _cleanError(e));
      }
    }
  }

  Future<void> _advanceToWork() async {
    try {
      await ref.read(mechanicDispatchProvider.notifier).advanceToWork();
      if (mounted) {
        HapticFeedback.mediumImpact();
        AppToast.showSuccess(
          context,
          'Status: Tiba di lokasi & mulai memeriksa kendaraan.',
        );
      }
    } catch (e) {
      if (mounted) {
        AppToast.showError(context, _cleanError(e));
      }
    }
  }

  Future<void> _completeOrder() async {
    try {
      await ref.read(mechanicDispatchProvider.notifier).completeOrder();
      if (mounted) {
        HapticFeedback.heavyImpact();
        SuccessDialog.show(
          context,
          title: 'Pekerjaan Selesai! 👏',
          message: 'Layanan servis darurat telah berhasil diselesaikan. Catatan telah masuk ke riwayat servis.',
          buttonLabel: 'Kembali',
        );
      }
    } catch (e) {
      if (mounted) {
        AppToast.showError(context, _cleanError(e));
      }
    }
  }

  Future<void> _callCustomer(String phone) async {
    if (ref.read(mechanicDispatchProvider).activeOrder?.isDemo == true) {
      AppToast.showInfo(
        context,
        'Panggilan telepon dinonaktifkan selama simulasi.',
      );
      return;
    }
    if (phone.trim().isEmpty) {
      if (mounted) {
        AppToast.showInfo(context, 'Nomor kontak pelanggan belum tersedia.');
      }
      return;
    }
    final uri = Uri.parse('tel:$phone');
    try {
      if (await launchUrl(uri)) return;
    } catch (_) {}
    if (mounted) {
      await Clipboard.setData(ClipboardData(text: phone));
      if (mounted) {
        AppToast.showSuccess(context, 'Nomor pelanggan disalin: $phone');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final dispatchState = ref.watch(mechanicDispatchProvider);
    final bool isOnline = _isLiveSupabase
        ? dispatchState.isAvailable
        : ref.watch(mechanicIsOnlineProvider);
    final order = dispatchState.activeOrder;
    final activeOrder = !isOnline && order?.status == RequestStatus.pending
        ? null
        : order;

    final displayName = user?.fullName ?? 'Mekanik Mitra MotoCare';

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        titleSpacing: 16,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              displayName,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              _isLiveSupabase
                  ? 'Mekanik Mitra'
                  : 'Demo mekanik • Data simulasi',
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            tooltip: 'Notifikasi',
            onPressed: () => context.push('/notifications'),
          ),
          IconButton(
            icon: const Icon(Icons.person_outline_rounded),
            tooltip: 'Profil Saya',
            onPressed: () => context.push('/profile'),
          ),
        ],
      ),
      body: AppBackground(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: () =>
                ref.read(mechanicDispatchProvider.notifier).fetchLiveOrders(),
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              children: <Widget>[
                // Banner Saklar Status Ketersediaan (Online / Siaga vs Offline)
                AnimatedEntrance(
                  index: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: isOnline
                          ? const Color(0xFFE8F7EE)
                          : const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isOnline ? AppColors.emerald : AppColors.border,
                        width: 1.2,
                      ),
                    ),
                    child: Row(
                      children: <Widget>[
                        LivePulsingDot(
                          color: isOnline ? AppColors.emerald : Colors.grey,
                          size: 12,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                isOnline ? 'Siaga' : 'Istirahat',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: isOnline
                                      ? AppColors.emerald
                                      : AppColors.textSecondary,
                                  letterSpacing: 0.2,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                isOnline
                                    ? 'Siap menerima panggilan baru.'
                                    : 'Panggilan baru dijeda.',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          key: const Key('mechanic_availability_switch'),
                          value: isOnline,
                          activeThumbColor: AppColors.emerald,
                          onChanged: (val) async {
                            HapticFeedback.lightImpact();
                            if (_isLiveSupabase) {
                              final ok = await ref
                                  .read(mechanicDispatchProvider.notifier)
                                  .toggleAvailability(val);
                              if (!ok && context.mounted) {
                                AppToast.showError(
                                  context,
                                  ref
                                          .read(mechanicDispatchProvider)
                                          .errorMessage ??
                                      'Gagal mengubah status ketersediaan.',
                                );
                              }
                            } else {
                              ref
                                      .read(mechanicIsOnlineProvider.notifier)
                                      .state =
                                  val;
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                if (_isLiveSupabase && !dispatchState.isVerified) ...<Widget>[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.warning),
                    ),
                    child: const Row(
                      children: <Widget>[
                        Icon(
                          Icons.verified_user_outlined,
                          color: AppColors.warning,
                          size: 20,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Akun mekanik Anda menunggu verifikasi Admin sebelum dapat menerima panggilan pelanggan.',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),

                // Kartu Ringkasan Kinerja Harian (3 Metrik)
                AnimatedEntrance(
                  index: 1,
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: _buildMetricCard(
                          title: 'Panggilan',
                          value:
                              activeOrder != null &&
                                  activeOrder.status != RequestStatus.completed
                              ? '1'
                              : '0',
                          icon: Icons.emergency_rounded,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildMetricCard(
                          title: 'Selesai',
                          value: '${dispatchState.completedCount}',
                          icon: Icons.verified_rounded,
                          color: AppColors.emerald,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildMetricCard(
                          title: 'Rating',
                          value: _isLiveSupabase
                              ? (dispatchState.ratingAvg > 0
                                    ? dispatchState.ratingAvg.toStringAsFixed(1)
                                    : 'Baru')
                              : 'Baru',
                          icon: Icons.star_rounded,
                          color: const Color(0xFFFFB800),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Bagian Panggilan Bantuan Darurat Masuk (Live Dispatching)
                Row(
                  children: <Widget>[
                    const Expanded(
                      child: Text(
                        'Panggilan servis',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    if (_isLiveSupabase)
                      TextButton.icon(
                        key: const Key('mechanic_refresh_orders_button'),
                        onPressed: () => ref
                            .read(mechanicDispatchProvider.notifier)
                            .fetchLiveOrders(),
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text(
                          'Segarkan',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),

                if (dispatchState.isLoading && activeOrder == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (activeOrder == null && !isOnline)
                  const EmptyState(
                    icon: Icons.pause_circle_outline,
                    title: 'Sedang istirahat',
                    message: 'Aktifkan Siaga untuk menerima panggilan.',
                  )
                else if (activeOrder == null)
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: EmptyState(
                      icon: Icons.wifi_tethering_rounded,
                      title: 'Belum Ada Panggilan Darurat',
                      message: _isLiveSupabase
                          ? (isOnline
                                ? 'Menunggu pesanan nyata dari pengendara di sekitar wilayah layanan.'
                                : 'Aktifkan status SIAGA di atas agar Anda muncul di antrean panggilan.')
                          : 'Mulai simulasi untuk mencoba alur servis dari awal.',
                      actionLabel: _isLiveSupabase
                          ? 'Segarkan Antrean'
                          : 'Simulasikan panggilan',
                      onAction: () {
                        if (_isLiveSupabase) {
                          ref
                              .read(mechanicDispatchProvider.notifier)
                              .fetchLiveOrders();
                        } else {
                          ref
                              .read(mechanicDispatchProvider.notifier)
                              .loadSampleOrder(nearCurrentLocation: true);
                        }
                      },
                    ),
                  )
                else
                  _buildActiveDispatchCard(activeOrder, dispatchState),

                const SizedBox(height: 24),

                // Riwayat Pengerjaan Servis Terbaru
                const Text(
                  'Riwayat servis',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),

                if (dispatchState.historyJobs.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const Text(
                      'Belum ada riwayat pengerjaan selesai untuk akun mekanik ini.',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  )
                else
                  ...dispatchState.historyJobs.map((job) {
                    final costVal = job.finalCost ?? job.estimatedCost ?? 0;
                    final costFmt = NumberFormat.currency(
                      locale: 'id_ID',
                      symbol: 'Rp ',
                      decimalDigits: 0,
                    ).format(costVal);
                    final dateText = DateFormat('dd/MM/yyyy, HH:mm')
                        .format((job.completedAt ?? job.createdAt).toLocal());
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _buildCompletedJobTile(
                        customerName: job.cityRegency.isNotEmpty
                            ? '${job.issueCategory} (${job.cityRegency})'
                            : job.issueCategory,
                        motor: job.motorcycleName ?? 'Sepeda Motor Pelanggan',
                        issue: job.cityRegency.isNotEmpty
                            ? 'Wilayah ${job.cityRegency}'
                            : 'Penanganan Darurat Selesai',
                        time: dateText,
                        cost: costVal > 0 ? costFmt : 'Selesai',
                        rating: job.finalCost == null && costVal > 0
                            ? 'Estimasi'
                            : 'Selesai',
                      ),
                    );
                  }),
                const SizedBox(height: AppTokens.tabContentBottomPadding),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.surfaceBright,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveDispatchCard(
    ServiceRequest order,
    MechanicDispatchState dispatchState,
  ) {
    final status = order.status;
    final bool showLiveRoute =
        status == RequestStatus.accepted ||
        status == RequestStatus.onTheWay ||
        status == RequestStatus.inProgress;
    final user = ref.watch(currentUserProvider);

    MechanicLocationUpdate? liveUpdate;
    if (showLiveRoute && order.latitude != null && order.longitude != null) {
      final liveStream = ref.watch(
        mechanicLiveLocationStreamProvider((
          requestId: order.id,
          destLat: order.latitude!,
          destLng: order.longitude!,
          mechanicId: dispatchState.mechanicId,
          mechanicName: user?.fullName ?? 'Posisi Anda',
          mechanicPhone: user?.phone,
          initialMechLat: dispatchState.mechanicLat,
          initialMechLng: dispatchState.mechanicLng,
        )),
      );
      liveUpdate = liveStream.valueOrNull;
    }

    AsyncValue<OsrmRouteData>? pendingRoutePreview;
    if (status == RequestStatus.pending &&
        dispatchState.mechanicLat != null &&
        dispatchState.mechanicLng != null &&
        order.latitude != null &&
        order.longitude != null) {
      pendingRoutePreview = ref.watch(
        osrmRoadPreviewProvider((
          startLat: dispatchState.mechanicLat!,
          startLng: dispatchState.mechanicLng!,
          destLat: order.latitude!,
          destLng: order.longitude!,
        )),
      );
    }

    String distanceLabelText;
    if (liveUpdate != null) {
      if (liveUpdate.isArrived) {
        distanceLabelText = 'Tiba di lokasi';
      } else if (liveUpdate.isLoadingRoute) {
        distanceLabelText = 'Menghitung rute...';
      } else if (liveUpdate.isRoadRouteAvailable) {
        distanceLabelText =
            'Rute: ${liveUpdate.distanceKm} km (~${liveUpdate.etaMinutes} mnt)';
      } else if (liveUpdate.straightLineDistanceKm != null) {
        distanceLabelText =
            'Garis lurus: ${liveUpdate.straightLineDistanceKm!.toStringAsFixed(1)} km';
      } else {
        distanceLabelText = 'Rute tidak tersedia';
      }
    } else if (pendingRoutePreview != null) {
      distanceLabelText = pendingRoutePreview.when(
        loading: () => 'Menghitung rute jalan...',
        error: (_, _) => 'Rute tidak tersedia',
        data: (route) {
          if (route.isOsrmRoadRoute && route.totalDistanceMeters > 0) {
            final km = (route.totalDistanceMeters / 1000).toStringAsFixed(1);
            final eta = (route.totalDurationSeconds / 60).ceil().clamp(1, 999);
            return 'Rute: $km km (~$eta mnt)';
          }
          final straightKm = LiveTrackingService.calculateDistanceKm(
            lat1: dispatchState.mechanicLat!,
            lon1: dispatchState.mechanicLng!,
            lat2: order.latitude!,
            lon2: order.longitude!,
          ).toStringAsFixed(1);
          return 'Garis lurus: $straightKm km';
        },
      );
    } else {
      distanceLabelText = 'GPS Menunggu';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceBright,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: status == RequestStatus.pending
              ? AppColors.warning
              : AppColors.primary,
          width: 1.5,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color:
                (status == RequestStatus.pending
                        ? AppColors.warning
                        : AppColors.primary)
                    .withValues(alpha: 0.12),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // Header Status Badge
          Row(
            children: <Widget>[
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: status.backgroundColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(status.icon, size: 14, color: status.textColor),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          status.label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: status.textColor,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                flex: 0,
                child: Text(
                  distanceLabelText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Detail Pengendara & Motor
          Row(
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.cream,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.two_wheeler_rounded,
                  color: AppColors.primary,
                  size: 26,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      order.motorcycleName ?? 'Sepeda Motor Pengguna',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Kendala: ${order.issueCategory}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Deskripsi Kerusakan
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '"${order.issueDescription}"',
              style: const TextStyle(
                fontSize: 12,
                fontStyle: FontStyle.italic,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Alamat Lokasi Kejadian
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Icon(
                Icons.location_on_rounded,
                color: AppColors.primary,
                size: 18,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      order.addressText,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (order.cityRegency.isNotEmpty)
                      Text(
                        order.cityRegency,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),

          // Patokan Lokasi jika tersedia
          if (order.landmark != null && order.landmark!.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Container(
              key: const Key('mechanic_order_landmark'),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.cream,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.peach),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Icon(
                    Icons.flag_rounded,
                    size: 13,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      'Patokan: ${order.landmark}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryText,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Pratinjau Peta:
          // - Sebelum diterima (pending): MiniMapPickerPreview statis area penjemputan
          // - Setelah diterima: Peta Navigasi Rute Real-Time ala Google Maps / Gojek / Grab
          if (order.latitude != null && order.longitude != null) ...<Widget>[
            const SizedBox(height: 12),
            if (!showLiveRoute)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: MiniMapPickerPreview(
                  latitude: order.latitude!,
                  longitude: order.longitude!,
                  address: order.addressText,
                  isWithinServiceArea: true,
                  height: 120,
                ),
              )
            else
              _buildEmbeddedRouteCard(
                order: order,
                update: liveUpdate,
                dispatchState: dispatchState,
              ),
          ],
          const SizedBox(height: 14),

          // Privasi Kontak Pengendara (Figma 07.02)
          if (status == RequestStatus.pending) ...<Widget>[
            Container(
              key: const Key('mechanic_privacy_notice'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: const Row(
                children: <Widget>[
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Kontak telepon dan rute navigasi akan terbuka setelah panggilan diterima demi privasi pengguna.',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textSecondary,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else ...<Widget>[
            // Tombol Kontak & Rute Google Maps (Hanya setelah order diterima)
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    key: const Key('call_customer_button'),
                    onPressed: () => _callCustomer(order.contactPhone),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                      side: const BorderSide(color: AppColors.border),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(Icons.phone_rounded, size: 16),
                        SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Hubungi Pengendara',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  key: const Key('open_mechanic_route_button'),
                  onPressed: () => launchGoogleMapsDirections(
                    context,
                    destLat: order.latitude,
                    destLng: order.longitude,
                    originLat:
                        liveUpdate?.latitude ?? dispatchState.mechanicLat,
                    originLng:
                        liveUpdate?.longitude ?? dispatchState.mechanicLng,
                    fallbackAddress: order.addressText,
                  ),
                  icon: const Icon(Icons.directions_rounded),
                  tooltip: 'Buka Rute di Google Maps',
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.cream,
                    foregroundColor: AppColors.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Kartu Berbagi Lokasi Real-Time (GPS) seperti Gojek / Grab
            if (status == RequestStatus.onTheWay ||
                status == RequestStatus.accepted) ...<Widget>[
              Container(
                key: const Key('mechanic_gps_broadcast_card'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F7EE),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.emerald, width: 1.2),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const LivePulsingDot(
                          color: AppColors.emerald,
                          size: 10,
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Berbagi Lokasi Real-Time (GPS)',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.emerald,
                            ),
                          ),
                        ),
                        Switch(
                          key: const Key('mechanic_gps_share_switch'),
                          value: _isSharingGps,
                          activeThumbColor: AppColors.emerald,
                          onChanged: (val) {
                            setState(() => _isSharingGps = val);
                            if (val) {
                              ref
                                  .read(liveTrackingServiceProvider)
                                  .startBroadcastingLocation(
                                    requestId: order.id,
                                    mechanicId: dispatchState.mechanicId,
                                  );
                              AppToast.showSuccess(
                                context,
                                'Berbagi lokasi GPS aktif. Pengendara dapat melacak rute Anda secara live.',
                              );
                            } else {
                              ref
                                  .read(liveTrackingServiceProvider)
                                  .stopBroadcastingLocation(order.id);
                              AppToast.showInfo(
                                context,
                                'Berbagi lokasi dinonaktifkan.',
                              );
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Posisi Anda dikirimkan secara berkala ke pengendara motor seperti aplikasi Gojek / Grab.',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
          ],
          const SizedBox(height: 6),

          // Tombol Alur Kerja Berdasarkan Status (Sequence Diagram UC-03)
          if (status == RequestStatus.pending) ...<Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: SecondaryButton(
                    label: 'Tolak',
                    height: 44,
                    onPressed: _handleReject,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: PrimaryButton(
                    label: 'Terima Panggilan',
                    icon: Icons.check_circle_rounded,
                    height: 44,
                    onPressed: _handleAccept,
                  ),
                ),
              ],
            ),
          ] else if (status == RequestStatus.accepted) ...<Widget>[
            PrimaryButton(
              label: 'Mulai Berangkat ke Lokasi (OTW)',
              icon: Icons.directions_bike_rounded,
              height: 44,
              onPressed: _advanceToOtw,
            ),
          ] else if (status == RequestStatus.onTheWay) ...<Widget>[
            PrimaryButton(
              label: 'Tiba di Lokasi & Tangani Kerusakan',
              icon: Icons.build_circle_rounded,
              height: 44,
              onPressed: _advanceToWork,
            ),
          ] else if (status == RequestStatus.inProgress) ...<Widget>[
            PrimaryButton(
              label: 'Tandai Pekerjaan Servis Selesai',
              icon: Icons.verified_rounded,
              height: 44,
              onPressed: _completeOrder,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEmbeddedRouteCard({
    required ServiceRequest order,
    required MechanicLocationUpdate? update,
    required MechanicDispatchState dispatchState,
  }) {
    final custLat = order.latitude ?? 5.1782;
    final custLng = order.longitude ?? 97.1390;
    final mechLat =
        update?.latitude ?? dispatchState.mechanicLat ?? (custLat + 0.0085);
    final mechLng =
        update?.longitude ?? dispatchState.mechanicLng ?? (custLng + 0.0075);
    final bool arrived =
        order.status == RequestStatus.inProgress ||
        (update?.isArrived ?? false);

    return Container(
      key: const Key('mechanic_embedded_live_route_card'),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary, width: 1.3),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Header Turn-by-Turn Mini Banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            color: const Color(0xFF0F4C3A),
            child: Row(
              children: <Widget>[
                Icon(
                  maneuverIconData(update?.nextManeuver ?? 'straight'),
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    arrived
                        ? 'Anda telah tiba di lokasi pelanggan'
                        : '${formatDistanceMeters(update?.nextStepDistanceMeters ?? 250)} • ${update?.currentInstruction ?? 'Menyiapkan rute jalan OSRM...'}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Peta Rute Live
          SizedBox(
            height: 215,
            child: MotocareLiveOsmMap(
              key: const Key('mechanic_embedded_osm_map'),
              userLat: custLat,
              userLng: custLng,
              mechLat: mechLat,
              mechLng: mechLng,
              heading: update?.heading ?? 45.0,
              isArrived: order.status == RequestStatus.inProgress,
              mechanicName: 'Posisi Anda',
              destinationLabel: 'Lokasi Pelanggan',
              isMechanicView: true,
              routeWaypoints: update?.routeWaypoints ?? const <List<double>>[],
              fullRouteWaypoints:
                  update?.fullRouteWaypoints ?? const <List<double>>[],
              followMechanic: true,
              showRecenterButton: true,
            ),
          ),
          // Footer ETA, Jarak & Tombol Navigasi Layar Penuh
          Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        arrived
                            ? 'Tiba di Lokasi'
                            : (update == null || update.isLoadingRoute)
                            ? 'Menghitung rute jalan...'
                            : update.isRoadRouteAvailable
                            ? '~${update.etaMinutes} Menit • ${update.distanceKm} km'
                            : 'Rute jalan tidak tersedia',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color:
                              (update != null &&
                                  !update.isRoadRouteAvailable &&
                                  !update.isLoadingRoute &&
                                  !arrived)
                              ? AppColors.error
                              : AppColors.primary,
                        ),
                      ),
                      Text(
                        arrived
                            ? 'Siap memeriksa kendaraan pelanggan'
                            : (update != null &&
                                  !update.isRoadRouteAvailable &&
                                  !update.isLoadingRoute)
                            ? (update.straightLineDistanceKm != null
                                  ? 'Garis lurus: ${update.straightLineDistanceKm!.toStringAsFixed(1)} km • Ketuk Muat Ulang'
                                  : 'Periksa koneksi internet Anda')
                            : 'Jarak & ETA sesuai rute jalan raya OSRM',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (update != null &&
                    !update.isRoadRouteAvailable &&
                    !update.isLoadingRoute &&
                    !arrived)
                  IconButton(
                    tooltip: 'Muat ulang rute jalan',
                    onPressed: () => ref
                        .read(liveTrackingServiceProvider)
                        .retryRoute(order.id),
                    icon: const Icon(
                      Icons.refresh_rounded,
                      color: AppColors.primary,
                    ),
                  ),
                const SizedBox(width: 8),
                ElevatedButton(
                  key: const Key('mechanic_open_full_navigation_button'),
                  onPressed: () => context.push('/mechanic/navigate'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1A73E8),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(Icons.navigation_rounded, size: 16),
                      SizedBox(width: 5),
                      Text(
                        'Navigasi',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompletedJobTile({
    required String customerName,
    required String motor,
    required String issue,
    required String time,
    required String cost,
    required String rating,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Expanded(
                child: Text(
                  customerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                cost,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '$motor • $issue',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Expanded(
                child: Text(
                  time,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                rating,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
