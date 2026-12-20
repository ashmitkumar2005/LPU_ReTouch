import 'model_utils.dart';

/// Row of
/// `GET /StudentAccountStatmentForServiceNew/{userId}/{token}/{deviceId}/{year}`.
/// Official bindings (`1775.…js`): YearName, Narration, Balance, Date, Amount, Type.
class FeeStatementRow {
  final String yearName;
  final String narration;
  final String balance;
  final String date;
  final String amount;
  final String type;
  final Map<String, dynamic> raw;

  const FeeStatementRow({
    required this.yearName,
    required this.narration,
    required this.balance,
    required this.date,
    required this.amount,
    required this.type,
    required this.raw,
  });

  factory FeeStatementRow.fromJson(Map<String, dynamic> json) {
    return FeeStatementRow(
      yearName: asString(json['YearName']),
      narration: asString(json['Narration']),
      balance: asString(json['Balance']),
      date: asString(json['Date']),
      amount: asString(json['Amount']),
      type: asString(json['Type']),
      raw: json,
    );
  }
}

/// Response of `GET /GetFinYearReceipt/{token}/{deviceId}/{userId}`.
///
/// Official consumers (`1775.…js`, `8272.…js`) read the first list key (e.g.
/// `finYears` → `[{YearName}]`) and `receiptNumbers` → `[{FinYear,
/// AccountCode, ReceiptNo}]` for ODL receipts.
class FeeYearData {
  final List<Map<String, dynamic>> finYears;
  final List<Map<String, dynamic>> receiptNumbers;
  final Map<String, dynamic> raw;

  const FeeYearData({
    required this.finYears,
    required this.receiptNumbers,
    required this.raw,
  });

  factory FeeYearData.fromJson(dynamic data) {
    final root = asMap(data) ?? <String, dynamic>{};
    List<Map<String, dynamic>> years = asMapList(root['finYears']);
    if (years.isEmpty) {
      // Fee statement consumers take the first key of the response object.
      for (final v in root.values) {
        if (v is List) {
          years = asMapList(v);
          break;
        }
      }
    }
    return FeeYearData(
      finYears: years,
      receiptNumbers: asMapList(root['receiptNumbers'] ?? root['receiptList']),
      raw: root,
    );
  }

  List<String> get yearNames => finYears
      .map((e) => asString(e['YearName']))
      .where((s) => s.isNotEmpty)
      .toList();

  List<FeeReceiptNumber> get receipts =>
      receiptNumbers.map(FeeReceiptNumber.fromJson).toList();
}

class FeeReceiptNumber {
  final String finYear;
  final String accountCode;
  final String receiptNo;
  final Map<String, dynamic> raw;

  const FeeReceiptNumber({
    required this.finYear,
    required this.accountCode,
    required this.receiptNo,
    required this.raw,
  });

  factory FeeReceiptNumber.fromJson(Map<String, dynamic> json) {
    return FeeReceiptNumber(
      finYear: asString(json['FinYear']),
      accountCode: asString(json['AccountCode']),
      receiptNo: asString(json['ReceiptNo'], asString(json['ReceiptNumber'])),
      raw: json,
    );
  }
}

/// Row of `GET /StudentAccountStatmentHeadWise/{userId}/{token}/{deviceId}`.
/// Official bindings (`6379.…js`): Term, FeeHead, DueAmount, PaidAmount,
/// Scholarship, BalanceAmount.
class FeeHeadWiseRow {
  final String term;
  final String feeHead;
  final double dueAmount;
  final double paidAmount;
  final double scholarship;
  final double balanceAmount;
  final Map<String, dynamic> raw;

  const FeeHeadWiseRow({
    required this.term,
    required this.feeHead,
    required this.dueAmount,
    required this.paidAmount,
    required this.scholarship,
    required this.balanceAmount,
    required this.raw,
  });

