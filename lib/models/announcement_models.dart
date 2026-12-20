import 'model_utils.dart';

/// One row of `GET /GetAnnouncementsForServiceNew/{userId}/{token}/{deviceId}/S`.
///
/// Live response keys: AnnouncementId, Category, Description, DisplayByOrder,
/// EntryDate, IsNew, IsOdl, RoleType, Subject, Tab. The official screen also
/// shows UploadDate, Uploadedby and UpdateDate (from the same payload family).
class Announcement {
  final String id;
  final String subject;
  final String description;
  final String category;
  final String entryDate;
  final String uploadDate;
  final String updateDate;
  final String uploadedBy;
  final String displayByOrder;
  final bool isNew;
  final bool isOdl;
  final String roleType;
  final String tab;
  final Map<String, dynamic> raw;

  const Announcement({
    required this.id,
    required this.subject,
    required this.description,
    required this.category,
    required this.entryDate,
    required this.uploadDate,
    required this.updateDate,
    required this.uploadedBy,
    required this.displayByOrder,
    required this.isNew,
    required this.isOdl,
    required this.roleType,
    required this.tab,
    required this.raw,
  });

  factory Announcement.fromJson(Map<String, dynamic> json) {
    return Announcement(
      id: asString(json['AnnouncementId']),
      subject: asString(json['Subject'], asString(json['Title'], 'Announcement')),
      description: asString(json['Description']),
      category: asString(json['Category'], asString(json['Type'], 'General')),
      entryDate: asString(json['EntryDate'], asString(json['Date'])),
      uploadDate: asString(json['UploadDate']),
      updateDate: asString(json['UpdateDate']),
      uploadedBy: asString(
        json['UploadedBy'],
        asString(json['Uploadedby'], asString(json['PostedBy'], asString(json['CreatedBy']))),
      ),
      displayByOrder: asString(json['DisplayByOrder']),
      isNew: asBool(json['IsNew']) || asString(json['IsNew']).toLowerCase() == 'y',
      isOdl: asBool(json['IsOdl']),
      roleType: asString(json['RoleType']),
      tab: asString(json['Tab']),
      raw: json,
    );
  }
}

/// Response of
/// `GET mobileapi.lpu.in/api/Announcement/GetAnnouncementDetails?AId=..&tbl=..`.
class AnnouncementDetails {
  final String? announcementId;
  final String? subject;
  final String? description;
  final String? attachment;
  final Map<String, dynamic> raw;

  const AnnouncementDetails({
    required this.announcementId,
    required this.subject,
    required this.description,
    required this.attachment,
    required this.raw,
  });

  factory AnnouncementDetails.fromJson(Map<String, dynamic> json) {
    return AnnouncementDetails(
      announcementId: asString(json['AnnouncementId'], asString(json['AId'])).isEmpty
          ? null
          : asString(json['AnnouncementId'], asString(json['AId'])),
      subject: asString(json['Subject'], asString(json['Title'])).isEmpty
          ? null
          : asString(json['Subject'], asString(json['Title'])),
      description: asString(json['Description'], asString(json['Detail'])).isEmpty
          ? null
          : asString(json['Description'], asString(json['Detail'])),
      attachment: asString(json['Attachment'], asString(json['FilePath'])).isEmpty
          ? null
          : asString(json['Attachment'], asString(json['FilePath'])),
      raw: json,
    );
  }
}
