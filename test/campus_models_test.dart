import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_touch/models/campus_models.dart';
import 'package:lpu_touch/services/campus_service.dart';

void main() {
  group('rowsOf normalisation', () {
    test('handles list, item1, first-list and object', () {
      expect(CampusService.rowsOf([{'a': 1}]).length, 1);
      expect(CampusService.rowsOf({'item1': [{'a': 1}, {'a': 2}]}).length, 2);
      expect(CampusService.rowsOf({'finYears': [{'a': 1}]}).length, 1);
      expect(CampusService.rowsOf({'a': 1}).length, 1);
      expect(CampusService.rowsOf(null), isEmpty);
    });

    test('drops Error rows', () {
      final rows = CampusService.rowsOf([
        {'a': 1, 'Error': ''},
        {'Error': 'boom'},
      ]);
      expect(rows.length, 1);
    });
  });

  test('Library models', () {
    final b = LibraryBook.fromJson({'Title': 'Clean Code', 'AuthorName': 'Robert Martin', 'PublicationYear': '2008'});
    expect(b.title, 'Clean Code');
    expect(b.authorName, 'Robert Martin');
    expect(b.publicationYear, '2008');

    final i = IssuedBook.fromJson({
      'Title': 'Clean Code', 'Author': 'RM', 'Library_Location': 'Block 34',
      'AccNo': 'A1', 'DaysLeft': '3', 'Due_Date': '22-12-2026',
    });
    expect(i.accNo, 'A1');
    expect(i.daysLeft, '3');
    expect(i.dueDate, '22-12-2026');

    final d = LibraryDataBook.fromJson({
      'bookTitle': 'DS', 'accession': '9', 'author': 'X', 'location': 'L1',
      'daysleft': '5', 'issueDate': '01-12-2026', 'returnDate': '15-12-2026',
    });
    expect(d.bookTitle, 'DS');
    expect(d.daysLeft, '5');
  });

  test('Leave / hostel models', () {
    final b = LeaveBalanceInfo.fromJson({'total': '10', 'availed': '4', 'balance': '6'});
    expect(b.balance, '6');

    final r = LeaveRecord.fromJson({
      'name': 'A', 'leaveType': 'Home', 'status': 'Approved', 'checkIn': '10:00',
      'checkOut': '18:00', 'dateOfLeaving': '20-12-2026', 'dateOfReturn': '22-12-2026',
      'reasonType': 'Family',
    });
    expect(r.leaveType, 'Home');
    expect(r.status, 'Approved');

    final h = HostelAttendanceRow.fromJson({
      'roomNumber': 'A-101', 'studentName': 'A', 'vid': 'V1',
      'attendanceCode': 'P', 'roomNo': '101', 'verificationId': 'X9',
    });
    expect(h.roomNumber, 'A-101');
    expect(h.verificationId, 'X9');
  });

  test('Placement models', () {
    final d = PlacementDrive.fromJson({
      'CompanyName': 'Acme', 'DriveCode': 'D1', 'Venue': 'Hall', 'StreamName': 'CSE',
      'SalaryPackage': '10 LPA', 'Stream': 'CSE', 'DriveDate': '25-12-2026', 'Selected': 'Y',
    });
    expect(d.companyName, 'Acme');
    expect(d.salaryPackage, '10 LPA');

    final s = DriveSummaryRow.fromJson({
      'driveType': 'On Campus', 'eligible': '500', 'registred': '120', 'participated': '100',
      'resultDeclared': '90', 'selected': '20', 'companyName': 'Acme', 'salaryPackage': '10 LPA',
    });
    expect(s.registred, '120');
    expect(s.selected, '20');
  });

  test('Transport models', () {
    final r = BusRoute.fromJson({'routeId': 7, 'routeName': 'Route 7', 'annualFee': '12000', 'sessionName': '2026'});
    expect(r.routeId, '7');
    expect(r.annualFee, '12000');

    final p = PickupPoint.fromJson({'stationId': 3, 'stationName': 'Stop A', 'charges': '500'});
    expect(p.stationName, 'Stop A');
    expect(p.charges, '500');

    final t = TransportSessionInfo.fromJson({
      'transportSessionID': 11, 'trasportSession': 'Even', 'cityFullName': 'Jalandhar',
      'stationName': 'Bus Stand', 'feecharges': '9000',
    });
    expect(t.transportSessionId, '11');
    expect(t.sessionName, 'Even');
  });

  test('Doctor models', () {
    final d = Doctor.fromJson({
      'Specialization': 'General', 'SpecializationId': 2, 'DoctorName': 'Dr. X',
      'Name': 'X', 'UmsId': 'U9',
    });
    expect(d.specialization, 'General');
    expect(d.umsId, 'U9');

    final s = DoctorSlot.fromJson({'Day': 'Monday', 'FromTime': '10:00', 'ToTime': '11:00', 'Name': 'Slot A'});
    expect(s.day, 'Monday');
    expect(s.fromTime, '10:00');
  });

  test('Visitor pass / no dues / inventory / certificate / laundry models', () {
    final v = VisitorPassRow.fromJson({
      'GatePassNo': 'GP1', 'ScheduledDate': '25-12-2026', 'Name': 'Visitor',
      'NumberOfPersons': '2', 'Phone': '999', 'PurposeOfVisit': 'Meeting',
      'VehicleType': 'Car', 'IsCancelled': 'No', 'CategoryName': 'Parent',
    });
    expect(v.gatePassNo, 'GP1');
    expect(v.numberOfPersons, '2');

    final n = NoDueDetail.fromJson({
      'Clearance': 'Yes', 'ResponsilbeDepartment': 'Library', 'AuthorityName': 'Librarian',
      'Status': 'Clear', 'ResponsiblePerson': 'Mr. A', 'Name': 'Lib', 'ContactNo': '123',
    });
    expect(n.department, 'Library');
    expect(n.status, 'Clear');

    final inv = InventoryItem.fromJson({'Sno': '1', 'Code': 'C1', 'ItemDescription': 'Chair', 'ItemType': 'Furniture', 'Qty': '10', 'UOM': 'pcs'});
    expect(inv.itemDescription, 'Chair');
    expect(inv.qty, '10');

    final cd = CertificateDefaulter.fromJson({'Grade': 'A', 'DefaulterReason': 'Pending', 'MarkedDate': '01-12-2026'});
    expect(cd.defaulterReason, 'Pending');

    final l = LaundryRecord.fromJson({
      'name': 'Student', 'hostel': 'BH1', 'totalItems': '5', 'laundryDate': '18-12-2026',
      'tokenNo': 'T9', 'status': 'Process',
    });
    expect(l.tokenNo, 'T9');
    expect(l.status, 'Process');
  });
}