  factory FeeHeadWiseRow.fromJson(Map<String, dynamic> json) {
    return FeeHeadWiseRow(
      term: asString(json['Term']),
      feeHead: asString(json['FeeHead']),
      dueAmount: asDouble(json['DueAmount']) ?? 0,
      paidAmount: asDouble(json['PaidAmount']) ?? 0,
      scholarship: asDouble(json['Scholarship']) ?? 0,
      balanceAmount: asDouble(json['BalanceAmount']) ?? 0,
      raw: json,
    );
  }

  /// Official UI shows "Paid" when BalanceAmount == 0, otherwise "Pending".
  bool get isPaid => balanceAmount == 0;
}

/// One term group of the head-wise statement (same aggregation as official).
class FeeTermSummary {
  final String termName;
  final List<FeeHeadWiseRow> items;
  final double totalDue;
  final double totalPaid;
  final double totalScholarship;
  final double totalBalance;

  const FeeTermSummary({
    required this.termName,
    required this.items,
    required this.totalDue,
    required this.totalPaid,
    required this.totalScholarship,
    required this.totalBalance,
  });

  static List<FeeTermSummary> group(List<FeeHeadWiseRow> rows) {
    final order = <String>[];
    final buckets = <String, List<FeeHeadWiseRow>>{};
    for (final r in rows) {
      final k = r.term.isEmpty ? '—' : r.term;
      if (!buckets.containsKey(k)) {
        buckets[k] = [];
        order.add(k);
      }
      buckets[k]!.add(r);
    }
    return [
      for (final k in order)
        FeeTermSummary(
          termName: 'Term $k',
          items: buckets[k]!,
          totalDue: buckets[k]!.fold(0.0, (s, r) => s + r.dueAmount),
          totalPaid: buckets[k]!.fold(0.0, (s, r) => s + r.paidAmount),
          totalScholarship: buckets[k]!.fold(0.0, (s, r) => s + r.scholarship),
          totalBalance: buckets[k]!.fold(0.0, (s, r) => s + r.balanceAmount),
        ),
    ];
  }
}

/// Receipt returned by
/// `GET /GetFeeReceipt/{token}/{deviceId}/{userId}/{AccountCode}/{FinYear}/{ReceiptNo}`.
/// Official bindings (`8272.…js`): ReceiptNumber, ReceiptDate,
/// RegisterationNumber, Paymentmode, TotalReceiptAmount, WordAmount,
/// ProgramName, OfficialCode, Name, FatherName, Feeaccountcode, Term, Year,
/// Dddate, Drawnon, PayableAt.
class FeeReceipt {
  final String receiptNumber;
  final String receiptDate;
  final String registrationNumber;
  final String paymentMode;
  final String totalAmount;
  final String wordAmount;
  final String programName;
  final String officialCode;
  final String name;
  final String fatherName;
  final String feeAccountCode;
  final String term;
  final String year;
  final String ddDate;
  final String drawnOn;
  final String payableAt;
  final Map<String, dynamic> raw;

  const FeeReceipt({
    required this.receiptNumber,
    required this.receiptDate,
    required this.registrationNumber,
    required this.paymentMode,
    required this.totalAmount,
    required this.wordAmount,
    required this.programName,
    required this.officialCode,
    required this.name,
    required this.fatherName,
    required this.feeAccountCode,
    required this.term,
    required this.year,
    required this.ddDate,
    required this.drawnOn,
    required this.payableAt,
    required this.raw,
  });

  factory FeeReceipt.fromJson(Map<String, dynamic> json) {
    return FeeReceipt(
      receiptNumber: asString(json['ReceiptNumber']),
      receiptDate: asString(json['ReceiptDate']),
      registrationNumber: asString(json['RegisterationNumber'], asString(json['RegistrationNumber'])),
      paymentMode: asString(json['Paymentmode'], asString(json['PaymentMode'])),
      totalAmount: asString(json['TotalReceiptAmount']),
      wordAmount: asString(json['WordAmount']),
      programName: asString(json['ProgramName']),
      officialCode: asString(json['OfficialCode']),
      name: asString(json['Name']),
      fatherName: asString(json['FatherName']),
      feeAccountCode: asString(json['Feeaccountcode'], asString(json['FeeAccountCode'])),
      term: asString(json['Term']),
      year: asString(json['Year']),
      ddDate: asString(json['Dddate']),
      drawnOn: asString(json['Drawnon']),
      payableAt: asString(json['PayableAt']),
      raw: json,
    );
  }
}

