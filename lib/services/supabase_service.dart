import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/user_profile.dart';
import '../models/diagnosis.dart'; // Assumed to exist

// Service class to handle all Supabase database operations
class SupabaseService {
  // Get reference to Supabase client
  final SupabaseClient _supabase = SupabaseConfig.client;
  
  // ===== USER PROFILE METHODS =====
  
  // Create a new user profile after signup
  Future<void> createUserProfile({
    required String userId,
    required String fullName,
    required String gender,
    required DateTime dateOfBirth,
  }) async {
    try {
      // Insert new profile into user_profiles table
      await _supabase.from('user_profiles').insert({
        'id': userId,
        'full_name': fullName,
        'gender': gender,
        'date_of_birth': dateOfBirth.toIso8601String(),
        'share_health_data': false, // Default to false
      });
    } catch (e) {
      // Throw error with descriptive message
      throw Exception('Failed to create user profile: $e');
    }
  }
  
  // Get user profile by user ID (Used by userProfileProvider)
  Future<UserProfile?> getUserProfile(String userId) async {
    try {
      // Query user_profiles table for this user
      final response = await _supabase
          .from('user_profiles')
          .select()
          .eq('id', userId)
          .single(); // Get single row
      
      // Convert JSON response to UserProfile object
      return UserProfile.fromJson(response);
    } catch (e) {
      // Return null if profile not found (PostgrestError on .single())
      return null;
    }
  }
  
  // Update user's health data sharing preference
  Future<void> updateShareHealthData(String userId, bool share) async {
    try {
      await _supabase
          .from('user_profiles')
          .update({'share_health_data': share})
          .eq('id', userId);
    } catch (e) {
      throw Exception('Failed to update sharing preference: $e');
    }
  }
  
  // ===== DIAGNOSIS METHODS =====
  
  // Save a new diagnosis to database (Used by DiagnosisScreen)
  Future<String> saveDiagnosis(Diagnosis diagnosis) async {
    try {
      // Insert diagnosis and return the ID
      final response = await _supabase
          .from('diagnoses')
          .insert(diagnosis.toJson())
          .select('id') // Select only the ID field
          .single();
      
      return response['id'] as String;
    } catch (e) {
      throw Exception('Failed to save diagnosis: $e');
    }
  }
  
  // Get all diagnoses for a user (ordered by most recent)
  Future<List<Diagnosis>> getUserDiagnoses(String userId) async {
    try {
      // Query diagnoses table for this user
      final response = await _supabase
          .from('diagnoses')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false); // Most recent first
      
      // Convert each JSON object to Diagnosis object
      return (response as List)
          .map((json) => Diagnosis.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      throw Exception('Failed to fetch diagnoses: $e');
    }
  }
  
  // Get recent diagnoses (for prompt context) (Used by DiagnosisScreen)
  Future<List<Diagnosis>> getRecentDiagnoses(String userId, {int limit = 5}) async {
    try {
      final response = await _supabase
          .from('diagnoses')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(limit); // Only get last 5 diagnoses
      
      return (response as List)
          .map((json) => Diagnosis.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      return []; // Return empty list if error
    }
  }
  
  // Check if any diagnosis contains contagious disease (Used by DiagnosisScreen)
  bool isDiagnosisContagious(Diagnosis diagnosis) {
    // List of contagious skin conditions
    final contagiousDiseases = [
      'ringworm',
      'scabies',
      'impetigo',
      'chickenpox',
      'shingles',
      'herpes',
      'molluscum contagiosum',
      'warts',
      'measles',
      'rubella',
    ];
    
    // Check if any detected disease is in the contagious list
    for (var disease in diagnosis.diseases) {
      final diseaseName = disease.name.toLowerCase();
      if (contagiousDiseases.any((c) => diseaseName.contains(c))) {
        return true;
      }
    }
    
    return false;
  }
  
  // ===== FAMILY MEMBER METHODS ===== (Used by DiagnosisScreen)
  
  // Add a family member connection
  Future<void> addFamilyMember({
    required String userId,
    required String memberUserId,
    required String relationship,
  }) async {
    try {
      await _supabase.from('family_members').insert({
        'user_id': userId,
        'member_user_id': memberUserId,
        'relationship': relationship,
        'notify_contagious': true, // Enable notifications by default
      });
    } catch (e) {
      throw Exception('Failed to add family member: $e');
    }
  }
  
  // Get all family members for a user
  Future<List<Map<String, dynamic>>> getFamilyMembers(String userId) async {
    try {
      final response = await _supabase
          .from('family_members')
          .select('*, member:member_user_id(full_name, gender)')
          .eq('user_id', userId);
      
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }
  
  // Get users who should be notified about contagious disease
  Future<List<String>> getUsersToNotify(String userId) async {
    try {
      // Find all family members who have this user added
      // AND have notifications enabled
      final response = await _supabase
          .from('family_members')
          .select('user_id')
          .eq('member_user_id', userId)
          .eq('notify_contagious', true);
      
      return (response as List)
          .map((row) => row['user_id'] as String)
          .toList();
    } catch (e) {
      return [];
    }
  }
  
  // ===== NOTIFICATION METHODS ===== (Used by DiagnosisScreen)
  
  // Create notification for contagious disease
  Future<void> createNotification({
    required String userId,
    required String message,
    required String diagnosisId,
  }) async {
    try {
      await _supabase.from('notifications').insert({
        'user_id': userId,
        'message': message,
        'diagnosis_id': diagnosisId,
        'is_read': false,
      });
    } catch (e) {
      throw Exception('Failed to create notification: $e');
    }
  }
  
  // Get unread notifications for user
  Future<List<Map<String, dynamic>>> getUnreadNotifications(String userId) async {
    try {
      final response = await _supabase
          .from('notifications')
          .select()
          .eq('user_id', userId)
          .eq('is_read', false)
          .order('created_at', ascending: false);
      
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }
  
  // Mark notification as read
  Future<void> markNotificationAsRead(String notificationId) async {
    try {
      await _supabase
          .from('notifications')
          .update({'is_read': true})
          .eq('id', notificationId);
    } catch (e) {
      throw Exception('Failed to mark notification as read: $e');
    }
  }
}