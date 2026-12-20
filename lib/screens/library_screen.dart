import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/campus_models.dart';
import '../services/campus_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// Library — tabs over:
///  - Search   → GET /GetLibraryBookSearch/{token}/{deviceId}/{userId}/{lib}/{title}/{author}
///               (+ GET /GetLibraryBookDetail/{token}/{deviceId}/{userId}/{titleId}/{library})
///  - Issued   → GET /GetUserLibraryBook/{token}/{deviceId}/{userId}
///               + mobileapi /api/Student/GetLibraryData
///  - Location → GET /GetLibraryLocation/{token}/{deviceId}/{userId}
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final CampusService _service = CampusService();
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _authorCtrl = TextEditingController();

  bool _loading = true;
  String? _error;
  List<IssuedBook> _issued = const [];
  List<LibraryDataBook> _libraryData = const [];
  dynamic _location;

  bool _searching = false;
  bool _searched = false;
  String? _searchError;
  List<LibraryBook> _results = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _authorCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      Future<T?> safe<T>(Future<T> Function() f) async {
        try {
          return await f();
        } catch (e) {
          debugPrint('[LIBRARY] partial failure: $e');
          return null;
        }
      }

      final results = await Future.wait<dynamic>([
        safe(() => _service.fetchIssuedBooks(forceRefresh: forceRefresh)),
        safe(() => _service.fetchLibraryData(forceRefresh: forceRefresh)),
        safe(() => _service.fetchLibraryLocation(forceRefresh: forceRefresh)),
      ]);
      if (!mounted) return;
      setState(() {
        _issued = (results[0] as List<IssuedBook>?) ?? const [];
        _libraryData = (results[1] as List<LibraryDataBook>?) ?? const [];
        _location = results[2];
        _loading = false;
        if (results[0] == null && results[1] == null && results[2] == null) {
          _error = 'Could not load library data. Check your connection and try again.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _search() async {
    final title = _titleCtrl.text.trim();
    final author = _authorCtrl.text.trim();
    if (title.isEmpty && author.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter Book Title or Author Name'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    setState(() {
      _searching = true;
      _searchError = null;
      _searched = true;
    });
    try {
      final rows = await _service.searchLibraryBooks(
        title: title.isEmpty ? '-' : title,
        author: author.isEmpty ? '-' : author,
      );
      if (!mounted) return;
      setState(() { _results = rows; _searching = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _searchError = e.toString(); _searching = false; });
    }
  }

  Future<void> _openBook(LibraryBook book) async {
    final titleId = book.raw['TitleId']?.toString() ?? '';
    final library = book.raw['Library']?.toString() ?? '';
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => FutureBuilder<dynamic>(
        future: _service.fetchBookStatus(titleId: titleId, library: library),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const SizedBox(height: 160, child: Center(child: CircularProgressIndicator()));
          }
          if (snap.hasError) {
            return SizedBox(
              height: 180,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(snap.error.toString(), textAlign: TextAlign.center),
                ),
              ),
            );
          }
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(book.title, style: AppTextStyles.headline.copyWith(fontSize: 17)),
                    const SizedBox(height: 8),
                    DynamicFields(data: snap.data),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: SubPageScaffold(
        title: 'Library',
        child: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(text: 'Search'),
                Tab(text: 'Issued'),
                Tab(text: 'Location'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _buildSearchTab(),
                  _buildIssuedTab(),
                  _buildLocationTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchTab() {
    final children = <Widget>[
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _titleCtrl,
              decoration: const InputDecoration(hintText: 'Book Title', isDense: true),
              onSubmitted: (_) => _search(),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _authorCtrl,
              decoration: const InputDecoration(hintText: 'Author Name', isDense: true),
              onSubmitted: (_) => _search(),
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: _searching ? null : _search,
            child: _searching
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Search'),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      if (_searchError != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Text(_searchError!, style: AppTextStyles.caption.copyWith(color: AppColors.error)),
        )
      else if (_searched && _results.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Center(
            child: Text('No Record Found', style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
          ),
        ),
      for (final b in _results)
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _openBook(b),
          child: RecordCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(b.title, style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (b.authorName.isNotEmpty) InfoChip('Author : ${b.authorName}'),
                    if (b.publicationYear.isNotEmpty)
                      InfoChip('Year : ${b.publicationYear}', color: AppColors.primaryBlue),
                  ],
                ),
                DynamicFields(
                  data: b.raw,
                  excludeKeys: const {'Title', 'AuthorName', 'PublicationYear'},
                ),
              ],
            ),
          ),
        ),
    ];

    return ListView(
      padding: RecordListView.bottomPad,
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      children: children,
    );
  }

  Widget _buildIssuedTab() {
    if (_loading || _error != null) {
      return RecordListView(
        loading: _loading,
        error: _error,
        onRetry: _load,
        onRefresh: () => _load(forceRefresh: true),
        emptyText: 'No issued books.',
        children: const [],
      );
    }
    if (_issued.isEmpty && _libraryData.isEmpty) {
      return RecordListView(
        loading: false,
        error: null,
        onRetry: _load,
        onRefresh: () => _load(forceRefresh: true),
        emptyText: 'No issued books.',
        children: const [],
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(forceRefresh: true),
      child: ListView(
        padding: RecordListView.bottomPad,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        children: [
          if (_issued.isNotEmpty) ...[
            const RecordSectionTitle('Issued Books'),
            for (final b in _issued)
              RecordCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(b.title, style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                    if (b.author.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(b.author, style: AppTextStyles.caption),
                      ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        if (b.accNo.isNotEmpty) InfoChip('AccNo ${b.accNo}'),
                        if (b.libraryLocation.isNotEmpty)
                          InfoChip('Location : ${b.libraryLocation}', color: AppColors.primaryBlue),
                        if (b.daysLeft.isNotEmpty)
                          InfoChip('Days-Left: ${b.daysLeft}', color: AppColors.warning),
                        if (b.dueDate.isNotEmpty)
                          InfoChip('Due On: ${b.dueDate}', color: AppColors.error),
                      ],
                    ),
                    DynamicFields(
                      data: b.raw,
                      excludeKeys: const {
                        'Title', 'Author', 'Library_Location', 'AccNo', 'DaysLeft', 'Due_Date',
                      },
                    ),
                  ],
                ),
              ),
          ],
          if (_libraryData.isNotEmpty) ...[
            const RecordSectionTitle('Library Data'),
            for (final b in _libraryData)
              RecordCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(b.bookTitle, style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        if (b.accession.isNotEmpty) InfoChip('Acc ${b.accession}'),
                        if (b.author.isNotEmpty) InfoChip(b.author),
                        if (b.location.isNotEmpty)
                          InfoChip(b.location, color: AppColors.primaryBlue),
                        if (b.daysLeft.isNotEmpty)
                          InfoChip('Days Left ${b.daysLeft}', color: AppColors.warning),
                        if (b.issueDate.isNotEmpty) InfoChip('Issued ${b.issueDate}'),
                        if (b.returnDate.isNotEmpty)
                          InfoChip('Return ${b.returnDate}', color: AppColors.error),
                      ],
                    ),
                    DynamicFields(
                      data: b.raw,
                      excludeKeys: const {
                        'bookTitle', 'accession', 'author', 'location', 'daysleft', 'daysLeft',
                        'issueDate', 'returnDate',
                      },
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildLocationTab() {
    if (_loading || _error != null) {
      return RecordListView(
        loading: _loading,
        error: _error,
        onRetry: _load,
        onRefresh: () => _load(forceRefresh: true),
        emptyText: 'No library location data.',
        children: const [],
      );
    }
    final loc = _location;
    final isEmpty = loc == null ||
        (loc is List && loc.isEmpty) ||
        (loc is Map && loc.isEmpty);
    return RefreshIndicator(
      onRefresh: () => _load(forceRefresh: true),
      child: ListView(
        padding: RecordListView.bottomPad,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        children: isEmpty
            ? [
                const SizedBox(height: 120),
                Center(
                  child: Text('No library location data.',
                      style: AppTextStyles.body.copyWith(color: AppColors.textTertiary)),
                ),
              ]
            : [RecordCard(child: DynamicFields(data: loc))],
      ),
    );
  }
}
