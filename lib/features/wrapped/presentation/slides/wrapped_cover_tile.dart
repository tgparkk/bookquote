import 'package:flutter/material.dart';

import '../../../../core/theme/tokens.dart';
import '../../../book/domain/book.dart';
import '../../../card_editor/presentation/widgets/card_cover_image.dart';

/// 결산 격자의 표지 한 칸. 카드와 같은 고정 provider(`cardSharpCoverProvider`)라
/// 화면 진입 때 precache해 두면 캡처 첫 프레임에 동기로 그려진다.
/// 표지가 없거나 아직 못 받았거나 실패하면 **제목 전체**를 쓴 글자 칸 — 기존
/// `BookCover`의 첫 글자 placeholder는 20칸 격자에서 책을 구분할 수 없다.
class WrappedCoverTile extends StatelessWidget {
  const WrappedCoverTile({
    super.key,
    required this.book,
    required this.width,
    required this.height,
  });

  final Book book;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final url = book.coverUrl?.trim() ?? '';
    final titleTile = _TitleTile(title: book.title, width: width);
    return SizedBox(
      width: width,
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(width * 0.06),
        child: url.isEmpty
            ? titleTile
            : Image(
                image: cardSharpCoverProvider(url),
                fit: BoxFit.cover,
                frameBuilder: (_, child, frame, sync) =>
                    frame == null && !sync ? titleTile : child,
                errorBuilder: (_, _, _) => titleTile,
              ),
      ),
    );
  }
}

class _TitleTile extends StatelessWidget {
  const _TitleTile({required this.title, required this.width});

  final String title;
  final double width;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.secondary500,
      child: Padding(
        padding: EdgeInsets.all(width * 0.1),
        child: Center(
          child: Text(
            title,
            textAlign: TextAlign.center,
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppFonts.quote,
              fontWeight: FontWeight.w600,
              fontSize: (width * 0.12).clamp(14.0, 48.0),
              height: 1.3,
              color: AppColors.primary800,
            ),
          ),
        ),
      ),
    );
  }
}
