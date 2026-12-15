import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';

class StorageService {
  final FirebaseStorage _storage;

  StorageService({FirebaseStorage? storage})
    : _storage = storage ?? FirebaseStorage.instance;

  Future<String> uploadUserProfileImage({
    required String userId,
    required File file,
  }) async {
    final ref = _storage.ref().child('users/$userId/avatar.jpg');
    await ref.putFile(file, SettableMetadata(contentType: 'image/jpeg'));
    return ref.getDownloadURL();
  }

  Future<String> uploadStudentProfileImage({
    required String userId,
    required String studentId,
    required File file,
  }) async {
    final ref = _storage.ref().child('students/$userId/$studentId.jpg');
    await ref.putFile(file, SettableMetadata(contentType: 'image/jpeg'));
    return ref.getDownloadURL();
  }
}
