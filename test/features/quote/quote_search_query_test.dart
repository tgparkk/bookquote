// 인용구 검색이 서버에 보내는 조건 — 연결한 책의 제목도 찾는지, 쉼표·괄호가 든
// 문장으로도 검색되는지, 제목 검색에 잠금 인용구가 섞이지 않는지.
// 실제 SupabaseClient에 가짜 HTTP 응답을 물려 요청 URL과 합친 결과를 본다.

import 'dart:convert';

import 'package:bookquote/features/quote/data/quote_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> _row(String id, String text, {required int day}) => {
      'id': id,
      'user_id': 'u1',
      'book_id': null,
      'text': text,
      'manual_book_text': null,
      'moods': <String>[],
      'is_private': false,
      'created_at': '2026-05-${day.toString().padLeft(2, '0')}T00:00:00Z',
      'updated_at': '2026-05-${day.toString().padLeft(2, '0')}T00:00:00Z',
      'book': null,
    };

void main() {
  late List<Uri> requests;

  /// 본문·직접 적은 책 이름 검색에는 [byText], 연결한 책 제목 검색에는 [byTitle]로 답한다.
  Future<QuoteRepository> signedInRepo({
    List<Map<String, dynamic>> byText = const [],
    List<Map<String, dynamic>> byTitle = const [],
  }) async {
    requests = [];
    final client = SupabaseClient(
      'http://localhost',
      'anon',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request.url);
        final isTitle = request.url.queryParameters.containsKey('book.title');
        return http.Response.bytes(
          utf8.encode(jsonEncode(isTitle ? byTitle : byText)),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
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
    return QuoteRepository(client);
  }

  test('연결한 책의 제목으로도 찾고, 본문 결과와 합쳐 최신순·중복 없이 돌려준다', () async {
    final repo = await signedInRepo(
      byText: [_row('q3', '본문 일치', day: 3), _row('q1', '둘 다 일치', day: 1)],
      byTitle: [_row('q2', '제목 일치', day: 2), _row('q1', '둘 다 일치', day: 1)],
    );

    final found = await repo.searchMyQuotesWithBook('페스트');

    expect(found.map((r) => r.quote.id), ['q3', 'q2', 'q1']);
  });

  test('합친 결과도 limit을 넘지 않는다', () async {
    final repo = await signedInRepo(
      byText: [_row('q3', '가', day: 3), _row('q1', '나', day: 1)],
      byTitle: [_row('q2', '다', day: 2)],
    );

    final found = await repo.searchMyQuotesWithBook('페스트', limit: 2);

    expect(found.map((r) => r.quote.id), ['q3', 'q2']);
  });

  test('제목 검색은 잠금 인용구를 뺀다', () async {
    final repo = await signedInRepo();

    await repo.searchMyQuotesWithBook('페스트');

    final title = requests
        .singleWhere((u) => u.queryParameters.containsKey('book.title'));
    expect(title.queryParameters['book.title'], 'ilike.%페스트%');
    expect(title.queryParameters['is_private'], 'eq.false');
    expect(title.queryParameters['user_id'], 'eq.u1');
    // inner가 아니면 제목이 안 맞는 인용구도 책만 비운 채 전부 돌아온다.
    expect(title.queryParameters['select'], contains('books!inner('));
  });

  test('쉼표·따옴표·%가 든 문장은 따옴표로 감싸 하나의 값으로 보낸다', () async {
    final repo = await signedInRepo();

    await repo.searchMyQuotesWithBook('채로도, "그" 100%');

    final or = requests
        .map((u) => u.queryParameters['or'])
        .whereType<String>()
        .single;
    const value = r'"%채로도, \"그\" 100\\%%"';
    expect(or, '(text.ilike.$value,manual_book_text.ilike.$value)');
  });
}
