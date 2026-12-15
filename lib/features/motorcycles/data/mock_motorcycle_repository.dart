import 'dart:async';
import '../../../core/errors/app_exception.dart';
import '../../../core/utils/result.dart';
import '../domain/motorcycle.dart';
import '../domain/motorcycle_repository.dart';
import 'motorcycle_catalog.dart';

/// Implementasi Mock MotorcycleRepository untuk testing dan mode offline
class MockMotorcycleRepository implements MotorcycleRepository {
  static int _nextIdSeq = 0;
  final List<Motorcycle> _motorcycles = <Motorcycle>[];
  final StreamController<List<Motorcycle>> _streamController =
      StreamController<List<Motorcycle>>.broadcast();
  final bool simulateDelay;

  MockMotorcycleRepository({
    bool populateDemoData = true,
    this.simulateDelay = false,
  }) {
    if (populateDemoData) {
      _motorcycles.addAll(<Motorcycle>[
        Motorcycle(
          id: 'demo-motor-1',
          userId: 'demo-user-id',
          brand: 'Honda',
          model: 'Vario 160 CBS',
          productionYear: 2023,
          licensePlate: 'BL 4521 KF',
          currentMileage: 12450,
          mileageUpdatedAt: DateTime.now().subtract(const Duration(days: 5)),
          color: 'Hitam Doff',
          category: 'Skutik Sporty',
          engineCc: 160,
          transmission: 'Otomatis (CVT)',
          fuelType: 'Pertamax (RON 92)',
          photoUrl: MotorcycleCatalog.assetVario,
          isActive: true,
          createdAt: DateTime.now().subtract(const Duration(days: 60)),
          updatedAt: DateTime.now().subtract(const Duration(days: 5)),
        ),
        Motorcycle(
          id: 'demo-motor-2',
          userId: 'demo-user-id',
          brand: 'Yamaha',
          model: 'NMAX 155 Connected',
          productionYear: 2022,
          licensePlate: 'BL 6812 KP',
          currentMileage: 24100,
          mileageUpdatedAt: DateTime.now().subtract(const Duration(days: 3)),
          color: 'Biru Navy',
          category: 'Skutik Maxi',
          engineCc: 155,
          transmission: 'Otomatis (CVT)',
          fuelType: 'Pertamax (RON 92)',
          photoUrl: MotorcycleCatalog.assetNmax,
          createdAt: DateTime.now().subtract(const Duration(days: 120)),
          updatedAt: DateTime.now().subtract(const Duration(days: 3)),
        ),
        Motorcycle(
          id: 'demo-motor-3',
          userId: 'demo-user-id',
          brand: 'Honda',
          model: 'BeAT Deluxe eSP',
          productionYear: 2021,
          licensePlate: 'BL 3190 QA',
          currentMileage: 31800,
          mileageUpdatedAt: DateTime.now().subtract(const Duration(days: 35)),
          color: 'Hitam Doff',
          category: 'Skutik Harian',
          engineCc: 110,
          transmission: 'Otomatis (CVT)',
          fuelType: 'Pertalite (RON 90)',
          photoUrl: MotorcycleCatalog.assetVario,
          createdAt: DateTime.now().subtract(const Duration(days: 200)),
          updatedAt: DateTime.now().subtract(const Duration(days: 35)),
        ),
        Motorcycle(
          id: 'demo-motor-4',
          userId: 'demo-user-id',
          brand: 'Yamaha',
          model: 'Aerox 155 CyberCity',
          productionYear: 2023,
          licensePlate: 'BL 5542 AB',
          currentMileage: 8200,
          mileageUpdatedAt: DateTime.now().subtract(const Duration(days: 8)),
          color: 'Abu Titanium',
          category: 'Skutik Sporty',
          engineCc: 155,
          transmission: 'Otomatis (CVT)',
          fuelType: 'Pertamax (RON 92)',
          photoUrl: MotorcycleCatalog.assetVario,
          createdAt: DateTime.now().subtract(const Duration(days: 90)),
          updatedAt: DateTime.now().subtract(const Duration(days: 8)),
        ),
        Motorcycle(
          id: 'demo-motor-5',
          userId: 'demo-user-id',
          brand: 'Honda',
          model: 'Scoopy Prestige',
          productionYear: 2022,
          licensePlate: 'BL 2981 LM',
          currentMileage: 16500,
          mileageUpdatedAt: DateTime.now().subtract(const Duration(days: 12)),
          color: 'Putih Mutiara',
          category: 'Skutik Retro',
          engineCc: 110,
          transmission: 'Otomatis (CVT)',
          fuelType: 'Pertalite (RON 90)',
          photoUrl: MotorcycleCatalog.assetScoopy,
          createdAt: DateTime.now().subtract(const Duration(days: 150)),
          updatedAt: DateTime.now().subtract(const Duration(days: 12)),
        ),
      ]);
    }
  }

