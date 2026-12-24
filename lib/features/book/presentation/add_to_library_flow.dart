// 책 담기 공통 흐름 — 상태 시트 → (필요하면) 날짜 확인 → 저장 → 안내.
//
// 서재 [책 추가] · 책 상세 [서재에 담기] · 빈 홈 [＋ 책 담기]가 함께 쓴다.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/app_snackbar.dart';
import '../../library/state/calendar_providers.dart';
import '../../me/state/me_providers.dart';
import '../data/book_repository.dart';
import '../domain/book.dart';
import '../domain/reading_dates.dart';
import '../state/book_providers.dart';
import 'widgets/add_book_status_sheet.dart';
import 'widgets/finished_date_sheet.dart';
import 'widgets/reading_date_overwrite_dialog.dart';

/// [action]은 성공 안내에 붙는다.
Future<void> addBookToLibraryFlow(
  BuildContext context,
  WidgetRef ref, {
  required Book book,
  SnackBarAction? action,
}) async {
  // "읽었어요"에 쓸 날짜는 시트를 띄우기 전에 불러 두어 다음 시트가 바로 뜨게 한다.
  final repo = ref.read(bookRepositoryProvider);
  // 안 쓰고 끝나는 길에서 조회 실패가 처리되지 않은 오류(치명적 크래시)로 새지 않게.
  final dates = repo.getReadingDates(book.id)..ignore();
  final status = await showAddBookStatusSheet(context, book: book);
  if (status == null || !context.mounted) return;

  // 저장하는 사이 화면이 사라질 수 있어 ref 대신 쓸 것들을 미리 잡아 둔다.
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  try {
    DateTime? started;
    DateTime? finished;
    if (status == ReadingStatus.reading) {
      final ok = await confirmReadingDateToday(context, repo, bookId: book.id);
      if (!ok) return;
      started = DateTime.now();
    } else if (status == ReadingStatus.finished) {
      final choice =
          await askFinishedDate(context, dates, bookTitle: book.title);
      if (choice == null) {
        showAppSnackBarOn(messenger, '담지 않았어요.');
        return;
      }
      finished = choice.date;
    }

    await repo.addToLibrary(
      book.id,
      status: status,
      startedAt: started,
      finishedAt: finished,
    );
    container
      ..invalidate(myLibraryProvider)
      ..invalidate(isInLibraryProvider(book.id))
      ..invalidate(currentlyReadingProvider)
      ..invalidate(readingDatesProvider(book.id))
      ..invalidate(userBooksCalendarProvider)
      ..invalidate(myBookCountProvider);
    showAppSnackBarOn(
      messenger,
      switch (status) {
        ReadingStatus.wishlist => '"${book.title}" 읽고 싶은 책으로 담았어요',
        ReadingStatus.reading => '"${book.title}" 읽기 시작했어요',
        ReadingStatus.finished => '"${book.title}" 읽은 책으로 담았어요',
      },
      action: action,
    );
  } on BookRepositoryException catch (e) {
    showAppSnackBarOn(
      messenger,
      switch (e.code) {
        'VAL_DATE_RANGE' => '완독일은 시작일 이후여야 해요.',
        'NOT_AUTHENTICATED' => '로그인이 필요해요.',
        _ => '서재에 추가하지 못했어요.',
      },
    );
  } catch (_) {
    showAppSnackBarOn(messenger, '서재에 추가하지 못했어요.');
  }
}
