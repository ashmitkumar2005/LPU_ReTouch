import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/feature_eligibility.dart';

class QuickAccessService {
  static final QuickAccessService _instance = QuickAccessService._internal();
  factory QuickAccessService() => _instance;
  QuickAccessService._internal();

  static const String _storageKey = 'custom_quick_access_v1';

  // Default items if none are saved
  static const List<String> _defaultItems = [
    'Attendance',
    'Time table',
    'View Marks',
    'Fee Statement',
    'Result',
    'Assignment (CA)'
  ];

  final ValueNotifier<List<String>> selectedItemsNotifier = ValueNotifier([]);

  /// Loads saved selection and filters it non-destructively for the current
  /// role (student by default). Hidden/invalid/duplicate titles are dropped
  /// from the in-memory view without rewriting SharedPreferences until the
  /// user explicitly saves. Malformed prefs fall back to defaults safely.
  Future<void> init() async {
    List<String>? saved;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.get(_storageKey);
      if (raw is List) {
        saved = StudentFeatureEligibility.sanitizeQuickAccessTitles(raw);
      }
    } catch (_) {
      saved = null;
    }
    if (saved != null && saved.isNotEmpty) {
      selectedItemsNotifier.value = saved;
    } else {
      selectedItemsNotifier.value = List<String>.from(_defaultItems);
    }
  }

  Future<void> saveItems(List<String> items) async {
    final sanitized =
        StudentFeatureEligibility.sanitizeQuickAccessTitles(items);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_storageKey, sanitized);
    selectedItemsNotifier.value = sanitized;
  }

  Future<void> resetToDefault() async {
    await saveItems(_defaultItems);
  }
}
