// 결산 화면 — 넘겨 보기·장 수·YES24 출처·빈 상태·오류 재시도·공유 텍스트·캡처.
import 'dart:typed_data';
import 'dart:ui' as ui;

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

Future<void> _pump(
  WidgetTester tester,
  WrappedStats stats, {
  Future<WrappedStats> Function()? load,
  DateTime? now,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      // Riverpod 3 기본 자동 재시도를 끈다 — 실패 화면을 그대로 보려고.
      retry: (_, _) => null,
      overrides: [
        wrappedClockProvider.overrideWithValue(
          () => now ?? DateTime(2026, 12, 17),
        ),
        wrappedStatsProvider.overrideWith(
          (ref) => load == null ? Future.value(stats) : load(),
        ),
        myProfileProvider.overrideWith((ref) async => null),
      ],
      child: const MaterialApp(home: WrappedScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

/// (x, y) 픽셀이 [c]와 같은 색인지 — RGBA 바이트로 비교.
bool _pixelIs(ByteData rgba, int width, int x, int y, Color c) {
  final i = (y * width + x) * 4;
  int ch(double v) => (v * 255).round();
  return rgba.getUint8(i) == ch(c.r) &&
      rgba.getUint8(i + 1) == ch(c.g) &&
      rgba.getUint8(i + 2) == ch(c.b) &&
      rgba.getUint8(i + 3) == 255;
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

  testWidgets('캡처 무대 — 화면 밖 장마다 1080×1920, 장의 배경색이 실제로 찍힌다', (tester) async {
    await _pump(tester, _stats(3, quotes: 2));

    final boundaries = find.byWidgetPredicate(
      (w) => w is RepaintBoundary && w.child is WrappedSlideCanvas,
    );
    expect(boundaries, findsNWidgets(5));

    // 무대 순서 = 장 순서: 표지(진한) · 격자 · 월별 · 문장(밝은) · 마무리(진한).
    const tones = [
      WrappedTone.dark,
      WrappedTone.light,
      WrappedTone.light,
      WrappedTone.light,
      WrappedTone.dark,
    ];
    final elements = boundaries.evaluate().toList();
    for (var i = 0; i < elements.length; i++) {
      final boundary = elements[i].renderObject! as RenderRepaintBoundary;
      final image = (await tester.runAsync(() => boundary.toImage()))!;
      expect(image.width, 1080);
      expect(image.height, 1920);
      final rgba = (await tester.runAsync(
        () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
      ))!;
      // 왼쪽 위 여백(글자·워터마크 없는 곳)은 그 장의 배경색, 투명 아님.
      expect(
        _pixelIs(rgba, 1080, 20, 20, tones[i].background),
        isTrue,
        reason: '장 $i 배경',
      );
      image.dispose();
    }
    // 진한 장과 밝은 장의 배경이 실제로 달라야 위 검사가 장을 구분한다.
    expect(WrappedTone.dark.background, isNot(WrappedTone.light.background));
  });

  testWidgets('불러오기 실패 → [다시 시도]로 다시 불러온다', (tester) async {
    var calls = 0;
    await _pump(
      tester,
      _stats(2),
      load: () async {
        calls++;
        if (calls == 1) throw Exception('network');
        return _stats(2);
      },
    );

    expect(find.text('결산을 불러오지 못했어요.'), findsOneWidget);
    expect(find.byType(PageView), findsNothing);

    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();

    expect(calls, 2);
    expect(find.text('결산을 불러오지 못했어요.'), findsNothing);
    expect(_inPreview('나의 2026 독서'), findsOneWidget);
  });

  testWidgets('[전체 공유] 중 표시는 그 버튼 자리에 — 아래 [이 장 공유하기]엔 없음', (tester) async {
    await _pump(tester, _stats(2));

    await tester.tap(find.text('전체 공유'));
    await tester.pump();

    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(FilledButton),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsNothing,
    );
    expect(find.byIcon(Icons.ios_share), findsOneWidget);
  });

  testWidgets('완독 0권 → 빈 상태와 [서재로], 넘겨 보기 없음', (tester) async {
    await _pump(tester, _stats(0));

    expect(find.text('2026년에 다 읽은 책을 담으면 결산을 만들어 드려요'), findsOneWidget);
    expect(find.textContaining('작년에 읽은 책은'), findsNothing);
    expect(find.text('서재로'), findsOneWidget);
    expect(find.byType(PageView), findsNothing);
  });

  testWidgets('1월의 빈 상태 — 작년 결산이라 완독일을 작년 날짜로 고르라고 안내', (tester) async {
    await _pump(tester, _stats(0), now: DateTime(2027, 1, 5));

    expect(find.text('2026년에 다 읽은 책을 담으면 결산을 만들어 드려요'), findsOneWidget);
    expect(find.text('작년에 읽은 책은 완독일을 2026년 날짜로 골라 주세요.'), findsOneWidget);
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
