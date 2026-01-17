import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/user_model.dart';
import '../models/class_model.dart';
import '../models/attendance_model.dart';

class FirebaseService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;

  // Collections
  static final CollectionReference _usersCollection = _firestore.collection('users');
  static final CollectionReference _classesCollection = _firestore.collection('classes');
  static final CollectionReference _attendanceCollection = _firestore.collection('attendance');

  // ==================== AUTH METHODS ====================

  // Register new user with email and password
  static Future<UserModel?> registerUser({
    required String email,
    required String password,
    required String fullName,
    required UserRole role,
  }) async {
    try {
      // Create user in Firebase Auth
      final UserCredential credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      if (credential.user == null) return null;

      // Create user model
      final UserModel user = UserModel(
        id: credential.user!.uid,
        fullName: fullName,
        email: email,
        password: password, // Note: In production, don't store plain password
        role: role,
      );

      // Save user to Firestore
      await _usersCollection.doc(user.id).set(user.toJson());

      return user;
    } on FirebaseException catch (e) {
      throw e.message ?? 'Registration failed';
    } catch (e) {
      throw 'Registration failed: $e';
    }
  }

  // Login user with email and password
  static Future<UserModel?> loginUser({
    required String email,
    required String password,
  }) async {
    try {
      final UserCredential credential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      if (credential.user == null) return null;

      // Get user from Firestore
      final doc = await _usersCollection.doc(credential.user!.uid).get();
      if (!doc.exists) return null;

      return UserModel.fromJson(doc.data() as Map<String, dynamic>);
    } on FirebaseException catch (e) {
      throw e.message ?? 'Login failed';
    } catch (e) {
      throw 'Login failed: $e';
    }
  }

  // Get current user
  static Future<UserModel?> getCurrentUser() async {
    final User? firebaseUser = _auth.currentUser;
    if (firebaseUser == null) return null;

    final doc = await _usersCollection.doc(firebaseUser.uid).get();
    if (!doc.exists) return null;

    return UserModel.fromJson(doc.data() as Map<String, dynamic>);
  }

  // Logout
  static Future<void> logout() async {
    await _auth.signOut();
  }

  // Get user by email
  static Future<UserModel?> getUserByEmail(String email) async {
    final query = await _usersCollection.where('email', isEqualTo: email).get();
    if (query.docs.isEmpty) return null;
    return UserModel.fromJson(query.docs.first.data() as Map<String, dynamic>);
  }

  // ==================== CLASS METHODS ====================

  // Save/Update class
  static Future<void> saveClass(ClassModel classModel) async {
    await _classesCollection.doc(classModel.id).set(classModel.toJson());
  }

  // Get all classes
  static Future<List<ClassModel>> getClasses() async {
    final snapshot = await _classesCollection.get();
    return snapshot.docs
        .map((doc) => ClassModel.fromJson(doc.data() as Map<String, dynamic>))
        .toList();
  }

  // Get classes by teacher
  static Future<List<ClassModel>> getClassesByTeacher(String teacherId) async {
    final snapshot = await _classesCollection
        .where('teacherId', isEqualTo: teacherId)
        .get();
    return snapshot.docs
        .map((doc) => ClassModel.fromJson(doc.data() as Map<String, dynamic>))
        .toList();
  }

  // Get classes for student
  static Future<List<ClassModel>> getClassesForStudent(String studentId) async {
    final snapshot = await _classesCollection
        .where('studentIds', arrayContains: studentId)
        .get();
    return snapshot.docs
        .map((doc) => ClassModel.fromJson(doc.data() as Map<String, dynamic>))
        .toList();
  }

  // Get all available classes
  static Future<List<ClassModel>> getAllAvailableClasses() async {
    return await getClasses();
  }

  // Update class live status
  static Future<void> updateClassLiveStatus(String classId, bool isLive, {int studentsJoined = 0}) async {
    await _classesCollection.doc(classId).update({
      'isLive': isLive,
      'studentsJoined': studentsJoined,
    });
  }

  // Join class
  static Future<void> joinClass(String classId, String studentId) async {
    await _classesCollection.doc(classId).update({
      'studentIds': FieldValue.arrayUnion([studentId]),
    });
  }

  // Get class by ID
  static Future<ClassModel?> getClassById(String classId) async {
    final doc = await _classesCollection.doc(classId).get();
    if (!doc.exists) return null;
    return ClassModel.fromJson(doc.data() as Map<String, dynamic>);
  }

  // Stream classes for real-time updates (Teacher)
  static Stream<List<ClassModel>> streamClassesByTeacher(String teacherId) {
    return _classesCollection
        .where('teacherId', isEqualTo: teacherId)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => ClassModel.fromJson(doc.data() as Map<String, dynamic>))
            .toList());
  }

  // Stream classes for real-time updates (Student)
  static Stream<List<ClassModel>> streamClassesForStudent(String studentId) {
    return _classesCollection
        .where('studentIds', arrayContains: studentId)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => ClassModel.fromJson(doc.data() as Map<String, dynamic>))
            .toList());
  }

  // Stream single class for real-time updates
  static Stream<ClassModel?> streamClass(String classId) {
    return _classesCollection.doc(classId).snapshots().map((doc) {
      if (!doc.exists) return null;
      return ClassModel.fromJson(doc.data() as Map<String, dynamic>);
    });
  }

  // ==================== ATTENDANCE METHODS ====================

  // Start a new attendance session
  static Future<String> startAttendanceSession({
    required String classId,
    required String className,
    required String teacherId,
  }) async {
    final sessionId = '${classId}_${DateTime.now().millisecondsSinceEpoch}';
    final attendance = ClassAttendance(
      odidclassId: classId,
      className: className,
      teacherId: teacherId,
      sessionStartTime: DateTime.now(),
      records: [],
    );
    await _attendanceCollection.doc(sessionId).set(attendance.toJson());
    return sessionId;
  }

  // Record student joining
  static Future<void> recordStudentJoin({
    required String sessionId,
    required String odiduserId,
    required String studentName,
    required String classId,
  }) async {
    final record = AttendanceRecord(
      odiduserId: odiduserId,
      odidostudentName: studentName,
      classId: classId,
      joinTime: DateTime.now(),
      isPresent: true,
    );

    await _attendanceCollection.doc(sessionId).update({
      'records': FieldValue.arrayUnion([record.toJson()]),
    });
  }

  // Record student leaving
  static Future<void> recordStudentLeave({
    required String sessionId,
    required String odiduserId,
  }) async {
    final doc = await _attendanceCollection.doc(sessionId).get();
    if (!doc.exists) return;

    final data = doc.data() as Map<String, dynamic>;
    final records = (data['records'] as List<dynamic>)
        .map((r) => AttendanceRecord.fromJson(r as Map<String, dynamic>))
        .toList();

    for (int i = 0; i < records.length; i++) {
      if (records[i].odiduserId == odiduserId && records[i].leaveTime == null) {
        records[i].leaveTime = DateTime.now();
        records[i].isPresent = false;
      }
    }

    await _attendanceCollection.doc(sessionId).update({
      'records': records.map((r) => r.toJson()).toList(),
    });
  }

  // End attendance session
  static Future<void> endAttendanceSession(String sessionId) async {
    await _attendanceCollection.doc(sessionId).update({
      'sessionEndTime': DateTime.now().toIso8601String(),
    });
  }

  // Get attendance for a session
  static Future<ClassAttendance?> getAttendanceSession(String sessionId) async {
    final doc = await _attendanceCollection.doc(sessionId).get();
    if (!doc.exists) return null;
    return ClassAttendance.fromJson(doc.data() as Map<String, dynamic>);
  }

  // Get all attendance records for a class
  static Future<List<ClassAttendance>> getAttendanceByClass(String classId) async {
    final snapshot = await _attendanceCollection
        .where('classId', isEqualTo: classId)
        .orderBy('sessionStartTime', descending: true)
        .get();
    return snapshot.docs
        .map((doc) => ClassAttendance.fromJson(doc.data() as Map<String, dynamic>))
        .toList();
  }

  // Stream attendance for real-time updates
  static Stream<ClassAttendance?> streamAttendance(String sessionId) {
    return _attendanceCollection.doc(sessionId).snapshots().map((doc) {
      if (!doc.exists) return null;
      return ClassAttendance.fromJson(doc.data() as Map<String, dynamic>);
    });
  }

  // Get active session ID for a class (for students joining)
  static Future<String?> getActiveSessionId(String classId) async {
    try {
      final snapshot = await _attendanceCollection
          .where('classId', isEqualTo: classId)
          .where('sessionEndTime', isNull: true)
          .orderBy('sessionStartTime', descending: true)
          .limit(1)
          .get();

      if (snapshot.docs.isEmpty) return null;
      return snapshot.docs.first.id;
    } catch (e) {
      // Fallback: get the most recent session without the sessionEndTime filter
      final snapshot = await _attendanceCollection
          .where('classId', isEqualTo: classId)
          .orderBy('sessionStartTime', descending: true)
          .limit(1)
          .get();

      if (snapshot.docs.isEmpty) return null;
      return snapshot.docs.first.id;
    }
  }

  // Get user by ID
  static Future<UserModel?> getUserById(String odiduserId) async {
    final doc = await _usersCollection.doc(odiduserId).get();
    if (!doc.exists) return null;
    return UserModel.fromJson(doc.data() as Map<String, dynamic>);
  }
}
