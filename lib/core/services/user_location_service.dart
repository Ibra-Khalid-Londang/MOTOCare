import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import '../config/app_constants.dart';
import '../config/env.dart';

/// Status perolehan lokasi pengguna
enum LocationStatus {
  initial,
  loading,
  success,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  timeout,
  outOfServiceArea,
  error,
}

/// Hasil reverse geocoding dari koordinat GPS
class ReverseGeocodeResult {
  const ReverseGeocodeResult({
    required this.address,
    required this.city,
    this.district,
    this.village,
  });

  final String address;
  final String city;
  final String? district;
  final String? village;
}

/// Model data lokasi pengguna MotoCare
class UserLocationState {
  const UserLocationState({
    this.status = LocationStatus.initial,
    this.latitude,
    this.longitude,
    this.formattedAddress,
    this.cityRegency = '',
    this.district,
    this.village,
    this.updatedAt,
    this.errorMessage,
  });

  final LocationStatus status;
  final double? latitude;
  final double? longitude;
  final String? formattedAddress;
  final String cityRegency;
  final String? district;
  final String? village;
  final DateTime? updatedAt;
  final String? errorMessage;

  bool get hasLocation => latitude != null && longitude != null;
  bool get isLoading => status == LocationStatus.loading;
  bool get isSuccess => status == LocationStatus.success;

  /// Bounding box cakupan resmi: Kota Lhokseumawe & Kab. Aceh Utara
  bool get isWithinServiceArea {
    if (status == LocationStatus.outOfServiceArea) {
      return false;
    }
    if (latitude != null && longitude != null) {
      return latitude! >= 4.70 &&
          latitude! <= 5.35 &&
          longitude! >= 96.80 &&
          longitude! <= 97.50;
    }
    if (cityRegency.isNotEmpty) {
      final clean = cityRegency.toLowerCase();
      if (clean.contains('lhokseumawe') || clean.contains('aceh utara')) {
        return true;
      }
      return false;
    }
    return true;
  }

  UserLocationState copyWith({
    LocationStatus? status,
    double? latitude,
    double? longitude,
    String? formattedAddress,
    String? cityRegency,
    String? district,
    String? village,
    DateTime? updatedAt,
    String? errorMessage,
  }) {
    return UserLocationState(
      status: status ?? this.status,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      formattedAddress: formattedAddress ?? this.formattedAddress,
      cityRegency: cityRegency ?? this.cityRegency,
      district: district ?? this.district,
      village: village ?? this.village,
      updatedAt: updatedAt ?? this.updatedAt,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

/// Service lokasi terpusat MotoCare (real GPS, minta izin lokasi, reverse geocode nyata)
class UserLocationService {
  UserLocationService();

  static bool get _isWidgetTestEnv {
    try {
      return WidgetsBinding.instance
          .toString()
          .contains('TestWidgetsFlutterBinding');
    } catch (_) {
      return true;
    }
  }

  static bool isInCoverageBounds(double latitude, double longitude) {
    return latitude >= 4.70 &&
        latitude <= 5.35 &&
        longitude >= 96.80 &&
        longitude <= 97.50;
  }

  /// Mendapatkan lokasi terkini pengguna satu kali (one-shot)
  Future<UserLocationState> requestCurrentLocation() async {
    if (_isWidgetTestEnv) {
      return const UserLocationState(
        status: LocationStatus.initial,
        cityRegency: '',
      );
    }

    try {
      // 1. Cek apakah layanan GPS aktif di perangkat
      final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const UserLocationState(
          status: LocationStatus.serviceDisabled,
          cityRegency: '',
          errorMessage:
              'Layanan GPS di perangkat Anda belum aktif. Silakan aktifkan GPS.',
        );
      }

      // 2. Cek dan minta izin lokasi ke OS/Browser jika belum diberikan
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return const UserLocationState(
            status: LocationStatus.permissionDenied,
            cityRegency: '',
            errorMessage:
                'Izin lokasi diperlukan untuk menemukan posisi Anda saat ini.',
          );
        }
      }

      if (permission == LocationPermission.deniedForever) {
        return const UserLocationState(
          status: LocationStatus.permissionDeniedForever,
          cityRegency: '',
          errorMessage:
              'Izin lokasi dinonaktifkan permanen di setelan perangkat.',
        );
      }

      // 3. Baca koordinat aktual (timeout 12 detik + fallback posisi terakhir bila ada)
      Position pos;
      try {
        pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 12),
        );
      } on TimeoutException {
        Position? lastKnown;
        if (!kIsWeb) {
          try {
            lastKnown = await Geolocator.getLastKnownPosition();
          } catch (_) {
            lastKnown = null;
          }
        }
        if (lastKnown != null) {
          pos = lastKnown;
        } else {
          rethrow;
        }
      }

