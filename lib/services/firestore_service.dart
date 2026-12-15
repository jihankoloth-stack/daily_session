import 'package:cloud_firestore/cloud_firestore.dart';

class FirestoreService {
  final FirebaseFirestore firestore;

  FirestoreService({FirebaseFirestore? firestore})
    : firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> collection(String name) =>
      firestore.collection(name);

  String newId(String collectionName) =>
      firestore.collection(collectionName).doc().id;

  /// Commits an arbitrary number of batch operations, chunking at 450 writes
  /// per Firestore WriteBatch to stay safely under Firestore's 500-op limit.
  Future<void> commitOperations(
    List<void Function(WriteBatch batch)> operations,
  ) async {
    if (operations.isEmpty) return;
    const chunkSize = 450;
    for (var i = 0; i < operations.length; i += chunkSize) {
      final end = (i + chunkSize < operations.length)
          ? i + chunkSize
          : operations.length;
      final batch = firestore.batch();
      for (var j = i; j < end; j++) {
        operations[j](batch);
      }
      await batch.commit();
    }
  }
}
