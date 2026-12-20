import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/theme/app_text_styles.dart';
import '../core/theme/design_tokens.dart';

/// Recursively renders any decoded JSON value as labelled rows.
///
/// Used for two jobs:
///  1. rendering fields that are documented but not laid out explicitly yet;
///  2. rendering every extra/unknown key so no API data is silently dropped.
class DynamicFields extends StatelessWidget {
  final dynamic data;
  final Set<String> excludeKeys;
  final int depth;

  const DynamicFields({
    super.key,
    required this.data,
    this.excludeKeys = const {},
    this.depth = 0,
  });

  static bool _isEmpty(dynamic v) {
    if (v == null) return true;
    if (v is String) return v.trim().isEmpty;
    if (v is List) return v.isEmpty;
    if (v is Map) return v.isEmpty;
    return false;
  }

  static String _label(String key) => key;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final keyColor = isDark ? const Color(0xFFA1A1AA) : AppColors.textTertiary;
    final valueColor = isDark ? Colors.white : AppColors.textPrimary;

    final value = data;
    if (value is Map) {
      final entries = value.entries
          .where((e) => !excludeKeys.contains(e.key.toString()) && !_isEmpty(e.value))
          .toList();
      if (entries.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final e in entries)
            Padding(
              padding: EdgeInsets.only(top: depth == 0 ? 4 : 6),
              child: _Row(
                label: _label(e.key.toString()),
                keyColor: keyColor,
                valueColor: valueColor,
                child: _valueWidget(e.value, isDark, keyColor, valueColor),
              ),
            ),
        ],
      );
    }
    if (value is List) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < value.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('#${i + 1}', style: AppTextStyles.caption.copyWith(fontWeight: FontWeight.w800, color: keyColor)),
                  Padding(
                    padding: const EdgeInsets.only(left: 10),
                    child: DynamicFields(
                      data: value[i],
                      depth: depth + 1,
                      excludeKeys: excludeKeys,
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    }
    return Text(
      _stringify(value),
      style: AppTextStyles.caption.copyWith(color: valueColor, fontWeight: FontWeight.w600, height: 1.35),
    );
  }

  Widget _valueWidget(dynamic v, bool isDark, Color keyColor, Color valueColor) {
    if (v is Map || v is List) {
      return Padding(
        padding: const EdgeInsets.only(left: 8, top: 2),
        child: DynamicFields(data: v, depth: depth + 1),
      );
    }
    return Text(
      _stringify(v),
      style: AppTextStyles.caption.copyWith(color: valueColor, fontWeight: FontWeight.w600, height: 1.35),
    );
  }

  static String _stringify(dynamic v) {
    if (v == null) return '';
    if (v is String) {
      var t = v;
      t = t.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
      t = t.replaceAll(RegExp(r'</p>|</div>|</li>', caseSensitive: false), '\n');
      t = t.replaceAll(RegExp(r'<[^>]*>'), '');
      t = t.replaceAll('&nbsp;', ' ').replaceAll('&amp;', '&').replaceAll('&lt;', '<').replaceAll('&gt;', '>');
      return t.trim();
    }
    if (v is double && v == v.roundToDouble()) return v.toInt().toString();
    if (v is Map || v is List) {
      try {
        return const JsonEncoder.withIndent('  ').convert(v);
      } catch (_) {
        return v.toString();
      }
    }
    return v.toString();
  }
}

class _Row extends StatelessWidget {
  final String label;
  final Color keyColor;
  final Color valueColor;
  final Widget child;

  const _Row({required this.label, required this.keyColor, required this.valueColor, required this.child});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 118,
          child: Text(
            label,
            style: AppTextStyles.caption.copyWith(color: keyColor, fontSize: 10.5),
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}