  void _notify() {
    if (!_streamController.isClosed) {
      _streamController.add(List<Motorcycle>.unmodifiable(_motorcycles));
    }
  }

  @override
  Future<Result<List<Motorcycle>>> getMotorcycles({required String userId}) async {
    if (simulateDelay) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    final userMotors = _motorcycles
        .where((m) => m.userId == userId)
        .toList()
      ..sort((a, b) {
        if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
        return a.createdAt.compareTo(b.createdAt);
      });
    return Result.success(userMotors);
  }

  @override
  Future<Result<Motorcycle?>> getActiveMotorcycle({required String userId}) async {
    if (simulateDelay) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
    final userMotors = _motorcycles
        .where((m) => m.userId == userId)
        .toList();
    if (userMotors.isEmpty) {
      return const Result.success(null);
    }
    for (final m in userMotors) {
      if (m.isActive) return Result.success(m);
    }
    return Result.success(userMotors.first);
  }

  @override
  Future<Result<Motorcycle>> getMotorcycleById(String id) async {
    if (simulateDelay) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
    try {
      final motor = _motorcycles.firstWhere((m) => m.id == id);
      return Result.success(motor);
    } catch (_) {
      return const Result.failure(NotFoundException('Sepeda motor tidak ditemukan'));
    }
  }

  @override
  Future<Result<Motorcycle>> addMotorcycle({
    required String userId,
    required String brand,
    required String model,
    required int productionYear,
    String? licensePlate,
    required int currentMileage,
    String? color,
    String? category,
    int? engineCc,
    String? transmission,
    String? fuelType,
    String? photoUrl,
    bool setAsActive = false,
  }) async {
    if (simulateDelay) {
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }
    final now = DateTime.now();
    final spec = MotorcycleCatalog.findSpec(brand, model);
    final userMotors = _motorcycles
        .where((m) => m.userId == userId)
        .toList();
    final bool hasActive = userMotors.any((m) => m.isActive);
    final bool becomeActive = userMotors.isEmpty || setAsActive || !hasActive;

    if (becomeActive) {
      for (int i = 0; i < _motorcycles.length; i++) {
        if ((_motorcycles[i].userId == userId) &&
            _motorcycles[i].isActive) {
          _motorcycles[i] = _motorcycles[i].copyWith(isActive: false);
        }
      }
    }

    final cleanPlate = licensePlate?.trim().toUpperCase();
    final newMotor = Motorcycle(
      id: 'motor-${DateTime.now().millisecondsSinceEpoch}-${++_nextIdSeq}',
      userId: userId,
      brand: brand.trim(),
      model: model.trim(),
      productionYear: productionYear,
      licensePlate: (cleanPlate != null && cleanPlate.isNotEmpty) ? cleanPlate : null,
      currentMileage: currentMileage,
      mileageUpdatedAt: now,
      color: (color != null && color.trim().isNotEmpty) ? color.trim() : spec.defaultColor,
      category: (category != null && category.trim().isNotEmpty) ? category.trim() : spec.category,
      engineCc: engineCc ?? spec.engineCc,
      transmission: (transmission != null && transmission.trim().isNotEmpty)
          ? transmission.trim()
          : spec.transmission,
      fuelType: (fuelType != null && fuelType.trim().isNotEmpty) ? fuelType.trim() : spec.fuelType,
      photoUrl: (photoUrl != null && photoUrl.trim().isNotEmpty) ? photoUrl.trim() : spec.assetPath,
      isActive: becomeActive,
      createdAt: now,
      updatedAt: now,
    );

    _motorcycles.add(newMotor);
    _notify();
    return Result.success(newMotor);
  }

