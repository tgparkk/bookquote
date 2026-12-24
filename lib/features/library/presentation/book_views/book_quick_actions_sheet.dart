// 서재 책 카드 long-press 액션시트 (PR6 — 2026-05-28).
//
// Letterboxd 패턴: 표지 길게 누르면 책 상세로 가지 않고 바로 액션시트가 떠
// 인용구 추가·읽기 시작·다 읽음·공유 4개 동선을 1탭으로 처리. 읽기 날짜가 없는
// 책엔 [읽고 싶은 책으로]도(서재 상태 필터 정리용, 2026-09-26).
// 서재 4뷰(shelf/grid/list/stack)에서 공통 호출.
//
// 시각 정렬: ListTile 아이콘 + 라벨 + (필요 시) subtitle. dense·zero padding로
// 시트 높이 절약.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/theme/app_semantic_colors.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/ui/app_snackbar.dart';
import '../../../book/data/book_repository.dart';
import '../../../book/domain/book.dart';
import '../../../book/domain/reading_dates.dart';
import '../../../book/presentation/widgets/finished_date_sheet.dart';
import '../../../book/presentation/widgets/reading_date_overwrite_dialog.dart';
import '../../../book/state/book_providers.dart';
import '../../../card_editor/presentation/widgets/share_sheet.dart'
    show buildBookPurchaseUrl;
import '../../state/calendar_providers.dart';

Future<void> showBookQuickActionsSheet({
  required BuildContext context,
  required WidgetRef ref,
  required Book book,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: context.colors.surfaceSheet,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
    ),
    builder: (ctx) => _BookQuickActionsSheet(book: book),
  );
}

class _BookQuickActionsSheet extends ConsumerStatefulWidget {
  const _BookQuickActionsSheet({required this.book});

  final Book book;

  @override
  ConsumerState<_BookQuickActionsSheet> createState() =>
      _BookQuickActionsSheetState();
}

