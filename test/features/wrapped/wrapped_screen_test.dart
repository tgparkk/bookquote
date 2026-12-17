// 결산 화면 — 넘겨 보기·장 수·YES24 출처·빈 상태·공유 텍스트.
import 'package:bookquote/features/book/domain/book.dart';
import 'package:bookquote/features/profile/data/profile_repository.dart';
import 'package:bookquote/features/wrapped/data/wrapped_share.dart';
import 'package:bookquote/features/wrapped/domain/reading_wrapped.dart';
import 'package:bookquote/features/wrapped/presentation/slides/wrapped_slide.dart';
import 'package:bookquote/features/wrapped/presentation/wrapped_screen.dart';
import 'package:bookquote/features/wrapped/state/wrapped_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

WrappedStats _stats(int books, {int quotes = 0}) => WrappedStats(
  year: 2026,
  finishedBooks: [
    for (var i = 0; i < books; i++)
      Book(id: 'b$i', isbn13: '97800000000$i', title: '책 $i'),
  ],
  totalPages: 0,
  booksWithPages: 0,
  monthly: [books] + List.filled(11, 0),
  peakMonth: books == 0 ? null : 1,
  quoteCount: quotes,
  mostQuotedBook: null,
  mostQuotedCount: 0,
);

Future<void> _pump(WidgetTester tester, WrappedStats stats) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        wrappedClockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
        wrappedStatsProvider.overrideWith((ref) async => stats),
        myProfileProvider.overrideWith((ref) async => null),
      ],
      child: const MaterialApp(home: WrappedScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _inPreview(String text) =>
    find.descendant(of: find.byType(PageView), matching: find.text(text));

void main() {
  group('precache 범위', precacheScopeTests);

  testWidgets('완독 3권·인용구 0 → 4장, 넘기면 마무리 장, YES24 출처', (tester) async {
    await _pump(tester, _stats(3));

    expect(find.text('2026 독서 결산'), findsOneWidget);
    expect(
      tester.widget<WrappedPageDots>(find.byType(WrappedPageDots)).count,
      4,
    );
    expect(_inPreview('나의 2026 독서'), findsOneWidget);
    expect(find.text('도서 정보 제공: YES24'), findsOneWidget);

    for (var i = 0; i < 3; i++) {
      await tester.fling(find.byType(PageView), const Offset(-500, 0), 1500);
      await tester.pumpAndSettle();
    }
    expect(_inPreview('2027년에도 함께 읽어요'), findsOneWidget);
    expect(
      tester.widget<WrappedPageDots>(find.byType(WrappedPageDots)).index,
      3,
    );
  });

  testWidgets('캡처 무대 — 화면 밖 장마다 1080×1920 이미지로 찍힌다', (tester) async {
    await _pump(tester, _stats(3, quotes: 2));

    final boundaries = find.byWidgetPredicate(
      (w) => w is RepaintBoundary && w.child is WrappedSlideCanvas,
    );
    expect(boundaries, findsNWidgets(5));

    for (final element in boundaries.evaluate()) {
      final boundary = element.renderObject! as RenderRepaintBoundary;
      final image = await tester.runAsync(() => boundary.toImage());
      expect(image!.width, 1080);
      expect(image.height, 1920);
      image.dispose();
    }
  });

  testWidgets('완독 0권 → 빈 상태와 [서재로], 넘겨 보기 없음', (tester) async {
    await _pump(tester, _stats(0));

    expect(find.text('올해 완독한 책을 기록하면 결산을 만들어 드려요'), findsOneWidget);
    expect(find.text('서재로'), findsOneWidget);
    expect(find.byType(PageView), findsNothing);
  });

  test('공유 텍스트 — 결산 문구 + Play 직접 링크(utm_campaign=wrapped)', () {
    expect(
      buildWrappedShareText(2026),
      '나의 2026 독서 결산 · 책글귀\n'
      'https://play.google.com/store/apps/details?id=io.github.tgparkk.bookquote'
      '&referrer=utm_source%3Dshare_card%26utm_campaign%3Dwrapped',
    );
  });
}

// 리뷰 Important #1 — 미리 받는 표지는 격자에 실제로 보이는 것 + 가장 많이 인용한 책만.
void precacheScopeTests() {
  Book book(int i) => Book(
    id: 'b$i',
    isbn13: '97800000000$i',
    title: '책 $i',
    coverUrl: 'https://img/$i.jpg',
  );

  WrappedStats withBooks(int n, {Book? quoted}) => WrappedStats(
    year: 2026,
    finishedBooks: [for (var i = 0; i < n; i++) book(i)],
    totalPages: 0,
    booksWithPages: 0,
    monthly: List.filled(12, 0),
    peakMonth: null,
    quoteCount: quoted == null ? 0 : 1,
    mostQuotedBook: quoted,
    mostQuotedCount: quoted == null ? 0 : 1,
  );

  test('80권이면 앞 19권 표지 + 인용 책만 미리 받는다', () {
    final urls = wrappedPrecacheUrls(withBooks(80, quoted: book(50)));
    expect(urls, hasLength(20));
    expect(urls, contains('https://img/18.jpg'));
    expect(urls, isNot(contains('https://img/19.jpg')));
    expect(urls, contains('https://img/50.jpg'));
  });

  test('20권 이하면 전부', () {
    expect(wrappedPrecacheUrls(withBooks(20)), hasLength(20));
    expect(wrappedPrecacheUrls(withBooks(3)), hasLength(3));
  });
}
