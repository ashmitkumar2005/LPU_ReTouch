import 'model_utils.dart';

/// One row of `GET /StudentMyMessagesForService/{userId}/{token}/{deviceId}`
/// (or `EmployeeMyMessagesForService`).
///
/// Live keys: Announcement, Detail, Error, Name, RouteName, SrNo, Subject,
/// TotalMessages.
class MessageItem {
  final String subject;
  final String detail;
  final String announcement;
  final String name;
  final String routeName;
  final String srNo;
  final String totalMessages;
  final Map<String, dynamic> raw;

  const MessageItem({
    required this.subject,
    required this.detail,
    required this.announcement,
    required this.name,
    required this.routeName,
    required this.srNo,
    required this.totalMessages,
    required this.raw,
  });

  factory MessageItem.fromJson(Map<String, dynamic> json) {
    return MessageItem(
      subject: asString(json['Subject']),
      detail: asString(json['Detail']),
      announcement: asString(json['Announcement']),
      name: asString(json['Name']),
      routeName: asString(json['RouteName']),
      srNo: asString(json['SrNo']),
      totalMessages: asString(json['TotalMessages']),
      raw: json,
    );
  }
}

/// One row of the `GetMyMessagesHistoryResult` array returned by
/// `POST /GetMyMessagesHistory` body `{AccessToken, deviceId, LoginName,
/// Subject, Description}`.
///
/// Official component (`8217.3584c82f0f9a1b14.js`) renders `e.Subject`,
/// `e.Announcement`, `e.Detail` and routes on `e.RouteName`.
class MessageHistoryItem {
  final String subject;
  final String announcement;
  final String detail;
  final String routeName;
  final Map<String, dynamic> raw;

  const MessageHistoryItem({
    required this.subject,
    required this.announcement,
    required this.detail,
    required this.routeName,
    required this.raw,
  });

  factory MessageHistoryItem.fromJson(Map<String, dynamic> json) {
    return MessageHistoryItem(
      subject: asString(json['Subject']),
      announcement: asString(json['Announcement']),
      detail: asString(json['Detail']),
      routeName: asString(json['RouteName']),
      raw: json,
    );
  }
}
