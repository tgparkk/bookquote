// 권장 업데이트 홈 배너 — 기준 파일의 최신 버전보다 낮을 때 한 줄.
//
// [✕]로 닫으면 그 latest versionCode에는 다시 안 뜬다(더 높은 latest가 오면 다시).
// 틀은 결산 배너(`WrappedHomeBanner`)와 같다.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_semantic_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/store_listing.dart';
import '../domain/app_update.dart';
import '../state/app_update_providers.dart';

class UpdateAvailableBanner extends ConsumerWidget {
  const UpdateAvailableBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final update = ref.watch(appUpdateControllerProvider);
    final latest = update.policy?.latestVersionCode;
    if (update.status != AppUpdateStatus.recommended || latest == null) {
      return const SizedBox.shrink();
    }
    final dismissed = ref.watch(updateBannerDismissedProvider);
    // 닫은 값을 읽는 동안은 숨김(닫은 배너가 한 번 번쩍이지 않게).
    if (dismissed.isLoading || dismissed.value == latest) {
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
        child: Padding(
          padding: const EdgeInsets.only(left: AppSpacing.s4),
          child: Row(
            children: <Widget>[
              Icon(
                Icons.system_update_alt,
                size: 20,
                color: colors.accentDefault,
              ),
              const SizedBox(width: AppSpacing.s3),
              Expanded(
                child: Text(
                  '새 버전이 나왔어요',
                  style: TextStyle(
                    fontFamily: AppFonts.ui,
                    fontSize: AppFontSize.sm,
                    fontWeight: FontWeight.w600,
                    color: colors.accentOnContainer,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => openStoreListing(context),
                child: const Text('업데이트'),
              ),
              IconButton(
                tooltip: '닫기',
                icon: Icon(
                  Icons.close,
                  size: 18,
                  color: colors.accentOnContainer,
                ),
                onPressed: () => ref
                    .read(updateBannerDismissedProvider.notifier)
                    .dismiss(latest),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
