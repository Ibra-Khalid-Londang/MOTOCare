import '../../../core/config/env.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/animated_loading.dart';
import 'auth_state_provider.dart';

/// Layar Splash Screen MotoCare dengan animasi halus 3-5 detik,
/// inisialisasi paralel, dan penanganan timeout/retry sesuai PRD M0 & TC-25.
class SplashScreen extends ConsumerStatefulWidget {
  /// Opsi override inisialisasi untuk pengujian unit & widget (TC-25)
  final Future<bool> Function()? customInitializer;

  /// Opsi override durasi minimum untuk testing
  final Duration? minDuration;

  /// Opsi override durasi maksimum untuk testing
  final Duration? maxDuration;

  /// Tujuan rute setelah inisialisasi selesai (mis. saat browser refresh F5)
  final String? redirectAfterInit;

  const SplashScreen({
    super.key,
    this.customInitializer,
    this.minDuration,
    this.maxDuration,
    this.redirectAfterInit,
  });

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _fadeAnimation;
  late final Animation<double> _motorcycleSlideAnimation;

  bool _isInitCompleted = false;
  bool _isMinDurationElapsed = false;
  bool _hasError = false;
  String _statusMessage = 'Menyiapkan MotoCare...';

  Timer? _minTimer;
  Timer? _maxTimer;

  @override
  void initState() {
    super.initState();

    _animController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: AppEnv.useMock && AppEnv.showDemoFeatures ? 780 : 1800),
    );

    _scaleAnimation = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOutCubic),
      ),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.0, 0.5, curve: Curves.easeIn),
      ),
    );

    _motorcycleSlideAnimation = Tween<double>(begin: -30.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.2, 0.8, curve: Curves.easeOutCubic),
      ),
    );

    _animController.forward();
    _startInitialization();
  }

  @override
  void dispose() {
    _minTimer?.cancel();
    _maxTimer?.cancel();
    _animController.dispose();
    super.dispose();
  }

  void _startInitialization() {
    setState(() {
      _hasError = false;
      _isInitCompleted = false;
      _isMinDurationElapsed = false;
      _statusMessage = 'Menyiapkan MotoCare...';
    });

    final Duration effectiveMin = widget.minDuration ??
        Duration(milliseconds: AppEnv.useMock && AppEnv.showDemoFeatures ? 950 : AppConstants.splashMinMs);
    final Duration effectiveMax = widget.maxDuration ??
        const Duration(milliseconds: AppConstants.splashMaxMs);

    // Mode demo dapat masuk lebih cepat setelah sesi siap.
    _minTimer?.cancel();
    _minTimer = Timer(effectiveMin, () {
      if (mounted) {
        setState(() {
          _isMinDurationElapsed = true;
        });
        _checkAndNavigate();
      }
    });

    // Timer peringatan durasi maksimal 5 detik
    _maxTimer?.cancel();
    _maxTimer = Timer(effectiveMax, () {
      if (mounted && !_isInitCompleted) {
        setState(() {
          _statusMessage = 'Inisialisasi memakan waktu lebih lama dari biasanya...';
        });
      }
    });

    // Eksekusi inisialisasi secara paralel
    _executeInitialization();
  }

  Future<void> _executeInitialization() async {
    try {
      bool success = true;
      if (widget.customInitializer != null) {
        success = await widget.customInitializer!();
      } else {
        // Inisialisasi default aplikasi (simulasi pemulihan sesi & cek mock/supabase)
        await Future<void>.delayed(Duration.zero);
        if (!mounted) return;
        ref.read(authStateProvider.notifier).markInitialized();
      }

      if (!mounted) return;

      if (success) {
        setState(() {
          _isInitCompleted = true;
          _statusMessage = 'Siap!';
        });
        _checkAndNavigate();
      } else {
        setState(() {
          _hasError = true;
          _statusMessage = 'Gagal menginisialisasi aplikasi.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _hasError = true;
          _statusMessage = 'Terjadi kesalahan saat memuat data.';
        });
      }
    }
  }

  void _checkAndNavigate() {
    if (!mounted) return;

    // Navigasi hanya dilakukan bila durasi minimum selesai DAN inisialisasi selesai
    if (_isMinDurationElapsed && _isInitCompleted && !_hasError) {
      final authState = ref.read(authStateProvider);
      if (authState.isAuthenticated) {
        final rawRedirect = widget.redirectAfterInit;
        if (rawRedirect != null &&
            rawRedirect != '/' &&
            rawRedirect.startsWith('/') &&
            !rawRedirect.startsWith('/splash') &&
            !rawRedirect.startsWith('/login') &&
            !rawRedirect.startsWith('/register')) {
          context.go(rawRedirect);
        } else {
          context.go('/home');
        }
      } else {
        context.go('/login');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool disableAnim = AppMotion.shouldDisableAnimation(context);

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        color: AppColors.coral,
        child: SafeArea(
          child: Column(
            children: <Widget>[
              const Spacer(flex: 3),

              // Logo dan ikon animasi motor (Figma 01 Splash)
              AnimatedBuilder(
                animation: _animController,
                builder: (context, child) {
                  final double scale = disableAnim ? 1.0 : _scaleAnimation.value;
                  final double opacity = disableAnim ? 1.0 : _fadeAnimation.value;
                  final double slideX = disableAnim ? 0.0 : _motorcycleSlideAnimation.value;

                  return Opacity(
                    opacity: opacity,
                    child: Transform.scale(
                      scale: scale,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          // Ikon motor khas MotoCare
                          Container(
                            width: 100,
                            height: 100,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.20),
                              borderRadius: BorderRadius.circular(28),
                            ),
                            child: Transform.translate(
                              offset: Offset(slideX, 0),
                              child: const Icon(
                                Icons.two_wheeler_rounded,
                                size: 58,
                                color: AppColors.deepTeal,
                                semanticLabel: 'Logo MotoCare Ikon Motor',
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),

                          // Nama Aplikasi (Figma 01)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Text(
                                'MOTO',
                                style: Theme.of(context).textTheme.displayLarge?.copyWith(
                                      color: AppColors.deepTeal,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.5,
                                    ),
                              ),
                              Text(
                                'CARE',
                                style: Theme.of(context).textTheme.displayLarge?.copyWith(
                                      color: AppColors.deepTeal,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.5,
                                    ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),

                          // Slogan resmi Figma
                          const Text(
                            'Teman andalan di perjalanan.',
                            style: TextStyle(
                              fontSize: 14,
                              color: AppColors.deepTeal,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),

              const Spacer(flex: 3),

              // Bagian indikator status dan progress startup
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 48.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (_hasError) ...<Widget>[
                      const Icon(
                        Icons.error_outline_rounded,
                        color: Colors.white,
                        size: 32,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _statusMessage,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        key: const Key('splash_retry_button'),
                        onPressed: _startInitialization,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Coba Lagi'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.action,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(160, 44),
                        ),
                      ),
                    ] else ...<Widget>[
                      // Indikator loading startup berkarakter MotoCare
                      MotoCareLoadingIndicator.small(
                        color: AppColors.action,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _statusMessage,
                        key: const Key('splash_status_text'),
                        style: const TextStyle(
                          color: AppColors.deepTeal,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 28),

              // Footer resmi Figma: BANTUAN · BENGKEL · PERAWATAN
              const Text(
                'BANTUAN • BENGKEL • PERAWATAN',
                style: TextStyle(
                  color: AppColors.deepTeal,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}
