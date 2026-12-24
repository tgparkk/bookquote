// 2026 독서 결산 — 집계 순수 함수.
import 'package:bookquote/features/book/domain/book.dart';
import 'package:bookquote/features/book/domain/library_entry.dart';
import 'package:bookquote/features/wrapped/domain/reading_wrapped.dart';
import 'package:flutter_test/flutter_test.dart';

Book _book(String id, {String? title, int? pages}) => Book(
  id: id,
  isbn13: '978000000000${id.hashCode % 10}',
  title: title ?? '책 $id',
  pageCount: pages,
);

LibraryEntry _entry(
  String id, {
  DateTime? addedAt,
  DateTime? startedAt,
  DateTime? finishedAt,
  String status = 'reading',
  int? pages,
  String? title,
}) => (
  book: _book(id, title: title, pages: pages),
  addedAt: addedAt ?? DateTime.utc(2026, 6, 1, 3),
  startedAt: startedAt,
  finishedAt: finishedAt,
  readingStatus: status,
  rating: null,
);

QuoteStamp _q(String? bookId, DateTime at) => (bookId: bookId, createdAt: at);

void main() {
  group('wrappedYearFor / isWrappedSeason', () {
    test('1월이면 전년도, 그 외엔 올해', () {
      expect(wrappedYearFor(DateTime(2027, 1, 10)), 2026);
      expect(wrappedYearFor(DateTime(2026, 12, 17)), 2026);
      expect(wrappedYearFor(DateTime(2026, 6, 1)), 2026);
    });

    test('12/1~1/31만 시즌', () {
      expect(isWrappedSeason(DateTime(2026, 12, 1)), isTrue);
      expect(isWrappedSeason(DateTime(2027, 1, 31, 23, 59)), isTrue);
      expect(isWrappedSeason(DateTime(2027, 2, 1)), isFalse);
      expect(isWrappedSeason(DateTime(2026, 11, 30, 23, 59)), isFalse);
    });
  });

  group('완독 판정·연도', () {
    test('완독일·날짜 없는 다 읽음은 포함, 다른 해·읽는 중·미분류는 제외', () {
      final stats = computeWrapped(
        year: 2026,
        library: [
          _entry('a', finishedAt: DateTime(2026, 3, 2)),
          _entry('b', finishedAt: DateTime(2025, 12, 30)),
          _entry('c', startedAt: DateTime(2026, 2, 1)),
          _entry('d', status: 'finished', addedAt: DateTime.utc(2026, 5, 1, 3)),
          _entry('e', status: 'reading', addedAt: DateTime.utc(2026, 5, 1, 3)),
        ],
        quotes: const [],
      );
      expect(stats.year, 2026);
      expect(stats.finishedBooks.map((b) => b.id), ['a', 'd']);
    });

    test('2027년 1월에 담아도 완독일을 2026년으로 고른 책은 2026 결산에 들어간다', () {
      final library = [
        _entry(
          'last-year',
          status: 'finished',
          addedAt: DateTime(2027, 1, 5),
          finishedAt: DateTime(2026, 11, 20),
        ),
      ];
      expect(hasFinishedIn(2026, library), isTrue);
      expect(
        computeWrapped(year: 2026, library: library, quotes: const [])
            .finishedBooks
            .map((b) => b.id),
        ['last-year'],
      );
    });

    test('날짜 없는 완독은 담은 시각을 현지 시각으로 바꿔 연도를 판정', () {
      final addedAt = DateTime.utc(2026, 12, 31, 15, 30);
      final library = [_entry('x', status: 'finished', addedAt: addedAt)];
      final localYear = addedAt.toLocal().year;

      expect(
        computeWrapped(
          year: localYear,
          library: library,
          quotes: const [],
        ).finishedBooks,
        hasLength(1),
      );
      expect(
        computeWrapped(
          year: localYear == 2026 ? 2027 : 2026,
          library: library,
          quotes: const [],
        ).finishedBooks,
        isEmpty,
      );
    });

    test('완독 시점 오름차순 (1월 → 12월)', () {
      final stats = computeWrapped(
        year: 2026,
        library: [
          _entry('nov', finishedAt: DateTime(2026, 11, 3)),
          _entry('feb', finishedAt: DateTime(2026, 2, 9)),
          _entry('jul', finishedAt: DateTime(2026, 7, 21)),
        ],
        quotes: const [],
      );
      expect(stats.finishedBooks.map((b) => b.id), ['feb', 'jul', 'nov']);
    });
  });

  test('쪽수 — 아는 책만 합산하고 몇 권 기준인지 센다', () {
    final stats = computeWrapped(
      year: 2026,
      library: [
        _entry('a', finishedAt: DateTime(2026, 1, 2), pages: 300),
        _entry('b', finishedAt: DateTime(2026, 1, 3)),
        _entry('c', finishedAt: DateTime(2026, 1, 4), pages: 120),
      ],
      quotes: const [],
    );
    expect(stats.totalPages, 420);
    expect(stats.booksWithPages, 2);
  });

  group('월별', () {
    test('달별 권수와 최다 달 — 동률이면 늦은 달', () {
      final stats = computeWrapped(
        year: 2026,
        library: [
          _entry('m3a', finishedAt: DateTime(2026, 3, 1)),
          _entry('m3b', finishedAt: DateTime(2026, 3, 20)),
          _entry('m8a', finishedAt: DateTime(2026, 8, 1)),
          _entry('m8b', finishedAt: DateTime(2026, 8, 30)),
          _entry('m1', finishedAt: DateTime(2026, 1, 15)),
        ],
        quotes: const [],
      );
      expect(stats.monthly, hasLength(12));
      expect(stats.monthly[0], 1);
      expect(stats.monthly[2], 2);
      expect(stats.monthly[7], 2);
      expect(stats.peakMonth, 8);
    });

    test('0권이면 최다 달 없음', () {
      final stats = computeWrapped(
        year: 2026,
        library: const [],
        quotes: const [],
      );
      expect(stats.peakMonth, isNull);
      expect(stats.monthly, List.filled(12, 0));
    });
  });

  group('인용구', () {
    final library = [
      _entry('A', finishedAt: DateTime(2026, 4, 1), title: '이방인'),
      _entry('B', finishedAt: DateTime(2026, 5, 1), title: '페스트'),
    ];

    test('올해 인용구만 세고, 가장 많이 인용한 책을 찾는다(책 없는 인용구는 개수만)', () {
      final stats = computeWrapped(
        year: 2026,
        library: library,
        quotes: [
          _q('A', DateTime.utc(2026, 2, 1)),
          _q('A', DateTime.utc(2026, 3, 1)),
          _q(null, DateTime.utc(2026, 4, 1)),
          _q('B', DateTime.utc(2025, 6, 1)),
        ],
      );
      expect(stats.quoteCount, 3);
      expect(stats.mostQuotedBook?.id, 'A');
      expect(stats.mostQuotedCount, 2);
    });

    test('동률이면 가장 최근에 인용한 책', () {
      final stats = computeWrapped(
        year: 2026,
        library: library,
        quotes: [
          _q('A', DateTime.utc(2026, 2, 1)),
          _q('B', DateTime.utc(2026, 9, 1)),
        ],
      );
      expect(stats.mostQuotedBook?.id, 'B');
      expect(stats.mostQuotedCount, 1);
    });

    test('서재에 없는 책이면 책은 null이고 개수는 유지', () {
      final stats = computeWrapped(
        year: 2026,
        library: library,
        quotes: [_q('Z', DateTime.utc(2026, 2, 1))],
      );
      expect(stats.quoteCount, 1);
      expect(stats.mostQuotedBook, isNull);
    });
  });

  // 연도 경계는 현지 시각 기준. 시각을 현지로 만든 뒤 UTC로 바꿔 넣으므로 실행 환경
  // 시간대(CI는 UTC, 로컬은 KST)와 상관없이 같은 뜻 — KST에선 UTC 날짜가 하루 어긋난다.
  group('연도 경계 (현지 12/31 밤 · 1/1 새벽)', () {
    final lateDec31 = DateTime(2026, 12, 31, 23, 30).toUtc();
    final earlyJan1 = DateTime(2027, 1, 1, 0, 30).toUtc();

    test('인용구 — 저장 시각을 현지로 바꿔 해를 가른다', () {
      final stats = computeWrapped(
        year: 2026,
        library: [_entry('a', finishedAt: DateTime(2026, 5, 1))],
        quotes: [_q('a', lateDec31), _q('a', earlyJan1)],
      );
      expect(stats.quoteCount, 1);
      expect(stats.mostQuotedCount, 1);
    });

    test('날짜 없는 완독 — 담은 시각이 현지 1/1 새벽이면 새해 책', () {
      final library = [
        _entry('dec', status: 'finished', addedAt: lateDec31),
        _entry('jan', status: 'finished', addedAt: earlyJan1),
      ];
      expect(
        computeWrapped(
          year: 2026,
          library: library,
          quotes: const [],
        ).finishedBooks.map((b) => b.id),
        ['dec'],
      );
      expect(
        computeWrapped(
          year: 2027,
          library: library,
          quotes: const [],
        ).finishedBooks.map((b) => b.id),
        ['jan'],
      );
    });

    test('12월 완독은 12월 막대, 1월 완독은 다음 해', () {
      final stats = computeWrapped(
        year: 2026,
        library: [
          _entry('a', finishedAt: DateTime(2026, 12, 31)),
          _entry('b', finishedAt: DateTime(2027, 1, 1)),
        ],
        quotes: const [],
      );
      expect(stats.monthly[11], 1);
      expect(stats.monthly.reduce((a, b) => a + b), 1);
    });
  });

  test('hasFinishedIn — 그 해 완독이 있는지(미분류·읽는 중·다른 해는 아님)', () {
    final library = [
      _entry('reading', startedAt: DateTime(2026, 2, 1)),
      _entry('unknown'),
      _entry('old', finishedAt: DateTime(2025, 7, 1)),
    ];
    expect(hasFinishedIn(2026, library), isFalse);
    expect(hasFinishedIn(2025, library), isTrue);
    expect(
      hasFinishedIn(2026, [
        ...library,
        _entry('new', status: 'finished', addedAt: DateTime(2026, 3, 1)),
      ]),
      isTrue,
    );
  });

  group('slides', () {
    test('완독 0권이면 장 없음', () {
      expect(
        computeWrapped(year: 2026, library: const [], quotes: const []).slides,
        isEmpty,
      );
    });

    test('완독 있고 인용구 0이면 남긴 문장 장 생략', () {
      final stats = computeWrapped(
        year: 2026,
        library: [_entry('a', finishedAt: DateTime(2026, 3, 2))],
        quotes: const [],
      );
      expect(stats.slides, [
        WrappedSlide.cover,
        WrappedSlide.covers,
        WrappedSlide.monthly,
        WrappedSlide.outro,
      ]);
    });

    test('인용구가 있으면 5장 전부', () {
      final stats = computeWrapped(
        year: 2026,
        library: [_entry('a', finishedAt: DateTime(2026, 3, 2))],
        quotes: [_q('a', DateTime.utc(2026, 3, 3))],
      );
      expect(stats.slides, WrappedSlide.values);
    });
  });
}
