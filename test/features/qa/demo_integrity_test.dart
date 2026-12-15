import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/features/auth/data/mock_auth_repository.dart';
import 'package:motocare/features/motorcycles/data/mock_motorcycle_repository.dart';
import 'package:motocare/features/service_history/domain/service_history.dart';

void main() {
  test('The demo customer signs in to a populated garage', () async {
    final result = await MockAuthRepository().signIn(
      email: MockAuthRepository.demoEmail,
      password: MockAuthRepository.demoPassword,
    );
    final garage = MockMotorcycleRepository();
    final motor = await garage.getActiveMotorcycle(
      userId: result.dataOrNull!.id,
    );
    expect(motor.dataOrNull, isNotNull);
    expect(motor.dataOrNull!.userId, result.dataOrNull!.id);
  });

  test('Another customer cannot activate the demo vehicle', () async {
    final garage = MockMotorcycleRepository();
    final before = await garage.getActiveMotorcycle(userId: 'demo-user-id');
    final result = await garage.setActiveMotorcycle(
      userId: 'other',
      motorcycleId: 'demo-motor-2',
    );
    expect(result.isFailure, isTrue);
    final after = await garage.getActiveMotorcycle(userId: 'demo-user-id');
    expect(after.dataOrNull!.id, before.dataOrNull!.id);
  });

  test('Editing a service note preserves the parts and labor amounts', () {
    final entry = ServiceHistory.fromJson({
      'parts_cost': '85000.00',
      'labor_cost': 15000,
    }).copyWith(description: 'Catatan baru');
    expect(entry.cost, 100000);
    expect(entry.partsCost, 85000);
    expect(ServiceHistory.fromJson(entry.toJson()).partsCost, 85000);
  });
}
