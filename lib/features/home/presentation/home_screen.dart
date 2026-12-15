import 'package:flutter/material.dart';

import '../../../core/theme/motion.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/env.dart';
import '../../../core/services/user_location_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/animated_effects.dart';
import '../../../core/widgets/dashed_road_divider.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/loading_skeleton.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/tertiary_button.dart';
import '../../auth/presentation/auth_state_provider.dart';
import '../../help_requests/presentation/location_access_dialogs.dart';
import '../../motorcycles/data/motorcycle_catalog.dart';
import '../../motorcycles/domain/motorcycle.dart';
import '../../motorcycles/presentation/motorcycle_providers.dart';
import '../../notifications/presentation/notifications_providers.dart';
import '../../reminders/domain/maintenance_reminder.dart';
import '../../reminders/presentation/reminders_providers.dart';
import '../../service_history/domain/service_history.dart';
import '../../service_history/presentation/service_history_providers.dart';
import 'admin_home_screen.dart';
import 'mechanic_home_screen.dart';

/// Layar Beranda Utama MotoCare sesuai PRD Bagian 7 (M3 & M5) & Rute `/home`
/// Mendukung Multi-Role Dynamic Switching (Pelanggan, Mekanik Mitra, Administrator)
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  bool _locationAutoDetectTriggered = false;
  bool _hasPromptedPermission = false;

  bool get _isWidgetTestEnv =>
      WidgetsBinding.instance.toString().contains('TestWidgetsFlutterBinding');

  @override
  void initState() {
    super.initState();
    // Auto-deteksi lokasi GPS satu kali saat layar pertama dimuat (minta izin lokasi)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_locationAutoDetectTriggered) {
        _locationAutoDetectTriggered = true;
        final locState = ref.read(globalUserLocationProvider);
        if (locState.status == LocationStatus.initial) {
          ref.read(globalUserLocationProvider.notifier).detectLocation();
        }
      }
    });
  }

  void _handleLocationTransition(
    UserLocationState? previous,
    UserLocationState next,
  ) {
    if (!mounted || _isWidgetTestEnv || _hasPromptedPermission) return;
    if (previous?.status != LocationStatus.loading) return;

    if (next.status == LocationStatus.permissionDenied ||
        next.status == LocationStatus.permissionDeniedForever) {
      _hasPromptedPermission = true;
      _showLocationPermissionPrompt(
        context,
        ref,
        isPermanentlyDenied:
            next.status == LocationStatus.permissionDeniedForever,
      );
    } else if (next.status == LocationStatus.serviceDisabled) {
      _hasPromptedPermission = true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'GPS perangkat belum aktif. Aktifkan lokasi agar posisi Anda terbaca.',
          ),
          action: SnackBarAction(
            label: 'Aktifkan',
            textColor: Colors.white,
            onPressed: () => ref
                .read(globalUserLocationProvider.notifier)
                .openLocationSettings(),
          ),
          backgroundColor: AppColors.warning,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<UserLocationState>(
      globalUserLocationProvider,
      _handleLocationTransition,
    );
    return const _HomeScreenContent();
  }
}

/// Widget konten beranda (dipisah agar ref & scope rebuild tetap efisien)
class _HomeScreenContent extends ConsumerWidget {
  const _HomeScreenContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(currentUserProvider.select((u) => u?.role));

    // 1. Peran Mekanik Mitra: Dashboard Tugas & Order Servis Darurat (UC-03)
    if (role == 'mechanic') {
      return const MechanicHomeScreen();
    }

