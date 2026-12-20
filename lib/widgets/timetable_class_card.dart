import 'package:flutter/material.dart';

import '../core/theme/design_tokens.dart';
import 'neumorphic_surface.dart';

/// Attendance state for a single class on a given day.
///
/// The timetable endpoint does NOT return this — it has to be derived from the
/// attendance endpoints and joined to the class by course code + date.
enum ClassAttendanceStatus { present, absent, notMarked, upcoming }

/// One class tile on the dashboard grid.
///
/// Neumorphic: the card shares the parent surface colour and communicates
/// elevation purely through a dual shadow (white upper-left, grey lower-right).
/// No borders, hairlines or outlines.
///
/// Deliberately a plain widget (no state, no service access) so it can be
/// previewed in a widget test at true phone width.
class TimetableClassCard extends StatelessWidget {
  final String code;
  final String room;
  final String time;

  /// `null` renders the card without the attendance pill.
  final ClassAttendanceStatus? status;

  /// Marks the card as a date-specific make-up / adjustment class
  /// (from GetMakeupandAdjustmentforStudents) instead of a regular class.
  final bool isMakeup;

  /// Raw `MakeupAdjustmentDate` shown on the make-up pill when available.
  final String? makeupDate;

  const TimetableClassCard({
    super.key,
    required this.code,
    required this.room,
    required this.time,
    this.status,
    this.isMakeup = false,
    this.makeupDate,
  });

  /// LPU accent — used for the location and clock icons only.
  static const Color brand = Color(0xFFFF7400);

  /// "09:00 AM - 10:00 AM" → "09:00–10:00 AM"
  /// "11:00 AM - 12:00 PM" → "11:00–12:00 PM"
  ///
  /// The tile is half the screen wide, so the range is compacted to a single
  /// meridiem. Returns the input unchanged when it can't be parsed safely.
  static String compactTime(String raw) {
    final t = raw.trim();
    final m = RegExp(
      r'^(\d{1,2}:\d{2})\s*(AM|PM)?\s*(?:-|–|—|to)\s*(\d{1,2}:\d{2})\s*(AM|PM)?$',
      caseSensitive: false,
    ).firstMatch(t);
    if (m == null) return t;

    final startSuffix = m.group(2)?.toUpperCase();
    final endSuffix = m.group(4)?.toUpperCase();
    // When the two differ ("11:00 AM – 12:00 PM") keep the end meridiem only.
    final suffix = (startSuffix != null && endSuffix != null && startSuffix != endSuffix)
        ? endSuffix
        : (startSuffix ?? endSuffix);

    return '${m.group(1)}–${m.group(3)}${suffix != null ? ' $suffix' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;

    final primary = dark ? const Color(0xFFF5F5F7) : const Color(0xFF000000);
    final roomColor = dark ? const Color(0xFFA1A1AA) : const Color(0xFF112130);
    final timeColor = dark ? const Color(0xFFA1A1AA) : const Color(0xFF0C1926);

    return NeumorphicSurface(
      padding: const EdgeInsets.all(12),
      lighting: dark ? NeumorphicLighting.appDark : NeumorphicLighting.appLight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // ── Course code + room ──────────────────────────────────────────
          Row(
            children: [
              Expanded(
                child: Text(
                  code.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'SF Pro Display',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    height: 1.2,
                    color: primary,
                  ),
                ),
              ),
              const SizedBox(width: 2),
              const Icon(Icons.location_on_outlined, size: 12, color: brand),
              const SizedBox(width: 2),
              Text(
                room,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: 'SF Pro Text',
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  height: 1.2,
                  color: roomColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // ── Timing ──────────────────────────────────────────────────────
          Row(
            children: [
              const Icon(Icons.schedule_outlined, size: 12, color: brand),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  compactTime(time),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'SF Pro Text',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    height: 1.2,
                    color: timeColor,
                  ),
                ),
              ),
            ],
          ),

          // ── Attendance / Make-up badge ──────────────────────────────────
          if (isMakeup) ...[
            const SizedBox(height: 8),
            _MakeupPill(date: makeupDate),
          ] else if (status != null) ...[
            const SizedBox(height: 8),
            _StatusPill(status: status!, dark: dark),
          ],
        ],
      ),
    );
  }
}

/// Compact pill marking a date-specific make-up / adjustment class.
class _MakeupPill extends StatelessWidget {
  final String? date;

  const _MakeupPill({this.date});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = dark ? const Color(0xFFFFB060) : const Color(0xFFB45309);
    final bg = dark ? const Color(0x24FF8C00) : const Color(0xFFFEF0E0);
    final d = (date ?? '').trim();
    final label = d.isEmpty ? 'Makeup' : 'Makeup · $d';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.autorenew_rounded, size: 11, color: fg),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'SF Pro Text',
                fontSize: 11,
                fontWeight: FontWeight.w600,
                height: 1.2,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact pill: coloured dot + label on a soft tint of the same colour.
class _StatusPill extends StatelessWidget {
  final ClassAttendanceStatus status;
  final bool dark;

  const _StatusPill({required this.status, required this.dark});

  static const Map<ClassAttendanceStatus, String> _labels = {
    ClassAttendanceStatus.present: 'Present',
    ClassAttendanceStatus.absent: 'Absent',
    ClassAttendanceStatus.notMarked: 'Not Marked',
    ClassAttendanceStatus.upcoming: 'Upcoming',
  };

  ({Color fg, Color bg, Color dot}) get _colors {
    switch (status) {
      case ClassAttendanceStatus.present:
        return dark
            ? (fg: const Color(0xFF34D399), bg: const Color(0x2434D399), dot: const Color(0xFF34D399))
            : (fg: const Color(0xFF009A29), bg: const Color(0xFFE0F5E3), dot: const Color(0xFF05C045));
      case ClassAttendanceStatus.absent:
        return dark
            ? (fg: const Color(0xFFF87171), bg: const Color(0x24F87171), dot: const Color(0xFFF87171))
            : (fg: const Color(0xFFDC2626), bg: const Color(0xFFFDECEC), dot: const Color(0xFFEF4444));
      case ClassAttendanceStatus.notMarked:
        return dark
            ? (fg: const Color(0xFFFBBF24), bg: const Color(0x24FBBF24), dot: const Color(0xFFFBBF24))
            : (fg: const Color(0xFFB45309), bg: const Color(0xFFFEF6E7), dot: const Color(0xFFF59E0B));
      case ClassAttendanceStatus.upcoming:
        return dark
            ? (fg: const Color(0xFF9CA3AF), bg: const Color(0x249CA3AF), dot: const Color(0xFF9CA3AF))
            : (fg: const Color(0xFF6B7280), bg: const Color(0xFFEFEFEF), dot: const Color(0xFF9CA3AF));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: c.dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            _labels[status]!,
            maxLines: 1,
            style: TextStyle(
              fontFamily: 'SF Pro Text',
              fontSize: 11,
              fontWeight: FontWeight.w600,
              height: 1.2,
              color: c.fg,
            ),
          ),
        ],
      ),
    );
  }
}