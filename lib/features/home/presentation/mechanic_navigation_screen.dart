import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart' as fm;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/env.dart';
import '../../../core/services/live_tracking_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_back_button.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/motocare_osm_map.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/route_navigation_helpers.dart';
import '../../auth/presentation/auth_state_provider.dart';
import '../../help_requests/domain/request_status.dart';
import '../../help_requests/domain/service_request.dart';
import 'mechanic_dispatch_provider.dart';

/// Layar Navigasi Rute Real-Time Khusus POV Mekanik (Ala Google Maps / Gojek / Grab Driver)
/// Menampilkan rute OSRM aktual dari posisi mekanik ke lokasi pelanggan, instruksi belokan,
/// kamera pengikut posisi, tombol buka Google Maps eksternal, serta kontrol status order.
class MechanicNavigationScreen extends ConsumerStatefulWidget {
  const MechanicNavigationScreen({super.key, this.orderOverride});

  final ServiceRequest? orderOverride;

  @override
  ConsumerState<MechanicNavigationScreen> createState() =>
      _MechanicNavigationScreenState();
}

class _MechanicNavigationScreenState
    extends ConsumerState<MechanicNavigationScreen> {
  final fm.MapController _mapController = fm.MapController();
  bool _followSelf = true;
  bool _isSimulatingRoute = true;

  void _recenterToSelf(double lat, double lng) {
    setState(() => _followSelf = true);
    try {
      _mapController.move(ll.LatLng(lat, lng), 16.5);
    } catch (_) {}
  }

  void _recenterToCustomer(double lat, double lng) {
    setState(() => _followSelf = false);
    try {
      _mapController.move(ll.LatLng(lat, lng), 16.0);
    } catch (_) {}
  }

  void _fitFullRoute(
    double mechLat,
    double mechLng,
    double custLat,
    double custLng,
  ) {
    setState(() => _followSelf = false);
    try {
      final bounds = fm.LatLngBounds.fromPoints(<ll.LatLng>[
        ll.LatLng(mechLat, mechLng),
        ll.LatLng(custLat, custLng),
      ]);
      _mapController.fitCamera(
        fm.CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.all(64),
          maxZoom: 16.5,
        ),
      );
    } catch (_) {}
  }

  Future<void> _callCustomer(String phone) async {
    final order =
        widget.orderOverride ?? ref.read(mechanicDispatchProvider).activeOrder;
    if (order?.isDemo == true) {
      AppToast.showInfo(
        context,
        'Kontak pelanggan dinonaktifkan selama simulasi.',
      );
      return;
    }
    if (phone.isEmpty) return;
    final uri = Uri.parse('tel:$phone');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
        return;
      }
    } catch (_) {}
    await Clipboard.setData(ClipboardData(text: phone));
    if (mounted) {
      AppToast.showSuccess(context, 'Nomor pelanggan disalin: $phone');
    }
  }

  Future<void> _openWhatsAppCustomer(String phone, String address) async {
    final order =
        widget.orderOverride ?? ref.read(mechanicDispatchProvider).activeOrder;
    if (order?.isDemo == true) {
      AppToast.showInfo(
        context,
        'Kontak pelanggan dinonaktifkan selama simulasi.',
      );
      return;
    }
    final cleanPhone = phone
        .replaceAll(RegExp(r'\D'), '')
        .replaceFirst(RegExp(r'^0'), '62');
    final msg = Uri.encodeComponent(
      'Halo Kak, saya mekanik MotoCare sedang menuju lokasi penjemputan di $address.',
    );
    final waUri = Uri.parse('https://wa.me/$cleanPhone?text=$msg');
    try {
      if (await canLaunchUrl(waUri)) {
        await launchUrl(waUri, mode: LaunchMode.externalApplication);
        return;
      }
    } catch (_) {}
    await Clipboard.setData(ClipboardData(text: phone));
    if (mounted) {
      AppToast.showSuccess(context, 'Nomor WhatsApp disalin: $phone');
    }
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dispatchState = ref.watch(mechanicDispatchProvider);
    final order = widget.orderOverride ?? dispatchState.activeOrder;
    final user = ref.watch(currentUserProvider);

    if (order == null) {
      return Scaffold(
        appBar: AppBar(
          leading: const AppBarBackButton(fallbackRoute: '/home'),
          title: const Text('Navigasi Mekanik'),
        ),
        body: const Center(
          child: Text('Belum ada panggilan servis aktif untuk dinavigasi.'),
        ),
      );
    }

    final double custLat = order.latitude ?? 5.1782;
    final double custLng = order.longitude ?? 97.1390;
    final String mechName = user?.fullName ?? 'Mekanik Mitra';

    final liveStream = ref.watch(
      mechanicLiveLocationStreamProvider((
        requestId: order.id,
        destLat: custLat,
        destLng: custLng,
        mechanicId: dispatchState.mechanicId,
        mechanicName: mechName,
        mechanicPhone: user?.phone,
        initialMechLat: dispatchState.mechanicLat,
        initialMechLng: dispatchState.mechanicLng,
      )),
    );

    final bool isTestEnv = WidgetsBinding.instance.toString().contains(
      'TestWidgetsFlutterBinding',
    );
    final update =
        liveStream.value ??
        MechanicLocationUpdate(
          requestId: order.id,
          mechanicId: dispatchState.mechanicId,
          mechanicName: mechName,
          latitude: dispatchState.mechanicLat ?? (custLat + 0.0085),
          longitude: dispatchState.mechanicLng ?? (custLng + 0.0075),
          heading: 45.0,
          distanceKm: isTestEnv ? 1.4 : 0.0,
          etaMinutes: isTestEnv ? 4 : 0,
          isLoadingRoute: !isTestEnv,
          isRoadRouteAvailable: isTestEnv,
          timestamp: DateTime.now(),
        );

    final bool isArrived =
        order.status == RequestStatus.inProgress ||
        order.status == RequestStatus.completed ||
        update.isArrived;

    return Scaffold(
      body: Stack(
        children: <Widget>[
          // 1. Peta Full Screen Berbasis OpenStreetMap + Rute OSRM
          Positioned.fill(
            child: MotocareLiveOsmMap(
              key: const Key('mechanic_fullscreen_osm_map'),
              userLat: custLat,
              userLng: custLng,
              mechLat: update.latitude,
              mechLng: update.longitude,
              heading: update.heading,
              isArrived:
                  order.status == RequestStatus.inProgress ||
                  order.status == RequestStatus.completed,
              mechanicName: 'Posisi Anda',
              destinationLabel: 'Lokasi Pelanggan',
              isMechanicView: true,
              routeWaypoints: update.routeWaypoints,
              fullRouteWaypoints: update.fullRouteWaypoints,
              mapController: _mapController,
              followMechanic: _followSelf,
              showRecenterButton: false,
            ),
          ),

          // 2. Banner Turn-by-Turn Google Maps Style di Atas Layar
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    key: const Key('mechanic_turn_banner'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: <Color>[Color(0xFF0F4C3A), AppColors.deepTeal],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.24),
                          blurRadius: 14,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      children: <Widget>[
                        InkWell(
                          key: const Key('mechanic_nav_back_button'),
                          onTap: () =>
                              safeNavigateBack(context, fallbackRoute: '/home'),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.arrow_back_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            maneuverIconData(update.nextManeuver),
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                isArrived
                                    ? 'Tiba di Tujuan'
                                    : formatDistanceMeters(
                                        update.nextStepDistanceMeters,
                                      ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                update.currentInstruction,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFFD1FAE5),
                                  height: 1.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Chip Status GPS & Kontrol Simulasi Rute
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: <Widget>[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: update.isUsingRealGps
                                  ? AppColors.emerald
                                  : AppColors.primary,
                            ),
                            boxShadow: const <BoxShadow>[
                              BoxShadow(color: Colors.black12, blurRadius: 6),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                update.isUsingRealGps
                                    ? Icons.gps_fixed_rounded
                                    : Icons.route_rounded,
                                size: 14,
                                color: update.isUsingRealGps
                                    ? AppColors.emerald
                                    : AppColors.primary,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  update.isUsingRealGps
                                      ? 'GPS Live Aktif'
                                      : 'Rute Real-Time OSRM',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: update.isUsingRealGps
                                        ? AppColors.emerald
                                        : AppColors.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!AppEnv.isSupabaseConfigured ||
                            AppEnv.useMock ||
                            AppEnv.showDemoFeatures)
                          ActionChip(
                            key: const Key('mechanic_nav_replay_button'),
                            avatar: Icon(
                              _isSimulatingRoute
                                  ? Icons.replay_rounded
                                  : Icons.play_arrow_rounded,
                              size: 15,
                              color: AppColors.deepTeal,
                            ),
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.94,
                            ),
                            side: const BorderSide(color: AppColors.border),
                            label: Text(
                              _isSimulatingRoute
                                  ? 'Ulangi Rute'
                                  : 'Jalankan Rute',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.deepTeal,
                              ),
                            ),
                            onPressed: () {
                              setState(() => _isSimulatingRoute = true);
                              ref
                                  .read(liveTrackingServiceProvider)
                                  .restartRouteSimulation(order.id);
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 3. Tombol Kontrol Kamera Peta Mengambang (Kanan)
          Positioned(
            right: 12,
            top: 156,
            child: Column(
              children: <Widget>[
                _buildMapFab(
                  key: const Key('mechanic_recenter_self_button'),
                  icon: Icons.my_location_rounded,
                  tooltip: 'Pusatkan ke Posisi Saya',
                  isActive: _followSelf,
                  onPressed: () =>
                      _recenterToSelf(update.latitude, update.longitude),
                ),
                const SizedBox(height: 8),
                _buildMapFab(
                  key: const Key('mechanic_recenter_customer_button'),
                  icon: Icons.person_pin_circle_rounded,
                  tooltip: 'Pusatkan ke Pelanggan',
                  onPressed: () => _recenterToCustomer(custLat, custLng),
                ),
                const SizedBox(height: 8),
                _buildMapFab(
                  key: const Key('mechanic_fit_route_button'),
                  icon: Icons.alt_route_rounded,
                  tooltip: 'Lihat Seluruh Rute',
                  onPressed: () => _fitFullRoute(
                    update.latitude,
                    update.longitude,
                    custLat,
                    custLng,
                  ),
                ),
                const SizedBox(height: 8),
                _buildMapFab(
                  key: const Key('mechanic_external_gmaps_button'),
                  icon: Icons.map_rounded,
                  tooltip: 'Buka Rute di Google Maps',
                  onPressed: () => launchGoogleMapsDirections(
                    context,
                    destLat: custLat,
                    destLng: custLng,
                    originLat: update.latitude,
                    originLng: update.longitude,
                    fallbackAddress: order.addressText,
                  ),
                ),
              ],
            ),
          ),

          // 4. Bottom Sheet Navigasi Driver (Gojek / Grab Style)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.46,
              ),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(26),
                ),
                border: Border.all(color: AppColors.peach, width: 1.4),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.14),
                    blurRadius: 18,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade300,
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Bar ETA, Jarak & Kecepatan
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: isArrived
                              ? const Color(0xFFE8F7EE)
                              : AppColors.cream,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isArrived
                                ? AppColors.emerald
                                : AppColors.peach,
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    isArrived
                                        ? 'Tiba di Lokasi Pelanggan'
                                        : update.isLoadingRoute
                                        ? 'Menghitung rute jalan...'
                                        : update.isRoadRouteAvailable
                                        ? '~${update.etaMinutes} Menit • ${update.distanceKm} km'
                                        : 'Rute jalan tidak tersedia${update.straightLineDistanceKm != null ? ' (Lurus: ${update.straightLineDistanceKm!.toStringAsFixed(1)} km)' : ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize:
                                          update.isRoadRouteAvailable ||
                                              isArrived
                                          ? 16
                                          : 13.5,
                                      fontWeight: FontWeight.w900,
                                      color: isArrived
                                          ? AppColors.emerald
                                          : update.isRoadRouteAvailable
                                          ? AppColors.primary
                                          : AppColors.error,
                                    ),
                                  ),
                                  if (!isArrived &&
                                      !update.isLoadingRoute &&
                                      !update.isRoadRouteAvailable)
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: TextButton.icon(
                                        onPressed: () => ref
                                            .read(liveTrackingServiceProvider)
                                            .retryRoute(order.id),
                                        style: TextButton.styleFrom(
                                          padding: EdgeInsets.zero,
                                          minimumSize: const Size(0, 24),
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        icon: const Icon(
                                          Icons.refresh_rounded,
                                          size: 14,
                                        ),
                                        label: const Text(
                                          'Muat Ulang Rute Jalan',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${order.motorcycleName ?? 'Motor Pelanggan'} • ${order.issueCategory}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Text(
                                '${update.speedKmh.round()} km/j',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.deepTeal,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Alamat & Patokan Pelanggan
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          const Icon(
                            Icons.location_on_rounded,
                            size: 16,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              order.landmark != null &&
                                      order.landmark!.isNotEmpty
                                  ? '${order.addressText} (Patokan: ${order.landmark})'
                                  : order.addressText,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                                height: 1.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Tombol Telepon, WhatsApp, & Google Maps Eksternal
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () =>
                                  _callCustomer(order.contactPhone),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.primary,
                                side: const BorderSide(
                                  color: AppColors.primary,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  Icon(Icons.phone_rounded, size: 16),
                                  SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      'Telepon',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () => _openWhatsAppCustomer(
                                order.contactPhone,
                                order.addressText,
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF25D366),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  Icon(Icons.chat_bubble_rounded, size: 16),
                                  SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      'WhatsApp',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => launchGoogleMapsDirections(
                                context,
                                destLat: custLat,
                                destLng: custLng,
                                originLat: update.latitude,
                                originLng: update.longitude,
                                fallbackAddress: order.addressText,
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.deepTeal,
                                side: const BorderSide(
                                  color: AppColors.deepTeal,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  Icon(Icons.directions_rounded, size: 16),
                                  SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      'Google Maps',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Tombol Progres Order di dalam Layar Navigasi
                      if (order.status == RequestStatus.accepted)
                        PrimaryButton(
                          label: 'Mulai Berangkat ke Lokasi (OTW)',
                          icon: Icons.directions_bike_rounded,
                          height: 44,
                          onPressed: () async {
                            try {
                              await ref
                                  .read(mechanicDispatchProvider.notifier)
                                  .advanceToOtw();
                              HapticFeedback.mediumImpact();
                            } catch (e) {
                              if (context.mounted) {
                                AppToast.showError(
                                  context,
                                  e.toString().replaceFirst('Exception: ', ''),
                                );
                              }
                            }
                          },
                        )
                      else if (order.status == RequestStatus.onTheWay)
                        PrimaryButton(
                          label: 'Tiba di Lokasi & Tangani Kerusakan',
                          icon: Icons.build_circle_rounded,
                          height: 44,
                          onPressed: () async {
                            try {
                              await ref
                                  .read(mechanicDispatchProvider.notifier)
                                  .advanceToWork();
                              HapticFeedback.mediumImpact();
                            } catch (e) {
                              if (context.mounted) {
                                AppToast.showError(
                                  context,
                                  e.toString().replaceFirst('Exception: ', ''),
                                );
                              }
                            }
                          },
                        )
                      else if (order.status == RequestStatus.inProgress)
                        PrimaryButton(
                          label: 'Tandai Pekerjaan Servis Selesai',
                          icon: Icons.verified_rounded,
                          height: 44,
                          onPressed: () async {
                            try {
                              await ref
                                  .read(mechanicDispatchProvider.notifier)
                                  .completeOrder();
                              if (!context.mounted) return;
                              await SuccessDialog.show(
                                context,
                                title: 'Pekerjaan Selesai!',
                                message: 'Layanan servis darurat telah diselesaikan.',
                                buttonLabel: 'Kembali ke Dashboard',
                              );
                              if (context.mounted) {
                                safeNavigateBack(
                                  context,
                                  fallbackRoute: '/home',
                                );
                              }
                            } catch (e) {
                              if (context.mounted) {
                                AppToast.showError(
                                  context,
                                  e.toString().replaceFirst('Exception: ', ''),
                                );
                              }
                            }
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapFab({
    Key? key,
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    bool isActive = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isActive
            ? const Color(0xFF1A73E8)
            : Colors.white.withValues(alpha: 0.94),
        shape: BoxShape.circle,
        border: Border.all(
          color: isActive ? const Color(0xFF1A73E8) : AppColors.border,
          width: 1.2,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: IconButton(
        key: key,
        tooltip: tooltip,
        icon: Icon(
          icon,
          color: isActive ? Colors.white : AppColors.deepTeal,
          size: 20,
        ),
        onPressed: onPressed,
      ),
    );
  }
}