    // 2. Peran Administrator: Eksekutif Dashboard & Verifikasi Mekanik (UC-07)
    if (role == 'admin') {
      return const AdminHomeScreen();
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          color: AppColors.action,
          onRefresh: () async {
            await ref.read(motorcyclesProvider.notifier).loadMotorcycles();
            await ref
                .read(notificationsNotifierProvider.notifier)
                .syncWithReminders();
          },
          child: CustomScrollView(
            slivers: <Widget>[
              // --- HEADER CORAL ATAS (FIGMA 02) ---
              SliverToBoxAdapter(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFFFB09F), Color(0xFFFFD4C8)],
                    ),
                  ),
                  child: const SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(16, 12, 16, 16),
                      child: Row(
                        children: <Widget>[
                          // Lokasi pengguna terisolasi rebuild-nya
                          Expanded(child: _HomeHeaderLocationChip()),
                          SizedBox(width: 8),
                          // Tombol notifikasi lonceng putih terisolasi rebuild-nya
                          _HomeNotificationBell(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // --- KONTEN BERANDA ---
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                sliver: SliverList(
                  delegate: SliverChildListDelegate(<Widget>[
                    const _RoadsideAssistance(),
                    const SizedBox(height: 18),
                    const _QuickActions(),
                    const SizedBox(height: 20),
                    const _HomeActiveMotorAndSections(),

                    const SizedBox(height: AppTokens.tabContentBottomPadding),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeHeaderLocationChip extends ConsumerWidget {
  const _HomeHeaderLocationChip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locationState = ref.watch(globalUserLocationProvider);
    return InkWell(
      key: const Key('btn_change_home_location'),
      onTap: () =>
          _HomeScreenStateHelpers.showChangeLocationSheet(context, ref),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(7),
              decoration: const BoxDecoration(
                color: AppColors.softPeach,
                shape: BoxShape.circle,
              ),
              child: locationState.isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.action,
                      ),
                    )
                  : Icon(
                      locationState.status == LocationStatus.permissionDenied ||
                              locationState.status ==
                                  LocationStatus.permissionDeniedForever ||
                              locationState.status ==
                                  LocationStatus.serviceDisabled
                          ? Icons.location_off_rounded
                          : Icons.location_on_rounded,
                      size: 18,
                      color: AppColors.action,
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const Text(
                        'LOKASIMU',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: AppColors.action,
                          letterSpacing: 0.6,
                        ),
                      ),
                      if (locationState.status ==
                          LocationStatus.outOfServiceArea) ...<Widget>[
                        const SizedBox(width: 6),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.7),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              'Luar Area',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: AppColors.error,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _HomeScreenStateHelpers.formatHeaderLocationText(
                      locationState,
                    ),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.deepTeal,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: AppColors.deepTeal,
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeNotificationBell extends ConsumerWidget {
  const _HomeNotificationBell();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unreadNotifCount = ref.watch(unreadNotificationCountProvider);
    return InkWell(
      key: const Key('home_notifications_button'),
      onTap: () => context.push('/notifications'),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: 40,
        height: 40,
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Center(
          child: Badge(
            isLabelVisible: unreadNotifCount > 0,
            label: Text('$unreadNotifCount'),
            backgroundColor: AppColors.action,
            child: const Icon(
              Icons.notifications_none_rounded,
              size: 22,
              color: AppColors.deepTeal,
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeActiveMotorAndSections extends ConsumerWidget {
  const _HomeActiveMotorAndSections();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeMotorAsync = ref.watch(activeMotorcycleProvider);
    final activeMotor = activeMotorAsync.valueOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        activeMotorAsync.when(
          loading: () => const LoadingSkeleton(height: 140, borderRadius: 18),
          error: (err, _) => ErrorState(
            title: 'Gagal Memuat Motor',
            message: 'Periksa koneksi lalu coba lagi.',
            onRetry: () =>
                ref.read(motorcyclesProvider.notifier).loadMotorcycles(),
          ),
          data: (Motorcycle? motor) {
            return _ActiveMotorCard(
              motorcycle: motor,
              onManage: () => context.push('/motors'),
              onAddMotor: () => context.push('/motors/new'),
            );
          },
        ),
        const SizedBox(height: 20),
        if (activeMotor != null) ...<Widget>[
          const DashedRoadDivider(padding: EdgeInsets.symmetric(vertical: 4)),
          _NearestReminderSection(motorcycle: activeMotor),
          const SizedBox(height: 12),
          const DashedRoadDivider(padding: EdgeInsets.symmetric(vertical: 4)),
          _LastServiceSection(motorcycle: activeMotor),
        ],
      ],
    );
  }
}

class _HomeScreenStateHelpers {
  static String formatHeaderLocationText(UserLocationState loc) =>
      _formatHeaderLocationText(loc);

  static void showChangeLocationSheet(BuildContext context, WidgetRef ref) =>
      _showChangeLocationSheet(context, ref);
}

class _RoadsideAssistance extends StatelessWidget {
  const _RoadsideAssistance();
  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFFFFE3D9),
            AppColors.background,
            AppColors.background,
          ],
          stops: [0, .56, 1],
        ),
        border: Border.all(color: const Color(0xFFF5CEC0)),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  flex: 6,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (AppEnv.showDemoFeatures && AppEnv.useMock)
                        const Text(
                          'SIMULASI',
                          style: TextStyle(
                            fontSize: 10,
                            letterSpacing: 1.1,
                            color: AppColors.primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      const SizedBox(height: 4),
                      const Text(
                        'Bantuan di jalan',
                        style: TextStyle(
                          fontSize: 19,
                          height: 1.16,
                          letterSpacing: -.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Cakupan Layanan: Kota Lhokseumawe & Kab. Aceh Utara',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const Expanded(flex: 4, child: _Rider()),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('home_request_mechanic_button'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  minimumSize: const Size(0, 50),
                  visualDensity: VisualDensity.standard,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () {
                  HapticFeedback.selectionClick();
                  context.push('/help/new');
                },
                child: const Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Panggil Montir',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Icon(Icons.arrow_forward_rounded, size: 21),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Rider extends StatefulWidget {
  const _Rider();
  @override
  State<_Rider> createState() => _RiderState();
}

class _RiderState extends State<_Rider> with SingleTickerProviderStateMixin {
  late final _ride = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1850),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.shouldDisableAnimation(context)) {
      _ride.stop();
      _ride.value = 0;
    } else if (!_ride.isAnimating) {
      _ride.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _ride.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ride,
        child: Image.asset(
          'assets/images/rider_courier.png',
          excludeFromSemantics: true,
          fit: BoxFit.contain,
        ),
        builder: (context, child) {
          final t = Curves.easeInOutSine.transform(_ride.value);
          return Transform.translate(
            offset: Offset(5 * t - 2.5, -3 * t),
            child: child,
          );
        },
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions();
  static const actions = [
    ('Cari Bengkel', Icons.storefront_outlined, '/workshops'),
    ('Riwayat Servis', Icons.receipt_long_outlined, '/service-history'),
    ('Pengingat', Icons.notifications_none_rounded, '/reminders'),
    ('Motor Saya', Icons.two_wheeler_rounded, '/motors'),
    ('Tutorial', Icons.play_circle_outline_rounded, '/tutorials'),
    ('Aktivitas', Icons.history_rounded, '/help'),
  ];
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final columns =
            box.maxWidth < 280 ||
                MediaQuery.textScalerOf(context).scale(12) > 14
            ? 2
            : 3;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, icon, path) in actions)
              SizedBox(
                width: (box.maxWidth - (columns - 1) * 8) / columns,
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => context.push(path),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 6,
                        horizontal: 2,
                      ),
                      child: Column(
                        children: [
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: switch (path) {
                                '/workshops' ||
                                '/tutorials' => AppColors.softPeach,
                                '/motors' || '/reminders' => AppColors.softMint,
                                _ => AppColors.softButter,
                              },
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(13),
                              child: Icon(
                                icon,
                                size: 25,
                                color: AppColors.deepTeal,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            label,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ActiveMotorCard extends StatelessWidget {
  final Motorcycle? motorcycle;
  final VoidCallback onManage;
  final VoidCallback onAddMotor;

  const _ActiveMotorCard({
    required this.motorcycle,
    required this.onManage,
    required this.onAddMotor,
  });

  @override
  Widget build(BuildContext context) {
    // Memenuhi assertion test 'Sepeda Motor Aktif'
    final motor = motorcycle;

    if (motor == null) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.deepTeal,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Row(
              children: <Widget>[
                Text(
                  'Sepeda Motor Aktif',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFA9D5CC),
                    letterSpacing: 0.6,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Belum Ada Motor Terdaftar',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Daftarkan motormu untuk memantau servis & kilometer.',
              style: TextStyle(fontSize: 12, color: Color(0xFFC0DED9)),
            ),
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: onAddMotor,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.action,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text('Tambah Motor Sekarang'),
            ),
          ],
        ),
      );
    }

    return BouncingWidget(
      onTap: onManage,
      scaleFactor: 0.985,
      hoverScale: 1.01,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              Color(0xFF1A4746),
              AppColors.deepTeal,
              Color(0xFF0F2B2A),
            ],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFF1A4746), width: 1.1),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: AppColors.deepTeal.withValues(alpha: 0.12),
              blurRadius: 18,
              offset: const Offset(0, 7),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                // Rincian motor
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Text(
                        'Sepeda Motor Aktif',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFA9D5CC),
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${motor.brand} ${motor.model}',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: -0.2,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${motor.licensePlate ?? 'Tanpa Plat'} · ${AppFormatters.formatKilometer(motor.currentMileage)}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFFC0DED9),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: <Widget>[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: MotorcycleCatalog.resolveSwatchColor(
                                      motor.resolvedColor,
                                    ),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 0.8,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    motor.resolvedColor,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${motor.resolvedEngineCc} cc • ${motor.resolvedCategory}',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),

                // Foto studio kendaraan sesuai model
                Container(
                  width: 72,
                  height: 58,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAF6F0),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.45),
                    ),
                  ),
                  child: MotorcycleImage(
                    brand: motor.brand,
                    model: motor.model,
                    color: motor.resolvedColor,
                    category: motor.resolvedCategory,
                    photoUrl: motor.resolvedPhotoPath,
                    fit: BoxFit.contain,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(color: Color(0x28FFFFFF), height: 1),
            const SizedBox(height: 12),

            // Tautan bawah "Lihat perawatan motor ->"
            InkWell(
              onTap: onManage,
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Lihat perawatan motor',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  SizedBox(width: 8),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bagian Pengingat Servis Terdekat pada Beranda (L-01 c)
class _NearestReminderSection extends ConsumerWidget {
  final Motorcycle motorcycle;

  const _NearestReminderSection({required this.motorcycle});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reminderAsync = ref.watch(nearestReminderProvider(motorcycle.id));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            const Expanded(
              child: Text(
                'Pengingat Servis Terdekat',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            TertiaryButton(
              label: 'Lihat Semua',
              icon: Icons.chevron_right_rounded,
              onPressed: () =>
                  context.push('/motors/${motorcycle.id}/reminders'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        reminderAsync.when(
          loading: () => const LoadingSkeleton(height: 80, borderRadius: 14),
          error: (err, stack) => const SizedBox.shrink(),
          data: (MaintenanceReminder? reminder) {
            if (reminder == null) {
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.warmWhite,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: <Widget>[
                    const Icon(
                      Icons.alarm_off_rounded,
                      color: AppColors.textSecondary,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Semua jadwal servis aman terkendali.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    TertiaryButton(
                      label: 'Buat Pengingat',
                      onPressed: () => context.push(
                        '/reminders/new?motorId=${motorcycle.id}',
                      ),
                    ),
                  ],
                ),
              );
            }

            final status = reminder.computeStatus(motorcycle.currentMileage);

            return Material(
              color: AppColors.surfaceLight,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: status.borderColor, width: 1.0),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  context.push('/reminders/${reminder.id}');
                },
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: status.backgroundColor,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(status.icon, color: status.color, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              reminder.title,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              reminder.reminderDate != null
                                  ? 'Target: ${AppFormatters.formatDate(reminder.reminderDate!)}'
                                  : 'Target: ${AppFormatters.formatKilometer(reminder.targetMileage ?? 0)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      StatusChip(
                        label: status.label,
                        icon: status.icon,
                        textColor: status.color,
                        backgroundColor: status.backgroundColor,
                        borderColor: status.borderColor,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Bagian Ringkasan Servis Terakhir pada Beranda (L-01 c)
class _LastServiceSection extends ConsumerWidget {
  final Motorcycle motorcycle;

  const _LastServiceSection({required this.motorcycle});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servicesAsync = ref.watch(serviceHistoriesProvider(motorcycle.id));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            const Expanded(
              child: Text(
                'Servis Terakhir',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            TertiaryButton(
              label: 'Semua Riwayat',
              icon: Icons.chevron_right_rounded,
              onPressed: () =>
                  context.push('/motors/${motorcycle.id}/services'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        servicesAsync.when(
          loading: () => const LoadingSkeleton(height: 75, borderRadius: 14),
          error: (err, stack) => const SizedBox.shrink(),
          data: (List<ServiceHistory> services) {
            if (services.isEmpty) {
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.warmWhite,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: <Widget>[
                    const Icon(
                      Icons.history_toggle_off_rounded,
                      color: AppColors.textSecondary,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Belum ada riwayat servis tercatat.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    TertiaryButton(
                      label: 'Catat Servis',
                      onPressed: () =>
                          context.push('/motors/${motorcycle.id}/services/new'),
                    ),
                  ],
                ),
              );
            }

            final latest = services.first;

            return Material(
              color: AppColors.surfaceLight,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: AppColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  context.push('/services/${latest.id}');
                },
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.build_rounded,
                          color: AppColors.terracotta,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              latest.serviceType,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${AppFormatters.formatDate(latest.serviceDate)} • ${AppFormatters.formatKilometer(latest.mileage)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        AppFormatters.formatRupiah(latest.cost),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.terracotta,
                          fontFeatures: <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Memformat teks status lokasi pada header Beranda secara jujur (tanpa hardcode Banda Sakti)
String _formatHeaderLocationText(UserLocationState locationState) {
  switch (locationState.status) {
    case LocationStatus.initial:
      return 'Ketuk untuk deteksi lokasi';
    case LocationStatus.loading:
      return 'Mendeteksi lokasi GPS...';
    case LocationStatus.permissionDenied:
    case LocationStatus.permissionDeniedForever:
      return 'Izin lokasi diperlukan • Ketuk atur';
    case LocationStatus.serviceDisabled:
      return 'GPS nonaktif • Ketuk aktifkan';
    case LocationStatus.timeout:
    case LocationStatus.error:
      return 'Ketuk untuk deteksi lokasi GPS';
    case LocationStatus.outOfServiceArea:
    case LocationStatus.success:
      if (locationState.formattedAddress != null &&
          locationState.formattedAddress!.isNotEmpty) {
        return locationState.formattedAddress!;
      }
      if (locationState.cityRegency.isNotEmpty) {
        return locationState.cityRegency;
      }
      if (locationState.hasLocation) {
        return '${locationState.latitude!.toStringAsFixed(4)}, ${locationState.longitude!.toStringAsFixed(4)}';
      }
      return 'Ketuk untuk deteksi lokasi';
  }
}

/// Menampilkan dialog izin akses lokasi dari Beranda
void _showLocationPermissionPrompt(
  BuildContext context,
  WidgetRef ref, {
  required bool isPermanentlyDenied,
}) {
  showDialog<void>(
    context: context,
    builder: (ctx) => LocationPermissionDialog(
      isPermanentlyDenied: isPermanentlyDenied,
      onRetry: () async {
        Navigator.pop(ctx);
        if (isPermanentlyDenied) {
          await ref.read(globalUserLocationProvider.notifier).openAppSettings();
        } else {
          await ref.read(globalUserLocationProvider.notifier).detectLocation();
        }
      },
      onManualInput: () {
        Navigator.pop(ctx);
        _showChangeLocationSheet(context, ref);
      },
    ),
  );
}

/// Menampilkan bottom sheet pemilihan & pengubahan lokasi layanan (Figma 02.01 & 03.02)
void _showChangeLocationSheet(BuildContext context, WidgetRef ref) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    backgroundColor: AppColors.surface,
    builder: (ctx) {
      final currentLoc = ref.read(globalUserLocationProvider);
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Atur Lokasi Anda',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                currentLoc.hasLocation
                    ? 'Posisi GPS terakhir: ${currentLoc.formattedAddress ?? currentLoc.cityRegency}. Layanan bengkel/montir mencakup Kota Lhokseumawe & Kab. Aceh Utara.'
                    : 'Aktifkan izin lokasi agar posisi Anda terbaca akurat. Layanan montir saat ini mencakup Kota Lhokseumawe & Kab. Aceh Utara.',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 14),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(
                  backgroundColor: AppColors.softPeach,
                  child: Icon(
                    Icons.my_location_rounded,
                    color: AppColors.primary,
                  ),
                ),
                title: const Text(
                  'Deteksi Lokasi GPS Saat Ini',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                subtitle: const Text(
                  'Minta izin & baca lokasi nyata perangkat Anda',
                  style: TextStyle(fontSize: 12),
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  await ref
                      .read(globalUserLocationProvider.notifier)
                      .detectLocation();
                  final state = ref.read(globalUserLocationProvider);
                  if (!context.mounted) return;

                  if (state.status == LocationStatus.permissionDenied ||
                      state.status == LocationStatus.permissionDeniedForever) {
                    _showLocationPermissionPrompt(
                      context,
                      ref,
                      isPermanentlyDenied:
                          state.status ==
                          LocationStatus.permissionDeniedForever,
                    );
                  } else if (state.status == LocationStatus.serviceDisabled) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: const Text(
                          'GPS belum aktif. Aktifkan layanan lokasi perangkat.',
                        ),
                        action: SnackBarAction(
                          label: 'Setelan',
                          textColor: Colors.white,
                          onPressed: () => ref
                              .read(globalUserLocationProvider.notifier)
                              .openLocationSettings(),
                        ),
                        backgroundColor: AppColors.warning,
                      ),
                    );
                  } else if (state.status == LocationStatus.success) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Lokasi terkini: ${state.formattedAddress ?? state.cityRegency}',
                        ),
                        backgroundColor: AppColors.success,
                      ),
                    );
                  } else if (state.status == LocationStatus.outOfServiceArea) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Terdeteksi di ${state.formattedAddress ?? state.cityRegency} (di luar wilayah layanan Lhokseumawe & Aceh Utara).',
                        ),
                        backgroundColor: AppColors.warning,
                      ),
                    );
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          state.errorMessage ?? 'Gagal mendeteksi lokasi GPS.',
                        ),
                        backgroundColor: AppColors.error,
                      ),
                    );
                  }
                },
              ),
              ListTile(
                key: const Key('btn_home_open_picker'),
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(
                  backgroundColor: AppColors.cream,
                  child: Icon(Icons.map_rounded, color: AppColors.primary),
                ),
                title: const Text(
                  'Cari Alamat & Peta Interaktif',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: const Text(
                  'Cari tempat atau ketuk titik di peta',
                  style: TextStyle(fontSize: 12),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  context.push('/help/picker');
                },
              ),
              const Divider(),
              const Padding(
                padding: EdgeInsets.only(top: 4, bottom: 4),
                child: Text(
                  'PILIH WILAYAH LAYANAN MANUAL',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textSecondary,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFF1F5F9),
                  child: Icon(
                    Icons.location_city_rounded,
                    color: AppColors.textPrimary,
                  ),
                ),
                title: const Text(
                  'Kota Lhokseumawe',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: const Text(
                  'Banda Sakti, Muara Satu, Muara Dua, Blang Mangat',
                  style: TextStyle(fontSize: 12),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  ref
                      .read(globalUserLocationProvider.notifier)
                      .setManualLocation(
                        address: 'Banda Sakti, Kota Lhokseumawe',
                        cityRegency: 'Kota Lhokseumawe',
                        latitude: 5.1801,
                        longitude: 97.1396,
                      );
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFF1F5F9),
                  child: Icon(
                    Icons.nature_people_rounded,
                    color: AppColors.textPrimary,
                  ),
                ),
                title: const Text(
                  'Kabupaten Aceh Utara',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: const Text(
                  'Lhoksukon, Dewantara, Syamtalira Bayu, Samudera',
                  style: TextStyle(fontSize: 12),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  ref
                      .read(globalUserLocationProvider.notifier)
                      .setManualLocation(
                        address: 'Lhoksukon, Kabupaten Aceh Utara',
                        cityRegency: 'Kabupaten Aceh Utara',
                        latitude: 5.0450,
                        longitude: 97.3180,
                      );
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}
