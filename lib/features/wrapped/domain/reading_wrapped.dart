// 독서 결산(Wrapped) 집계 — 순수 함수.
//
// 설계: docs/superpowers/specs/2026-12-17-reading-wrapped-design.md §6.
// 완독 판정은 서재와 같은 `libraryStatusOf`, 완독 시점은 완독일 → 없으면 담은
// 시각(현지 시각). `tool/growth_weekly.sql`의 완독 집계와 같은 기준이다.

import '../../book/domain/book.dart';
import '../../book/domain/library_entry.dart';
import '../../book/domain/reading_dates.dart';

/// 인용구 한 개의 집계용 최소 정보(본문은 쓰지 않는다 — 잠긴 인용구도 개수에 포함).
typedef QuoteStamp = ({String? bookId, DateTime createdAt});

/// 결산 장 순서. [WrappedStats.slides]가 데이터에 따라 일부를 뺀다.
enum WrappedSlide { cover, covers, monthly, quotes, outro }

/// 1월이면 전년도 결산, 그 외에는 올해 결산.
int wrappedYearFor(DateTime nowLocal) =>
    nowLocal.month == 1 ? nowLocal.year - 1 : nowLocal.year;

/// 결산 진입점이 보이는 기간 — 현지 시각 12/1~1/31.
bool isWrappedSeason(DateTime nowLocal) =>
    nowLocal.month == 12 || nowLocal.month == 1;

/// 결산에서 쓰는 완독 시점(현지 시각) — 완독일, 없으면 담은 시각. 완독이 아니면 null.
DateTime? wrappedFinishedAt(LibraryEntry e) {
  if (libraryStatusOf(e) != ReadingStatus.finished) return null;
  return e.finishedAt ?? e.addedAt.toLocal();
}

/// [year]에 완독한 책이 한 권이라도 있는지 — 없으면 결산은 빈 상태라 인용구를 셀 필요가 없다.
bool hasFinishedIn(int year, List<LibraryEntry> library) =>
    library.any((e) => wrappedFinishedAt(e)?.year == year);

class WrappedStats {
  const WrappedStats({
    required this.year,
    required this.finishedBooks,
    required this.totalPages,
    required this.booksWithPages,
    required this.monthly,
    required this.peakMonth,
    required this.quoteCount,
    required this.mostQuotedBook,
    required this.mostQuotedCount,
  });

  final int year;

  /// 결산 연도에 완독한 책 — 완독 시점 오름차순.
  final List<Book> finishedBooks;

  /// [finishedBooks] 중 쪽수를 아는 책의 쪽수 합.
  final int totalPages;

  /// 쪽수를 아는 책 수.
  final int booksWithPages;

  /// 달별 완독 권수, 길이 12 — `[0]`이 1월.
  final List<int> monthly;

  /// 가장 많이 읽은 달(1~12, 동률이면 늦은 달). 완독 0권이면 null.
  final int? peakMonth;

  /// 결산 연도에 저장한 인용구 수.
  final int quoteCount;

  /// 그 해 가장 많이 인용한 책(동률이면 가장 최근 인용). 서재에 없으면 null.
  final Book? mostQuotedBook;
  final int mostQuotedCount;

  /// 보여 줄 장. 완독 0권이면 비어 있고(빈 상태), 인용구 0이면 남긴 문장 장을 뺀다.
  List<WrappedSlide> get slides {
    if (finishedBooks.isEmpty) return const [];
    return [
      WrappedSlide.cover,
      WrappedSlide.covers,
      WrappedSlide.monthly,
      if (quoteCount > 0) WrappedSlide.quotes,
      WrappedSlide.outro,
    ];
  }
}

/// [year] 결산을 계산한다.
WrappedStats computeWrapped({
  required int year,
  required List<LibraryEntry> library,
  required List<QuoteStamp> quotes,
}) {
  final finished = <({Book book, DateTime at})>[];
  for (final e in library) {
    final at = wrappedFinishedAt(e);
    if (at != null && at.year == year) finished.add((book: e.book, at: at));
  }
  finished.sort((a, b) => a.at.compareTo(b.at));

  final monthly = List<int>.filled(12, 0);
  var totalPages = 0;
  var booksWithPages = 0;
  for (final f in finished) {
    monthly[f.at.month - 1]++;
    final pages = f.book.pageCount;
    if (pages != null) {
      totalPages += pages;
      booksWithPages++;
    }
  }

  int? peakMonth;
  for (var m = 0; m < 12; m++) {
    if (monthly[m] > 0 &&
        (peakMonth == null || monthly[m] >= monthly[peakMonth - 1])) {
      peakMonth = m + 1;
    }
  }

  final yearQuotes = quotes
      .where((q) => q.createdAt.toLocal().year == year)
      .toList();
  final counts = <String, int>{};
  final lastQuotedAt = <String, DateTime>{};
  for (final q in yearQuotes) {
    final id = q.bookId;
    if (id == null) continue;
    counts[id] = (counts[id] ?? 0) + 1;
    final prev = lastQuotedAt[id];
    if (prev == null || q.createdAt.isAfter(prev)) {
      lastQuotedAt[id] = q.createdAt;
    }
  }
  String? topId;
  for (final id in counts.keys) {
    if (topId == null ||
        counts[id]! > counts[topId]! ||
        (counts[id] == counts[topId] &&
            lastQuotedAt[id]!.isAfter(lastQuotedAt[topId]!))) {
      topId = id;
    }
  }
  Book? topBook;
  if (topId != null) {
    for (final e in library) {
      if (e.book.id == topId) {
        topBook = e.book;
        break;
      }
    }
  }

  return WrappedStats(
    year: year,
    finishedBooks: [for (final f in finished) f.book],
    totalPages: totalPages,
    booksWithPages: booksWithPages,
    monthly: monthly,
    peakMonth: peakMonth,
    quoteCount: yearQuotes.length,
    mostQuotedBook: topBook,
    mostQuotedCount: topId == null ? 0 : counts[topId]!,
  );
}
