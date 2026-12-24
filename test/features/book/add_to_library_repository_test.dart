// `addToLibrary`가 서버에 보내는 것 — 상태와 읽기 날짜를 요청 한 번에 담는지,
// 날짜 범위 거절을 알아보는지. 실제 SupabaseClient에 가짜 HTTP 응답을 물린다.

import 'dart:convert';

import 'package:bookquote/features/book/data/book_repository.dart';
import 'package:bookquote/features/book/domain/reading_dates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late List<Map<String, dynamic>> bodies;

  Future<BookRepository> signedInRepo({int status = 201, String body = ''}) async {
    bodies = [];
    final client = SupabaseClient(
      'http://localhost',
      'anon',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response(
          body,
          status,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);
    await client.auth.setInitialSession(jsonEncode({
      'access_token': 'test-token',
      'token_type': 'bearer',
      'user': {
        'id': 'u1',
        'app_metadata': <String, dynamic>{},
        'user_metadata': <String, dynamic>{},
        'aud': 'authenticated',
        'created_at': '2026-05-01T00:00:00Z',
      },
    }));
    return BookRepository(client);
  }

  test('상태와 날짜를 upsert 한 번에 보낸다', () async {
    final repo = await signedInRepo();

    await repo.addToLibrary(
      'b1',
      status: ReadingStatus.finished,
      startedAt: DateTime(2026, 3, 1, 23),
      finishedAt: DateTime(2026, 3, 5),
    );

    expect(bodies, [
      {
        'user_id': 'u1',
        'book_id': 'b1',
        'reading_status': 'finished',
        'started_at': '2026-03-01',
        'finished_at': '2026-03-05',
      },
    ]);
  });

  test('값이 없는 열은 보내지 않는다 — 적어 둔 날짜를 비우지 않게', () async {
    final repo = await signedInRepo();

    await repo.addToLibrary('b1');

    expect(bodies, [
      {'user_id': 'u1', 'book_id': 'b1'},
    ]);
  });

  test('날짜 범위 거절(23514)은 VAL_DATE_RANGE', () async {
    final repo = await signedInRepo(
      status: 400,
      body: jsonEncode({'code': '23514', 'message': 'check violation'}),
    );

    await expectLater(
      repo.addToLibrary('b1', finishedAt: DateTime(2026, 3, 5)),
      throwsA(
        isA<BookRepositoryException>()
            .having((e) => e.code, 'code', 'VAL_DATE_RANGE'),
      ),
    );
  });
}
