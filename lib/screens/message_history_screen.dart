import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/message_models.dart';
import '../services/student_service.dart';
import '../widgets/error_retry_widget.dart';
import '../widgets/message_body.dart';
import '../widgets/neumorphic_surface.dart';
import '../widgets/shimmer_loading.dart';

/// Thread history for one message subject.
///
/// `POST /GetMyMessagesHistory` body
/// `{AccessToken, deviceId, LoginName, Subject, Description}` →
/// `{GetMyMessagesHistoryResult: [{Subject, Announcement, Detail, RouteName}]}`.
class MessageHistoryScreen extends StatefulWidget {
  final String subject;
  final String description;

  const MessageHistoryScreen({
    super.key,
    required this.subject,
    this.description = '',
  });

  @override
  State<MessageHistoryScreen> createState() => _MessageHistoryScreenState();
}

class _MessageHistoryScreenState extends State<MessageHistoryScreen> {
  final StudentService _student = StudentService();
  List<MessageHistoryItem>? _items;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final items = await _student.fetchMessageHistory(
        subject: widget.subject,
        description: widget.description,
      );
      if (mounted) {
        setState(() {
          _items = items;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark
        ? NeumorphicLighting.appDark.surface
        : NeumorphicLighting.appLight.surface;

    return Scaffold(
      backgroundColor: surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: const SizedBox(
                      width: 44,
                      height: 44,
                      child: Icon(Icons.arrow_back_ios_new_rounded,
                          color: AppColors.textPrimary, size: 20),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      'Message History',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.headline.copyWith(fontSize: 20),
                    ),
                  ),
                  const SizedBox(width: 44),
                ],
              ),
            ),
            Expanded(child: _buildBody(isDark)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(bool isDark) {
    if (_loading) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: List.generate(
          4,
          (_) => const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: ShimmerLoading(width: double.infinity, height: 96, borderRadius: AppRadius.lg),
          ),
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: ErrorRetryWidget(
          message: ErrorRetryWidget.friendlyMessage(_error!),
          onRetry: _load,
        ),
      );
    }
    final items = _items ?? const <MessageHistoryItem>[];
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 120),
            Center(
              child: Text('No Record Found',
                  style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.dockBuffer + AppSpacing.xl),
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: NeumorphicSurface(
              padding: const EdgeInsets.all(AppSpacing.md),
              lighting: isDark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (item.subject.isNotEmpty)
                    MessageBody(
                      html: item.subject,
                      baseStyle: AppTextStyles.subhead.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  if (item.announcement.isNotEmpty || item.detail.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    MessageBody(
                      html: item.announcement.isNotEmpty ? item.announcement : item.detail,
                      baseStyle: AppTextStyles.body.copyWith(fontSize: 14),
                    ),
                  ],
                  if (item.announcement.isNotEmpty && item.detail.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Entry Date : ${item.detail}',
                      style: AppTextStyles.caption,
                    ),
                  ],
                  if (item.routeName.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text('Route : ${item.routeName}', style: AppTextStyles.caption.copyWith(fontSize: 10)),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
