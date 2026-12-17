import 'package:flutter/material.dart';

import '../../../../core/theme/tokens.dart';
import '../../domain/reading_wrapped.dart';
import 'wrapped_slide.dart';

/// 1장 — "나의 {Y} 독서" + 큰 권수.
class CoverSlide extends StatelessWidget {
  const CoverSlide({super.key, required this.stats});

  final WrappedStats stats;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        Text(
          '나의 ${stats.year} 독서',
          style: const TextStyle(
            fontFamily: AppFonts.quote,
            fontWeight: FontWeight.w600,
            fontSize: 80,
          ),
        ),
        const SizedBox(height: 64),
        Text(
          '${formatWrappedNumber(stats.finishedBooks.length)}권',
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 240,
            height: 1.0,
            color: kWrappedAccent,
          ),
        ),
        const SizedBox(height: 40),
        const Opacity(
          opacity: 0.7,
          child: Text('올해 끝까지 읽은 책', style: TextStyle(fontSize: 48)),
        ),
      ],
    );
  }
}
