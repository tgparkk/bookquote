// 1.5.1 Crashlytics BookRepositoryException(UPSTREAM) 회귀 테스트.
//
// 검색 Provider는 캐시 조회와 알라딘 검색을 동시에 시작한다. 알라딘이 먼저
// 실패하면 그 오류가 '처리되지 않은 오류'로 새면 안 되고(→ fatal 크래시 기록),
// Riverpod 기본 재시도로 Edge Function이 여러 번 불려서도 안 된다.

import 'dart:async';

import 'package:bookquote/features/book/data/aladin_dto.dart';
import 'package:bookquote/features/book/data/book_repository.dart';
import 'package:bookquote/features/book/domain/book.dart';
import 'package:bookquote/features/book/state/book_search_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// 캐시 조회는 느리고, 알라딘 검색은 곧바로 실패하는 저장소.
class _SlowCacheFailingRemoteRepo implements BookRepository {
  int searchCalls = 0;

  @override
  Future<List<Book>> findCachedByQuery(String query, {int limit = 5}) async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    return const [];
  }

  @override
  Future<AladinSearchResponse> searchBooks({
    required String query,
    int page = 1,
    int size = 20,
  }) async {
    searchCalls++;
    throw BookRepositoryException('UPSTREAM', 'edge 502');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('알라딘 실패는 Provider 에러로만 전달되고 처리되지 않은 오류로 새지 않는다', () async {
    final repo = _SlowCacheFailingRemoteRepo();
    final uncaughtErrors = <Object>[];
    Object? providerError;
    final done = Completer<void>();

    runZonedGuarded(() async {
      final container = ProviderContainer(
        overrides: [bookRepositoryProvider.overrideWithValue(repo)],
      );
      final sub = container.listen(bookSearchProvider, (_, _) {});
      container.read(bookSearchQueryProvider.notifier).update('데미안');
      try {
        await container.read(bookSearchProvider.future);
      } catch (e) {
        providerError = e;
      }
      // 재시도가 있었다면 첫 재시도(200ms)가 돌 만큼 기다린다.
      await Future<void>.delayed(const Duration(milliseconds: 500));
      sub.close();
      container.dispose();
      done.complete();
    }, (error, _) => uncaughtErrors.add(error));

    await done.future;

    expect(uncaughtErrors, isEmpty);
    expect(providerError, isA<BookRepositoryException>());
    expect((providerError! as BookRepositoryException).code, 'UPSTREAM');
    expect(repo.searchCalls, 1);
  });
}
