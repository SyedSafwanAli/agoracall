import 'dart:convert';

class AttendanceRecord {
  final String odiduserId;
  final String odidostudentName;
  final String classId;
  final DateTime joinTime;
  DateTime? leaveTime;
  bool isPresent;

  AttendanceRecord({
    required this.odiduserId,
    required this.odidostudentName,
    required this.classId,
    required this.joinTime,
    this.leaveTime,
    this.isPresent = true,
  });

  int get durationMinutes {
    final end = leaveTime ?? DateTime.now();
    return end.difference(joinTime).inMinutes;
  }

  Map<String, dynamic> toJson() => {
        'userId': odiduserId,
        'studentName': odidostudentName,
        'classId': classId,
        'joinTime': joinTime.toIso8601String(),
        'leaveTime': leaveTime?.toIso8601String(),
        'isPresent': isPresent,
      };

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) => AttendanceRecord(
        odiduserId: json['userId'],
        odidostudentName: json['studentName'],
        classId: json['classId'],
        joinTime: DateTime.parse(json['joinTime']),
        leaveTime: json['leaveTime'] != null ? DateTime.parse(json['leaveTime']) : null,
        isPresent: json['isPresent'] ?? false,
      );

  String toJsonString() => jsonEncode(toJson());
}

class ClassAttendance {
  final String odidclassId;
  final String className;
  final String teacherId;
  final DateTime sessionStartTime;
  DateTime? sessionEndTime;
  final List<AttendanceRecord> records;

  ClassAttendance({
    required this.odidclassId,
    required this.className,
    required this.teacherId,
    required this.sessionStartTime,
    this.sessionEndTime,
    this.records = const [],
  });

  int get totalStudents => records.length;
  int get presentStudents => records.where((r) => r.isPresent).length;

  Map<String, dynamic> toJson() => {
        'classId': odidclassId,
        'className': className,
        'teacherId': teacherId,
        'sessionStartTime': sessionStartTime.toIso8601String(),
        'sessionEndTime': sessionEndTime?.toIso8601String(),
        'records': records.map((r) => r.toJson()).toList(),
      };

  factory ClassAttendance.fromJson(Map<String, dynamic> json) => ClassAttendance(
        odidclassId: json['classId'],
        className: json['className'],
        teacherId: json['teacherId'],
        sessionStartTime: DateTime.parse(json['sessionStartTime']),
        sessionEndTime: json['sessionEndTime'] != null
            ? DateTime.parse(json['sessionEndTime'])
            : null,
        records: (json['records'] as List<dynamic>?)
                ?.map((r) => AttendanceRecord.fromJson(r))
                .toList() ??
            [],
      );
}
