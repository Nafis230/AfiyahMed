import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class StorageService {
  final _supabase = Supabase.instance.client;
  final String _bucketName = 'diagnosis-images';
  
  Future<String> uploadImage({
    required String userId,
    File? imageFile,
    Uint8List? imageBytes,
  }) async {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final fileName = '$userId/$timestamp.jpg';
    
    if (kIsWeb && imageBytes != null) {
      await _supabase.storage
          .from(_bucketName)
          .uploadBinary(fileName, imageBytes);
    } else if (imageFile != null) {
      await _supabase.storage
          .from(_bucketName)
          .upload(fileName, imageFile);
    }
    
    return fileName;
  }
}