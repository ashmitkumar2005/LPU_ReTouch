import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import 'error_retry_widget.dart';
import 'neumorphic_surface.dart';
import 'shimmer_loading.dart';

/// Shared skeleton / error / empty / pull-to-refresh list for Phase B–E screens.
class RecordListView extends StatelessWidget {
  final bool loading;
  final String? error;
  final VoidCallback onRetry;
  final Future<void> Function() onRefresh;
  final String emptyText;
  final List<Widget> children;
  final double skeletonHeight;
  final int skeletonCount;

  const RecordListView({
    super.key,
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.onRefresh,
    required this.emptyText,
    required this.children,
    this.skeletonHeight = 88,
    this.skeletonCount = 5,
  });

  static const EdgeInsets bottomPad = EdgeInsets.fromLTRB(
    AppSpacing.lg,
    AppSpacing.sm,
    AppSpacing.lg,
    AppSpacing.dockBuffer + AppSpacing.xl,
  );

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        physics: const NeverScrollableScrollPhysics(),
        children: List.generate(
          skeletonCount,
          (_) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ShimmerLoading(
              width: double.infinity,
              height: skeletonHeight,
              borderRadius: AppRadius.lg,
            ),
          ),
        ),
      );
    }
    if (error != null) {
      return Center(
        child: ErrorRetryWidget(
          message: ErrorRetryWidget.friendlyMessage(error!),
          onRetry: onRetry,
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: bottomPad,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        children: children.isEmpty
            ? [
                const SizedBox(height: 120),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      emptyText,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.body.copyWith(color: AppColors.textTertiary),
                    ),
                  ),
                ),
              ]
            : children,
      ),
    );
  }
}

/// Standard neumorphic card wrapper used by Phase B–E list rows.
class RecordCard extends StatelessWidget {
  final Widget child;
  const RecordCard({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: NeumorphicSurface(
        padding: const EdgeInsets.all(AppSpacing.md),
        lighting: dark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
        child: child,
      ),
    );
  }
}

/// Simple section heading for a group of [RecordCard]s.
class RecordSectionTitle extends StatelessWidget {
  final String text;
  const RecordSectionTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 6, top: 4),
      child: Text(
        text,
        style: AppTextStyles.title3.copyWith(
          fontSize: 16,
          color: dark ? Colors.white : AppColors.textPrimary,
        ),
      ),
    );
  }
}
