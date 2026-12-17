// 결산 장 위젯 5종 — 1080×1920 캔버스에서 문구·생략 규칙·넘침 없음.
import 'package:bookquote/features/book/domain/book.dart';
import 'package:bookquote/features/wrapped/domain/reading_wrapped.dart';
import 'package:bookquote/features/wrapped/presentation/slides/wrapped_cover_tile.dart';
import 'package:bookquote/features/wrapped/presentation/slides/wrapped_slide.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Book _book(int i, {int? pages, String? title}) => Book(
  id: 'b$i',
  isbn13: '97800000${i.toString().padLeft(5, '0')}',
  title: title ?? '책 $i',
  pageCount: pages,
);

WrappedStats _stats({
  List<Book>? books,
  int totalPages = 0,
  int booksWithPages = 0,
  List<int>? monthly,
  int? peakMonth = 1,
  int quoteCount = 0,
  Book? mostQuotedBook,
  int mostQuotedCount = 0,
}) {
  final b = books ?? [for (var i = 0; i < 13; i++) _book(i)];
  return WrappedStats(
    year: 2026,
    finishedBooks: b,
    totalPages: totalPages,
    booksWithPages: booksWithPages,
    monthly: monthly ?? ([b.length] + List.filled(11, 0)),
    peakMonth: peakMonth,
    quoteCount: quoteCount,
    mostQuotedBook: mostQuotedBook,
    mostQuotedCount: mostQuotedCount,
  );
}

Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1080, 1920);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home: Center(child: child)));
  await tester.pump();
}

Widget _slide(WrappedSlide s, WrappedStats stats) =>
    WrappedSlideCanvas(slide: s, stats: stats, displayName: '느긋한 수달');

