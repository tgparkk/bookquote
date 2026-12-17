// 업데이트 안내 게이트 — `MaterialApp.router`의 `builder`에서 앱 전체를 감싼다.
//
// 첫 프레임 뒤와 앱이 다시 앞으로 올 때 확인을 부르고(간격은 컨트롤러가 판단),
// 필수로 판정되면 라우터 대신 [UpdateRequiredScreen]을 그린다. 라우터를 트리에서
// 빼므로 뒤로 가기는 앱 종료가 된다. 확인 중·실패는 막지 않는다(fail-open).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/app_update.dart';
import '../state/app_update_providers.dart';
import 'update_required_screen.dart';

class AppUpdateGate extends ConsumerStatefulWidget {
  const AppUpdateGate({super.key, required this.child});

  /// 평소 그릴 앱(라우터).
  final Widget child;

  @override
  ConsumerState<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends ConsumerState<AppUpdateGate> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  void _check() {
    if (!mounted) return;
    ref.read(appUpdateControllerProvider.notifier).check();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final update = ref.watch(appUpdateControllerProvider);
    if (update.status == AppUpdateStatus.required) {
      return UpdateRequiredScreen(message: update.policy?.message);
    }
    return widget.child;
  }
}
