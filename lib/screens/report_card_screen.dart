import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../services/academic_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/neumorphic_surface.dart';
import '../widgets/sub_page_scaffold.dart';

/// Student Report Card.
///
/// Every section is one mobileapi endpoint:
/// `GET /api/StudentReportCard/<method>?Reg=<userId>` with the JWT bearer token.
/// Response shapes vary per section, so each section is rendered recursively
/// through [DynamicFields] (no field is dropped).
class ReportCardScreen extends StatefulWidget {
  const ReportCardScreen({super.key});

  @override
  State<ReportCardScreen> createState() => _ReportCardScreenState();
}

class _ReportCardScreenState extends State<ReportCardScreen> {
  final AcademicService _service = AcademicService();

  final Map<String, dynamic> _data = {};
  final Set<String> _loading = {};
  final Map<String, String> _errors = {};
  final Set<String> _expanded = {};

  @override
  void initState() {
    super.initState();
    _load('Student Details');
  }

  Future<void> _load(String section, {bool forceRefresh = false}) async {
    final method = AcademicService.reportCardSections[section];
    if (method == null) return;
    if (_loading.contains(section)) return;

    setState(() {
      _loading.add(section);
      _errors.remove(section);
    });

    try {
      final data = await _service.fetchReportCardSection(method, forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _data[section] = data;
        _loading.remove(section);
        _expanded.add(section);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errors[section] = e.toString();
        _loading.remove(section);
      });
    }
  }

  void _toggle(String section) {
    setState(() {
      if (_expanded.contains(section)) {
        _expanded.remove(section);
      } else {
        _expanded.add(section);
        if (!_data.containsKey(section) && !_loading.contains(section)) {
          _load(section);
        }
      }
    });
  }

  Future<void> _refreshAll() async {
    final loaded = _data.keys.toList();
    for (final s in loaded) {
      await _load(s, forceRefresh: true);
    }
  }

  dynamic _extract(dynamic raw) {
    if (raw is Map && raw.containsKey('data')) return raw['data'];
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final sections = AcademicService.reportCardSections.keys.toList();

    return SubPageScaffold(
      title: 'Report Card',
      child: RefreshIndicator(
        onRefresh: _refreshAll,
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.dockBuffer + AppSpacing.xl,
          ),
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          itemCount: sections.length,
          itemBuilder: (context, i) {
            final section = sections[i];
            final expanded = _expanded.contains(section);
            final loading = _loading.contains(section);
            final error = _errors[section];
            final hasData = _data.containsKey(section);

            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: NeumorphicSurface(
                padding: const EdgeInsets.all(AppSpacing.md),
                lighting: dark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      onTap: () => _toggle(section),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              section,
                              style: AppTextStyles.subhead.copyWith(
                                fontWeight: FontWeight.w800,
                                color: dark ? Colors.white : AppColors.textPrimary,
                              ),
                            ),
                          ),
                          if (loading)
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          else
                            Icon(
                              expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                              color: AppColors.textTertiary,
                            ),
                        ],
                      ),
                    ),
                    if (expanded) ...[
                      const SizedBox(height: 8),
                      if (loading && !hasData)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: LinearProgressIndicator(minHeight: 2),
                        )
                      else if (error != null && !hasData)
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                error,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.caption.copyWith(color: AppColors.error),
                              ),
                            ),
                            TextButton(
                              onPressed: () => _load(section),
                              child: const Text('Retry'),
                            ),
                          ],
                        )
                      else if (hasData)
                        _buildSectionData(_extract(_data[section]))
                      else
                        const SizedBox.shrink(),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSectionData(dynamic data) {
    if (data == null) {
      return Text('No data', style: AppTextStyles.caption);
    }
    if (data is List && data.isEmpty) {
      return Text('No records', style: AppTextStyles.caption);
    }
    if (data is List) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < data.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (data.length > 1)
                    Text('#${i + 1}', style: AppTextStyles.caption.copyWith(fontWeight: FontWeight.w800)),
                  DynamicFields(data: data[i]),
                ],
              ),
            ),
        ],
      );
    }
    return DynamicFields(data: data);
  }
}