      // 4. Validasi batasan cakupan geografis Kota Lhokseumawe & Kab. Aceh Utara
      final bool inBounds = isInCoverageBounds(pos.latitude, pos.longitude);

      // 5. Reverse geocoding nyata dari koordinat GPS sebenarnya
      final geo = await reverseGeocode(pos.latitude, pos.longitude);

      if (!inBounds) {
        return UserLocationState(
          status: LocationStatus.outOfServiceArea,
          latitude: pos.latitude,
          longitude: pos.longitude,
          formattedAddress: geo.address,
          cityRegency: geo.city.isNotEmpty
              ? geo.city
              : 'Di Luar Wilayah Layanan',
          district: geo.district,
          village: geo.village,
          updatedAt: DateTime.now(),
          errorMessage:
              'Posisi Anda saat ini (${geo.address}) berada di luar wilayah layanan MotoCare (${AppConstants.supportedRegions.join(', ')}).',
        );
      }

      return UserLocationState(
        status: LocationStatus.success,
        latitude: pos.latitude,
        longitude: pos.longitude,
        formattedAddress: geo.address,
        cityRegency: geo.city,
        district: geo.district,
        village: geo.village,
        updatedAt: DateTime.now(),
      );
    } on TimeoutException {
      return const UserLocationState(
        status: LocationStatus.timeout,
        cityRegency: '',
        errorMessage:
            'Waktu permintaan lokasi habis. Periksa sinyal GPS atau masukkan lokasi manual.',
      );
    } catch (e) {
      return UserLocationState(
        status: LocationStatus.error,
        cityRegency: '',
        errorMessage: 'Kendala membaca GPS: ${e.toString()}',
      );
    }
  }

  /// Reverse geocoding nyata menggunakan Nominatim OSM & BigDataCloud fallback (CORS-safe di Web)
  Future<ReverseGeocodeResult> reverseGeocode(
    double latitude,
    double longitude,
  ) async {
    final bool inBounds = isInCoverageBounds(latitude, longitude);
    if (_isWidgetTestEnv) {
      return _offlineFallback(latitude, longitude, inBounds);
    }

    // 1. Nominatim OpenStreetMap (gratis, detail jalan lengkap; jangan kirim User-Agent di Web karena aturan CORS browser)
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse'
        '?lat=$latitude&lon=$longitude'
        '&format=json&addressdetails=1&accept-language=id',
      );
      final headers = kIsWeb
          ? const <String, String>{}
          : const <String, String>{'User-Agent': 'MotoCareApp/1.0'};

      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final addr = (data['address'] as Map<String, dynamic>?) ?? <String, dynamic>{};

        final String road = _firstNonEmpty(addr, const <String>[
          'road',
          'pedestrian',
          'path',
          'residential',
          'street',
          'footway',
        ]);
        final String village = _firstNonEmpty(addr, const <String>[
          'village',
          'neighbourhood',
          'quarter',
          'hamlet',
        ]);
        final String district = _firstNonEmpty(addr, const <String>[
          'suburb',
          'city_district',
          'district',
          'municipality',
        ]);
        final String city = _firstNonEmpty(addr, const <String>[
          'city',
          'town',
          'county',
          'regency',
          'state_district',
          'state',
        ]);

        final List<String> parts = _dedupeParts(<String>[
          road,
          village,
          district,
          city,
        ]);

        String address = parts.join(', ');
        if (address.isEmpty && data['display_name'] != null) {
          final rawParts = data['display_name']
              .toString()
              .split(',')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .take(3)
              .toList();
          address = rawParts.join(', ');
        }

        if (address.isNotEmpty || city.isNotEmpty) {
          final resolvedCity = city.isNotEmpty
              ? city
              : (district.isNotEmpty
                  ? district
                  : _fallbackRegionName(latitude, inBounds));
          return ReverseGeocodeResult(
            address: address.isNotEmpty ? address : resolvedCity,
            city: resolvedCity,
            district: district.isEmpty ? null : district,
            village: village.isEmpty ? null : village,
          );
        }
      }
    } catch (_) {
      // Lanjut ke BigDataCloud fallback bila Nominatim timeout/rate-limited/CORS
    }

    // 2. Fallback BigDataCloud Reverse Geocode Client (gratis tanpa API key & penuh mendukung CORS di Web)
    try {
      final uri = Uri.parse(
        'https://api.bigdatacloud.net/data/reverse-geocode-client'
        '?latitude=$latitude&longitude=$longitude&localityLanguage=id',
      );
      final response = await http.get(uri).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final String locality = (data['locality'] ?? '').toString().trim();
        final String city = (data['city'] ?? '').toString().trim();
        final String province =
            (data['principalSubdivision'] ?? '').toString().trim();

        final parts = _dedupeParts(<String>[locality, city, province]);
        final resolvedCity = city.isNotEmpty
            ? city
            : (locality.isNotEmpty
                ? locality
                : _fallbackRegionName(latitude, inBounds));
        if (parts.isNotEmpty) {
          return ReverseGeocodeResult(
            address: parts.join(', '),
            city: resolvedCity,
            district: locality.isEmpty ? null : locality,
          );
        }
      }
    } catch (_) {
      // Offline penuh — jatuh ke koordinat GPS jujur
    }

    return _offlineFallback(latitude, longitude, inBounds);
  }

  ReverseGeocodeResult _offlineFallback(
    double latitude,
    double longitude,
    bool inBounds,
  ) {
    final coordText =
        '${latitude.toStringAsFixed(4)}, ${longitude.toStringAsFixed(4)}';
    if (!inBounds) {
      return ReverseGeocodeResult(
        address: 'Lokasi GPS ($coordText)',
        city: 'Di Luar Wilayah Layanan',
      );
    }
    final region = _fallbackRegionName(latitude, inBounds);
    return ReverseGeocodeResult(
      address: '$region ($coordText)',
      city: region,
    );
  }

  String _fallbackRegionName(double latitude, bool inBounds) {
    if (!inBounds) return 'Di Luar Wilayah Layanan';
    return latitude > 5.15 ? 'Kota Lhokseumawe' : 'Kabupaten Aceh Utara';
  }

  String _firstNonEmpty(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final val = map[key]?.toString().trim() ?? '';
      if (val.isNotEmpty) return val;
    }
    return '';
  }

  List<String> _dedupeParts(List<String> raw) {
    final List<String> result = <String>[];
    final Set<String> seen = <String>{};
    for (final item in raw) {
      final clean = item.trim();
      if (clean.isEmpty) continue;
      final lower = clean.toLowerCase();
      if (seen.add(lower)) {
        result.add(clean);
      }
    }
    return result;
  }

  /// Buka pengaturan aplikasi di perangkat
  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  /// Buka pengaturan lokasi/GPS di perangkat
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}