/// mobileapi `GET /api/Student/GetFeeBalance` → `{item1: [{balance, lastDate, term}]}`.
class FeeBalanceInfo {
  final String balance;
  final String lastDate;
  final String term;
  final Map<String, dynamic> raw;

  const FeeBalanceInfo({
    required this.balance,
    required this.lastDate,
    required this.term,
    required this.raw,
  });

  factory FeeBalanceInfo.fromJson(Map<String, dynamic> json) {
    return FeeBalanceInfo(
      balance: asString(json['balance'], asString(json['Balance'])),
      lastDate: asString(json['lastDate'], asString(json['LastDate'])),
      term: asString(json['term'], asString(json['Term'])),
      raw: json,
    );
  }
}

/// Fee extension category (`GET /api/FeeExt/GetFeeExtensionCategory`):
/// official select binds `t.id` → value, `t.name` → label (`7577.…js`).
class FeeExtensionCategory {
  final String id;
  final String name;
  final Map<String, dynamic> raw;

  const FeeExtensionCategory({required this.id, required this.name, required this.raw});

  factory FeeExtensionCategory.fromJson(Map<String, dynamic> json) {
    return FeeExtensionCategory(
      id: asString(json['id'], asString(json['Id'])),
      name: asString(json['name'], asString(json['Name'])),
      raw: json,
    );
  }
}

/// Row of mobileapi `GET /api/FeeExt/GetFeeBalance/{regNo}`.
/// Official bindings (`7577.…js`): feeHead, term, feeAccountCode,
/// debitAmount, creditAmount, creditAmountPer, balanceAmount, netBalance.
class FeeExtBalanceRow {
  final String feeHead;
  final String term;
  final String feeAccountCode;
  final String debitAmount;
  final String creditAmount;
  final String creditAmountPer;
  final String balanceAmount;
  final String netBalance;
  final Map<String, dynamic> raw;

  const FeeExtBalanceRow({
    required this.feeHead,
    required this.term,
    required this.feeAccountCode,
    required this.debitAmount,
    required this.creditAmount,
    required this.creditAmountPer,
    required this.balanceAmount,
    required this.netBalance,
    required this.raw,
  });

  factory FeeExtBalanceRow.fromJson(Map<String, dynamic> json) {
    return FeeExtBalanceRow(
      feeHead: asString(json['feeHead'], asString(json['feeHead'])),
      term: asString(json['term']),
      feeAccountCode: asString(json['feeAccountCode']),
      debitAmount: asString(json['debitAmount']),
      creditAmount: asString(json['creditAmount']),
      creditAmountPer: asString(json['creditAmountPer']),
      balanceAmount: asString(json['balanceAmount']),
      netBalance: asString(json['netBalance']),
      raw: json,
    );
  }
}

/// Row of mobileapi `GET /api/FeeExt/GetFeeSchedule/{regNo}`:
/// feeHead, startDate, lastDate, lateFeeCharges, termType.
class FeeExtScheduleRow {
  final String feeHead;
  final String startDate;
  final String lastDate;
  final String lateFeeCharges;
  final String termType;
  final Map<String, dynamic> raw;

  const FeeExtScheduleRow({
    required this.feeHead,
    required this.startDate,
    required this.lastDate,
    required this.lateFeeCharges,
    required this.termType,
    required this.raw,
  });

  factory FeeExtScheduleRow.fromJson(Map<String, dynamic> json) {
    return FeeExtScheduleRow(
      feeHead: asString(json['feeHead']),
      startDate: asString(json['startDate']),
      lastDate: asString(json['lastDate']),
      lateFeeCharges: asString(json['lateFeeCharges']),
      termType: asString(json['termType']),
      raw: json,
    );
  }
}

