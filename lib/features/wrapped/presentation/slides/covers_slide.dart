import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/tokens.dart';
import '../../../book/domain/book.dart';
import '../../domain/reading_wrapped.dart';
import 'wrapped_cover_tile.dart';
import 'wrapped_slide.dart';

/// 격자 최대 칸 수 — 넘치면 앞 19권 + 마지막 칸 "+N".
const int kWrappedMaxCells = 20;

/// 격자에 표지로 실제 그려지는 책. 넘치면 앞 19권(마지막 칸은 "+N").
/// 표지 미리 받기도 이 목록만 대상으로 한다(80권 독자가 61장을 헛받지 않게).
List<Book> wrappedVisibleCovers(List<Book> books) =>
    books.length > kWrappedMaxCells
    ? books.take(kWrappedMaxCells - 1).toList()
    : books;

/// 2장 — 올해 완독 표지 격자 + 총 쪽수.
class CoversSlide extends StatelessWidget {
  const CoversSlide({super.key, required this.stats, this.onBookTap});

  final WrappedStats stats;
  final void Function(Book book)? onBookTap;

  @override
  Widget build(BuildContext context) {
    final books = stats.finishedBooks;
    final n = books.length;
    final overflow = n > kWrappedMaxCells;
    final shown = wrappedVisibleCovers(books);
    final cells = shown.length + (overflow ? 1 : 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Text(
          '올해 완독한 책',
          style: TextStyle(
            fontFamily: AppFonts.quote,
            fontWeight: FontWeight.w600,
            fontSize: 64,
          ),
        ),
        const SizedBox(height: 56),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) {
              const gap = 24.0;
              const ratio = 1.45; // 표지 세로/가로
              final cols = cells <= 1
                  ? 1
                  : cells <= 4
                  ? 2
                  : cells <= 9
                  ? 3
                  : cells <= 16
                  ? 4
                  : 5;
              final rows = (cells / cols).ceil();
              var w = math.min((c.maxWidth - gap * (cols - 1)) / cols, 420.0);
              var h = w * ratio;
              final maxH = (c.maxHeight - gap * (rows - 1)) / rows;
              if (h > maxH) {
                h = maxH;
                w = h / ratio;
              }
              // 격자는 가로 가운데(높이 때문에 칸이 줄면 한쪽으로 쏠리지 않게),
              // 1권이면 남는 칸 한가운데.
              return Align(
                alignment: cells == 1 ? Alignment.center : Alignment.topCenter,
                child: Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: <Widget>[
                    for (final b in shown)
                      GestureDetector(
                        onTap: onBookTap == null ? null : () => onBookTap!(b),
                        child: WrappedCoverTile(book: b, width: w, height: h),
                      ),
                    if (overflow)
                      _MoreCell(count: n - shown.length, width: w, height: h),
                  ],
                ),
              );
            },
          ),
        ),
        if (stats.booksWithPages > 0) ...<Widget>[
          const SizedBox(height: 48),
          Text(
            '총 ${formatWrappedNumber(stats.totalPages)}쪽',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 72),
          ),
          if (stats.booksWithPages < n)
            Opacity(
              opacity: 0.6,
              child: Text(
                '쪽수 확인된 ${stats.booksWithPages}권 기준',
                style: const TextStyle(fontSize: 36),
              ),
            ),
        ],
      ],
    );
  }
}

class _MoreCell extends StatelessWidget {
  const _MoreCell({
    required this.count,
    required this.width,
    required this.height,
  });

  final int count;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.primary900.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(width * 0.06),
      ),
      child: Text(
        '+$count',
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: (width * 0.3).clamp(24.0, 96.0),
        ),
      ),
    );
  }
}
