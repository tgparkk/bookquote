// 책 담기 공통 흐름 — 서재 [책 추가] · 책 상세 [서재에 담기] · 빈 홈 [＋ 책 담기].
// "읽었어요"로 담으면 완독일을 묻는다(없으면 결산이 담은 시각을 완독 시점으로 쓴다).

import 'package:bookquote/app/auth_state_provider.dart';
import 'package:bookquote/features/book/data/book_repository.dart';
import 'package:bookquote/features/book/domain/book.dart';
import 'package:bookquote/features/book/domain/library_entry.dart';
import 'package:bookquote/features/book/domain/reading_dates.dart';
import 'package:bookquote/features/book/presentation/widgets/library_actions.dart';
import 'package:bookquote/features/book/state/book_providers.dart';
import 'package:bookquote/features/book/state/book_search_controller.dart';
import 'package:bookquote/features/home/home_screen.dart';
import 'package:bookquote/features/library/library_screen.dart';
import 'package:bookquote/features/wrapped/state/wrapped_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mockito/mockito.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _book = Book(
  id: 'b1',
  isbn13: '9788937462672',
  title: '페스트',
  author: '알베르 카뮈',
);
final _march5 = DateTime(2026, 3, 5);

/// 담기 진입점 하나 — 화면과, 상태 시트가 뜨기까지 누르는 것들.
typedef _Path = ({
  String name,
  Widget screen,
  List<String> taps,
  String? snackAction,
});

const List<_Path> _paths = [
  (
    name: '서재 [책 추가]',
    screen: LibraryScreen(),
    taps: ['책 추가', '페스트'],
    snackAction: '열기',
  ),
  (
    name: '책 상세 [서재에 담기]',
    screen: Scaffold(body: LibraryActionButton(book: _book, prominent: false)),
    taps: ['서재에 담기'],
    snackAction: '서재 보기',
  ),
  (
    name: '책 상세 [내 서재에 담기]',
    screen: Scaffold(body: LibraryActionButton(book: _book, prominent: true)),
    taps: ['내 서재에 담기'],
    snackAction: '서재 보기',
  ),
  (
    name: '빈 홈 [＋ 책 담기]',
    screen: HomeScreen(),
    taps: ['＋ 책 담기', '페스트'],
    snackAction: null,
  ),
];

/// 담는 동안 버튼의 스피너가 계속 돌아 pumpAndSettle은 끝나지 않는다.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).last);
  await _settle(tester);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<_FakeRepo> openStatusSheet(
    WidgetTester tester,
    _Path path, {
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
          wrappedClockProvider.overrideWithValue(() => DateTime(2026, 9, 15)),
          currentSessionProvider.overrideWithValue(
            Session(
              accessToken: 'token',
              tokenType: 'bearer',
              user: const User(
                id: 'u1',
                appMetadata: {},
                userMetadata: {},
                aud: 'authenticated',
                createdAt: '2026-01-01',
              ),
            ),
          ),
          isInLibraryProvider('b1').overrideWith((ref) async => false),
          myLibraryProvider.overrideWith((ref) async => const <LibraryEntry>[]),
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
            routes: [GoRoute(path: '/', builder: (_, _) => path.screen)],
          ),
        ),
      ),
    );
    await _settle(tester);
    for (final t in path.taps) {
      await _tap(tester, t);
    }
    expect(find.text('어떻게 담을까요?'), findsOneWidget);
    return repo;
  }

  for (final path in _paths) {
    group(path.name, () {
      testWidgets('읽었어요 → 날짜 고르기 → 고른 날짜를 완독일로 적고 담는다', (tester) async {
        final repo = await openStatusSheet(tester, path);

        await _tap(tester, '읽었어요');
        expect(find.text('언제 다 읽었나요?'), findsOneWidget);
        expect(repo.calls, isEmpty);
        await _tap(tester, '날짜 고르기');
        await _tap(tester, '1');
        await _tap(tester, 'OK');

        final now = DateTime.now();
        // 완독일을 먼저 — 거절되면 아무것도 담기지 않게.
        expect(repo.calls, [
          'finished:${formatReadingDate(DateTime(now.year, now.month))}',
          'add:finished',
        ]);
        expect(find.text('"페스트" 읽은 책으로 담았어요'), findsOneWidget);
        if (path.snackAction != null) {
          expect(
            find.widgetWithText(SnackBarAction, path.snackAction!),
            findsOneWidget,
          );
        }
      });

      testWidgets('읽었어요 → 기억이 안 나요 → 날짜 없이 담는다', (tester) async {
        final repo = await openStatusSheet(tester, path);

        await _tap(tester, '읽었어요');
        await _tap(tester, '기억이 안 나요');

        expect(repo.calls, ['add:finished']);
      });

      testWidgets('읽었어요 → 완독 시트를 닫으면 아무것도 저장하지 않는다', (tester) async {
        final repo = await openStatusSheet(tester, path);

        await _tap(tester, '읽었어요');
        await tester.tapAt(const Offset(10, 10)); // 시트 바깥
        await _settle(tester);

        expect(find.text('언제 다 읽었나요?'), findsNothing);
        expect(repo.calls, isEmpty);
      });
    });
  }

  final library = _paths.first;

  testWidgets('시작일보다 앞선 완독일 → 이유를 알리고 담지 않는다', (tester) async {
    final repo = await openStatusSheet(tester, library);
    repo.rejectDateRange = true;

    await _tap(tester, '읽었어요');
    await _tap(tester, '오늘');

    expect(find.text('완독일은 시작일 이후여야 해요.'), findsOneWidget);
    expect(repo.calls, isEmpty);
  });

  testWidgets('적힌 완독일은 보여 주고, 시트를 닫으면 그대로 둔다', (tester) async {
    final repo = await openStatusSheet(
      tester,
      library,
      dates: ReadingDates(finishedAt: _march5),
    );

    await _tap(tester, '읽었어요');
    expect(find.text('지금은 2026년 3월 5일로 적혀 있어요.'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await _settle(tester);

    expect(repo.calls, isEmpty);
  });

  testWidgets('시작일만 있는 책엔 [기억이 안 나요]가 없다 — 날짜 없이는 읽는 중으로 남는다',
      (tester) async {
    await openStatusSheet(
      tester,
      library,
      dates: ReadingDates(startedAt: _march5),
    );

    await _tap(tester, '읽었어요');

    expect(find.text('오늘'), findsOneWidget);
    expect(find.text('기억이 안 나요'), findsNothing);
  });

  testWidgets('읽고 싶어요 → 날짜를 묻지 않고 담는다', (tester) async {
    final repo = await openStatusSheet(tester, library);

    await _tap(tester, '읽고 싶어요');

    expect(repo.calls, ['add:wishlist']);
    expect(find.text('"페스트" 읽고 싶은 책으로 담았어요'), findsOneWidget);
  });
}

class _FakeRepo extends Mock implements BookRepository {
  _FakeRepo(this._dates);

  final ReadingDates _dates;

  /// 저장 호출을 순서대로.
  final List<String> calls = [];
  bool rejectDateRange = false;

  @override
  Future<ReadingDates> getReadingDates(String bookId) async => _dates;

  @override
  Future<void> setReadingDate({
    required String bookId,
    required ReadingDateKind kind,
    DateTime? date,
  }) async {
    if (rejectDateRange) {
      throw BookRepositoryException('VAL_DATE_RANGE', '거절');
    }
    calls.add('${kind.name}:${formatReadingDate(date!)}');
  }

  @override
  Future<void> addToLibrary(String bookId, {ReadingStatus? status}) async {
    calls.add('add:${status?.name}');
  }
}
