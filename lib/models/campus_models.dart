import 'model_utils.dart';

/// Library search result (`GET /GetLibraryBookSearch/...`).
/// Official bindings (`5207.…js`): Title, AuthorName, PublicationYear.
class LibraryBook {
  final String title;
  final String authorName;
  final String publicationYear;
  final Map<String, dynamic> raw;

  const LibraryBook({
    required this.title,
    required this.authorName,
    required this.publicationYear,
    required this.raw,
  });

  factory LibraryBook.fromJson(Map<String, dynamic> json) => LibraryBook(
        title: asString(json['Title']),
        authorName: asString(json['AuthorName']),
        publicationYear: asString(json['PublicationYear']),
        raw: json,
      );
}

/// Issued book (`GET /GetUserLibraryBook/{token}/{deviceId}/{userId}`).
/// Official bindings (`2983.…js`): Title, Author, Library_Location, AccNo,
/// DaysLeft, Due_Date.
class IssuedBook {
  final String title;
  final String author;
  final String libraryLocation;
  final String accNo;
  final String daysLeft;
  final String dueDate;
  final Map<String, dynamic> raw;

  const IssuedBook({
    required this.title,
    required this.author,
    required this.libraryLocation,
    required this.accNo,
    required this.daysLeft,
    required this.dueDate,
    required this.raw,
  });

  factory IssuedBook.fromJson(Map<String, dynamic> json) => IssuedBook(
        title: asString(json['Title']),
        author: asString(json['Author']),
        libraryLocation: asString(json['Library_Location']),
        accNo: asString(json['AccNo']),
        daysLeft: asString(json['DaysLeft']),
        dueDate: asString(json['Due_Date']),
        raw: json,
      );
}

/// Row of mobileapi `GET /api/Student/GetLibraryData` → `{LibraryData: [...]}`
/// (`55.…js`): bookTitle, accession, author, location, daysleft, issueDate,
/// returnDate.
class LibraryDataBook {
  final String bookTitle;
  final String accession;
  final String author;
  final String location;
  final String daysLeft;
  final String issueDate;
  final String returnDate;
  final Map<String, dynamic> raw;

  const LibraryDataBook({
    required this.bookTitle,
    required this.accession,
    required this.author,
    required this.location,
    required this.daysLeft,
    required this.issueDate,
    required this.returnDate,
    required this.raw,
  });

  factory LibraryDataBook.fromJson(Map<String, dynamic> json) => LibraryDataBook(
        bookTitle: asString(json['bookTitle']),
        accession: asString(json['accession']),
        author: asString(json['author']),
        location: asString(json['location']),
        daysLeft: asString(json['daysleft'], asString(json['daysLeft'])),
        issueDate: asString(json['issueDate']),
        returnDate: asString(json['returnDate']),
        raw: json,
      );
}

/// Leave balance `item1[0]` from `HL/GetLeaveBalance/1` (casual) or `/3`
/// (night): `{total, availed, balance}` (`4848.…js`).
class LeaveBalanceInfo {
  final String total;
  final String availed;
  final String balance;
  final Map<String, dynamic> raw;

  const LeaveBalanceInfo({
    required this.total,
    required this.availed,
    required this.balance,
    required this.raw,
  });

  factory LeaveBalanceInfo.fromJson(Map<String, dynamic> json) => LeaveBalanceInfo(
        total: asString(json['total']),
        availed: asString(json['availed']),
        balance: asString(json['balance']),
        raw: json,
      );
}

/// Leave record `HL/GetLeaveRecord` — bindings from `4848.…js`:
/// name, leaveType, status, checkIn, checkOut, dateOfLeaving, dateOfReturn,
/// reasonType.
class LeaveRecord {
  final String name;
  final String leaveType;
  final String status;
  final String checkIn;
  final String checkOut;
  final String dateOfLeaving;
  final String dateOfReturn;
  final String reasonType;
  final Map<String, dynamic> raw;

  const LeaveRecord({
    required this.name,
    required this.leaveType,
    required this.status,
    required this.checkIn,
    required this.checkOut,
    required this.dateOfLeaving,
    required this.dateOfReturn,
    required this.reasonType,
    required this.raw,
  });

  factory LeaveRecord.fromJson(Map<String, dynamic> json) => LeaveRecord(
        name: asString(json['name']),
        leaveType: asString(json['leaveType']),
        status: asString(json['status']),
        checkIn: asString(json['checkIn']),
        checkOut: asString(json['checkOut']),
        dateOfLeaving: asString(json['dateOfLeaving']),
        dateOfReturn: asString(json['dateOfReturn']),
        reasonType: asString(json['reasonType']),
        raw: json,
      );
}