  @override
  Future<Result<Motorcycle>> setActiveMotorcycle({
    required String userId,
    required String motorcycleId,
  }) async {
    if (simulateDelay) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    final targetIdx = _motorcycles.indexWhere(
      (m) => m.id == motorcycleId && m.userId == userId,
    );
    if (targetIdx == -1) {
      return const Result.failure(NotFoundException('Sepeda motor tidak ditemukan'));
    }

    final now = DateTime.now();
    for (int i = 0; i < _motorcycles.length; i++) {
      if (_motorcycles[i].userId == userId) {
        final bool isTarget = _motorcycles[i].id == motorcycleId;
        if (_motorcycles[i].isActive != isTarget) {
          _motorcycles[i] = _motorcycles[i].copyWith(
            isActive: isTarget,
            updatedAt: now,
          );
        }
      }
    }

    _notify();
    return Result.success(_motorcycles[targetIdx]);
  }

  @override
  Future<Result<Motorcycle>> updateMotorcycle(Motorcycle motorcycle) async {
    if (simulateDelay) {
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }
    final index = _motorcycles.indexWhere((m) => m.id == motorcycle.id && m.userId == motorcycle.userId);
    if (index == -1) {
      return const Result.failure(NotFoundException('Sepeda motor tidak ditemukan'));
    }

    final updated = motorcycle.copyWith(
      updatedAt: DateTime.now(),
    );
    _motorcycles[index] = updated;
    _notify();
    return Result.success(updated);
  }

  @override
  Future<Result<Motorcycle>> updateMileage({
    required String motorcycleId,
    required int newMileage,
  }) async {
    if (simulateDelay) {
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }
    final index = _motorcycles.indexWhere((m) => m.id == motorcycleId);
    if (index == -1) {
      return const Result.failure(NotFoundException('Sepeda motor tidak ditemukan'));
    }

    final existing = _motorcycles[index];
    final updated = existing.copyWith(
      currentMileage: newMileage,
      mileageUpdatedAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    _motorcycles[index] = updated;
    _notify();
    return Result.success(updated);
  }

  @override
  Future<Result<void>> deleteMotorcycle(String id) async {
    if (simulateDelay) {
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }
    final index = _motorcycles.indexWhere((m) => m.id == id);
    if (index == -1) {
      return const Result.failure(NotFoundException('Sepeda motor tidak ditemukan'));
    }

    final removed = _motorcycles.removeAt(index);
    if (removed.isActive) {
      final remainingIdx =
          _motorcycles.indexWhere((m) => m.userId == removed.userId);
      if (remainingIdx != -1) {
        _motorcycles[remainingIdx] =
            _motorcycles[remainingIdx].copyWith(isActive: true);
      }
    }
    _notify();
    return const Result.success(null);
  }

  @override
  Stream<List<Motorcycle>> watchMotorcycles({required String userId}) async* {
    yield _motorcycles.where((m) => m.userId == userId).toList();
    yield* _streamController.stream.map(
      (list) => list.where((m) => m.userId == userId).toList(),
    );
  }

  /// Helper untuk reset state mock pada unit test
  void clear() {
    _motorcycles.clear();
    _notify();
  }

  void dispose() {
    _streamController.close();
  }
}
