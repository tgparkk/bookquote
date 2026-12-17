// 결산 공유 — 텍스트와 여러 장 이미지 공유.

import 'package:share_plus/share_plus.dart';

import '../../card_editor/data/share_service.dart' show CardShareException;

/// Play 스토어 직접 링크. 랜딩(`docs/b`)은 책 한 권용이라 쓰지 않는다.
/// Play 획득 보고서가 source·campaign으로 나뉘므로 `utm_campaign=wrapped`로
/// 인용구 카드(`share_card`) 유입과 구분한다.
const String kWrappedPlayLink =
    'https://play.google.com/store/apps/details?id=io.github.tgparkk.bookquote'
    '&referrer=utm_source%3Dshare_card%26utm_campaign%3Dwrapped';

String buildWrappedShareText(int year) =>
    '나의 $year 독서 결산 · 책글귀\n$kWrappedPlayLink';

/// PNG 여러 장을 OS 공유 시트로 한 번에(스레드·인스타 다중 이미지). 사용자 취소는 정상.
Future<ShareResult> shareWrappedImages({
  required List<XFile> files,
  required String text,
}) async {
  try {
    return await SharePlus.instance.share(
      ShareParams(files: files, text: text),
    );
  } catch (e) {
    throw CardShareException('공유 시트를 열지 못했어요. ($e)');
  }
}
