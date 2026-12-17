import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/tokens.dart';
import '../../domain/reading_wrapped.dart';
import 'wrapped_slide.dart';

/// 3장 — 1~12월 완독 막대 + 가장 많이 읽은 달.
class MonthlySlide extends StatelessWidget {
  const MonthlySlide({super.key, required this.stats});

  final WrappedStats stats;

  @override
  Widget build(BuildContext context) {
    final monthly = stats.monthly;
    final peak = stats.peakMonth;
    final maxCount = monthly.fold<int>(0, math.max);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Text(
          '달마다 읽은 책',
          style: TextStyle(
            fontFamily: AppFonts.quote,
            fontWeight: FontWeight.w600,
            fontSize: 64,
          ),
        ),
        const SizedBox(height: 80),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) {
              const labelSpace = 140.0; // 막대 위 숫자 + 아래 월 라벨
              final barMax = math.max(0.0, c.maxHeight - labelSpace);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  for (var m = 0; m < 12; m++)
                    Expanded(
                      child: _Bar(
                        month: m + 1,
                        count: monthly[m],
                        height: maxCount == 0
                            ? 0
                            : barMax * monthly[m] / maxCount,
                        highlight: peak == m + 1,
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        if (peak != null) ...<Widget>[
          const SizedBox(height: 64),
          Text(
            '가장 많이 읽은 달: $peak월 (${monthly[peak - 1]}권)',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 56),
          ),
        ],
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.month,
    required this.count,
    required this.height,
    required this.highlight,
  });

  final int month;
  final int count;
  final double height;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final ink =
        DefaultTextStyle.of(context).style.color ?? AppColors.primary900;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: <Widget>[
          if (count > 0)
            Text(
              '$count',
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 32),
            ),
          const SizedBox(height: 8),
          Container(
            height: math.max(height, 6),
            decoration: BoxDecoration(
              color: highlight ? kWrappedAccent : ink.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '$month',
            maxLines: 1,
            softWrap: false,
            style: const TextStyle(fontSize: 30),
          ),
        ],
      ),
    );
  }
}
