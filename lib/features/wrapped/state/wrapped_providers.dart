// 독서 결산 상태 — 시계 + 내 서재 + 그 해 인용구 → [computeWrapped].

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../book/data/book_repository.dart';
import '../../book/state/book_providers.dart';
import '../../quote/data/quote_repository.dart';
import '../domain/reading_wrapped.dart';

/// 현재 시각. 테스트에서 시즌·연도를 고정하려고 주입한다.
final wrappedClockProvider = Provider<DateTime Function()>((_) => DateTime.now);

/// 결산 연도(1월이면 전년도) 통계.
///
/// 서재는 화면들과 같은 [myLibraryProvider]를 쓰되, 그 목록이 상한
/// ([kMyLibraryListLimit]권)까지 꽉 차 있으면 오래전에 담은 책이 잘렸을 수 있어 전체를
/// 다시 받는다. 그 해 완독이 0권이면 결산은 빈 상태라 인용구는 조회하지 않는다
/// (홈 배너가 시즌 내내 이 provider를 보므로).
///
/// 실패해도 자동 재시도하지 않는다 — Riverpod 3 기본(최대 10회, 약 38초)을 두면 서재
/// 재시도 뒤에 또 재시도해서 [다시 시도] 화면이 1분 넘게 늦게 뜬다. 서재 자체의
/// 일시 오류는 [myLibraryProvider]가 알아서 재시도한다.
final wrappedStatsProvider = FutureProvider.autoDispose<WrappedStats>(
  retry: _noRetry,
  (ref) async {
    final year = wrappedYearFor(ref.watch(wrappedClockProvider)());
    var library = await ref.watch(myLibraryProvider.future);
    if (library.length >= kMyLibraryListLimit) {
      library = await ref.read(bookRepositoryProvider).listMyLibraryAll();
    }
    if (!hasFinishedIn(year, library)) {
      return computeWrapped(year: year, library: library, quotes: const []);
    }
    final quotes = await ref
        .read(quoteRepositoryProvider)
        .listMyQuoteStamps(
          from: DateTime(year).toUtc(),
          to: DateTime(year + 1).toUtc(),
        );
    return computeWrapped(year: year, library: library, quotes: quotes);
  },
);

Duration? _noRetry(int retryCount, Object error) => null;
