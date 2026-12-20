import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/academic_models.dart';
import '../services/academic_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/error_retry_widget.dart';
import '../widgets/message_body.dart';
import '../widgets/neumorphic_surface.dart';
import '../widgets/shimmer_loading.dart';
import '../widgets/sub_page_scaffold.dart';

/// Campus events — `GET /GetEventsListingForService/{userId}/F/{token}/{deviceId}`.
/// Official bindings (`3983.…js`): Title, Venue, EventDate, EventTime,
/// Description/Content.
class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key});

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  final AcademicService _service = AcademicService();
  List<EventItem>? _items;
  bool _loading = true;
  String? _error;

  static const _known = {'Title', 'Venue', 'EventDate', 'EventTime', 'Description', 'Content'};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final items = await _service.fetchEvents(forceRefresh: forceRefresh);
      if (mounted) setState(() { _items = items; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget body;

    if (_loading) {
      body = ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: List.generate(
          4,
          (_) => const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: ShimmerLoading(width: double.infinity, height: 110, borderRadius: AppRadius.lg),
          ),
        ),
      );
    } else if (_error != null) {
      body = Center(
        child: ErrorRetryWidget(
          message: ErrorRetryWidget.friendlyMessage(_error!),
          onRetry: _load,
        ),
      );
    } else {
      final items = _items ?? const <EventItem>[];
      body = RefreshIndicator(
        onRefresh: () => _load(forceRefresh: true),
        child: items.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  const SizedBox(height: 120),
                  Center(
                    child: Text('No events right now.',
                        style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
                  ),
                ],
              )
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.dockBuffer + AppSpacing.xl,
                ),
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                itemCount: items.length,
                itemBuilder: (context, i) {
                  final e = items[i];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: NeumorphicSurface(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      lighting: dark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.title.isEmpty ? 'Event' : e.title,
                            style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800, fontSize: 16),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              if (e.venue.isNotEmpty) InfoChip('Venue : ${e.venue}'),
                              if (e.eventDate.isNotEmpty)
                                InfoChip('Date: ${e.eventDate}', color: AppColors.primaryBlue),
                              if (e.eventTime.isNotEmpty)
                                InfoChip('Time : ${e.eventTime}', color: AppColors.success),
                            ],
                          ),
                          if (e.description.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            MessageBody(
                              html: e.description,
                              baseStyle: AppTextStyles.body.copyWith(fontSize: 13),
                            ),
                          ],
                          DynamicFields(data: e.raw, excludeKeys: _known),
                        ],
                      ),
                    ),
                  );
                },
              ),
      );
    }

    return SubPageScaffold(title: 'Events', child: body);
  }
}
