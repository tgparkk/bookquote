import 'package:flutter/material.dart';

import '../../../../core/theme/tokens.dart';
import '../../domain/reading_wrapped.dart';

/// 5장 — 다음 해 인사.
class OutroSlide extends StatelessWidget {
  const OutroSlide({super.key, required this.stats});

  final WrappedStats stats;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        Text(
          '${stats.year + 1}년에도 함께 읽어요',
          style: const TextStyle(
            fontFamily: AppFonts.quote,
            fontWeight: FontWeight.w600,
            fontSize: 80,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 48),
        const Opacity(
          opacity: 0.7,
          child: Text('책글귀 · 독서 기록', style: TextStyle(fontSize: 44)),
        ),
      ],
    );
  }
}
