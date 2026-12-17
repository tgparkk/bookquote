// 업데이트 안내 — 권장일 때 홈 배너(닫으면 그 버전엔 다시 안 뜸).
import 'package:bookquote/core/ui/store_listing.dart';
import 'package:bookquote/features/app_update/domain/app_update.dart';
import 'package:bookquote/features/app_update/presentation/update_available_banner.dart';
import 'package:bookquote/features/app_update/state/app_update_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '_fakes.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pumpBanner(WidgetTester tester, AppUpdateState state) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appUpdateControllerProvider.overrideWith(
            () => FixedAppUpdateController(state),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: Column(children: [UpdateAvailableBanner()])),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('recommended(latest 24) → 배너, [업데이트]는 스토어로', (tester) async {
    final fake = FakeUrlLauncher();
    final original = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = fake;
    addTearDown(() => UrlLauncherPlatform.instance = original);

    await pumpBanner(tester, updateState(AppUpdateStatus.recommended));
    expect(find.text('새 버전이 나왔어요'), findsOneWidget);

    await tester.tap(find.text('업데이트'));
    await tester.pumpAndSettle();
    expect(fake.launched.first, kStoreMarketUrl);
  });

  testWidgets('✕(닫기) → 사라지고 24를 기억', (tester) async {
    await pumpBanner(tester, updateState(AppUpdateStatus.recommended));

    await tester.tap(find.byTooltip('닫기'));
    await tester.pumpAndSettle();

    expect(find.text('새 버전이 나왔어요'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(kUpdateBannerDismissedPrefsKey), 24);
  });

  testWidgets('24를 닫았으면 latest 24엔 안 보임', (tester) async {
    SharedPreferences.setMockInitialValues({
      kUpdateBannerDismissedPrefsKey: 24,
    });
    await pumpBanner(tester, updateState(AppUpdateStatus.recommended));
    expect(find.text('새 버전이 나왔어요'), findsNothing);
  });

  testWidgets('24를 닫았어도 latest 25가 오면 다시 보임', (tester) async {
    SharedPreferences.setMockInitialValues({
      kUpdateBannerDismissedPrefsKey: 24,
    });
    await pumpBanner(
      tester,
      updateState(AppUpdateStatus.recommended, latest: 25),
    );
    expect(find.text('새 버전이 나왔어요'), findsOneWidget);
  });

  testWidgets('none·required → 배너 없음', (tester) async {
    await pumpBanner(tester, (status: AppUpdateStatus.none, policy: null));
    expect(find.text('새 버전이 나왔어요'), findsNothing);

    await pumpBanner(tester, updateState(AppUpdateStatus.required, min: 24));
    expect(find.text('새 버전이 나왔어요'), findsNothing);
  });
}
