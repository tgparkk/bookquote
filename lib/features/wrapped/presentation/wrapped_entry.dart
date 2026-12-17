// 결산 진입점 — 12/1~1/31(현지 시각)에만 보인다. 그 밖엔 "부분 연도 결산"이 되므로 숨김.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_semantic_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/tokens.dart';
import '../domain/reading_wrapped.dart';
import '../state/wrapped_providers.dart';

const String _route = '/me/wrapped';

/// 내 정보 "내 데이터" 섹션 타일. 로그인 여부는 그 섹션(로그인일 때만 그려짐)이 가른다.
class WrappedMeTile extends ConsumerWidget {
  const WrappedMeTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(wrappedClockProvider)();
    if (!isWrappedSeason(now)) return const SizedBox.shrink();
    final colors = context.colors;
    return ListTile(
      leading: Icon(
        Icons.auto_awesome_outlined,
        color: colors.iconPrimary,
        size: 22,
      ),
      title: Text(
        '${wrappedYearFor(now)} 독서 결산',
        style: AppTextStyles.bodyLarge,
      ),
      trailing: Icon(Icons.chevron_right, color: colors.iconMuted, size: 20),
      onTap: () => context.push(_route),
    );
  }
}

/// 홈 상단 한 줄 배너. 시즌 + 그 해 완독 1권 이상일 때만(비로그인은 서재가 비어 자연히 숨김).
class WrappedHomeBanner extends ConsumerWidget {
  const WrappedHomeBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(wrappedClockProvider)();
    if (!isWrappedSeason(now)) return const SizedBox.shrink();
    final stats = ref.watch(wrappedStatsProvider).value;
    if (stats == null || stats.finishedBooks.isEmpty) {
      return const SizedBox.shrink();
    }
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s4,
        AppSpacing.s3,
        AppSpacing.s4,
        0,
      ),
      child: Material(
        color: colors.accentContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          onTap: () => context.push(_route),
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.s4,
              AppSpacing.s3,
              AppSpacing.s2,
              AppSpacing.s3,
            ),
            child: Row(
              children: <Widget>[
                Icon(Icons.auto_awesome, size: 20, color: colors.accentDefault),
                const SizedBox(width: AppSpacing.s3),
                Expanded(
                  child: Text(
                    '${stats.year} 독서 결산이 나왔어요',
                    style: TextStyle(
                      fontFamily: AppFonts.ui,
                      fontSize: AppFontSize.sm,
                      fontWeight: FontWeight.w600,
                      color: colors.accentOnContainer,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: colors.accentOnContainer,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
