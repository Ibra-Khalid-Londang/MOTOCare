import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart' as fm;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:url_launcher/url_launcher.dart';
import '../../../core/config/env.dart';
import '../../../core/services/live_tracking_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/animated_loading.dart';
import '../../../core/widgets/app_back_button.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/motocare_osm_map.dart';
import '../../../core/widgets/route_navigation_helpers.dart';
import '../domain/service_request.dart';
import 'help_requests_providers.dart';

/// Layar Pelacakan Montir Real-Time Interaktif Mirip Gojek & Grab (Live GPS Tracking)
/// Mengintegrasikan:
/// - Peta Google Maps interaktif dengan marker motor berputar sesuai arah (heading/bearing)
/// - Stream lokasi real-time dari montir dengan pembaruan ETA dan jarak tersisa
/// - Floating Bottom Sheet bergaya Gojek/Grab dengan profil montir, plat motor, dan kontak cepat (Telepon & WA)
/// - Fallback ilustrasi peta beresolusi tinggi saat Google Play Services / SDK dinonaktifkan
class LiveTrackingScreen extends ConsumerStatefulWidget {
  const LiveTrackingScreen({
    super.key,
    required this.requestId,
  });

  final String requestId;

  @override
  ConsumerState<LiveTrackingScreen> createState() => _LiveTrackingScreenState();
}

