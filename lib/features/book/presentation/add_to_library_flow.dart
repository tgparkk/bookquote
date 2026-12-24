// 책 담기 공통 흐름 — 상태 시트 → (필요하면) 날짜 확인 → 저장 → 안내.
//
// 서재 [책 추가] · 책 상세 [서재에 담기] · 빈 홈 [＋ 책 담기]가 함께 쓴다.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/app_snackbar.dart';
import '../../library/state/calendar_providers.dart';
import '../data/book_repository.dart';
import '../domain/book.dart';
import '../domain/reading_dates.dart';
import '../state/book_providers.dart';
import 'widgets/add_book_status_sheet.dart';
import 'widgets/finished_date_sheet.dart';
import 'widgets/reading_date_overwrite_dialog.dart';

/// 담았으면 true, 취소·실패면 false. [action]은 성공 안내에 붙는다.
Future<bool> addBookToLibraryFlow(
  BuildContext context,
  WidgetRef ref, {
  required Book book,
  SnackBarAction? action,
}) async {
  final status = await showAddBookStatusSheet(context, book: book);
  if (status == null || !context.mounted) return false;

  // 저장하는 사이 화면이 사라질 수 있어 ref 대신 쓸 것들을 미리 잡아 둔다.
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final repo = ref.read(bookRepositoryProvider);
  try {
    DateTime? finished;
    if (status == ReadingStatus.reading) {
      final ok = await confirmReadingDateToday(context, repo, bookId: book.id);
      if (!ok) return false;
    } else if (status == ReadingStatus.finished) {
      final dates = await repo.getReadingDates(book.id);
      if (!context.mounted) return false;
      final choice = await showFinishedDateSheet(
        context,
        bookTitle: book.title,
        current: dates.finishedAt,
        // 시작일만 있는 책은 날짜 없이는 '읽는 중'으로 남는다(libraryStatusOf).
        allowUnknown: dates.startedAt == null || dates.finishedAt != null,
      );
      if (choice == null) return false;
      finished = choice.date;
    }

    // 완독일을 먼저 — 시작일보다 앞서 거절되면 아무것도 담기지 않게.
    if (finished != null) {
      await repo.setReadingDate(
        bookId: book.id,
        kind: ReadingDateKind.finished,
        date: finished,
      );
    }
    await repo.addToLibrary(book.id, status: status);
    if (status == ReadingStatus.reading) {
      await repo.setReadingDate(
        bookId: book.id,
        kind: ReadingDateKind.started,
        date: DateTime.now(),
      );
    }
    container
      ..invalidate(myLibraryProvider)
      ..invalidate(isInLibraryProvider(book.id))
      ..invalidate(currentlyReadingProvider)
      ..invalidate(readingDatesProvider(book.id))
      ..invalidate(userBooksCalendarProvider);
    showAppSnackBarOn(
      messenger,
      switch (status) {
        ReadingStatus.wishlist => '"${book.title}" 읽고 싶은 책으로 담았어요',
        ReadingStatus.reading => '"${book.title}" 읽기 시작했어요',
        ReadingStatus.finished => '"${book.title}" 읽은 책으로 담았어요',
      },
      action: action,
    );
    return true;
  } on BookRepositoryException catch (e) {
    showAppSnackBarOn(
      messenger,
      switch (e.code) {
        'VAL_DATE_RANGE' => '완독일은 시작일 이후여야 해요.',
        'NOT_AUTHENTICATED' => '로그인이 필요해요.',
        _ => '서재에 추가하지 못했어요.',
      },
    );
    return false;
  } catch (_) {
    showAppSnackBarOn(messenger, '서재에 추가하지 못했어요.');
    return false;
  }
}
