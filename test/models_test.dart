import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_touch/models/announcement_models.dart';
import 'package:lpu_touch/models/attendance_models.dart';
import 'package:lpu_touch/models/message_models.dart';
import 'package:lpu_touch/models/model_utils.dart';
import 'package:lpu_touch/models/timetable_models.dart';

void main() {
  group('model_utils', () {
    test('asMapList handles double-encoded / wrapped payloads', () {
      expect(asMapList('[{"a":1}]'), isEmpty); // not decoded here
      expect(asMapList({'data': [{'a': 1}]}), [
        {'a': 1}
      ]);
      expect(asMapList([1, {'a': 2}, 'x']), [
        {'a': 2}
      ]);
    });

    test('cleanRows drops rows with a non-empty Error', () {
      final rows = cleanRows([
        {'CourseCode': 'A', 'Error': ''},
        {'Error': 'Session expired'},
      ]);
      expect(rows.length, 1);
      expect(rows.first['CourseCode'], 'A');
    });

    test('friendlyDate parses ISO and M/D/YYYY', () {
      expect(friendlyDate('2026-01-15T00:00:00'), '15 Jan 2026');
      expect(friendlyDate('12/19/2026'), '19 Dec 2026');
      expect(friendlyDate('not a date'), 'not a date');
    });
  });

  group('AttendanceCourse', () {
    test('parses numeric strings and tolerates missing fields', () {
      final c = AttendanceCourse.fromJson({
        'CourseCode': 'CSE202',
        'CourseName': 'Data Structures',
        'Faculty': 'Dr. X',
        'Total_Perc': '82.5 %',
        'Total_Attd': '33',
        'Total_Delv': '40',
        'Total': '82.5',
        'Room': '26-505',
        'Group': 'G1',
        'Section': 'K20',
        'RollNumber': 'R1',
        'Last_Date': '12/18/2026',
      });
      expect(c.courseCode, 'CSE202');
      expect(c.totalPercent, 82.5);
      expect(c.totalAttended, 33);
      expect(c.attendedLabel, '33 / 40');
      expect(c.group, 'G1');
      expect(c.lastDate, '12/18/2026');
    });

    test('defaults courseCode and tolerates empty map', () {
      final c = AttendanceCourse.fromJson({});
      expect(c.courseCode, '—');
      expect(c.faculty, 'Unknown Faculty');
      expect(c.attendedLabel, '—');
    });
  });

  group('AttendanceDetailEntry', () {
    test('maps P/A status and BlockReason', () {
      final e = AttendanceDetailEntry.fromJson({
        'AttendanceCode': 'a',
        'AttendanceDate': '2026-12-10T00:00:00',
        'AttendanceType': 'Lecture',
        'AttendanceTime': '09:00 - 10:00',
        'BlockReason': 'Medical',
        'Name': 'Dr. Y',
        'LoginName': '12345',
      });
      expect(e.attendanceCode, 'A');
      expect(e.isAbsent, isTrue);
      expect(e.isPresent, isFalse);
      expect(e.hasBlockReason, isTrue);
      expect(e.name, 'Dr. Y');
      expect(e.loginName, '12345');
    });

    test('OK block reason is not treated as a block', () {
      final e = AttendanceDetailEntry.fromJson({'AttendanceCode': 'P', 'BlockReason': 'OK'});
      expect(e.isPresent, isTrue);
      expect(e.hasBlockReason, isFalse);
    });
  });

  group('Rectification models', () {
    test('reason id/description', () {
      final r = RectificationReason.fromJson({'Id': 9, 'Description': 'Missing In Punch'});
      expect(r.id, '9');
      expect(r.description, 'Missing In Punch');
    });

    test('request fields', () {
      final r = RectificationRequest.fromJson({
        'RectificationId': 12,
        'Emp_name': 'A B',
        'EmpCode': '12505327',
        'RectificationDate': '2026-12-18 00:00:00',
        'InTime': '2026-12-18 09:00:00',
        'OutTime': '2026-12-18 00:00:00',
        'Description': 'Missing In Punch',
        'Status': 'Pending',
      });
      expect(r.rectificationId, '12');
      expect(r.empCode, '12505327');
      expect(r.status, 'Pending');
      expect(r.description, 'Missing In Punch');
    });
  });

  group('Announcement / Message models', () {
    test('Announcement maps live keys', () {
      final a = Announcement.fromJson({
        'AnnouncementId': '77',
        'Subject': 'Exam schedule',
        'Description': '<p>...',
        'Category': 'Examination',
        'EntryDate': '12/19/2026',
        'IsNew': 'Y',
        'Tab': 'S',
      });
      expect(a.id, '77');
      expect(a.subject, 'Exam schedule');
      expect(a.category, 'Examination');
      expect(a.isNew, isTrue);
      expect(a.tab, 'S');
    });

    test('MessageItem / MessageHistoryItem', () {
      final m = MessageItem.fromJson({
        'Subject': 'Hi',
        'Detail': '<p>Body</p>',
        'Announcement': 'A',
        'TotalMessages': '3',
      });
      expect(m.subject, 'Hi');
      expect(m.detail, '<p>Body</p>');
      expect(m.totalMessages, '3');

      final h = MessageHistoryItem.fromJson({
        'Subject': 'S',
        'Announcement': 'A',
        'Detail': 'Entry Date : 15-12-2026',
        'RouteName': '/x',
      });
      expect(h.subject, 'S');
      expect(h.detail, 'Entry Date : 15-12-2026');
      expect(h.routeName, '/x');
    });
  });

  group('MakeupClass / TimetableEntry', () {
    test('MakeupClass maps all 9 fields and parses date', () {
      final m = MakeupClass.fromJson({
        'CourseCode': 'cse320',
        'GroupNo': 'G1',
        'AttendanceType': 'Lecture',
        'Category': 'Makeup',
        'LectureTime': '02:00 PM - 03:00 PM',
        'RoomNo': '14-305',
        'SectionNo': 'K20',
        'MakeupAdjustmentBy': 'Faculty',
        'MakeupAdjustmentDate': '15-12-2026',
      });
      expect(m.courseCode, 'CSE320');
      expect(m.parsedDate, DateTime(2026, 12, 15));
      final d = m.toDisplayMap();
      expect(d['status'], 'makeup');
      expect(d['by'], 'Faculty');
      expect(d['section'], 'K20');
    });

    test('TimetableEntry rejects the placeholder and parses description', () {
      expect(
        TimetableEntry.tryFromJson({
          'AttendanceDay': 'NA',
          'Day': 0,
          'Description': 'Dear Student, Your Timetable Will be available Shortly',
        }),
        isNull,
      );
      final e = TimetableEntry.tryFromJson({
        'AttendanceDay': 'Monday',
        'Day': 1,
        'AttendanceTime': '09:00 AM - 10:00 AM',
        'Description': 'Lecture/C:CSE202 /G:G1 /R:26-505',
      });
      expect(e, isNotNull);
      expect(e!.weekday, 'Monday');
      expect(e.code, 'CSE202');
      expect(e.group, 'G1');
      expect(e.room, '26-505');
    });
  });
}
