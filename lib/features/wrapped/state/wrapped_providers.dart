// 독서 결산 상태 — 시계 + 내 서재 + 그 해 인용구 → [computeWrapped].

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../book/state/book_providers.dart';
import '../../quote/data/quote_repository.dart';
import '../domain/reading_wrapped.dart';

/// 현재 시각. 테스트에서 시즌·연도를 고정하려고 주입한다.
final wrappedClockProvider = Provider<DateTime Function()>((_) => DateTime.now);

/// 결산 연도(1월이면 전년도) 통계.
final wrappedStatsProvider = FutureProvider.autoDispose<WrappedStats>((
  ref,
) async {
  final year = wrappedYearFor(ref.watch(wrappedClockProvider)());
  final library = await ref.watch(myLibraryProvider.future);
  final quotes = await ref
      .read(quoteRepositoryProvider)
      .listMyQuoteStamps(
        from: DateTime(year).toUtc(),
        to: DateTime(year + 1).toUtc(),
      );
  return computeWrapped(year: year, library: library, quotes: quotes);
});
