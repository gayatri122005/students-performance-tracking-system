import 'package:cloud_firestore/cloud_firestore.dart';

class AppNotification {
  final String id;
  final String uid;
  final String title;
  final String message;
  final String type;
  final String priority;
  final bool isRead;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? actionRoute;
  final String? classLevel;
  final String? semesterId;
  final String? relatedAssessmentId;
  final String? relatedPredictionId;
  final DateTime? inAppShownAt;
  final DateTime? systemShownAt;
  final Map<String, dynamic> metadata;

  const AppNotification({
    required this.id,
    required this.uid,
    required this.title,
    required this.message,
    required this.type,
    required this.priority,
    required this.isRead,
    required this.createdAt,
    required this.updatedAt,
    this.actionRoute,
    this.classLevel,
    this.semesterId,
    this.relatedAssessmentId,
    this.relatedPredictionId,
    this.inAppShownAt,
    this.systemShownAt,
    this.metadata = const <String, dynamic>{},
  });

  Map<String, dynamic> toMap() {
    return {
      'userId': uid,
      'uid': uid,
      'title': title,
      'message': message,
      'type': type,
      'priority': priority,
      'isRead': isRead,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'actionRoute': actionRoute,
      'classLevel': classLevel,
      'semesterId': semesterId,
      'relatedAssessmentId': relatedAssessmentId,
      'relatedPredictionId': relatedPredictionId,
      'inAppShownAt': inAppShownAt?.toIso8601String(),
      'systemShownAt': systemShownAt?.toIso8601String(),
      'metadata': metadata,
    };
  }

  AppNotification copyWith({
    String? id,
    String? uid,
    String? title,
    String? message,
    String? type,
    String? priority,
    bool? isRead,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? actionRoute,
    String? classLevel,
    String? semesterId,
    String? relatedAssessmentId,
    String? relatedPredictionId,
    DateTime? inAppShownAt,
    DateTime? systemShownAt,
    Map<String, dynamic>? metadata,
  }) {
    return AppNotification(
      id: id ?? this.id,
      uid: uid ?? this.uid,
      title: title ?? this.title,
      message: message ?? this.message,
      type: type ?? this.type,
      priority: priority ?? this.priority,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      actionRoute: actionRoute ?? this.actionRoute,
      classLevel: classLevel ?? this.classLevel,
      semesterId: semesterId ?? this.semesterId,
      relatedAssessmentId: relatedAssessmentId ?? this.relatedAssessmentId,
      relatedPredictionId: relatedPredictionId ?? this.relatedPredictionId,
      inAppShownAt: inAppShownAt ?? this.inAppShownAt,
      systemShownAt: systemShownAt ?? this.systemShownAt,
      metadata: metadata ?? this.metadata,
    );
  }

  static AppNotification fromMap(String id, Map<String, dynamic> map) {
    return AppNotification(
      id: id,
      uid: map['userId']?.toString() ?? map['uid']?.toString() ?? '',
      title: map['title']?.toString() ?? 'Notification',
      message: map['message']?.toString() ?? '',
      type: map['type']?.toString() ?? 'general',
      priority: map['priority']?.toString() ?? 'normal',
      isRead: map['isRead'] == true,
      createdAt: _toDateTime(map['createdAt']),
      updatedAt: _toDateTime(map['updatedAt']),
      actionRoute: map['actionRoute']?.toString(),
      classLevel: map['classLevel']?.toString(),
      semesterId: map['semesterId']?.toString(),
      relatedAssessmentId: map['relatedAssessmentId']?.toString(),
      relatedPredictionId: map['relatedPredictionId']?.toString(),
      inAppShownAt: _toNullableDateTime(map['inAppShownAt']),
      systemShownAt: _toNullableDateTime(map['systemShownAt']),
      metadata: map['metadata'] is Map
          ? Map<String, dynamic>.from(map['metadata'] as Map)
          : const <String, dynamic>{},
    );
  }

  static DateTime _toDateTime(dynamic raw) {
    if (raw is Timestamp) {
      return raw.toDate();
    }
    if (raw is DateTime) {
      return raw;
    }
    if (raw is String) {
      return DateTime.tryParse(raw) ?? DateTime.now();
    }
    return DateTime.now();
  }

  static DateTime? _toNullableDateTime(dynamic raw) {
    if (raw == null) {
      return null;
    }
    if (raw is Timestamp) {
      return raw.toDate();
    }
    if (raw is DateTime) {
      return raw;
    }
    if (raw is String) {
      return DateTime.tryParse(raw);
    }
    return null;
  }
}
