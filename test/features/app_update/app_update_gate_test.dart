// 업데이트 안내 — 앱 게이트(필수면 앱 대신 업데이트 화면)와 필수 화면.
import 'package:bookquote/core/ui/store_listing.dart';
import 'package:bookquote/features/app_update/domain/app_update.dart';
import 'package:bookquote/features/app_update/presentation/app_update_gate.dart';
import 'package:bookquote/features/app_update/state/app_update_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '_fakes.dart';

void main() {
  late FixedAppUpdateController controller;

  Future<void> pumpGate(WidgetTester tester, AppUpdateState state) async {
    controller = FixedAppUpdateController(state);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appUpdateControllerProvider.overrideWith(() => controller)],
        child: MaterialApp(
          builder: (context, child) => AppUpdateGate(child: child!),
          home: const Scaffold(body: Text('앱 화면')),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('none → 앱 화면 그대로, 첫 프레임 뒤 확인 1회', (tester) async {
    await pumpGate(tester, (status: AppUpdateStatus.none, policy: null));
    expect(find.text('앱 화면'), findsOneWidget);
    expect(find.text('업데이트가 필요해요'), findsNothing);
    expect(controller.checks, 1);
  });

  testWidgets('recommended → 앱 화면 그대로(막지 않음)', (tester) async {
    await pumpGate(tester, updateState(AppUpdateStatus.recommended));
    expect(find.text('앱 화면'), findsOneWidget);
    expect(find.text('업데이트가 필요해요'), findsNothing);
  });

  testWidgets('required + message → 앱 화면 대신 필수 화면과 그 문구', (tester) async {
    await pumpGate(
      tester,
      updateState(AppUpdateStatus.required, min: 24, message: '검색이 바뀌었어요'),
    );
    expect(find.text('업데이트가 필요해요'), findsOneWidget);
    expect(find.text('검색이 바뀌었어요'), findsOneWidget);
    expect(find.text('앱 화면'), findsNothing);
  });

  testWidgets('required + message 없음 → 기본 문구', (tester) async {
    await pumpGate(tester, updateState(AppUpdateStatus.required, min: 24));
    expect(
      find.text('이 버전에서 문제가 확인돼 업데이트가 필요해요.\n최신 버전으로 업데이트해 주세요.'),
      findsOneWidget,
    );
  });

  testWidgets('[업데이트] → market 후 웹 폴백, 실패면 스낵바', (tester) async {
    final fake = FakeUrlLauncher();
    final original = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = fake;
    addTearDown(() => UrlLauncherPlatform.instance = original);

    await pumpGate(tester, updateState(AppUpdateStatus.required, min: 24));
    await tester.tap(find.text('업데이트'));
    await tester.pumpAndSettle();

    expect(fake.launched, [kStoreMarketUrl, kStoreWebUrl]);
    expect(kStoreMarketUrl, 'market://details?id=io.github.tgparkk.bookquote');
    expect(
      kStoreWebUrl,
      'https://play.google.com/store/apps/details?id=io.github.tgparkk.bookquote',
    );
    expect(find.text('스토어를 열 수 없어요. 잠시 후 다시 시도해주세요.'), findsOneWidget);
  });

  testWidgets('앱이 다시 앞으로 오면 확인', (tester) async {
    await pumpGate(tester, (status: AppUpdateStatus.none, policy: null));
    expect(controller.checks, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(controller.checks, 2);
  });
}
