import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/utils/date_time_utils.dart';
import 'package:mini_project/models/student_model.dart';
import 'package:mini_project/services/firestore_service.dart';

class StudentService {
  final FirestoreService _firestore;

  StudentService({FirestoreService? firestoreService})
    : _firestore = firestoreService ?? FirestoreService();

  CollectionReference<Map<String, dynamic>> get _studentsRef =>
      _firestore.collection(AppConstants.studentsCollection);

  CollectionReference<Map<String, dynamic>> get _activitiesRef =>
      _firestore.collection(AppConstants.activitiesCollection);

  CollectionReference<Map<String, dynamic>> get _assignmentsRef =>
      _firestore.collection(AppConstants.assignmentsCollection);

  CollectionReference<Map<String, dynamic>> get _completionRef =>
      _firestore.collection(AppConstants.completionRecordsCollection);

  Stream<List<StudentModel>> watchStudents(String userId) {
    return _studentsRef
        .where('userId', isEqualTo: userId)
        .snapshots()
        .map((snapshot) {
          final items = snapshot.docs
              .map((doc) => StudentModel.fromMap(doc.data(), doc.id))
              .toList();
          items.sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
          return items;
        });
  }

  Future<List<StudentModel>> getStudents(String userId) async {
    final snapshot = await _studentsRef.where('userId', isEqualTo: userId).get();
    final items = snapshot.docs
        .map((doc) => StudentModel.fromMap(doc.data(), doc.id))
        .toList();
    items.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return items;
  }

  Future<StudentModel> addStudent({
    required String userId,
    required String name,
    String? email,
    String? phone,
    String? photoUrl,
    bool isActive = true,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw Exception('Student name is required.');
    }

    // Check duplicate active/existing student name for the same user
    final existing = await _studentsRef
        .where('userId', isEqualTo: userId)
        .where('nameLower', isEqualTo: trimmedName.toLowerCase())
        .get();
    if (existing.docs.isNotEmpty) {
      throw Exception('A student named "$trimmedName" already exists.');
    }

    final id = _firestore.newId(AppConstants.studentsCollection);
    final now = DateTime.now();
    final student = StudentModel(
      id: id,
      userId: userId,
      name: trimmedName,
      email: email?.trim(),
      phone: phone?.trim(),
      photoUrl: photoUrl,
      isActive: isActive,
      createdAt: now,
      updatedAt: now,
    );

    await _studentsRef.doc(id).set(student.toMap());
    return student;
  }

  Future<StudentModel> updateStudent(StudentModel student) async {
    final trimmedName = student.name.trim();
    if (trimmedName.isEmpty) {
      throw Exception('Student name is required.');
    }

    final duplicateCheck = await _studentsRef
        .where('userId', isEqualTo: student.userId)
        .where('nameLower', isEqualTo: trimmedName.toLowerCase())
        .get();
    final hasOtherDuplicate = duplicateCheck.docs.any((d) => d.id != student.id);
    if (hasOtherDuplicate) {
      throw Exception('Another student named "$trimmedName" already exists.');
    }

    final updated = student.copyWith(
      name: trimmedName,
      updatedAt: DateTime.now(),
    );

    await _studentsRef.doc(updated.id).set(updated.toMap(), SetOptions(merge: true));
    return updated;
  }

  Future<int> countPendingAssignmentsForStudent({
    required String userId,
    required String studentId,
  }) async {
    final todayKey = DateTimeUtils.todayDateKey();
    final snap = await _assignmentsRef
        .where('userId', isEqualTo: userId)
        .where('studentId', isEqualTo: studentId)
        .get();
    var count = 0;
    for (final doc in snap.docs) {
      final data = doc.data();
      final dateKey = (data['dateKey'] as String?) ?? '';
      final status = (data['status'] as String?) ?? 'pending';
      if (status != 'completed' && dateKey.compareTo(todayKey) >= 0) {
        count++;
      }
    }
    return count;
  }

  /// Safely deletes a student:
  /// - Deletes the student document from `students`.
  /// - Removes the student from uncompleted today/future activities and pending assignments.
  /// - Preserves historical and completed session/activity/completion records intact
  ///   (retaining the student's name snapshot in `studentNames`).
  Future<void> deleteStudentSafely({
    required String userId,
    required String studentId,
  }) async {
    final todayKey = DateTimeUtils.todayDateKey();
    final operations = <void Function(WriteBatch)>[];

    operations.add((batch) => batch.delete(_studentsRef.doc(studentId)));

    final activitiesSnap = await _activitiesRef
        .where('userId', isEqualTo: userId)
        .where('studentIds', arrayContains: studentId)
        .get();

    for (final doc in activitiesSnap.docs) {
      final data = doc.data();
      final dateKey = (data['dateKey'] as String?) ?? '';
      final isCompleted = (data['isCompleted'] as bool?) ?? false;
      final isUpcomingOrTodayPending =
          !isCompleted && dateKey.compareTo(todayKey) >= 0;

      if (isUpcomingOrTodayPending) {
        final studentIds = ((data['studentIds'] as List<dynamic>?) ?? [])
            .map((e) => e.toString())
            .where((id) => id != studentId)
            .toList();
        final completedStudentIds =
            ((data['completedStudentIds'] as List<dynamic>?) ?? [])
                .map((e) => e.toString())
                .where((id) => id != studentId)
                .toList();

        operations.add((batch) {
          batch.update(doc.reference, {
            'studentIds': studentIds,
            'completedStudentIds': completedStudentIds,
            'updatedAt': Timestamp.now(),
          });
        });

        final sessionId = (data['sessionId'] as String?) ?? '';
        final assignId = '${sessionId}_${doc.id}_$studentId';
        operations.add(
          (batch) => batch.delete(_assignmentsRef.doc(assignId)),
        );
        final compId = '${doc.id}_$studentId';
        operations.add(
          (batch) => batch.delete(_completionRef.doc(compId)),
        );
      }
      // Historical or completed activities retain studentIds + studentNames snapshots!
    }

    await _firestore.commitOperations(operations);
  }
}