class _BookQuickActionsSheetState
    extends ConsumerState<_BookQuickActionsSheet> {
  /// 날짜 조회·확인·저장이 진행 중 — 연달아 누른 탭을 무시한다.
  bool _settingDate = false;

  Book get book => widget.book;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    // [읽고 싶은 책으로]는 읽기 날짜가 없는 책에만 — 날짜가 있으면 상태 판정은
    // 날짜가 우선이라(libraryStatusOf) 눌러도 서재 필터에 반영되지 않는다.
    final entry = ref
        .watch(myLibraryProvider)
        .value
        ?.where((e) => e.book.id == book.id)
        .firstOrNull;
    final canMarkWishlist = entry != null &&
        entry.startedAt == null &&
        entry.finishedAt == null &&
        entry.readingStatus != ReadingStatus.wishlist.name;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.s4,
          0,
          AppSpacing.s4,
          AppSpacing.s2,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s2,
                vertical: AppSpacing.s2,
              ),
              child: Text(
                book.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: textTheme.titleMedium,
              ),
            ),
            _ActionTile(
              icon: Icons.format_quote_rounded,
              label: '인용구 추가',
              onTap: () {
                Navigator.of(context).pop();
                context.push('/quote/new?bookId=${book.id}');
              },
            ),
            _ActionTile(
              icon: Icons.play_arrow_rounded,
              label: '읽기 시작',
              onTap: () => _setReadingDate(ReadingDateKind.started),
            ),
            _ActionTile(
              icon: Icons.check_circle_outline_rounded,
              label: '다 읽음',
              onTap: () => _setReadingDate(ReadingDateKind.finished),
            ),
            if (canMarkWishlist)
              _ActionTile(
                icon: Icons.bookmark_add_outlined,
                label: '읽고 싶은 책으로',
                onTap: () => _markWishlist(context, ref),
              ),
            _ActionTile(
              icon: Icons.ios_share_rounded,
              label: '공유',
              onTap: () => _share(context),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _setReadingDate(ReadingDateKind kind) async {
    if (_settingDate) return;
    _settingDate = true;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final repo = ref.read(bookRepositoryProvider);
    // 기다리는 사이 사용자가 시트를 닫을 수 있다 — 그때는 ref를 못 쓰고, pop하면
    // 뒤 화면이 닫힌다. 그래서 container와 이 시트의 route를 미리 잡아 둔다.
    final container = ProviderScope.containerOf(context, listen: false);
    final sheet = ModalRoute.of(context);
    void closeSheet() {
      if (sheet?.isCurrent ?? false) navigator.pop();
    }

    try {
      DateTime? date = DateTime.now();
      if (kind == ReadingDateKind.started) {
        final ok =
            await confirmReadingDateToday(context, repo, bookId: book.id);
        if (!ok) return;
      } else {
        final dates = await repo.getReadingDates(book.id);
        if (!mounted) return;
        final choice = await showFinishedDateSheet(
          context,
          bookTitle: book.title,
          current: dates.finishedAt,
          // 시작일이 있는 책은 날짜 없이는 '읽는 중'으로 남는다(libraryStatusOf).
          allowUnknown: dates.isEmpty,
        );
        if (choice == null) return;
        date = choice.date;
      }
      if (date == null) {
        await repo.setReadingStatus(book.id, ReadingStatus.finished);
      } else {
        await repo.setReadingDate(bookId: book.id, kind: kind, date: date);
      }
      // 홈 NowReadingRow + 서재 책 목록·캘린더 즉시 반영.
      container
        ..invalidate(currentlyReadingProvider)
        ..invalidate(myLibraryProvider)
        ..invalidate(readingDatesProvider(book.id))
        ..invalidate(userBooksCalendarProvider);
      closeSheet();
      showAppSnackBarOn(
        messenger,
        kind == ReadingDateKind.started ? '읽기 시작에 표시했어요.' : '다 읽음으로 표시했어요.',
      );
    } catch (e) {
      closeSheet();
      showAppSnackBarOn(
        messenger,
        e is BookRepositoryException && e.code == 'VAL_DATE_RANGE'
            ? '완독일은 시작일 이후여야 해요.'
            : '표시하지 못했어요. 다시 시도해 주세요.',
      );
    } finally {
      _settingDate = false;
    }
  }

  Future<void> _markWishlist(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await ref
          .read(bookRepositoryProvider)
          .setReadingStatus(book.id, ReadingStatus.wishlist);
      ref.invalidate(myLibraryProvider);
      navigator.pop();
      showAppSnackBarOn(messenger, '읽고 싶은 책으로 표시했어요.');
    } catch (_) {
      navigator.pop();
      showAppSnackBarOn(messenger, '표시하지 못했어요. 다시 시도해 주세요.');
    }
  }

  Future<void> _share(BuildContext context) async {
    final navigator = Navigator.of(context);
    final author = book.author;
    final pageCount = book.pageCount;
    final url = buildBookPurchaseUrl(book.isbn13);
    // PR12 (2026-05-28): 책 정보 라인에 페이지 수 함께 (있을 때).
    // "책 제목 · 김저자 · 423쪽" 한 줄로 묶고, 다음 줄에 구매 URL.
    final headerParts = <String>[
      book.title,
      if (author != null && author.isNotEmpty) author,
      if (pageCount != null) '$pageCount쪽',
    ];
    final lines = <String>[
      headerParts.join(' · '),
      ?url,
    ];
    final text = lines.join('\n');
    navigator.pop();
    try {
      await SharePlus.instance.share(
        ShareParams(text: text, subject: book.title),
      );
    } catch (_) {/* 공유 취소·실패는 침묵 */}
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: context.colors.iconPrimary),
      title: Text(
        label,
        style: TextStyle(
          fontFamily: AppFonts.ui,
          fontSize: AppFontSize.base,
          fontWeight: FontWeight.w500,
          color: context.colors.onSurface,
        ),
      ),
      onTap: onTap,
      visualDensity: VisualDensity.compact,
    );
  }
}
