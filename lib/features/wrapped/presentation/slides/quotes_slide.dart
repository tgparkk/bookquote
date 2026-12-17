import 'package:flutter/material.dart';

import '../../../../core/theme/tokens.dart';
import '../../../book/domain/book.dart';
import '../../domain/reading_wrapped.dart';
import 'wrapped_cover_tile.dart';
import 'wrapped_slide.dart';

/// 4장 — 올해 남긴 문장 수 + 가장 많이 밑줄 그은 책(서재에 있을 때만).
class QuotesSlide extends StatelessWidget {
  const QuotesSlide({super.key, required this.stats, this.onBookTap});

  final WrappedStats stats;
  final void Function(Book book)? onBookTap;

  @override
  Widget build(BuildContext context) {
    final book = stats.mostQuotedBook;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        Text(
          '올해 남긴 문장 ${formatWrappedNumber(stats.quoteCount)}개',
          style: const TextStyle(
            fontFamily: AppFonts.quote,
            fontWeight: FontWeight.w600,
            fontSize: 72,
          ),
        ),
        if (book != null) ...<Widget>[
          const SizedBox(height: 120),
          const Opacity(
            opacity: 0.7,
            child: Text('가장 많이 밑줄 그은 책', style: TextStyle(fontSize: 44)),
          ),
          const SizedBox(height: 40),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              GestureDetector(
                onTap: onBookTap == null ? null : () => onBookTap!(book),
                child: WrappedCoverTile(book: book, width: 260, height: 377),
              ),
              const SizedBox(width: 56),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      book.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppFonts.quote,
                        fontWeight: FontWeight.w600,
                        fontSize: 56,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      '${formatWrappedNumber(stats.mostQuotedCount)}개 인용',
                      style: const TextStyle(fontSize: 40),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
