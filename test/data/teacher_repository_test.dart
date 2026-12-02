import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:adaptive_learning_app/core/error/app_exception.dart';
import 'package:adaptive_learning_app/data/repositories/teacher_repository_impl.dart';

class _MockSupabaseClient extends Mock implements SupabaseClient {}

class _MockAuth extends Mock implements GoTrueClient {}

const _teacher = User(
  id: 'guru-1',
  appMetadata: {},
  userMetadata: {},
  aud: '',
  createdAt: '2026-01-01T00:00:00Z',
);

void main() {
  late _MockSupabaseClient client;
  late _MockAuth auth;
  late SupabaseClient transport;
  late SupabaseTeacherRepository repository;
  late List<http.Request> requests;
  late http.Response response;

  setUp(() {
    requests = [];
    response = http.Response(
        jsonEncode([
          {
            'id': 'kelas-1',
            'teacher_id': 'guru-1',
            'name': 'Matematika 8B',
            'join_code': 'AB12CD',
          }
        ]),
        200,
        headers: {'content-type': 'application/json'});
    transport = SupabaseClient(
      'https://example.test',
      'test-key',
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response.bytes(
          response.bodyBytes,
          response.statusCode,
          headers: response.headers,
          request: request,
        );
      }),
    );
    client = _MockSupabaseClient();
    auth = _MockAuth();
    when(() => client.auth).thenReturn(auth);
    when(() => auth.currentUser).thenReturn(_teacher);
    when(() => client.from('classes'))
        .thenAnswer((_) => transport.from('classes'));
    repository = SupabaseTeacherRepository(client);
  });

  tearDown(() async => transport.dispose());

  test('edit hanya mengubah nama dan membatasi kelas ke guru aktif', () async {
    final updated = await repository.updateClass('kelas-1', ' Matematika 8B ');
    final request = requests.single;
    expect(request.method, 'PATCH');
    expect(request.url.path, '/rest/v1/classes');
    expect(request.url.queryParameters['id'], 'eq.kelas-1');
    expect(request.url.queryParameters['teacher_id'], 'eq.guru-1');
    expect(jsonDecode(request.body), {'name': 'Matematika 8B'});
    expect(updated.name, 'Matematika 8B');
    expect(updated.joinCode, 'AB12CD');
  });

  test('nama kosong ditolak sebelum mengirim permintaan', () async {
    await expectLater(
      repository.updateClass('kelas-1', '   '),
      throwsA(isA<AppException>().having(
          (e) => e.message, 'message', 'Nama kelas tidak boleh kosong.')),
    );
    expect(requests, isEmpty);
  });

  test('hapus hanya menyasar kelas milik guru aktif', () async {
    response = http.Response('[{"id":"kelas-1"}]', 200,
        headers: {'content-type': 'application/json'});
    await repository.deleteClass('kelas-1');
    final request = requests.single;
    expect(request.method, 'DELETE');
    expect(request.url.path, '/rest/v1/classes');
    expect(request.url.queryParameters['id'], 'eq.kelas-1');
    expect(request.url.queryParameters['teacher_id'], 'eq.guru-1');
    expect(request.url.queryParameters['select'], 'id');
  });

  for (final deleting in [false, true]) {
    final action = deleting ? 'hapus' : 'edit';
    Future<void> mutate() async {
      if (deleting) {
        await repository.deleteClass('kelas-1');
      } else {
        await repository.updateClass('kelas-1', 'Kelas Baru');
      }
    }

    test('$action menolak sesi yang sudah berakhir tanpa permintaan jaringan',
        () async {
      when(() => auth.currentUser).thenReturn(null);
      await expectLater(mutate(),
          throwsA(isA<AppException>().having((e) => e.code, 'code', 'auth')));
      expect(requests, isEmpty);
    });

    test('$action tidak melaporkan sukses bila tidak ada baris yang berubah',
        () async {
      response = http.Response('[]', 200,
          headers: {'content-type': 'application/json'});
      await expectLater(
          mutate(),
          throwsA(isA<AppException>().having(
            (e) => e.message,
            'message',
            'Kelas tidak ditemukan atau Anda tidak memiliki akses.',
          )));
      expect(requests, hasLength(1));
    });

    test('$action memetakan penolakan akses menjadi pesan aplikasi', () async {
      response = http.Response(
          jsonEncode({
            'code': '42501',
            'message': 'permission denied',
          }),
          403,
          headers: {'content-type': 'application/json'});
      await expectLater(
          mutate(),
          throwsA(isA<AppException>().having(
            (e) => e.message,
            'message',
            'Anda tidak memiliki akses untuk data ini.',
          )));
    });
  }
}
