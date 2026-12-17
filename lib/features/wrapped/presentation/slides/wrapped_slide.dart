// 결산 장 — 1080×1920(`AppCardSize.story`) 절대 크기 캔버스. 인용구 카드와 같은
// "미리보기 = export" 원칙: 화면에선 FittedBox로 줄여 보여 주고, 캡처는 이 크기 그대로.
// 테마(다크 모드)를 읽지 않는다 — 어느 기기에서 만들어도 같은 PNG.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/tokens.dart';
import '../../../book/domain/book.dart';
import '../../../card_editor/presentation/widgets/card_watermark.dart';
import '../../domain/reading_wrapped.dart';
import 'cover_slide.dart';
import 'covers_slide.dart';
import 'monthly_slide.dart';
import 'outro_slide.dart';
import 'quotes_slide.dart';

/// 진한 장(표지·마무리)과 밝은 장(나머지)의 배경·글자색.
enum WrappedTone {
  dark(AppColors.primary900, AppColors.secondary300),
  light(AppColors.secondary300, AppColors.primary900);

  const WrappedTone(this.background, this.ink);
  final Color background;
  final Color ink;
}

/// 강조색(큰 숫자·최다 달 막대).
const Color kWrappedAccent = AppColors.accent500;

/// 천 단위 쉼표.
String formatWrappedNumber(int n) => NumberFormat('#,###').format(n);

class WrappedSlideCanvas extends StatelessWidget {
  const WrappedSlideCanvas({
    super.key,
    required this.slide,
    required this.stats,
    this.displayName,
    this.onBookTap,
  });

  final WrappedSlide slide;
  final WrappedStats stats;
  final String? displayName;

  /// 미리보기에서만 넘긴다(책 상세 — YES24 링크 경로). 캡처 무대는 null.
  final void Function(Book book)? onBookTap;

  @override
  Widget build(BuildContext context) {
    final (tone, child) = switch (slide) {
      WrappedSlide.cover => (WrappedTone.dark, CoverSlide(stats: stats)),
      WrappedSlide.covers => (
        WrappedTone.light,
        CoversSlide(stats: stats, onBookTap: onBookTap),
      ),
      WrappedSlide.monthly => (WrappedTone.light, MonthlySlide(stats: stats)),
      WrappedSlide.quotes => (
        WrappedTone.light,
        QuotesSlide(stats: stats, onBookTap: onBookTap),
      ),
      WrappedSlide.outro => (WrappedTone.dark, OutroSlide(stats: stats)),
    };
    return _SlideFrame(tone: tone, displayName: displayName, child: child);
  }
}

class _SlideFrame extends StatelessWidget {
  const _SlideFrame({
    required this.tone,
    required this.displayName,
    required this.child,
  });

  final WrappedTone tone;
  final String? displayName;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final size = AppCardSize.story;
    return MediaQuery.withNoTextScaling(
      child: DefaultTextStyle(
        style: TextStyle(
          fontFamily: AppFonts.ui,
          color: tone.ink,
          decoration: TextDecoration.none,
          fontSize: 40,
        ),
        child: SizedBox(
          width: size.width,
          height: size.height,
          child: Stack(
            children: <Widget>[
              Positioned.fill(child: ColoredBox(color: tone.background)),
              Padding(
                padding: const EdgeInsets.fromLTRB(96, 180, 96, 240),
                child: child,
              ),
              Positioned(
                right: 96,
                bottom: 96,
                child: CardWatermark(
                  config: AppWatermark.forUser(displayName),
                  color: tone.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
