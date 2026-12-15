import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:motocare/core/errors/app_exception.dart';
import 'package:motocare/features/motorcycles/data/supabase_motorcycle_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

http.Response jsonResponse(String body, int status) =>
    http.Response(body, status, headers: {'content-type': 'application/json'});

void main() {
  late SupabaseClient client;
  late SupabaseMotorcycleRepository repository;
  late Future<http.Response> Function(http.Request) respond;
  late List<http.Request> calls;

  setUp(() {
    calls = [];
    client = SupabaseClient(
      'https://example.invalid',
      'demo',
      httpClient: MockClient((request) async {
        calls.add(request);
        final response = await respond(request);
        return http.Response(
          response.body,
          response.statusCode,
          request: request,
          headers: response.headers,
        );
      }),
    );
    repository = SupabaseMotorcycleRepository(client);
  });

  tearDown(() => client.dispose());

  Future<void> add({required bool succeeds}) async {
    final result = await repository.addMotorcycle(
      userId: 'owner',
      brand: 'Honda',
      model: 'Vario',
      productionYear: 2024,
      currentMileage: 100,
      setAsActive: true,
    );
    expect(result.isSuccess, succeeds);
  }

  test('Respons insert rusak tidak memicu pembuatan motor kedua', () async {
    respond = (_) async => jsonResponse('{}', 201);
    await add(succeeds: false);
    expect(calls, hasLength(1));
  });

  test(
    'Penolakan akses tidak memicu retry dengan data lebih sedikit',
    () async {
      respond = (_) async =>
          jsonResponse('{"code":"42501","message":"permission denied"}', 403);
      await add(succeeds: false);
      expect(calls, hasLength(1));
    },
  );

  test('Skema tanpa is_active tetap dapat menyimpan detail motor', () async {
    respond = (request) async {
      final payload = jsonDecode(request.body) as Map<String, dynamic>;
      if (payload.containsKey('is_active')) {
        return jsonResponse(
          '{"code":"PGRST204","message":"Missing column is_active"}',
          400,
        );
      }
      return jsonResponse(jsonEncode({...payload, 'id': 'vehicle'}), 201);
    };
    await add(succeeds: true);
    expect(calls, hasLength(2));
    expect(jsonDecode(calls.last.body), contains('engine_cc'));
  });

  test('Hapus tanpa baris yang berubah tidak dianggap berhasil', () async {
    respond = (_) async => jsonResponse('[]', 200);
    final result = await repository.deleteMotorcycle('missing');
    expect(result.exceptionOrNull, isA<NotFoundException>());
    expect(calls, hasLength(1));
  });
}
