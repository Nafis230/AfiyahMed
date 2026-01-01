// Model class representing a user's profile
class UserProfile {
  final String id; // User's unique identifier
  final String fullName; // User's full name
  final String gender; // 'male' or 'female'
  final DateTime dateOfBirth; // User's date of birth
  final bool shareHealthData; // Whether user allows sharing health data
  final DateTime createdAt; // When profile was created
  final DateTime updatedAt; // Last time profile was updated
  
  // Constructor with required fields
  UserProfile({
    required this.id,
    required this.fullName,
    required this.gender,
    required this.dateOfBirth,
    this.shareHealthData = false,
    required this.createdAt,
    required this.updatedAt,
  });
  
  // Calculate user's age from date of birth
  int get age {
    final now = DateTime.now();
    int age = now.year - dateOfBirth.year;
    
    // Adjust if birthday hasn't occurred this year yet
    if (now.month < dateOfBirth.month ||
        (now.month == dateOfBirth.month && now.day < dateOfBirth.day)) {
      age--;
    }
    
    return age;
  }
  
  // Create UserProfile from JSON data (from database)
  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String,
      fullName: json['full_name'] as String,
      gender: json['gender'] as String,
      dateOfBirth: DateTime.parse(json['date_of_birth'] as String),
      // Handle the possibility of null from DB (e.g., old rows)
      shareHealthData: json['share_health_data'] as bool? ?? false, 
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }
  
  // Convert UserProfile to JSON (for database storage)
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'full_name': fullName,
      'gender': gender,
      'date_of_birth': dateOfBirth.toIso8601String(),
      'share_health_data': shareHealthData,
      // Note: Supabase typically handles 'created_at' and 'updated_at' automatically 
      // via database defaults/triggers, so they might be excluded from the INSERT/UPDATE payload.
      // We keep them here for completeness if needed.
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }
}