/// Hostel attendance row — `4848.…js` / `3333.…js` bindings:
/// roomNumber, studentName, vid, attendanceCode, roomNo, verificationId.
class HostelAttendanceRow {
  final String roomNumber;
  final String studentName;
  final String vid;
  final String attendanceCode;
  final String roomNo;
  final String verificationId;
  final Map<String, dynamic> raw;

  const HostelAttendanceRow({
    required this.roomNumber,
    required this.studentName,
    required this.vid,
    required this.attendanceCode,
    required this.roomNo,
    required this.verificationId,
    required this.raw,
  });

  factory HostelAttendanceRow.fromJson(Map<String, dynamic> json) => HostelAttendanceRow(
        roomNumber: asString(json['roomNumber']),
        studentName: asString(json['studentName']),
        vid: asString(json['vid']),
        attendanceCode: asString(json['attendanceCode']),
        roomNo: asString(json['roomNo']),
        verificationId: asString(json['verificationId']),
        raw: json,
      );
}

/// Placement drive — `GetPlacementDetails`, `GetRecentDrives`, `GetDriveResult`
/// bindings (`6529.…js`): CompanyName, DriveCode, Venue, StreamName,
/// SalaryPackage, Stream, DriveDate, Selected.
class PlacementDrive {
  final String companyName;
  final String driveCode;
  final String venue;
  final String streamName;
  final String salaryPackage;
  final String stream;
  final String driveDate;
  final String selected;
  final Map<String, dynamic> raw;

  const PlacementDrive({
    required this.companyName,
    required this.driveCode,
    required this.venue,
    required this.streamName,
    required this.salaryPackage,
    required this.stream,
    required this.driveDate,
    required this.selected,
    required this.raw,
  });

  factory PlacementDrive.fromJson(Map<String, dynamic> json) => PlacementDrive(
        companyName: asString(json['CompanyName']),
        driveCode: asString(json['DriveCode']),
        venue: asString(json['Venue']),
        streamName: asString(json['StreamName']),
        salaryPackage: asString(json['SalaryPackage']),
        stream: asString(json['Stream']),
        driveDate: asString(json['DriveDate']),
        selected: asString(json['Selected']),
        raw: json,
      );
}

/// Drive summary row — `GetDriveSummaryAll` / `GetDriveSummaryDetails`
/// (`8706.…js`, `7794.…js`): driveType, eligible, registred, participated,
/// resultDeclared, selected, companyName, salaryPackage.
class DriveSummaryRow {
  final String driveType;
  final String eligible;
  final String registred;
  final String participated;
  final String resultDeclared;
  final String selected;
  final String companyName;
  final String salaryPackage;
  final Map<String, dynamic> raw;

  const DriveSummaryRow({
    required this.driveType,
    required this.eligible,
    required this.registred,
    required this.participated,
    required this.resultDeclared,
    required this.selected,
    required this.companyName,
    required this.salaryPackage,
    required this.raw,
  });

  factory DriveSummaryRow.fromJson(Map<String, dynamic> json) => DriveSummaryRow(
        driveType: asString(json['driveType']),
        eligible: asString(json['eligible']),
        registred: asString(json['registred'], asString(json['registered'])),
        participated: asString(json['participated']),
        resultDeclared: asString(json['resultDeclared']),
        selected: asString(json['selected']),
        companyName: asString(json['companyName'], asString(json['CompanyName'])),
        salaryPackage: asString(json['salaryPackage'], asString(json['SalaryPackage'])),
        raw: json,
      );
}

/// Bus route — mobileapi `GET /api/Student/GetBusRoutes` → `{item1: [...]}`
/// (`4108.…js`): routeId, routeName, annualFee, sessionName.
class BusRoute {
  final String routeId;
  final String routeName;
  final String annualFee;
  final String sessionName;
  final Map<String, dynamic> raw;

  const BusRoute({
    required this.routeId,
    required this.routeName,
    required this.annualFee,
    required this.sessionName,
    required this.raw,
  });

  factory BusRoute.fromJson(Map<String, dynamic> json) => BusRoute(
        routeId: asString(json['routeId'], asString(json['routeID'])),
        routeName: asString(json['routeName']),
        annualFee: asString(json['annualFee']),
        sessionName: asString(json['sessionName']),
        raw: json,
      );
}

/// Pick-up point `GET /api/Student/GetPickUpPoint/{routeId}` → `{item1: [...]}`
/// (`4108.…js`): stationId, stationName, charges.
class PickupPoint {
  final String stationId;
  final String stationName;
  final String charges;
  final Map<String, dynamic> raw;

  const PickupPoint({
    required this.stationId,
    required this.stationName,
    required this.charges,
    required this.raw,
  });