/// Row of mobileapi `GET /api/FeeExt/GetFeeDateExtensionRecord/{regNo}`:
/// requestID, feeHead, term, feeExtensionDate, category, requestBy,
/// approvalStatus, approvedBy, approvedFeeExtensionDate.
class FeeExtRecordRow {
  final String requestId;
  final String feeHead;
  final String term;
  final String feeExtensionDate;
  final String category;
  final String requestBy;
  final String approvalStatus;
  final String approvedBy;
  final String approvedFeeExtensionDate;
  final Map<String, dynamic> raw;

  const FeeExtRecordRow({
    required this.requestId,
    required this.feeHead,
    required this.term,
    required this.feeExtensionDate,
    required this.category,
    required this.requestBy,
    required this.approvalStatus,
    required this.approvedBy,
    required this.approvedFeeExtensionDate,
    required this.raw,
  });

  factory FeeExtRecordRow.fromJson(Map<String, dynamic> json) {
    return FeeExtRecordRow(
      requestId: asString(json['requestID'], asString(json['requestId'])),
      feeHead: asString(json['feeHead']),
      term: asString(json['term']),
      feeExtensionDate: asString(json['feeExtensionDate']),
      category: asString(json['category']),
      requestBy: asString(json['requestBy']),
      approvalStatus: asString(json['approvalStatus']),
      approvedBy: asString(json['approvedBy']),
      approvedFeeExtensionDate: asString(json['approvedFeeExtensionDate']),
      raw: json,
    );
  }
}

/// mobileapi `GET /api/FeeExt/GetFeeExtensionStudentDetails/{regNo}`:
/// `{name, feeHead, term, feeAccountCode, ...}`.
class FeeExtStudentDetails {
  final String name;
  final String feeHead;
  final String term;
  final String feeAccountCode;
  final List<FeeExtBalanceRow> feeHeads;
  final Map<String, dynamic> raw;

  const FeeExtStudentDetails({
    required this.name,
    required this.feeHead,
    required this.term,
    required this.feeAccountCode,
    required this.feeHeads,
    required this.raw,
  });

  factory FeeExtStudentDetails.fromJson(dynamic data) {
    final root = asMap(data) ?? <String, dynamic>{};
    List<Map<String, dynamic>> list = asMapList(data);
    if (list.isEmpty && root['feeHeads'] is List) list = asMapList(root['feeHeads']);
    if (list.isEmpty && root['data'] is List) list = asMapList(root['data']);
    final first = list.isNotEmpty ? list.first : root;
    return FeeExtStudentDetails(
      name: asString(first['name'], asString(root['name'])),
      feeHead: asString(first['feeHead']),
      term: asString(first['term']),
      feeAccountCode: asString(first['feeAccountCode']),
      feeHeads: list.map(FeeExtBalanceRow.fromJson).toList(),
      raw: root,
    );
  }
}

/// DEApp `POST https://apps.lpuonline.com/webapi/api/DEApp/GetDEContinueFee`
/// body `{regno}` → `{feeDetails: {message, lst: {...}}, userPaids: [...]}`
/// (`6549.…js`).
class ContinueFeeData {
  final String message;
  final Map<String, dynamic> lst;
  final List<Map<String, dynamic>> userPaids;
  final Map<String, dynamic> raw;

  const ContinueFeeData({
    required this.message,
    required this.lst,
    required this.userPaids,
    required this.raw,
  });

  factory ContinueFeeData.fromJson(dynamic data) {
    final root = asMap(data) ?? <String, dynamic>{};
    final details = asMap(root['feeDetails']) ?? <String, dynamic>{};
    return ContinueFeeData(
      message: asString(details['message'], asString(root['message'])),
      lst: asMap(details['lst']) ?? <String, dynamic>{},
      userPaids: asMapList(root['userPaids']),
      raw: root,
    );
  }

  /// `caTotalFee = programFee + examFee + latefee` (official computation).
  double? get computedTotalFee {
    double? numOf(String k) => asDouble(lst[k]);
    final p = numOf('programFee'), e = numOf('examFee') ?? 0, l = numOf('latefee') ?? 0;
    if (p == null) return null;
    return p + e + l;
  }
}
