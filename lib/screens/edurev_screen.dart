import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../services/engagement_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// EduRev — mobileapi `/api/EduRev/*` (Bearer NToken):
///  - Categories → GET /api/EduRev/Categories
///                 + GET /api/EduRev/CategoryNotes?CategoryId={id}
///  - Core       → GET /api/EduRev/EduRevCoreCourses
///  - Non-Core   → GET /api/EduRev/EduRevNonCoreCourses
///  - Applied    → GET /api/EduRev/GetAppliedData
///  - Saved      → GET /api/EduRev/SavedData
///  - More       → ExtraOptions, CartData, AchievementTypes
class EduRevScreen extends StatefulWidget {
  const EduRevScreen({super.key});

  @override
  State<EduRevScreen> createState() => _EduRevScreenState();
}

class _EduRevScreenState extends State<EduRevScreen> {
  final EngagementService _service = EngagementService();

  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _categories = const [];
  List<Map<String, dynamic>> _core = const [];
  List<Map<String, dynamic>> _nonCore = const [];
  dynamic _applied;
  dynamic _saved;
  List<Map<String, dynamic>> _extraOptions = const [];
  dynamic _cart;
  List<Map<String, dynamic>> _achievements = const [];

  String? _selectedCategoryId;
  dynamic _categoryNotes;
  bool _notesLoading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      Future<T?> safe<T>(Future<T> Function() f) async {
        try {
          return await f();
        } catch (e) {
          debugPrint('[EDUREV] partial failure: $e');
          return null;
        }
      }

      final r = await Future.wait<dynamic>([
        safe(() => _service.fetchEduRevCategories(forceRefresh: forceRefresh)),
        safe(() => _service.fetchEduRevCoreCourses(forceRefresh: forceRefresh)),
        safe(() => _service.fetchEduRevNonCoreCourses()),
        safe(() => _service.fetchEduRevApplied(forceRefresh: forceRefresh)),
        safe(() => _service.fetchEduRevSaved(forceRefresh: forceRefresh)),
        safe(() => _service.fetchEduRevExtraOptions()),
        safe(() => _service.fetchEduRevCart()),
        safe(() => _service.fetchEduRevAchievementTypes()),
      ]);
      if (!mounted) return;
      setState(() {
        _categories = (r[0] as List<Map<String, dynamic>>?) ?? const [];
        _core = (r[1] as List<Map<String, dynamic>>?) ?? const [];
        _nonCore = (r[2] as List<Map<String, dynamic>>?) ?? const [];
        _applied = r[3];
        _saved = r[4];
        _extraOptions = (r[5] as List<Map<String, dynamic>>?) ?? const [];
        _cart = r[6];
        _achievements = (r[7] as List<Map<String, dynamic>>?) ?? const [];
        _loading = false;
        if (r.every((x) => x == null)) _error = 'Could not load EduRev data.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  static String? _idOf(Map<String, dynamic> m) {
    for (final k in ['CategoryId', 'categoryId', 'Id', 'ID', 'id', 'Value']) {
      final v = m[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return null;
  }

  Future<void> _selectCategory(Map<String, dynamic> cat) async {
    final id = _idOf(cat);
    if (id == null) return;
    if (_selectedCategoryId == id) {
      setState(() { _selectedCategoryId = null; _categoryNotes = null; });
      return;
    }
    setState(() { _selectedCategoryId = id; _notesLoading = true; _categoryNotes = null; });
    try {
      final notes = await _service.fetchEduRevCategoryNotes(id);
      if (!mounted) return;
      setState(() { _categoryNotes = notes; _notesLoading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() => _notesLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Category notes failed: $e'), behavior: SnackBarBehavior.floating),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 6,
      child: SubPageScaffold(
        title: 'EduRev',
        child: Column(
          children: [
            const TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelStyle: TextStyle(fontFamily: 'SF Pro Text', fontSize: 12, fontWeight: FontWeight.w700),
              tabs: [
                Tab(text: 'Categories'),
                Tab(text: 'Core'),
                Tab(text: 'Non-Core'),
                Tab(text: 'Applied'),
                Tab(text: 'Saved'),
                Tab(text: 'More'),
              ],
            ),
            Expanded(
              child: _loading || _error != null
                  ? RecordListView(
                      loading: _loading,
                      error: _error,
                      onRetry: _load,
                      onRefresh: () => _load(forceRefresh: true),
                      emptyText: 'No EduRev data',
                      children: const [],
                    )
                  : TabBarView(
                      children: [
                        _categoryTab(),
                        _rowsTab(_core, 'No core courses.'),
                        _rowsTab(_nonCore, 'No non-core courses.'),
                        _dynamicTab(_applied, 'No applied data.'),
                        _dynamicTab(_saved, 'No saved data.'),
                        _moreTab(),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _categoryTab() {
    final children = <Widget>[];
    if (_categories.isEmpty) {
      children.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Text('No categories.',
              style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
        ),
      ));
    } else {
      children.add(Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final c in _categories)
            ChoiceChip(
              label: Text(
                (c['categoryTitle'] ?? c['CategoryName'] ?? c['Name'] ?? c['name'] ?? 'Category').toString(),
              ),
              selected: _idOf(c) != null && _idOf(c) == _selectedCategoryId,
              onSelected: (_) => _selectCategory(c),
            ),
        ],
      ));
    }
    if (_notesLoading) {
      children.add(const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      ));
    }
    if (_selectedCategoryId != null && !_notesLoading && _categoryNotes != null) {
      children.add(const RecordSectionTitle('Category Notes'));
      children.add(RecordCard(child: DynamicFields(data: _categoryNotes)));
    }
    children.add(const RecordSectionTitle('All Categories'));
    for (final c in _categories) {
      children.add(RecordCard(child: DynamicFields(data: c)));
    }
    return RecordListView(
      loading: false,
      error: null,
      onRetry: _load,
      onRefresh: () => _load(forceRefresh: true),
      emptyText: 'No categories.',
      children: children,
    );
  }

  Widget _rowsTab(List<Map<String, dynamic>> rows, String empty) {
    return RecordListView(
      loading: false,
      error: null,
      onRetry: _load,
      onRefresh: () => _load(forceRefresh: true),
      emptyText: empty,
      children: [for (final r in rows) RecordCard(child: DynamicFields(data: r))],
    );
  }

  Widget _dynamicTab(dynamic data, String empty) {
    final isEmpty = data == null ||
        (data is List && data.isEmpty) ||
        (data is Map && data.isEmpty);
    return RecordListView(
      loading: false,
      error: null,
      onRetry: _load,
      onRefresh: () => _load(forceRefresh: true),
      emptyText: empty,
      children: isEmpty ? const [] : [RecordCard(child: DynamicFields(data: data))],
    );
  }

  Widget _moreTab() {
    final children = <Widget>[
      const RecordSectionTitle('Extra Options'),
      for (final e in _extraOptions) RecordCard(child: DynamicFields(data: e)),
      if (_extraOptions.isEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text('No extra options.', style: AppTextStyles.caption),
        ),
      const RecordSectionTitle('Cart'),
      if (_cart != null && (_cart is! Map || (_cart as Map).isNotEmpty) && (_cart is! List || (_cart as List).isNotEmpty))
        RecordCard(child: DynamicFields(data: _cart)),
      const RecordSectionTitle('Achievement Types'),
      for (final a in _achievements) RecordCard(child: DynamicFields(data: a)),
    ];
    return RecordListView(
      loading: false,
      error: null,
      onRetry: _load,
      onRefresh: () => _load(forceRefresh: true),
      emptyText: 'No options.',
      children: children,
    );
  }
}
