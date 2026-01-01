import 'dart:io';
import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';

class StorageService {
  final _supabase = Supabase.instance.client;

  // Uploads diagnosis images to Supabase Storage with platform-specific handling
  Future<String> uploadImage({
    required String userId,
    File? imageFile,
    Uint8List? imageBytes,
  }) async {
    try {
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = '$userId/$timestamp.jpg';
      
      if (imageBytes != null) {
        await _supabase.storage
            .from('diagnosis-images')
            .uploadBinary(
              fileName,
              imageBytes,
              fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false),
            );
      } else if (imageFile != null) {
        await _supabase.storage
            .from('diagnosis-images')
            .upload(
              fileName,
              imageFile,
              fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false),
            );
      } else {
        throw Exception('No image provided - imageFile or imageBytes required');
      }
      
      return fileName;
    } catch (e) {
      print('Error uploading image: $e');
      rethrow;
    }
  }

  // Uploads profile images to the profile-images bucket
  Future<String> uploadProfileImage({
    required String userId,
    File? imageFile,
    Uint8List? imageBytes,
  }) async {
    try {
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = '$userId/$timestamp.jpg';
      
      if (imageBytes != null) {
        await _supabase.storage
            .from('profile-images')
            .uploadBinary(fileName, imageBytes, fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false));
      } else if (imageFile != null) {
        await _supabase.storage
            .from('profile-images')
            .upload(fileName, imageFile, fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false));
      } else {
        throw Exception('No image provided');
      }
      
      return fileName;
    } catch (e) {
      print('Error uploading profile image: $e');
      rethrow;
    }
  }

  // Gets the public URL for accessing stored images
  String getPublicUrl(String bucketName, String filePath) {
    try {
      return _supabase.storage.from(bucketName).getPublicUrl(filePath);
    } catch (e) {
      print('❌ Error getting public URL: $e');
      rethrow;
    }
  }

  // Deletes a single image from storage
  Future<void> deleteImage(String bucketName, String filePath) async {
    try {
      await _supabase.storage.from(bucketName).remove([filePath]);
      print('✅ Image deleted: $filePath');
    } catch (e) {
      print('❌ Error deleting image: $e');
      rethrow;
    }
  }

  // Deletes all images for a user from both diagnosis and profile buckets
  Future<void> deleteUserImages(String userId) async {
    try {
      // Delete diagnosis images
      final diagnosisFiles = await _supabase.storage.from('diagnosis-images').list(path: userId);
      
      if (diagnosisFiles.isNotEmpty) {
        final diagnosisPaths = diagnosisFiles.map((f) => '$userId/${f.name}').toList();
        await _supabase.storage.from('diagnosis-images').remove(diagnosisPaths);
      }
      
      // Delete profile images
      final profileFiles = await _supabase.storage.from('profile-images').list(path: userId);
      
      if (profileFiles.isNotEmpty) {
        final profilePaths = profileFiles.map((f) => '$userId/${f.name}').toList();
        await _supabase.storage.from('profile-images').remove(profilePaths);
      }
    } catch (e) {
      print('Error deleting user images: $e');
    }
  }
}