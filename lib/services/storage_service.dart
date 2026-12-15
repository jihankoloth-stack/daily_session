import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class StorageService {
  static const bucket = 'daily-session-photos';

  Future<String> uploadUserProfileImage({
    required String userId,
    required XFile file,
  }) => _upload(userId, 'profile', file);

  Future<String> uploadStudentProfileImage({
    required String userId,
    required String studentId,
    required XFile file,
  }) => _upload(userId, 'students/$studentId', file);

  Future<String> _upload(String userId, String name, XFile file) async {
    final path = '$userId/$name/${DateTime.now().microsecondsSinceEpoch}';
    await Supabase.instance.client.storage
        .from(bucket)
        .uploadBinary(
          path,
          await file.readAsBytes(),
          fileOptions: FileOptions(contentType: file.mimeType ?? 'image/jpeg'),
        );
    return path;
  }

  Future<String> signedPhotoUrl(String path) =>
      Supabase.instance.client.storage.from(bucket).createSignedUrl(path, 3600);
}