  factory PickupPoint.fromJson(Map<String, dynamic> json) => PickupPoint(
        stationId: asString(json['stationId']),
        stationName: asString(json['stationName']),
        charges: asString(json['charges']),
        raw: json,
      );
}

/// Transport session `GET /api/Student/GetTransportSession` → `{item1: [...]}`
/// (`4108.…js`): transportSessionID, trasportSession, sessionName,
/// cityFullName, stationName, feecharges.
class TransportSessionInfo {
  final String transportSessionId;
  final String sessionName;
  final String cityFullName;
  final String stationName;
  final String feeCharges;
  final Map<String, dynamic> raw;

  const TransportSessionInfo({
    required this.transportSessionId,
    required this.sessionName,
    required this.cityFullName,
    required this.stationName,
    required this.feeCharges,
    required this.raw,
  });

  factory TransportSessionInfo.fromJson(Map<String, dynamic> json) => TransportSessionInfo(
        transportSessionId: asString(json['transportSessionID']),
        sessionName: asString(json['trasportSession'], asString(json['sessionName'])),
        cityFullName: asString(json['cityFullName']),
        stationName: asString(json['stationName']),
        feeCharges: asString(json['feecharges']),
        raw: json,
      );
}

/// Doctor row from `GET /GetDoctors/{token}/{deviceId}/{userId}` (`6127.…js`):
/// Specialization, SpecializationId, DoctorName, Name, UmsId.
class Doctor {
  final String specialization;
  final String specializationId;
  final String doctorName;
  final String name;
  final String umsId;
  final Map<String, dynamic> raw;

  const Doctor({
    required this.specialization,
    required this.specializationId,
    required this.doctorName,
    required this.name,
    required this.umsId,
    required this.raw,
  });

  factory Doctor.fromJson(Map<String, dynamic> json) => Doctor(
        specialization: asString(json['Specialization']),
        specializationId: asString(json['SpecializationId']),
        doctorName: asString(json['DoctorName']),
        name: asString(json['Name']),
        umsId: asString(json['UmsId'], asString(json['DoctorId'])),
        raw: json,
      );
}

/// Doctor slot row from
/// `GET /GetDoctorData/{token}/{deviceId}/{userId}/{doctorId}/{date}`
/// (`6127.…js`): Day, FromTime, ToTime, Name.
class DoctorSlot {
  final String day;
  final String fromTime;
  final String toTime;
  final String name;
  final Map<String, dynamic> raw;

  const DoctorSlot({
    required this.day,
    required this.fromTime,
    required this.toTime,
    required this.name,
    required this.raw,
  });

  factory DoctorSlot.fromJson(Map<String, dynamic> json) => DoctorSlot(
        day: asString(json['Day']),
        fromTime: asString(json['FromTime']),
        toTime: asString(json['ToTime']),
        name: asString(json['Name']),
        raw: json,
      );
}

/// Visitor gate pass row — `3437.…js` bindings: GatePassNo, ScheduledDate,
/// Name, NumberOfPersons, Address, Phone, EarlierVisit, VehicleType,
/// PurposeOfVisit, ScheduledTime, DatetimeOut, IsCancelled, VehicleNo, Hostel,
/// room, CategoryName.
class VisitorPassRow {
  final String gatePassNo;
  final String scheduledDate;
  final String name;
  final String numberOfPersons;
  final String address;
  final String phone;
  final String earlierVisit;
  final String vehicleType;
  final String vehicleNo;
  final String purposeOfVisit;
  final String scheduledTime;
  final String dateTimeOut;
  final String isCancelled;
  final String categoryName;
  final Map<String, dynamic> raw;

  const VisitorPassRow({
    required this.gatePassNo,
    required this.scheduledDate,
    required this.name,
    required this.numberOfPersons,
    required this.address,
    required this.phone,
    required this.earlierVisit,
    required this.vehicleType,
    required this.vehicleNo,
    required this.purposeOfVisit,
    required this.scheduledTime,
    required this.dateTimeOut,
    required this.isCancelled,
    required this.categoryName,
    required this.raw,
  });

  factory VisitorPassRow.fromJson(Map<String, dynamic> json) => VisitorPassRow(
        gatePassNo: asString(json['GatePassNo']),
        scheduledDate: asString(json['ScheduledDate']),
        name: asString(json['Name']),
        numberOfPersons: asString(json['NumberOfPersons']),
        address: asString(json['Address']),
        phone: asString(json['Phone']),
        earlierVisit: asString(json['EarlierVisit']),
        vehicleType: asString(json['VehicleType']),
        vehicleNo: asString(json['VehicleNo']),
        purposeOfVisit: asString(json['PurposeOfVisit']),
        scheduledTime: asString(json['ScheduledTime']),
        dateTimeOut: asString(json['DatetimeOut']),
        isCancelled: asString(json['IsCancelled']),
        categoryName: asString(json['CategoryName']),
        raw: json,
      );
}

