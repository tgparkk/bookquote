// 업데이트 안내 위젯 테스트용 가짜들.
import 'package:bookquote/features/app_update/domain/app_update.dart';
import 'package:bookquote/features/app_update/state/app_update_providers.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

/// url_launcher — 호출 URL을 기록하고 항상 실패(폴백 경로까지 검증).
class FakeUrlLauncher extends UrlLauncherPlatform
    with MockPlatformInterfaceMixin {
  final launched = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => false;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add(url);
    return false;
  }
}

/// 판정을 고정하고 확인 호출 수만 센다(네트워크 없음).
class FixedAppUpdateController extends AppUpdateController {
  FixedAppUpdateController(this.fixed);

  final AppUpdateState fixed;
  int checks = 0;

  @override
  AppUpdateState build() => fixed;

  @override
  Future<void> check({bool force = false}) async => checks++;
}

AppUpdateState updateState(
  AppUpdateStatus status, {
  int latest = 24,
  int min = 0,
  String? message,
}) => (
  status: status,
  policy: (latestVersionCode: latest, minVersionCode: min, message: message),
);
