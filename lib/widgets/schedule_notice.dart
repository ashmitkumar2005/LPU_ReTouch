import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';

/// Unobtrusive inline notice shown on the dashboard/timetable when the
/// schedule is only partially available or a refresh failed while keeping
/// previously loaded data on screen.
class ScheduleNotice extends StatelessWidget {
  /// Refresh failed after valid schedule data had already loaded.
  static const String refreshFailedMessage =
      "Couldn't refresh. Showing the last loaded schedule.";

  /// Regular timetable loaded but make-up classes could not be fetched.
  static const String makeupUnavailableMessage =
      "Make-up classes couldn't be loaded. The schedule may be incomplete.";

  /// Regular timetable failed but valid make-up classes were preserved.
  static const String timetableUnavailableMessage =
      "Regular timetable couldn't be loaded. Showing make-up classes only.";

  final String message;
  final IconData icon;

  const ScheduleNotice({
    super.key,
    required this.message,
    this.icon = Icons.info_outline_rounded,
  });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.brandOrangeGlow.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: AppColors.brandOrangeGlow),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              message,
              style: AppTextStyles.caption.copyWith(
                color: dark ? Colors.white : AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
