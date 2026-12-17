// 결산 진입점 — 내 정보 타일·홈 배너는 12/1~1/31에만.
import 'package:bookquote/features/book/domain/book.dart';
import 'package:bookquote/features/wrapped/domain/reading_wrapped.dart';
import 'package:bookquote/features/wrapped/presentation/wrapped_entry.dart';
import 'package:bookquote/features/wrapped/state/wrapped_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

WrappedStats _stats(int books) => WrappedStats(
  year: 2026,
  finishedBooks: [
    for (var i = 0; i < books; i++)
      Book(id: 'b$i', isbn13: '97800000000$i', title: '책 $i'),
  ],
  totalPages: 0,
  booksWithPages: 0,
  monthly: List.filled(12, 0),
  peakMonth: null,
  quoteCount: 0,
  mostQuotedBook: null,
  mostQuotedCount: 0,
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  required DateTime now,
  int books = 1,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        wrappedClockProvider.overrideWithValue(() => now),
        wrappedStatsProvider.overrideWith((ref) async => _stats(books)),
      ],
      child: MaterialApp(home: Scaffold(body: child)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('WrappedMeTile', () {
    testWidgets('12월이면 올해 결산', (tester) async {
      await _pump(tester, const WrappedMeTile(), now: DateTime(2026, 12, 17));
      expect(find.text('2026 독서 결산'), findsOneWidget);
    });

    testWidgets('1월이면 전년도 결산', (tester) async {
      await _pump(tester, const WrappedMeTile(), now: DateTime(2027, 1, 20));
      expect(find.text('2026 독서 결산'), findsOneWidget);
    });

    testWidgets('2월부터는 안 보임', (tester) async {
      await _pump(tester, const WrappedMeTile(), now: DateTime(2027, 2, 1));
      expect(find.textContaining('독서 결산'), findsNothing);
    });
  });

  group('WrappedHomeBanner', () {
    testWidgets('시즌 + 올해 완독 1권 이상 → 배너', (tester) async {
      await _pump(
        tester,
        const WrappedHomeBanner(),
        now: DateTime(2026, 12, 17),
      );
      expect(find.text('2026 독서 결산이 나왔어요'), findsOneWidget);
    });

    testWidgets('시즌이어도 완독 0권이면 없음', (tester) async {
      await _pump(
        tester,
        const WrappedHomeBanner(),
        now: DateTime(2026, 12, 17),
        books: 0,
      );
      expect(find.textContaining('독서 결산'), findsNothing);
    });

    testWidgets('기간 밖(2월)이면 없음', (tester) async {
      await _pump(tester, const WrappedHomeBanner(), now: DateTime(2027, 2, 1));
      expect(find.textContaining('독서 결산'), findsNothing);
    });
  });
}
