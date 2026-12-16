// 결산 provider — 시계·서재·올해 인용구를 합쳐 computeWrapped에 넘긴다.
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
}
