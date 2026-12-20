import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_touch/models/academic_models.dart';

void main() {
  group('Results / marks models', () {
    test('SemesterResultRow splits "Grade: X" but keeps full raw', () {
      final r = SemesterResultRow.fromJson({
        'RomanTerm': 'I',
        'CourseCode': 'CSE101',
        'Course': 'Programming',
        'TermPercentOrTGPA': '8.5',
        'GradeOrMarks': 'Grade: A+',
      });
      expect(r.romanTerm, 'I');
      expect(r.courseCode, 'CSE101');
      expect(r.gradeOrMarks, 'A+');
      expect(r.gradeLabel, 'Grade: A+');
      expect(r.termPercentOrTgpa, '8.5');
    });

    test('SemesterResultRow keeps value without prefix', () {
      final r = SemesterResultRow.fromJson({'GradeOrMarks': '9.2'});
      expect(r.gradeOrMarks, '9.2');
    });

    test('MarksDetailRow maps official bindings', () {
      final r = MarksDetailRow.fromJson({
        'Termid': '1',
        'CourseCode': 'CSE101',
        'Coursename': 'Programming',
        'ExamType': 'Mid Term',
        'MarksObtd': '18',
        'MarksMax': '20',
        'WMarksObtd': '9',
        'WeightMarksMax': '10',
      });
      expect(r.termId, '1');
      expect(r.courseName, 'Programming');
      expect(r.marksObtd, '18');
      expect(r.weightMarksMax, '10');
    });

    test('ReappearResultRow', () {
      final r = ReappearResultRow.fromJson({
        'Termid': 2,
        'RomanTerm': 'II',
        'CourseCode': 'CSE201',
        'GradeOrMarks': 'E',
        'DetailTerm': 'Reappear',
      });
      expect(r.termId, '2');
      expect(r.romanTerm, 'II');
      expect(r.detailTerm, 'Reappear');
    });

    test('OdlMarksRow', () {
      final r = OdlMarksRow.fromJson({
        'TermId': 'III',
        'CourseName': 'Maths',
        'MarksType': 'Assignment',
        'MaximumMarks': '10',
        'MarksObtained': '8',
        'WtMaximumMarks': '5',
        'WtMarksObtained': '4',
      });
      expect(r.termId, 'III');
      expect(r.courseName, 'Maths');
      expect(r.marksType, 'Assignment');
      expect(r.wtMarksObtained, '4');
    });

    test('AssignmentMarksRow', () {
      final r = AssignmentMarksRow.fromJson({
        'CourseCode': 'CSE202',
        'Title': 'Lab 1',
        'Category': 'Practical',
        'MarksObtained': '9',
        'MaxMarks': '10',
        'Reason': '',
        'MarksOBT': '9',
        'MarksPercentage': '90',
        'FileUrl': 'https://x/y.pdf',
      });
      expect(r.courseCode, 'CSE202');
      expect(r.title, 'Lab 1');
      expect(r.category, 'Practical');
      expect(r.marksPercentage, '90');
    });

    test('SubjectMarksRow maps mobileapi camelCase keys', () {
      final r = SubjectMarksRow.fromJson({
        'termId': 1,
        'courseCode': 'CSE202',
        'coursename': 'DS',
        'examTypeShortName': 'CA',
        'marksObtd': 12,
        'marksMax': 15,
        'wMarksObtd': 6,
        'weightMarksMax': 7.5,
      });
      expect(r.termId, '1');
      expect(r.courseName, 'DS');
      expect(r.examType, 'CA');
      expect(r.marksObtd, '12');
      expect(r.weightMarksMax, '7.5');
    });
  });

  group('Exam models', () {
    test('SeatingPlanRow', () {
      final r = SeatingPlanRow.fromJson({
        'date': '20-12-2026',
        'time': '10:00 AM',
        'roomNo': '26-505',
        'courseCode': 'CSE202',
        'courseName': 'DS',
        'reportingTime': '09:30 AM',
        'defaulterDetail': '',
      });
      expect(r.roomNo, '26-505');
      expect(r.date, '20-12-2026');
      expect(r.courseName, 'DS');
    });

    test('AdmitCard parses wrapper + nested Courses', () {
      final a = AdmitCard.fromJson({
        'CenterCode': 'C1',
        'Centername': 'Main Centre',
        'CenterAddress': 'Jalandhar',
        'value': {
          'Name': 'Student A',
          'RegdNo': '12505327',
          'PName': 'Parent',
          'ECode': 'E9',
          'Courses': [
            {
              'CourseCode': 'CSE202',
              'Term': 'I',
              'EDate': '20-12-2026',
              'ExamType': 'End Term',
              'ReportingTime': '09:30',
              'ExamTimings': '10:00-12:00',
            }
          ],
        },
      });
      expect(a.centerCode, 'C1');
      expect(a.centerName, 'Main Centre');
      expect(a.name, 'Student A');
      expect(a.regdNo, '12505327');
      expect(a.courses.length, 1);
      expect(a.courses.first.courseCode, 'CSE202');
      expect(a.courses.first.examTimings, '10:00-12:00');
    });

    test('ExamAttendanceRow / SamplePaperRow / EventItem', () {
      final e = ExamAttendanceRow.fromJson({
        'courseCode': 'CSE202',
        'courseName': 'DS',
        'termId': '1',
        'examType': 'End Term',
        'examDate': '20-12-2026',
        'examTiming': '10:00',
        'seat': 'A-12',
        'status': 'Present',
      });
      expect(e.courseCode, 'CSE202');
      expect(e.seat, 'A-12');
      expect(e.status, 'Present');

      final s = SamplePaperRow.fromJson({
        'semester': '1',
        'semesterName': 'Semester 1',
        'courseCode': 'CSE101',
        'courseTitle': 'Programming',
        'fileUrl': 'https://x/sample.pdf',
      });
      expect(s.courseCode, 'CSE101');
      expect(s.semesterName, 'Semester 1');

      final ev = EventItem.fromJson({
        'Title': 'Hackathon',
        'Venue': 'Block 34',
        'EventDate': '25-12-2026',
        'EventTime': '10:00 AM',
        'Description': '<p>Join us</p>',
      });
      expect(ev.title, 'Hackathon');
      expect(ev.venue, 'Block 34');
      expect(ev.description, '<p>Join us</p>');
    });
  });

  group('Quiz models', () {
    test('QuizSubject / QuizItem / QuizQuestionData', () {
      final s = QuizSubject.fromJson({'CourseCode': 'CSE202', 'CourseName': 'DS'});
      expect(s.courseCode, 'CSE202');
      expect(s.courseName, 'DS');

      final q = QuizItem.fromJson({
        'QuizId': '9',
        'CourseCode': 'CSE202',
        'LectureType': 'Lecture',
        'LectureDate': '18-12-2026',
        'LectureFromTime': '10:00',
        'NoOfQuestions': '5',
        'RightAnswers': '4',
        'LectureNumber': '12',
        'FacultyLogin': 'F1',
        'AlongWithFeedback': 'True',
      });
      expect(q.quizId, '9');
      expect(q.noOfQuestions, '5');
      expect(q.rightAnswers, '4');

      final d = QuizQuestionData.fromJson({
        'Ratings': [
          {
            'QuestionText': 'Rate the lecture',
            'options': [
              {'Id': '1', 'OptionText': 'Good'}
            ]
          }
        ],
        'Questions': [
          {
            'QuestionId': '1',
            'QuestionText': '2+2?',
            'options': [
              {'Id': 'a', 'OptionText': '4'}
            ]
          }
        ],
      });
      expect(d.ratings.length, 1);
      expect(d.questions.length, 1);
      expect((d.questions.first['options'] as List).length, 1);
    });
  });
}
