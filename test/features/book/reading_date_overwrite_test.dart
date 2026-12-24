// 이미 적어 둔 시작일·완독일을 [오늘]로 조용히 덮어쓰지 않는지 — 오늘 날짜를 바로
// 적는 세 진입점(서재 길게 누르기 · 홈 [시작한 책 알려주기] · 서재 [책 추가]).

import 'dart:async';

import 'package:bookquote/features/book/data/book_repository.dart';
import 'package:bookquote/features/book/domain/book.dart';
import 'package:bookquote/features/book/domain/library_entry.dart';
import 'package:bookquote/features/book/domain/reading_dates.dart';
import 'package:bookquote/features/book/state/book_providers.dart';
import 'package:bookquote/features/book/state/book_search_controller.dart';
import 'package:bookquote/features/home/presentation/widgets/now_reading_row.dart';
import 'package:bookquote/features/library/library_screen.dart';
import 'package:bookquote/features/library/presentation/book_views/book_quick_actions_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mockito/mockito.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _book = Book(
  id: 'b1',
  isbn13: '9788937462672',
  title: '페스트',
  author: '알베르 카뮈',
);
final _march5 = DateTime(2026, 3, 5);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<_FakeRepo> pump(
    WidgetTester tester,
    Widget child, {
    ReadingDates dates = const ReadingDates(),
  }) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _FakeRepo(dates);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bookRepositoryProvider.overrideWithValue(repo),
          myLibraryProvider.overrideWith((ref) async {
            repo.libraryLoads++;
            return const <LibraryEntry>[];
          }),
          currentlyReadingProvider.overrideWith((ref) async => const []),
          bookSearchProvider.overrideWith(
            (ref) async => const BookSearchResult(
              cached: [_book],
              fresh: [],
              totalRemote: 0,
            ),
          ),
        ],
        child: MaterialApp.router(
          routerConfig: GoRouter(
            // 아래에 화면을 하나 깔아 둔다 — 시트를 닫다가 뒤 화면까지 닫는지 보려고.
            initialLocation: '/page',
            routes: [
              GoRoute(
                path: '/',
                builder: (_, _) => const Scaffold(body: Text('맨 아래 화면')),
                routes: [GoRoute(path: 'page', builder: (_, _) => child)],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return repo;
  }

  void expectWroteToday(_FakeRepo repo, ReadingDateKind kind) {
    expect(repo.dateWrites, hasLength(1));
    expect(repo.dateWrites.single.kind, kind);
    expect(
      formatReadingDate(repo.dateWrites.single.date!),
      formatReadingDate(DateTime.now()),
    );
  }

  group('서재 길게 누르기 시트', () {
    Future<_FakeRepo> openSheet(WidgetTester tester, ReadingDates dates) async {
      final repo = await pump(
        tester,
        Scaffold(
          body: Consumer(
            builder: (context, ref, _) {
              ref.watch(myLibraryProvider); // 서재 화면처럼 목록을 보고 있다.
              return TextButton(
                onPressed: () => showBookQuickActionsSheet(
                  context: context,
                  ref: ref,
                  book: _book,
                ),
                child: const Text('열기'),
              );
            },
          ),
        ),
        dates: dates,
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      return repo;
    }

    Future<void> tapFinished(WidgetTester tester) async {
      await tester.tap(find.text('다 읽음'));
      await tester.pumpAndSettle();
    }

    testWidgets('완독일이 있으면 [다 읽음]은 적힌 날짜를 보여 주며 묻고, 시트를 닫으면 안 바꾼다',
        (tester) async {
      final repo = await openSheet(tester, ReadingDates(finishedAt: _march5));

      await tapFinished(tester);
      expect(repo.dateWrites, isEmpty);
      expect(find.text('지금은 2026년 3월 5일로 적혀 있어요.'), findsOneWidget);
      expect(find.text('기억이 안 나요'), findsNothing);

      await tester.tapAt(const Offset(10, 10)); // 시트 바깥
      await tester.pumpAndSettle();
      expect(repo.dateWrites, isEmpty);
      expect(repo.statusWrites, isEmpty);
    });

    testWidgets('[오늘]을 고르면 오늘 완독으로 적는다', (tester) async {
      final repo = await openSheet(tester, ReadingDates(finishedAt: _march5));

      await tapFinished(tester);
      await tester.tap(find.text('오늘'));
      await tester.pumpAndSettle();

      expectWroteToday(repo, ReadingDateKind.finished);
      expect(find.text('다 읽음으로 표시했어요.'), findsOneWidget);
    });

    testWidgets('[날짜 고르기]에서 고른 날짜를 완독일로 적는다', (tester) async {
      final repo = await openSheet(tester, ReadingDates(finishedAt: _march5));

      await tapFinished(tester);
      await tester.tap(find.text('날짜 고르기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(repo.dateWrites, [
        (kind: ReadingDateKind.finished, date: DateTime(2026, 3, 2)),
      ]);
    });

    testWidgets('날짜가 없는 책의 [기억이 안 나요]는 날짜 없이 완독 상태만 적는다', (tester) async {
      final repo = await openSheet(tester, const ReadingDates());

      await tapFinished(tester);
      await tester.tap(find.text('기억이 안 나요'));
      await tester.pumpAndSettle();

      expect(repo.dateWrites, isEmpty);
      expect(repo.statusWrites, [ReadingStatus.finished]);
      expect(find.text('다 읽음으로 표시했어요.'), findsOneWidget);
    });

    testWidgets('시작일이 있는 책엔 [기억이 안 나요]가 없다', (tester) async {
      final repo = await openSheet(tester, ReadingDates(startedAt: _march5));

      await tapFinished(tester);

      expect(find.text('오늘'), findsOneWidget);
      expect(find.text('기억이 안 나요'), findsNothing);
      expect(repo.dateWrites, isEmpty);
    });

    testWidgets('시작일보다 앞선 완독일은 그 이유를 알려 준다', (tester) async {
      final repo = await openSheet(tester, ReadingDates(startedAt: _march5));
      repo.rejectDateRange = true;

      await tapFinished(tester);
      await tester.tap(find.text('오늘'));
      await tester.pumpAndSettle();

      expect(find.text('완독일은 시작일 이후여야 해요.'), findsOneWidget);
    });

    testWidgets('시작일이 있으면 [읽기 시작]도 묻는다', (tester) async {
      final repo = await openSheet(tester, ReadingDates(startedAt: _march5));

      await tester.tap(find.text('읽기 시작'));
      await tester.pumpAndSettle();

      expect(repo.dateWrites, isEmpty);
      expect(find.textContaining('2026년 3월 5일'), findsOneWidget);
    });

    testWidgets('시작일이 없는 책의 [읽기 시작]은 묻지 않고 바로 오늘로 적는다', (tester) async {
      final repo = await openSheet(tester, const ReadingDates());

      await tester.tap(find.text('읽기 시작'));
      await tester.pumpAndSettle();

      expect(find.text('오늘로 바꾸기'), findsNothing);
      expectWroteToday(repo, ReadingDateKind.started);
    });

    testWidgets('표시하면 서재 목록을 다시 불러온다', (tester) async {
      final repo = await openSheet(tester, const ReadingDates());
      final before = repo.libraryLoads;

      await tapFinished(tester);
      await tester.tap(find.text('오늘'));
      await tester.pumpAndSettle();

      expect(repo.libraryLoads, before + 1);
    });

    testWidgets('날짜를 불러오는 동안 두 번 눌러도 한 번만 묻는다', (tester) async {
      final repo = await openSheet(tester, ReadingDates(finishedAt: _march5));
      final gate = repo.holdDates();

      await tester.tap(find.text('다 읽음'));
      await tester.pump();
      await tester.tap(find.text('다 읽음'));
      await tester.pump();
      gate.complete();
      await tester.pumpAndSettle();

      expect(find.text('언제 다 읽었나요?'), findsOneWidget);
    });

    testWidgets('불러오는 중에 시트를 닫고 조회가 실패해도 뒤 화면은 닫히지 않는다', (tester) async {
      final repo = await openSheet(tester, const ReadingDates());
      final gate = repo.holdDates();

      await tester.tap(find.text('다 읽음'));
      await tester.pump();
      await tester.tapAt(const Offset(10, 10)); // 시트 바깥
      await tester.pumpAndSettle();
      gate.completeError(BookRepositoryException('FETCH_FAILED', '실패'));
      await tester.pumpAndSettle();

      expect(find.text('열기'), findsOneWidget);
      expect(repo.dateWrites, isEmpty);
    });

    testWidgets('저장하는 중에 시트를 닫아도 뒤 화면은 그대로, 성공으로 안내한다', (tester) async {
      final repo = await openSheet(tester, const ReadingDates());
      final gate = repo.holdWrites();

      await tapFinished(tester);
      await tester.tap(find.text('오늘'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10)); // 시트 바깥
      await tester.pumpAndSettle();
      gate.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('열기'), findsOneWidget);
      expect(find.text('다 읽음으로 표시했어요.'), findsOneWidget);
    });
  });

  testWidgets('홈 [시작한 책 알려주기] — 시작일이 있는 책을 고르면 묻고, [그대로 두기]는 안 바꾼다',
      (tester) async {
    final repo = await pump(
      tester,
      const Scaffold(body: NowReadingRow()),
      dates: ReadingDates(startedAt: _march5),
    );

    await tester.tap(find.text('＋ 시작한 책 알려주기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('페스트'));
    await tester.pumpAndSettle();
    expect(repo.dateWrites, isEmpty);

    await tester.tap(find.text('그대로 두기'));
    await tester.pumpAndSettle();
    expect(repo.dateWrites, isEmpty);
    expect(find.textContaining('오늘부터 읽고 있어요'), findsNothing);
  });

  testWidgets('홈 [시작한 책 알려주기] — [오늘로 바꾸기]를 고르면 오늘 시작으로 적는다', (tester) async {
    final repo = await pump(
      tester,
      const Scaffold(body: NowReadingRow()),
      dates: ReadingDates(startedAt: _march5),
    );

    await tester.tap(find.text('＋ 시작한 책 알려주기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('페스트'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('오늘로 바꾸기'));
    await tester.pumpAndSettle();

    expectWroteToday(repo, ReadingDateKind.started);
  });

  testWidgets('서재 [책 추가] → [읽고 있어요] — 시작일이 있는 책이면 묻고, [그대로 두기]는 아무것도 안 바꾼다',
      (tester) async {
    final repo = await pump(
      tester,
      const LibraryScreen(),
      dates: ReadingDates(startedAt: _march5),
    );

    await tester.tap(find.text('책 추가').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('페스트'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('읽고 있어요'));
    await tester.pumpAndSettle();
    expect(repo.dateWrites, isEmpty);

    await tester.tap(find.text('그대로 두기'));
    await tester.pumpAndSettle();
    expect(repo.dateWrites, isEmpty);
    expect(repo.libraryWrites, isEmpty);
  });

  testWidgets('서재 [책 추가] → [읽고 있어요] — [오늘로 바꾸기]를 고르면 담고 오늘 시작으로 적는다',
      (tester) async {
    final repo = await pump(
      tester,
      const LibraryScreen(),
      dates: ReadingDates(startedAt: _march5),
    );

    await tester.tap(find.text('책 추가').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('페스트'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('읽고 있어요'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('오늘로 바꾸기'));
    await tester.pumpAndSettle();

    expect(repo.libraryWrites, [ReadingStatus.reading]);
    expect(
      formatReadingDate(repo.libraryStarts.single!),
      formatReadingDate(DateTime.now()),
    );
  });
}

class _FakeRepo extends Mock implements BookRepository {
  _FakeRepo(this._dates);

  final ReadingDates _dates;
  final List<({ReadingDateKind kind, DateTime? date})> dateWrites = [];
  final List<ReadingStatus?> libraryWrites = [];
  final List<ReadingStatus> statusWrites = [];
  final List<DateTime?> libraryStarts = [];
  int libraryLoads = 0;
  bool rejectDateRange = false;
  Completer<void>? _datesGate;
  Completer<void>? _writesGate;

  /// 날짜 조회 / 날짜 저장을 반환된 completer가 끝날 때까지 붙잡아 둔다.
  Completer<void> holdDates() => _datesGate = Completer<void>();
  Completer<void> holdWrites() => _writesGate = Completer<void>();

  @override
  Future<ReadingDates> getReadingDates(String bookId) async {
    await _datesGate?.future;
    return _dates;
  }

  @override
  Future<void> setReadingDate({
    required String bookId,
    required ReadingDateKind kind,
    DateTime? date,
  }) async {
    if (rejectDateRange) {
      throw BookRepositoryException('VAL_DATE_RANGE', '거절');
    }
    // 시각은 저장되지 않는다(postgres date) — 날짜만 남긴다.
    dateWrites.add((kind: kind, date: DateUtils.dateOnly(date!)));
    await _writesGate?.future;
  }

  @override
  Future<void> setReadingStatus(String bookId, ReadingStatus status) async {
    statusWrites.add(status);
  }

  @override
  Future<void> addToLibrary(
    String bookId, {
    ReadingStatus? status,
    DateTime? startedAt,
    DateTime? finishedAt,
  }) async {
    libraryWrites.add(status);
    libraryStarts.add(startedAt);
  }
}
