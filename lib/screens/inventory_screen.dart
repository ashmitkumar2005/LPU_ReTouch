import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';
import '../models/campus_models.dart';
import '../services/campus_service.dart';
import '../widgets/dynamic_fields.dart';
import '../widgets/record_list.dart';
import '../widgets/sub_page_scaffold.dart';

/// Inventory report — `GET /GetInventoryReport/{token}/{deviceId}/{userId}`
/// (`[{Sno, Code, ItemDescription, ItemType, Qty, UOM}]`, `6489.…js`).
class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final CampusService _service = CampusService();
  bool _loading = true;
  String? _error;
  List<InventoryItem> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final items = await _service.fetchInventory(forceRefresh: forceRefresh);
      if (mounted) setState(() { _items = items; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SubPageScaffold(
      title: 'Inventory',
      child: RecordListView(
        loading: _loading,
        error: _error,
        onRetry: _load,
        onRefresh: () => _load(forceRefresh: true),
        emptyText: 'No inventory records.',
        children: [
          for (final i in _items)
            RecordCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          i.itemDescription.isNotEmpty ? i.itemDescription : i.code,
                          style: AppTextStyles.subhead.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      if (i.qty.isNotEmpty) InfoChip('Qty ${i.qty}${i.uom.isNotEmpty ? ' ${i.uom}' : ''}', color: AppColors.primaryBlue),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      if (i.code.isNotEmpty) InfoChip('Code : ${i.code}'),
                      if (i.itemType.isNotEmpty) InfoChip('Type : ${i.itemType}'),
                      if (i.sno.isNotEmpty) InfoChip('Sno ${i.sno}'),
                    ],
                  ),
                  DynamicFields(
                    data: i.raw,
                    excludeKeys: const {'Sno', 'Code', 'ItemDescription', 'ItemType', 'Qty', 'UOM'},
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
