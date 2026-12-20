import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_touch/models/fee_models.dart';

void main() {
  test('FeeStatementRow parses official bindings', () {
    final r = FeeStatementRow.fromJson({
      'YearName': '2026-27',
      'Narration': 'Fee deposited',
      'Balance': '12,000',
      'Date': '12/19/2026',
      'Amount': '45,000',
      'Type': 'Cr',
    });
    expect(r.yearName, '2026-27');
    expect(r.narration, 'Fee deposited');
    expect(r.balance, '12,000');
    expect(r.amount, '45,000');
    expect(r.type, 'Cr');
  });

  test('FeeYearData reads finYears + receiptNumbers', () {
    final d = FeeYearData.fromJson({
      'finYears': [
        {'YearName': '2026-27'},
        {'YearName': '2025-26'},
      ],
      'receiptNumbers': [
        {'FinYear': '2026-27', 'AccountCode': 'A1', 'ReceiptNo': 'R1'},
      ],
    });
    expect(d.yearNames, ['2026-27', '2025-26']);
    expect(d.receipts.length, 1);
    expect(d.receipts.first.receiptNo, 'R1');
  });

  test('FeeYearData falls back to first list value (fee statement consumer)', () {
    final d = FeeYearData.fromJson({
      'someKey': [
        {'YearName': '2024-25'}
      ]
    });
    expect(d.yearNames, ['2024-25']);
    expect(d.receipts, isEmpty);
  });

  test('FeeHeadWiseRow + FeeTermSummary grouping and paid flag', () {
    final rows = [
      FeeHeadWiseRow.fromJson({'Term': '1', 'FeeHead': 'Tuition', 'DueAmount': '50000', 'PaidAmount': '50000', 'Scholarship': '0', 'BalanceAmount': '0'}),
      FeeHeadWiseRow.fromJson({'Term': '1', 'FeeHead': 'Exam', 'DueAmount': '2000', 'PaidAmount': '1000', 'Scholarship': '100', 'BalanceAmount': '900'}),
      FeeHeadWiseRow.fromJson({'Term': '2', 'FeeHead': 'Hostel', 'DueAmount': 1000, 'PaidAmount': 0, 'Scholarship': 0, 'BalanceAmount': 1000}),
    ];
    expect(rows[0].isPaid, isTrue);
    expect(rows[1].isPaid, isFalse);

    final terms = FeeTermSummary.group(rows);
    expect(terms.length, 2);
    expect(terms[0].termName, 'Term 1');
    expect(terms[0].totalDue, 52000);
    expect(terms[0].totalPaid, 51000);
    expect(terms[0].totalScholarship, 100);
    expect(terms[0].totalBalance, 900);
    expect(terms[1].totalBalance, 1000);
  });

  test('FeeReceipt maps official bindings', () {
    final r = FeeReceipt.fromJson({
      'ReceiptNumber': 'R-99',
      'ReceiptDate': '10-12-2026',
      'RegisterationNumber': '12505327',
      'Paymentmode': 'Online',
      'TotalReceiptAmount': '45000',
      'WordAmount': 'Forty Five Thousand',
      'ProgramName': 'B.Tech',
      'OfficialCode': 'O1',
      'Name': 'Student',
      'FatherName': 'Father',
      'Feeaccountcode': 'FA1',
      'Term': '1',
      'Year': '2026',
      'Dddate': '',
      'Drawnon': '',
      'PayableAt': 'Jalandhar',
    });
    expect(r.receiptNumber, 'R-99');
    expect(r.totalAmount, '45000');
    expect(r.payableAt, 'Jalandhar');
    expect(r.registrationNumber, '12505327');
  });

  test('FeeBalanceInfo + FeeExtensionCategory + FeeExt rows', () {
    final b = FeeBalanceInfo.fromJson({'balance': '5000', 'lastDate': '25-12-2026', 'term': '2'});
    expect(b.balance, '5000');
    expect(b.term, '2');

    final c = FeeExtensionCategory.fromJson({'id': 3, 'name': 'Financial'});
    expect(c.id, '3');
    expect(c.name, 'Financial');

    final bal = FeeExtBalanceRow.fromJson({
      'feeHead': 'Tuition', 'term': '1', 'feeAccountCode': 'FA1',
      'debitAmount': '50000', 'creditAmount': '40000', 'creditAmountPer': '80',
      'balanceAmount': '10000', 'netBalance': '10000',
    });
    expect(bal.feeAccountCode, 'FA1');
    expect(bal.netBalance, '10000');

    final s = FeeExtScheduleRow.fromJson({
      'feeHead': 'Tuition', 'startDate': '01-12-2026', 'lastDate': '15-12-2026',
      'lateFeeCharges': '500', 'termType': 'Even',
    });
    expect(s.lateFeeCharges, '500');

    final rec = FeeExtRecordRow.fromJson({
      'requestID': 42, 'feeHead': 'Tuition', 'term': '1', 'feeExtensionDate': '20-12-2026',
      'category': 'Financial', 'requestBy': '12505327', 'approvalStatus': 'Pending',
      'approvedBy': '', 'approvedFeeExtensionDate': '',
    });
    expect(rec.requestId, '42');
    expect(rec.approvalStatus, 'Pending');
  });

  test('FeeExtStudentDetails handles list and map responses', () {
    final fromList = FeeExtStudentDetails.fromJson([
      {'name': 'Student', 'feeHead': 'Tuition', 'term': '1', 'feeAccountCode': 'FA1'}
    ]);
    expect(fromList.name, 'Student');
    expect(fromList.feeAccountCode, 'FA1');

    final fromMap = FeeExtStudentDetails.fromJson({
      'name': 'Student2',
      'feeHeads': [
        {'feeHead': 'Tuition', 'feeAccountCode': 'FA2', 'netBalance': '100'}
      ],
    });
    expect(fromMap.name, 'Student2');
    expect(fromMap.feeHeads.length, 1);
    expect(fromMap.feeHeads.first.feeAccountCode, 'FA2');
  });

  test('ContinueFeeData parses DEApp response and computes total fee', () {
    final c = ContinueFeeData.fromJson({
      'feeDetails': {
        'message': '',
        'lst': {'programFee': '45000', 'examFee': '2000', 'latefee': '500', 'registrationNumber': '12505327'},
      },
      'userPaids': [
        {'amount': '1000'}
      ],
    });
    expect(c.lst['registrationNumber'], '12505327');
    expect(c.computedTotalFee, 47500);
    expect(c.userPaids.length, 1);

    final withMsg = ContinueFeeData.fromJson({
      'feeDetails': {'message': 'No dues', 'lst': {}},
    });
    expect(withMsg.message, 'No dues');
    expect(withMsg.computedTotalFee, isNull);
  });
}
