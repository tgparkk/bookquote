// Play 스토어 앱 페이지 열기 — 업데이트 동선(내 정보 앱 버전 타일·업데이트 안내).
//
// market://가 Play 앱을 직접 열고, 미설치 환경(사이드로드 등)은 웹 URL 폴백.

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_snackbar.dart';

const String kStoreMarketUrl =
    'market://details?id=io.github.tgparkk.bookquote';
const String kStoreWebUrl =
    'https://play.google.com/store/apps/details?id=io.github.tgparkk.bookquote';

/// 스토어 앱 페이지를 연다. 둘 다 실패하면 안내 스낵바(크래시 금지).
Future<void> openStoreListing(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  if (await _tryLaunch(Uri.parse(kStoreMarketUrl))) return;
  if (await _tryLaunch(Uri.parse(kStoreWebUrl))) return;
  showAppSnackBarOn(messenger, '스토어를 열 수 없어요. 잠시 후 다시 시도해주세요.');
}

Future<bool> _tryLaunch(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