/// Notifier pengelola state lokasi pengguna di aplikasi
class UserLocationNotifier extends StateNotifier<UserLocationState> {
  UserLocationNotifier(this._service)
      : super(const UserLocationState(status: LocationStatus.initial));

  final UserLocationService _service;

  /// Deteksi lokasi kontekstual saat pengguna/layar meminta
  Future<void> detectLocation() async {
    // The public web demo starts inside the service area without requesting GPS.
    if (kIsWeb && AppEnv.useMock && AppEnv.showDemoFeatures) {
      setManualLocation(
        address: 'Lokasi simulasi, Lhokseumawe',
        cityRegency: 'Kota Lhokseumawe',
        latitude: 5.1801,
        longitude: 97.1396,
      );
      return;
    }

    state = state.copyWith(status: LocationStatus.loading);
    final result = await _service.requestCurrentLocation();
    state = result;
  }

  /// Perbarui alamat dan kota secara manual
  void setManualLocation({
    required String address,
    required String cityRegency,
    String? landmark,
    double? latitude,
    double? longitude,
  }) {
    final inBounds = (latitude != null && longitude != null)
        ? UserLocationService.isInCoverageBounds(latitude, longitude)
        : (cityRegency.toLowerCase().contains('lhokseumawe') ||
            cityRegency.toLowerCase().contains('aceh utara'));

    state = state.copyWith(
      status: inBounds
          ? LocationStatus.success
          : LocationStatus.outOfServiceArea,
      formattedAddress: address,
      cityRegency: cityRegency,
      latitude: latitude ?? state.latitude,
      longitude: longitude ?? state.longitude,
      updatedAt: DateTime.now(),
    );
  }

  Future<void> openAppSettings() => _service.openAppSettings();
  Future<void> openLocationSettings() => _service.openLocationSettings();
}

/// Provider global layanan lokasi
final userLocationServiceProvider = Provider<UserLocationService>((ref) {
  return UserLocationService();
});

/// Provider global state lokasi pengguna
final globalUserLocationProvider =
    StateNotifierProvider<UserLocationNotifier, UserLocationState>((ref) {
  final service = ref.watch(userLocationServiceProvider);
  return UserLocationNotifier(service);
});
