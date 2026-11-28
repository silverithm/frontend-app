import 'package:flutter/material.dart';

import '../../models/notice.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../utils/notice_attachments.dart';
import '../seed/seed_button.dart';
import 'notice_image.dart';

/// 공지 작성 화면의 첨부 칸 — 사진을 올려 두고 썸네일로 보여 준다. 각 항목은 뺄 수 있다.
/// 앱에는 파일 선택기가 없어서 사진만 새로 붙인다(웹에서 붙인 파일은 목록에 보이고 뺄 수 있다).
class NoticeAttachmentTray extends StatelessWidget {
  const NoticeAttachmentTray({
    super.key,
    required this.attachments,
    required this.uploadingCount,
    required this.onAddPhotos,
    required this.onRemove,
    this.urlOf,
    this.headers,
  });

  /// 썸네일 주소(없으면 fileUrl 그대로)와 로그인 머리말 — 로그인이 필요한 내려받기 경로용
  final String Function(NoticeAttachment)? urlOf;
  final Map<String, String>? headers;

  final List<NoticeAttachment> attachments;

  /// 지금 올라가는 중인 사진 수 — 자리표시자로 보인다
  final int uploadingCount;
  final VoidCallback onAddPhotos;
  final ValueChanged<NoticeAttachment> onRemove;

  @override
  Widget build(BuildContext context) {
    final split = splitNoticeAttachments(attachments);
    final total = attachments.length + uploadingCount;
    final full = total >= kNoticeAttachmentMax;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '사진·첨부',
                style: AppTypography.titleSmall.copyWith(
                  color: AppSemanticColors.textPrimary,
                ),
              ),
            ),
            Text(
              '$total/$kNoticeAttachmentMax',
              style: AppTypography.bodySmall.copyWith(
                color: AppSemanticColors.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.space2),
        if (split.images.isNotEmpty || uploadingCount > 0)
          Wrap(
            spacing: AppSpacing.space2,
            runSpacing: AppSpacing.space2,
            children: [
              for (final a in split.images)
                _Thumb(
                  attachment: a,
                  url: urlOf == null ? a.fileUrl : urlOf!(a),
                  headers: headers,
                  onRemove: () => onRemove(a),
                ),
              for (var i = 0; i < uploadingCount; i++) const _UploadingThumb(),
            ],
          ),
        for (final f in split.files)
          _FileRow(attachment: f, onRemove: () => onRemove(f)),
        const SizedBox(height: AppSpacing.space2),
        SeedButton(
          key: const ValueKey('notice-add-photo'),
          label: '사진 추가',
          variant: SeedButtonVariant.neutralWeak,
          prefixIcon: Icons.add_photo_alternate_outlined,
          isDisabled: full,
          onPressed: full ? null : onAddPhotos,
        ),
        if (full)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.space1_5),
            child: Text(
              '한 공지에 $kNoticeAttachmentMax개까지 붙일 수 있어요.',
              style: AppTypography.bodySmall.copyWith(
                color: AppSemanticColors.textSecondary,
              ),
            ),
          ),
      ],
    );
  }
}

const double _thumbSize = 88;

class _Thumb extends StatelessWidget {
  const _Thumb({
    required this.attachment,
    required this.url,
    required this.headers,
    required this.onRemove,
  });

  final NoticeAttachment attachment;
  final String url;
  final Map<String, String>? headers;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      // 빼기 단추(48)가 칸 안에 온전히 들어와야 누른 자리가 먹는다 — 칸 밖으로 튀어나오면 안 눌린다
      width: _thumbSize + 24,
      height: _thumbSize + 24,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            bottom: 0,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppBorderRadius.lg),
              child: SizedBox(
                width: _thumbSize,
                height: _thumbSize,
                child: NoticeImage(
                  url: url,
                  headers: headers,
                  cacheKey: attachment.fileUrl,
                ),
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            child: _RemoveButton(
              label: '${attachment.fileName} 빼기',
              onTap: onRemove,
            ),
          ),
        ],
      ),
    );
  }
}

class _UploadingThumb extends StatelessWidget {
  const _UploadingThumb();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, right: 24),
      child: Container(
        key: const ValueKey('notice-uploading'),
        width: _thumbSize,
        height: _thumbSize,
        decoration: BoxDecoration(
          color: AppSemanticColors.backgroundTertiary,
          borderRadius: BorderRadius.circular(AppBorderRadius.lg),
        ),
        child: const Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({required this.attachment, required this.onRemove});

  final NoticeAttachment attachment;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.space1),
      child: Row(
        children: [
          const Icon(
            Icons.insert_drive_file_outlined,
            size: 20,
            color: AppSemanticColors.textSecondary,
          ),
          const SizedBox(width: AppSpacing.space2),
          Expanded(
            child: Text(
              attachment.fileName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.bodyMedium.copyWith(
                color: AppSemanticColors.textPrimary,
              ),
            ),
          ),
          _RemoveButton(label: '${attachment.fileName} 빼기', onTap: onRemove),
        ],
      ),
    );
  }
}

class _RemoveButton extends StatelessWidget {
  const _RemoveButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // 눈에 보이는 동그라미는 24, 누르는 자리는 48
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 24,
        child: SizedBox(
          width: AppSpacing.minTouchTarget,
          height: AppSpacing.minTouchTarget,
          child: Center(
            child: Container(
              width: 24,
              height: 24,
              decoration: const BoxDecoration(
                color: Color(0xCC000000),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.close_rounded,
                size: 16,
                color: AppSemanticColors.textInverse,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