void main() {
  testWidgets('cover — 연도·권수·닉네임 워터마크', (tester) async {
    await _pump(tester, _slide(WrappedSlide.cover, _stats()));
    expect(tester.takeException(), isNull);
    expect(find.text('나의 2026 독서'), findsOneWidget);
    expect(find.text('13권'), findsOneWidget);
    expect(find.text('@느긋한 수달 · 책글귀'), findsOneWidget);
  });

  group('covers', () {
    testWidgets('총 쪽수와 몇 권 기준인지', (tester) async {
      final stats = _stats(
        books: [_book(1, pages: 300), _book(2), _book(3, pages: 120)],
        totalPages: 420,
        booksWithPages: 2,
      );
      await _pump(tester, _slide(WrappedSlide.covers, stats));
      expect(tester.takeException(), isNull);
      expect(find.text('총 420쪽'), findsOneWidget);
      expect(find.text('쪽수 확인된 2권 기준'), findsOneWidget);
    });

    testWidgets('천 단위 쉼표, 모두 알면 기준 문구 없음', (tester) async {
      final stats = _stats(
        books: [_book(1, pages: 4000), _book(2, pages: 210)],
        totalPages: 4210,
        booksWithPages: 2,
      );
      await _pump(tester, _slide(WrappedSlide.covers, stats));
      expect(find.text('총 4,210쪽'), findsOneWidget);
      expect(find.textContaining('쪽수 확인된'), findsNothing);
    });

    testWidgets('25권 → 표지 19칸 + "+6"', (tester) async {
      final stats = _stats(books: [for (var i = 0; i < 25; i++) _book(i)]);
      await _pump(tester, _slide(WrappedSlide.covers, stats));
      expect(tester.takeException(), isNull);
      expect(find.byType(WrappedCoverTile), findsNWidgets(19));
      expect(find.text('+6'), findsOneWidget);
    });

    testWidgets('쪽수를 하나도 모르면 총 쪽수 줄 없음', (tester) async {
      final stats = _stats(books: [_book(1), _book(2)]);
      await _pump(tester, _slide(WrappedSlide.covers, stats));
      expect(find.textContaining('총 '), findsNothing);
    });

    testWidgets('1권이면 표지를 장 가운데에', (tester) async {
      await _pump(
        tester,
        _slide(WrappedSlide.covers, _stats(books: [_book(1, pages: 200)])),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(WrappedCoverTile), findsOneWidget);
      final canvas = tester.getRect(find.byType(WrappedSlideCanvas));
      final tile = tester.getRect(find.byType(WrappedCoverTile));
      expect(tile.center.dx, moreOrLessEquals(canvas.center.dx, epsilon: 1));
      // 세로도 격자 영역(제목 아래 ~ 총 쪽수 위) 한가운데.
      final area = tester.getRect(
        find
            .ancestor(
              of: find.byType(WrappedCoverTile),
              matching: find.byType(Align),
            )
            .first,
      );
      expect(tile.center.dy, moreOrLessEquals(area.center.dy, epsilon: 1));
      expect(area.height, greaterThan(tile.height + 100));
    });
  });

  testWidgets('monthly — 가장 많이 읽은 달', (tester) async {
    final monthly = List<int>.filled(12, 0)
      ..[2] = 1
      ..[7] = 4;
    final stats = _stats(
      books: [for (var i = 0; i < 5; i++) _book(i)],
      monthly: monthly,
      peakMonth: 8,
    );
    await _pump(tester, _slide(WrappedSlide.monthly, stats));
    expect(tester.takeException(), isNull);
    expect(find.text('가장 많이 읽은 달: 8월 (4권)'), findsOneWidget);
  });

  group('quotes', () {
    testWidgets('개수 + 가장 많이 밑줄 그은 책(긴 제목도 넘침 없음)', (tester) async {
      final longTitle = '아주 긴 제목' * 8;
      final stats = _stats(
        quoteCount: 12,
        mostQuotedBook: _book(99, title: longTitle),
        mostQuotedCount: 5,
      );
      await _pump(tester, _slide(WrappedSlide.quotes, stats));
      expect(tester.takeException(), isNull);
      expect(find.text('올해 남긴 문장 12개'), findsOneWidget);
      expect(find.text('가장 많이 밑줄 그은 책'), findsOneWidget);
    });

    testWidgets('천 단위 쉼표', (tester) async {
      final stats = _stats(
        quoteCount: 1234,
        mostQuotedBook: _book(7),
        mostQuotedCount: 1001,
      );
      await _pump(tester, _slide(WrappedSlide.quotes, stats));
      expect(find.text('올해 남긴 문장 1,234개'), findsOneWidget);
      expect(find.text('1,001개 인용'), findsOneWidget);
    });

    testWidgets('책을 못 찾으면 개수만', (tester) async {
      final stats = _stats(quoteCount: 3);
      await _pump(tester, _slide(WrappedSlide.quotes, stats));
      expect(find.text('올해 남긴 문장 3개'), findsOneWidget);
      expect(find.text('가장 많이 밑줄 그은 책'), findsNothing);
    });
  });

  testWidgets('outro — 다음 해 인사', (tester) async {
    await _pump(tester, _slide(WrappedSlide.outro, _stats()));
    expect(tester.takeException(), isNull);
    expect(find.text('2027년에도 함께 읽어요'), findsOneWidget);
  });

  testWidgets('WrappedCoverTile — 표지 없으면 제목 전체를 쓴다', (tester) async {
    await _pump(
      tester,
      WrappedCoverTile(
        book: _book(1, title: '지하로부터의 수기'),
        width: 180,
        height: 260,
      ),
    );
    expect(find.text('지하로부터의 수기'), findsOneWidget);
  });

  testWidgets('onBookTap — 표지 칸을 누르면 그 책', (tester) async {
    Book? tapped;
    await _pump(
      tester,
      WrappedSlideCanvas(
        slide: WrappedSlide.covers,
        stats: _stats(
          books: [
            _book(1, title: '이방인'),
            _book(2),
          ],
        ),
        onBookTap: (b) => tapped = b,
      ),
    );
    await tester.tap(find.text('이방인'));
    expect(tapped?.id, 'b1');
  });
}
