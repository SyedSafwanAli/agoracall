import 'dart:convert';

class ClassModel {
  final String id;
  final String name;
  final String subject;
  final String description;
  final String teacherId;
  final String teacherName;
  final List<String> studentIds;
  bool isLive;
  int studentsJoined;

  ClassModel({
    required this.id,
    required this.name,
    required this.subject,
    required this.description,
    required this.teacherId,
    required this.teacherName,
    this.studentIds = const [],
    this.isLive = false,
    this.studentsJoined = 0,
  });

  String get channelName => 'class_$id';

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'subject': subject,
        'description': description,
        'teacherId': teacherId,
        'teacherName': teacherName,
        'studentIds': studentIds,
        'isLive': isLive,
        'studentsJoined': studentsJoined,
      };

  factory ClassModel.fromJson(Map<String, dynamic> json) => ClassModel(
        id: json['id'],
        name: json['name'],
        subject: json['subject'],
        description: json['description'],
        teacherId: json['teacherId'],
        teacherName: json['teacherName'],
        studentIds: List<String>.from(json['studentIds'] ?? []),
        isLive: json['isLive'] ?? false,
        studentsJoined: json['studentsJoined'] ?? 0,
      );

  String toJsonString() => jsonEncode(toJson());

  factory ClassModel.fromJsonString(String jsonString) =>
      ClassModel.fromJson(jsonDecode(jsonString));

  ClassModel copyWith({
    String? id,
    String? name,
    String? subject,
    String? description,
    String? teacherId,
    String? teacherName,
    List<String>? studentIds,
    bool? isLive,
    int? studentsJoined,
  }) {
    return ClassModel(
      id: id ?? this.id,
      name: name ?? this.name,
      subject: subject ?? this.subject,
      description: description ?? this.description,
      teacherId: teacherId ?? this.teacherId,
      teacherName: teacherName ?? this.teacherName,
      studentIds: studentIds ?? this.studentIds,
      isLive: isLive ?? this.isLive,
      studentsJoined: studentsJoined ?? this.studentsJoined,
    );
  }
}
