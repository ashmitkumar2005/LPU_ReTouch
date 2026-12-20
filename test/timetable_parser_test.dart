import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_touch/utils/timetable_parser.dart';

void main() {
  group('resolveWeekdayName', () {
    test('uses AttendanceDay first', () {
      expect(resolveWeekdayName({'AttendanceDay': 'Monday', 'Day': 3}), 'Monday');
    });

    test('accepts full and short weekday names, any case', () {
      expect(resolveWeekdayName({'AttendanceDay': 'tuesday'}), 'Tuesday');
      expect(resolveWeekdayName({'AttendanceDay': 'FRI'}), 'Friday');
      expect(resolveWeekdayName({'WeekDay': 'Sunday'}), 'Sunday');
    });

    test('falls back to numeric Day 1..7', () {
      expect(resolveWeekdayName({'Day': 1}), 'Monday');
      expect(resolveWeekdayName({'Day': '7'}), 'Sunday');
    });

    test('drops the official placeholder row', () {
      final placeholder = {
        'AttendanceDay': 'NA',
        'AttendanceTime': '',
        'Day': 0,
        'Description': 'Dear Student, Your Timetable Will be available Shortly',
      };
      expect(resolveWeekdayName(placeholder), isNull);
      expect(isTimetablePlaceholder(placeholder), isTrue);
      expect(resolveWeekdayName({'AttendanceDay': 'NA', 'Day': 2}), isNull);
      expect(resolveWeekdayName({'Day': 0}), isNull);
    });

    test('returns null for unknown weekdays / non-maps', () {
      expect(resolveWeekdayName({'AttendanceDay': 'Funday'}), isNull);
      expect(resolveWeekdayName({'Day': 9}), isNull);
      expect(resolveWeekdayName('nope'), isNull);
    });
  });

  group('parseMakeupDate', () {
    test('ISO and yyyy-M-d timestamps', () {
      expect(parseMakeupDate('2026-01-15'), DateTime(2026, 1, 15));
      expect(parseMakeupDate('2026-01-15T00:00:00'), DateTime(2026, 1, 15));
    });

    test('M/D/YYYY (UMS sibling format)', () {
      expect(parseMakeupDate('12/25/2026'), DateTime(2026, 12, 25));
      expect(parseMakeupDate('1/5/2026'), DateTime(2026, 1, 5));
    });

    test('DD-MM-YYYY and DD.MM.YYYY', () {
      expect(parseMakeupDate('15-12-2026'), DateTime(2026, 12, 15));
      expect(parseMakeupDate('31.12.2026'), DateTime(2026, 12, 31));
    });

    test('named months in both orders', () {
      expect(parseMakeupDate('31 December 2026'), DateTime(2026, 12, 31));
      expect(parseMakeupDate('5 Jan 2026'), DateTime(2026, 1, 5));
      expect(parseMakeupDate('December 31, 2026'), DateTime(2026, 12, 31));
    });

    test('returns null for empty or unparseable values', () {
      expect(parseMakeupDate(''), isNull);
      expect(parseMakeupDate('soon'), isNull);
      expect(parseMakeupDate('32/13/2026'), isNull);
    });
  });

  group('makeupEntryForDay', () {
    test('maps all 9 makeup endpoint fields', () {
      final entry = makeupEntryForDay({
        'CourseCode': 'cse320',
        'GroupNo': 'G1',
        'AttendanceType': 'Lecture',
        'Category': 'Makeup',
        'LectureTime': '02:00 PM - 03:00 PM',
        'RoomNo': '14-305',
        'SectionNo': 'K20',
        'MakeupAdjustmentBy': 'Some Faculty',
        'MakeupAdjustmentDate': '15-12-2026',
      }, weekday: 'Tuesday');

      expect(entry, isNotNull);
      expect(entry!['code'], 'CSE320');
      expect(entry['group'], 'G1');
      expect(entry['type'], 'Lecture');
      expect(entry['category'], 'Makeup');
      expect(entry['time'], '02:00 PM - 03:00 PM');
      expect(entry['room'], '14-305');
      expect(entry['section'], 'K20');
      expect(entry['by'], 'Some Faculty');
      expect(entry['date'], '15-12-2026');
      expect(entry['status'], 'makeup');
      expect(entry['weekday'], 'Tuesday');
    });

    test('defaults a missing room and ignores non-map rows', () {
      final entry = makeupEntryForDay({'CourseCode': 'XYZ'});
      expect(entry!['room'], 'Room');
      expect(makeupEntryForDay('bad'), isNull);
    });
  });

  test('isSameDay compares calendar date only', () {
    expect(isSameDay(DateTime(2026, 12, 19, 23, 59), DateTime(2026, 12, 19)), isTrue);
    expect(isSameDay(DateTime(2026, 12, 20), DateTime(2026, 12, 19)), isFalse);
  });
}
