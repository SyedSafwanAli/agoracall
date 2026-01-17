import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';
import '../models/class_model.dart';

class StorageService {
  static const String _usersKey = 'users';
  static const String _classesKey = 'classes';
  static const String _currentUserKey = 'currentUser';

  // User Methods
  static Future<void> saveUser(UserModel user) async {
    final prefs = await SharedPreferences.getInstance();
    final users = await getUsers();
    users.removeWhere((u) => u.id == user.id);
    users.add(user);
    final usersJson = users.map((u) => u.toJson()).toList();
    await prefs.setString(_usersKey, jsonEncode(usersJson));
  }

  static Future<List<UserModel>> getUsers() async {
    final prefs = await SharedPreferences.getInstance();
    final usersString = prefs.getString(_usersKey);
    if (usersString == null) return [];
    final usersList = jsonDecode(usersString) as List;
    return usersList.map((u) => UserModel.fromJson(u)).toList();
  }

  static Future<UserModel?> getUserByEmail(String email) async {
    final users = await getUsers();
    try {
      return users.firstWhere((u) => u.email == email);
    } catch (e) {
      return null;
    }
  }

  static Future<void> setCurrentUser(UserModel user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_currentUserKey, user.toJsonString());
  }

  static Future<UserModel?> getCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    final userString = prefs.getString(_currentUserKey);
    if (userString == null) return null;
    return UserModel.fromJsonString(userString);
  }

  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_currentUserKey);
  }

  // Class Methods
  static Future<void> saveClass(ClassModel classModel) async {
    final prefs = await SharedPreferences.getInstance();
    final classes = await getClasses();
    classes.removeWhere((c) => c.id == classModel.id);
    classes.add(classModel);
    final classesJson = classes.map((c) => c.toJson()).toList();
    await prefs.setString(_classesKey, jsonEncode(classesJson));
  }

  static Future<List<ClassModel>> getClasses() async {
    final prefs = await SharedPreferences.getInstance();
    final classesString = prefs.getString(_classesKey);
    if (classesString == null) return [];
    final classesList = jsonDecode(classesString) as List;
    return classesList.map((c) => ClassModel.fromJson(c)).toList();
  }

  static Future<List<ClassModel>> getClassesByTeacher(String teacherId) async {
    final classes = await getClasses();
    return classes.where((c) => c.teacherId == teacherId).toList();
  }

  static Future<List<ClassModel>> getClassesForStudent(String studentId) async {
    final classes = await getClasses();
    return classes.where((c) => c.studentIds.contains(studentId)).toList();
  }

  static Future<List<ClassModel>> getAllAvailableClasses() async {
    return await getClasses();
  }

  static Future<void> updateClassLiveStatus(String classId, bool isLive, {int studentsJoined = 0}) async {
    final classes = await getClasses();
    final index = classes.indexWhere((c) => c.id == classId);
    if (index != -1) {
      classes[index] = classes[index].copyWith(
        isLive: isLive,
        studentsJoined: studentsJoined,
      );
      final prefs = await SharedPreferences.getInstance();
      final classesJson = classes.map((c) => c.toJson()).toList();
      await prefs.setString(_classesKey, jsonEncode(classesJson));
    }
  }

  static Future<void> joinClass(String classId, String studentId) async {
    final classes = await getClasses();
    final index = classes.indexWhere((c) => c.id == classId);
    if (index != -1) {
      final updatedStudentIds = List<String>.from(classes[index].studentIds);
      if (!updatedStudentIds.contains(studentId)) {
        updatedStudentIds.add(studentId);
        classes[index] = classes[index].copyWith(studentIds: updatedStudentIds);
        final prefs = await SharedPreferences.getInstance();
        final classesJson = classes.map((c) => c.toJson()).toList();
        await prefs.setString(_classesKey, jsonEncode(classesJson));
      }
    }
  }

  static Future<ClassModel?> getClassById(String classId) async {
    final classes = await getClasses();
    try {
      return classes.firstWhere((c) => c.id == classId);
    } catch (e) {
      return null;
    }
  }
}