/// No-dues detail row from
/// `GET /GetStudentNoDueDetails/{token}/{deviceId}/{userId}/{noDueId}`
/// (`6780.…js`): Clearance, ResponsilbeDepartment, AuthorityName,
/// AuthorityRemarks, RemarksBy, RemarksTimestamp, Status, ResponsiblePerson,
/// Name, ContactNo, NoDueSheet, Additional.
class NoDueDetail {
  final String clearance;
  final String department;
  final String authorityName;
  final String authorityRemarks;
  final String remarksBy;
  final String remarksTimestamp;
  final String status;
  final String responsiblePerson;
  final String name;
  final String contactNo;
  final String noDueSheet;
  final String additional;
  final Map<String, dynamic> raw;

  const NoDueDetail({
    required this.clearance,
    required this.department,
    required this.authorityName,
    required this.authorityRemarks,
    required this.remarksBy,
    required this.remarksTimestamp,
    required this.status,
    required this.responsiblePerson,
    required this.name,
    required this.contactNo,
    required this.noDueSheet,
    required this.additional,
    required this.raw,
  });

  factory NoDueDetail.fromJson(Map<String, dynamic> json) => NoDueDetail(
        clearance: asString(json['Clearance']),
        department: asString(json['ResponsilbeDepartment'], asString(json['ResponsibleDepartment'])),
        authorityName: asString(json['AuthorityName']),
        authorityRemarks: asString(json['AuthorityRemarks']),
        remarksBy: asString(json['RemarksBy']),
        remarksTimestamp: asString(json['RemarksTimestamp']),
        status: asString(json['Status']),
        responsiblePerson: asString(json['ResponsiblePerson']),
        name: asString(json['Name']),
        contactNo: asString(json['ContactNo']),
        noDueSheet: asString(json['NoDueSheet']),
        additional: asString(json['Additional']),
        raw: json,
      );
}

/// Inventory row from `GET /GetInventoryReport/{token}/{deviceId}/{userId}`
/// (`6489.…js`): Sno, Code, ItemDescription, ItemType, Qty, UOM.
class InventoryItem {
  final String sno;
  final String code;
  final String itemDescription;
  final String itemType;
  final String qty;
  final String uom;
  final Map<String, dynamic> raw;

  const InventoryItem({
    required this.sno,
    required this.code,
    required this.itemDescription,
    required this.itemType,
    required this.qty,
    required this.uom,
    required this.raw,
  });

  factory InventoryItem.fromJson(Map<String, dynamic> json) => InventoryItem(
        sno: asString(json['Sno']),
        code: asString(json['Code']),
        itemDescription: asString(json['ItemDescription']),
        itemType: asString(json['ItemType']),
        qty: asString(json['Qty']),
        uom: asString(json['UOM']),
        raw: json,
      );
}

/// Certificate defaulter row — `3291.…js`: Grade, DefaulterReason, MarkedDate.
class CertificateDefaulter {
  final String grade;
  final String defaulterReason;
  final String markedDate;
  final Map<String, dynamic> raw;

  const CertificateDefaulter({
    required this.grade,
    required this.defaulterReason,
    required this.markedDate,
    required this.raw,
  });

  factory CertificateDefaulter.fromJson(Map<String, dynamic> json) => CertificateDefaulter(
        grade: asString(json['Grade']),
        defaulterReason: asString(json['DefaulterReason'], asString(json['GradeDefaulterReason'])),
        markedDate: asString(json['MarkedDate'], asString(json['GradeMarkedDate'])),
        raw: json,
      );
}

/// Laundry record — `7320.…js`: name, hostel, totalItems, laundryDate, tokenNo,
/// status.
class LaundryRecord {
  final String name;
  final String hostel;
  final String totalItems;
  final String laundryDate;
  final String tokenNo;
  final String status;
  final Map<String, dynamic> raw;

  const LaundryRecord({
    required this.name,
    required this.hostel,
    required this.totalItems,
    required this.laundryDate,
    required this.tokenNo,
    required this.status,
    required this.raw,
  });

  factory LaundryRecord.fromJson(Map<String, dynamic> json) => LaundryRecord(
        name: asString(json['name'], asString(json['Name'])),
        hostel: asString(json['hostel'], asString(json['Hostel'])),
        totalItems: asString(json['totalItems'], asString(json['TotalItems'])),
        laundryDate: asString(json['laundryDate'], asString(json['LaundryDate'])),
        tokenNo: asString(json['tokenNo'], asString(json['TokenNo'])),
        status: asString(json['status'], asString(json['Status'])),
        raw: json,
      );
}
