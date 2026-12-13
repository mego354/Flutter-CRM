import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

enum BadgeTone { success, warning, danger, info, neutral, purple }

class StatusBadge extends StatelessWidget {
  final String label;
  final BadgeTone tone;
  final IconData? icon;

  const StatusBadge({
    super.key,
    required this.label,
    this.tone = BadgeTone.neutral,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = switch (tone) {
      BadgeTone.success => (
          AppColors.successBg,
          AppColors.successText,
          AppColors.successBorder
        ),
      BadgeTone.warning => (
          AppColors.warningBg,
          AppColors.warningText,
          AppColors.warningBorder
        ),
      BadgeTone.danger => (
          AppColors.dangerBg,
          AppColors.dangerText,
          AppColors.dangerBorder
        ),
      BadgeTone.info => (
          AppColors.infoBg,
          AppColors.infoText,
          AppColors.infoBorder
        ),
      BadgeTone.purple => (
          AppColors.purpleBg,
          AppColors.purpleText,
          AppColors.purpleBorder
        ),
      BadgeTone.neutral => (
          AppColors.neutralBg,
          AppColors.neutralText,
          AppColors.neutralBorder
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}
