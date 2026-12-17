// 결산 provider — 시계·서재·올해 인용구를 합쳐 computeWrapped에 넘긴다.
import 'package:bookquote/features/book/data/book_repository.dart';
import 'package:bookquote/features/book/domain/book.dart';
import 'package:bookquote/features/book/domain/library_entry.dart';
import 'package:bookquote/features/book/state/book_providers.dart';
import 'package:bookquote/features/quote/data/quote_repository.dart';
import 'package:bookquote/features/wrapped/domain/reading_wrapped.dart';
import 'package:bookquote/features/wrapped/state/wrapped_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeQuoteRepo implements QuoteRepository {
  final calls = <({DateTime from, DateTime to})>[];

  @override
  Future<List<QuoteStamp>> listMyQuoteStamps({
    required DateTime from,
    required DateTime to,
  }) async {
    calls.add((from: from, to: to));
    return [(bookId: 'a', createdAt: DateTime.utc(2026, 4, 1))];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBookRepo implements BookRepository {
  _FakeBookRepo(this.all);

  final List<LibraryEntry> all;
  int allCalls = 0;

  @override
  Future<List<LibraryEntry>> listMyLibraryAll() async {
    allCalls++;
    return all;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

LibraryEntry _unclassified(String id) => (
  book: Book(id: id, isbn13: '978000000000$id', title: '책 $id'),
  addedAt: DateTime.utc(2026, 1, 1, 3),
  startedAt: null,
  finishedAt: null,
  readingStatus: 'reading',
  rating: null,
);

LibraryEntry _finished(String id, DateTime at) => (
  book: Book(id: id, isbn13: '978000000000$id', title: '책 $id'),
  addedAt: DateTime.utc(2026, 1, 1, 3),
  startedAt: null,
  finishedAt: at,
  readingStatus: 'finished',
  rating: null,
);

void main() {
  test('wrappedStatsProvider — 시계·서재·인용구를 합쳐 계산', () async {
    final repo = _FakeQuoteRepo();
    final container = ProviderContainer(
      overrides: [
        wrappedClockProvider.overrideWithValue(() => DateTime(2027, 1, 5)),
        myLibraryProvider.overrideWith(
          (ref) async => [
            _finished('a', DateTime(2026, 3, 2)),
            _finished('b', DateTime(2026, 9, 9)),
          ],
        ),
        quoteRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);

    final stats = await container.read(wrappedStatsProvider.future);

    expect(stats.year, 2026);
    expect(stats.finishedBooks.map((b) => b.id), ['a', 'b']);
    expect(stats.quoteCount, 1);
    expect(repo.calls, hasLength(1));
    expect(repo.calls.single.from, DateTime(2026).toUtc());
    expect(repo.calls.single.to, DateTime(2027).toUtc());
  });

  test('그 해 완독이 0권이면 인용구는 조회하지 않는다', () async {
    final repo = _FakeQuoteRepo();
    final container = ProviderContainer(
      overrides: [
        wrappedClockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
        myLibraryProvider.overrideWith(
          (ref) async => [
            _unclassified('x'),
            _finished('old', DateTime(2025, 8, 1)),
          ],
        ),
        quoteRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);

    final stats = await container.read(wrappedStatsProvider.future);

    expect(stats.slides, isEmpty);
    expect(stats.quoteCount, 0);
    expect(repo.calls, isEmpty);
  });

  test('서재 목록이 상한까지 꽉 찼으면 전체를 다시 받아 센다', () async {
    // 최근 담은 500권은 모두 미분류, 그 너머(501번째)에 올해 완독 책이 있다.
    final recent = [
      for (var i = 0; i < kMyLibraryListLimit; i++) _unclassified('r$i'),
    ];
    final books = _FakeBookRepo([
      ...recent,
      _finished('deep', DateTime(2026, 2, 3)),
    ]);
    final container = ProviderContainer(
      overrides: [
        wrappedClockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
        myLibraryProvider.overrideWith((ref) async => recent),
        bookRepositoryProvider.overrideWithValue(books),
        quoteRepositoryProvider.overrideWithValue(_FakeQuoteRepo()),
      ],
    );
    addTearDown(container.dispose);

    final stats = await container.read(wrappedStatsProvider.future);

    expect(books.allCalls, 1);
    expect(stats.finishedBooks.map((b) => b.id), ['deep']);
  });

  test('상한보다 적으면 서재 전체 조회는 하지 않는다', () async {
    final books = _FakeBookRepo(const []);
    final container = ProviderContainer(
      overrides: [
        wrappedClockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
        myLibraryProvider.overrideWith(
          (ref) async => [_finished('a', DateTime(2026, 3, 2))],
        ),
        bookRepositoryProvider.overrideWithValue(books),
        quoteRepositoryProvider.overrideWithValue(_FakeQuoteRepo()),
      ],
    );
    addTearDown(container.dispose);

    await container.read(wrappedStatsProvider.future);

    expect(books.allCalls, 0);
  });
}
