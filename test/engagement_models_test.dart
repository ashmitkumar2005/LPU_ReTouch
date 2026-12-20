import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_touch/models/engagement_models.dart';

void main() {
  test('RmsRequest maps official bindings', () {
    final r = RmsRequest.fromJson({
      'Id': 12,
      'Subject': 'Fan not working',
      'Description': 'Room 101 fan',
      'Remarks': 'In progress',
      'OrginDate': '18-12-2026',
    });
    expect(r.id, '12');
    expect(r.subject, 'Fan not working');
    expect(r.description, 'Room 101 fan');
    expect(r.remarks, 'In progress');
    expect(r.orginDate, '18-12-2026');
  });

  test('TeacherOnLeave maps courseCode/teacherName/section', () {
    final t = TeacherOnLeave.fromJson({
      'courseCode': 'CSE202',
      'teacherName': 'Dr. X',
      'section': 'K20',
    });
    expect(t.courseCode, 'CSE202');
    expect(t.teacherName, 'Dr. X');
    expect(t.section, 'K20');
  });

  test('MinorPollingArea maps area/preference fields', () {
    final a = MinorPollingArea.fromJson({
      'areaName': 'Robotics',
      'areaCount': '3',
      'isUpcoming': 'true',
      'totalSeats': '60',
      'pref1Seats': '40',
      'selectionCriteria': 'CGPA',
      'percent': '75',
      'cgpA0to3pt99': '10',
      'cgpA4to5pt99': '20',
      'cgpA6to7pt99': '30',
      'cgpAgteq8': '5',
    });
    expect(a.areaName, 'Robotics');
    expect(a.isUpcoming, isTrue);
    expect(a.totalSeats, '60');
    expect(a.cgpAgteq8, '5');

    final upcoming = MinorPollingArea.fromJson({'areaName': 'X', 'isUpcoming': true});
    expect(upcoming.isUpcoming, isTrue);
    expect(upcoming.areaCount, '');
  });

  test('GamificationSchool maps monthText/schoolRank/schoolName/schoolPoints', () {
    final s = GamificationSchool.fromJson({
      'monthText': 'December 2026',
      'schoolRank': '2',
      'schoolName': 'SCSE',
      'schoolPoints': '450',
    });
    expect(s.monthText, 'December 2026');
    expect(s.schoolRank, '2');
    expect(s.schoolName, 'SCSE');
    expect(s.schoolPoints, '450');
  });

  test('ThriveDialogue reads top-level or nested result', () {
    final flat = ThriveDialogue.fromJson({
      'lectureDate': '18-12-2026',
      'lectureTime': '10:00',
      'courseCode': 'CSE202',
      'section': 'K20',
      'dialogueType': 'Moral',
      'studentYear': '2',
      'dialogue': 'Be kind',
      'objective': 'Empathy',
    });
    expect(flat.dialogue, 'Be kind');
    expect(flat.courseCode, 'CSE202');

    final nested = ThriveDialogue.fromJson({
      'regNo': '12505327',
      'name': 'Student',
      'result': {
        'lectureDate': '19-12-2026',
        'dialogue': 'Keep learning',
        'objective': 'Growth',
      },
    });
    expect(nested.lectureDate, '19-12-2026');
    expect(nested.dialogue, 'Keep learning');
  });

  test('StudentFeedbackData splits Questions and Schedule', () {
    final d = StudentFeedbackData.fromJson({
      'Questions': [
        {'Id': '1', 'Question': 'How was the lecture?'}
      ],
      'Schedule': {'status': 'open'},
    });
    expect(d.questions.length, 1);
    expect(d.schedule, {'status': 'open'});
  });
}