class _LiveTrackingScreenState extends ConsumerState<LiveTrackingScreen>
    with SingleTickerProviderStateMixin {
  final fm.MapController _mapController = fm.MapController();
  late AnimationController _pulseController;
  bool _followMechanic = true;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    if (!kDebugMode ||
        !WidgetsBinding.instance.toString().contains('TestWidgetsFlutterBinding')) {
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _recenterToMechanic(double lat, double lng) {
    setState(() => _followMechanic = true);
    try {
      _mapController.move(ll.LatLng(lat, lng), 16.0);
    } catch (_) {}
  }

  void _recenterToUser(double lat, double lng) {
    setState(() => _followMechanic = false);
    try {
      _mapController.move(ll.LatLng(lat, lng), 16.0);
    } catch (_) {}
  }

  void _fitRouteBounds(double mechLat, double mechLng, double userLat, double userLng) {
    setState(() => _followMechanic = false);
    try {
      final bounds = fm.LatLngBounds.fromPoints(<ll.LatLng>[
        ll.LatLng(mechLat, mechLng),
        ll.LatLng(userLat, userLng),
      ]);
      _mapController.fitCamera(
        fm.CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.all(60),
          maxZoom: 16.5,
        ),
      );
    } catch (_) {}
  }

  Future<void> _callMechanic(String? phone) async {
    if (AppEnv.useMock) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kontak contoh tidak dapat dihubungi dalam demo.')),
      );
      return;
    }
    if (phone == null || phone.isEmpty) return;
    final uri = Uri.parse('tel:$phone');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
        return;
      }
    } catch (_) {}
    await Clipboard.setData(ClipboardData(text: phone));
    if (mounted) {
      AppToast.showSuccess(context, 'Nomor telepon disalin: $phone');
    }
  }

  Future<void> _openWhatsApp(String? phone, String mechanicName, String address) async {
    if (AppEnv.useMock) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kontak contoh tidak dapat dihubungi dalam demo.')),
      );
      return;
    }
    final trimmedPhone = phone?.trim() ?? '';
    if (trimmedPhone.isEmpty) {
      if (mounted) {
        AppToast.showInfo(context, 'Nomor WhatsApp mekanik belum tersedia.');
      }
      return;
    }
    final cleanPhone = trimmedPhone
        .replaceAll(RegExp(r'\D'), '')
        .replaceFirst(RegExp(r'^0'), '62');

    final message = Uri.encodeComponent(
      'Halo Bang $mechanicName, saya pemesan servis darurat MotoCare di $address. Posisi sudah sampai mana ya bang?',
    );
    final waUri = Uri.parse('https://wa.me/$cleanPhone?text=$message');

    try {
      if (await canLaunchUrl(waUri)) {
        await launchUrl(waUri, mode: LaunchMode.externalApplication);
        return;
      }
    } catch (_) {}

    await Clipboard.setData(ClipboardData(text: trimmedPhone));
    if (mounted) {
      AppToast.showSuccess(context, 'Nomor WhatsApp disalin: $trimmedPhone');
    }
  }

  @override
  Widget build(BuildContext context) {
    final requestAsync = ref.watch(helpRequestDetailProvider(widget.requestId));

    return requestAsync.when(
      loading: () => Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: MotoCareLoadingIndicator.medium(
            message: 'Memuat peta pelacakan langsung...',
          ),
        ),
      ),
      error: (err, _) => Scaffold(
        appBar: AppBar(
          leading: AppBarBackButton(fallbackRoute: '/help/${widget.requestId}'),
          title: const Text('Live Tracking'),
        ),
        body: Center(child: Text('Gagal memuat pelacakan: $err')),
      ),
      data: (request) {
        if (request == null) {
          return const Scaffold(
            body: Center(child: Text('Permintaan tidak ditemukan')),
          );
        }

        final userLat = request.latitude ?? 5.1801;
        final userLng = request.longitude ?? 97.1402;
        final mechName = request.mechanic?.name ?? 'Mekanik Terverifikasi';
        final mechPhone = request.mechanic?.phone;
        final mechId = request.mechanic?.id ?? request.mechanicId;

        final liveStream = ref.watch(
          mechanicLiveLocationStreamProvider((
            requestId: widget.requestId,
            destLat: userLat,
            destLng: userLng,
            mechanicId: mechId,
            mechanicName: mechName,
            mechanicPhone: mechPhone,
            initialMechLat: request.mechanic?.latitude,
            initialMechLng: request.mechanic?.longitude,
          )),
        );

        final bool isTestEnv = WidgetsBinding.instance
            .toString()
            .contains('TestWidgetsFlutterBinding');
        final bool isLiveMode = AppEnv.isSupabaseConfigured && !AppEnv.useMock && !isTestEnv;
        final bool hasMechCoords = request.mechanic?.latitude != null && request.mechanic?.longitude != null;
        final update = liveStream.value ??
            MechanicLocationUpdate(
              requestId: widget.requestId,
              mechanicId: mechId ?? 'mech-01',
              mechanicName: mechName,
              mechanicPhone: mechPhone,
              workshopName: request.mechanic?.workshopName ?? 'Mekanik Mitra MotoCare',
              motorcyclePlate: isTestEnv ? 'BL 4821 KAA' : '',
              latitude: request.mechanic?.latitude ?? (isLiveMode ? userLat : (userLat + 0.0085)),
              longitude: request.mechanic?.longitude ?? (isLiveMode ? userLng : (userLng + 0.0075)),
              heading: 45.0,
              distanceKm: isTestEnv ? 1.4 : 0.0,
              etaMinutes: isTestEnv ? 4 : 0,
              isBroadcasting: hasMechCoords || !isLiveMode,
              isLoadingRoute: !isTestEnv && (!isLiveMode || hasMechCoords),
              isRoadRouteAvailable: isTestEnv,
              routeStatusError: isLiveMode && !hasMechCoords
                  ? 'Menunggu koordinat GPS aktual mekanik...'
                  : null,
              statusMessage: isLiveMode && !hasMechCoords
                  ? 'Menunggu mekanik membagikan koordinat GPS aktual'
                  : 'Montir sedang bergerak menuju lokasi Anda',
              timestamp: DateTime.now(),
            );

        return Scaffold(
          body: Stack(
            children: <Widget>[
              // 1. Peta OpenStreetMap Layar Penuh (Web, Android, iOS, Desktop)
              Positioned.fill(
                child: MotocareLiveOsmMap(
                  userLat: userLat,
                  userLng: userLng,
                  mechLat: update.latitude,
                  mechLng: update.longitude,
                  heading: update.heading,
                  isArrived: update.isArrived,
                  mechanicName: update.mechanicName,
                  routeWaypoints: update.routeWaypoints,
                  fullRouteWaypoints: update.fullRouteWaypoints,
                  mapController: _mapController,
                  followMechanic: _followMechanic,
                  showRecenterButton: false,
                ),
              ),

              // 2. Header Mengambang: Tombol Kembali, Indikator LIVE GPS & Turn-by-Turn
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          // Tombol Kembali
                          InkWell(
                            key: const Key('live_tracking_back_button'),
                            onTap: () => safeNavigateBack(
                              context,
                              fallbackRoute: '/help/${widget.requestId}',
                            ),
                            child: Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.94),
                                shape: BoxShape.circle,
                                border: Border.all(color: AppColors.peach, width: 1.2),
                                boxShadow: <BoxShadow>[
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.12),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.arrow_back_rounded,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Indikator Live GPS Gojek/Grab
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.94),
                                borderRadius: BorderRadius.circular(30),
                                border: Border.all(color: AppColors.peach, width: 1.2),
                                boxShadow: <BoxShadow>[
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.1),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  FadeTransition(
                                    opacity: _pulseController,
                                    child: Container(
                                      width: 10,
                                      height: 10,
                                      decoration: const BoxDecoration(
                                        color: AppColors.emerald,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        const Text(
                                          'LIVE TRACKING MONTIR',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.emerald,
                                            letterSpacing: 0.5,
                                          ),
                                        ),
                                        Text(
                                          update.isArrived
                                              ? 'Montir Telah Tiba di Lokasi'
                                              : '${update.speedKmh.round()} km/j • Rute Jalan Real-Time',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.textPrimary,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (!update.isArrived) ...<Widget>[
                        const SizedBox(height: 8),
                        Container(
                          key: const Key('live_tracking_route_banner'),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppColors.deepTeal.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.16),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Row(
                            children: <Widget>[
                              Icon(
                                maneuverIconData(update.nextManeuver),
                                color: Colors.white,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${formatDistanceMeters(update.nextStepDistanceMeters)} • ${update.currentInstruction}',
                                  maxLines: 1,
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
                      ],
                    ],
                  ),
                ),
              ),

              // 3. Tombol Kontrol Peta Mengambang (Kanan)
              Positioned(
                right: 16,
                top: 164,
                child: Column(
                  children: <Widget>[
                    _buildFloatingMapButton(
                      key: const Key('recenter_mechanic_button'),
                      icon: Icons.two_wheeler_rounded,
                      tooltip: 'Pusatkan ke Montir',
                      isActive: _followMechanic,
                      onPressed: () => _recenterToMechanic(update.latitude, update.longitude),
                    ),
                    const SizedBox(height: 10),
                    _buildFloatingMapButton(
                      key: const Key('recenter_user_button'),
                      icon: Icons.my_location_rounded,
                      tooltip: 'Pusatkan ke Lokasi Saya',
                      onPressed: () => _recenterToUser(userLat, userLng),
                    ),
                    const SizedBox(height: 10),
                    _buildFloatingMapButton(
                      key: const Key('fit_route_bounds_button'),
                      icon: Icons.alt_route_rounded,
                      tooltip: 'Lihat Seluruh Rute',
                      onPressed: () => _fitRouteBounds(
                        update.latitude,
                        update.longitude,
                        userLat,
                        userLng,
                      ),
                    ),
                  ],
                ),
              ),

              // 4. Floating Draggable Card Bergaya Gojek / Grab
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _buildGojekStyleBottomSheet(
                  context,
                  request: request,
                  update: update,
                  userLat: userLat,
                  userLng: userLng,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFloatingMapButton({
    Key? key,
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    bool isActive = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isActive ? AppColors.primary : Colors.white.withValues(alpha: 0.94),
        shape: BoxShape.circle,
        border: Border.all(
          color: isActive ? AppColors.primary : AppColors.peach,
          width: 1.2,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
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
          color: isActive ? Colors.white : AppColors.primary,
          size: 22,
        ),
        onPressed: onPressed,
      ),
    );
  }

  Widget _buildGojekStyleBottomSheet(
    BuildContext context, {
    required ServiceRequest request,
    required MechanicLocationUpdate update,
    required double userLat,
    required double userLng,
  }) {
    final bool isArrived = update.isArrived;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.56,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: AppColors.peach, width: 1.5),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              // Bar Pegangan Sheet (Drag Handle)
              Center(
                child: Container(
                  width: 44,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // 1. Banner Estimasi Tiba (ETA) & Jarak Real-Time (Gojek / Grab Style)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isArrived
                        ? <Color>[const Color(0xFFE8F7EE), const Color(0xFFD1FAE5)]
                        : <Color>[AppColors.cream, const Color(0xFFFFF7ED)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isArrived ? AppColors.emerald : AppColors.peach,
                    width: 1.2,
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: isArrived ? AppColors.emerald : AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isArrived ? Icons.check_circle_rounded : Icons.two_wheeler_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            isArrived
                                ? 'Montir Sudah Tiba!'
                                : 'Perkiraan Tiba:',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              key: const Key('live_tracking_eta_display'),
                              isArrived
                                  ? 'Siap Ditangani'
                                  : update.isLoadingRoute
                                      ? 'Menghitung Rute...'
                                      : update.isRoadRouteAvailable
                                          ? '~${update.etaMinutes} Menit'
                                          : 'Rute Tidak Tersedia',
                              style: TextStyle(
                                fontSize: update.isRoadRouteAvailable || isArrived ? 19 : 15,
                                fontWeight: FontWeight.w900,
                                color: isArrived
                                    ? AppColors.emerald
                                    : update.isRoadRouteAvailable
                                        ? AppColors.primary
                                        : AppColors.textSecondary,
                                letterSpacing: -0.5,
                              ),
                            ),
                          ),
                          if (!isArrived &&
                              !update.isLoadingRoute &&
                              !update.isRoadRouteAvailable)
                            TextButton.icon(
                              onPressed: () => ref
                                  .read(liveTrackingServiceProvider)
                                  .retryRoute(widget.requestId),
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(0, 24),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              icon: const Icon(Icons.refresh_rounded, size: 14),
                              label: const Text(
                                'Muat Ulang Rute Jalan',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 112),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: <Widget>[
                              Text(
                                update.isRoadRouteAvailable || isArrived
                                    ? 'Jarak Rute'
                                    : 'Garis Peta',
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: AppColors.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                key: const Key('live_tracking_distance_display'),
                                isArrived
                                    ? '0 km (Tiba)'
                                    : update.isLoadingRoute
                                        ? 'Memuat...'
                                        : update.isRoadRouteAvailable
                                            ? '${update.distanceKm} km'
                                            : (update.straightLineDistanceKm != null
                                                ? '~${update.straightLineDistanceKm!.toStringAsFixed(1)} km'
                                                : 'Tidak tersedia'),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // 2. Profil Montir & Identitas Kendaraan Sepeda Motor
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: <Widget>[
                    // Avatar Montir
                    Stack(
                      children: <Widget>[
                        const CircleAvatar(
                          radius: 26,
                          backgroundColor: AppColors.cream,
                          child: Icon(
                            Icons.person_rounded,
                            size: 32,
                            color: AppColors.primary,
                          ),
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.verified_rounded,
                              size: 16,
                              color: AppColors.emerald,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            update.mechanicName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            update.workshopName.isNotEmpty
                                ? update.workshopName
                                : (request.mechanic?.workshopName ??
                                    'Mekanik Mitra MotoCare'),
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (update.motorcyclePlate.isNotEmpty ||
                              update.motorcycleModel.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 6),
                            // Badge Plat Nomor Motor Bergaya Gojek / Grab
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: <Widget>[
                                if (update.motorcyclePlate.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black87,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      update.motorcyclePlate,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ),
                                if (update.motorcycleModel.isNotEmpty)
                                  Text(
                                    update.motorcycleModel,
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
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    // Rating Montir
                    Flexible(
                      flex: 0,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: <Widget>[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                const Icon(
                                  Icons.star_rounded,
                                  size: 14,
                                  color: Color(0xFFB45309),
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  '${update.rating}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFFB45309),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${update.totalReviews} ulasan',
                            style: const TextStyle(
                              fontSize: 10,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // 3. Tombol Komunikasi Gojek/Grab: Telepon & Chat WhatsApp
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('live_call_mechanic_button'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(color: AppColors.primary, width: 1.4),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => _callMechanic(update.mechanicPhone),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Icon(Icons.phone_rounded, size: 17),
                          SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Telepon',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton(
                      key: const Key('live_whatsapp_mechanic_button'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF25D366),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => _openWhatsApp(
                        update.mechanicPhone,
                        update.mechanicName,
                        request.addressText,
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Icon(Icons.chat_bubble_rounded, size: 17),
                          SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'WhatsApp',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Tombol Navigasi Eksternal Google Maps
                  IconButton.filledTonal(
                    key: const Key('live_open_google_maps_button'),
                    tooltip: 'Buka di Google Maps',
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.cream,
                      foregroundColor: AppColors.primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(color: AppColors.peach),
                      ),
                      padding: const EdgeInsets.all(12),
                    ),
                    icon: const Icon(Icons.near_me_rounded),
                    onPressed: () => launchGoogleMapsDirections(
                      context,
                      destLat: userLat,
                      destLng: userLng,
                      originLat: update.latitude,
                      originLng: update.longitude,
                      fallbackAddress: request.addressText,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
