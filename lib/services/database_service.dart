import 'dart:async';
import 'dart:math';
import 'package:supabase_flutter/supabase_flutter.dart';

class DatabaseService {
  final _supabase = Supabase.instance.client;

  // Deletes a user account and all associated data with proper cascading cleanup
  Future<void> deleteUserAccount(String userId) async {
    try {
      // Call RPC function with elevated privileges to bypass RLS
      final result = await _supabase.rpc('delete_account', params: {'p_user_id': userId});
      
      if (result == null || result['success'] != true) {
        throw Exception('Account deletion failed: ${result?['error']}');
      }
      
      // Clean up profile images
      try {
        final files = await _supabase.storage.from('profile-images').list(path: userId);
        if (files.isNotEmpty) {
          final filePaths = files.map((f) => '$userId/${f.name}').toList();
          await _supabase.storage.from('profile-images').remove(filePaths);
        }
      } catch (e) {
        print('Could not delete profile images: $e');
      }

      // Clean up diagnosis images
      try {
        final diagnosisFiles = await _supabase.storage.from('diagnosis-images').list(path: userId);
        if (diagnosisFiles.isNotEmpty) {
          final filePaths = diagnosisFiles.map((f) => '$userId/${f.name}').toList();
          await _supabase.storage.from('diagnosis-images').remove(filePaths);
        }
      } catch (e) {
        print('Could not delete diagnosis images: $e');
      }
    } catch (e) {
      print('Error during account deletion: $e');
      rethrow;
    }
  }

  // Deletes a diagnosis record and its associated image file
  Future<void> deleteDiagnosis(String diagnosisId) async {
    try {
      final diagnosis = await _supabase
          .from('diagnoses')
          .select('image_url')
          .eq('id', diagnosisId)
          .maybeSingle();
      
      if (diagnosis == null) {
        throw Exception('Diagnosis not found');
      }
      
      // Delete image if it exists
      if (diagnosis['image_url'] != null) {
        try {
          await _supabase.storage
              .from('diagnosis-images')
              .remove([diagnosis['image_url']]);
        } catch (e) {
          print('Could not delete image: $e');
        }
      }
      
      // Delete the diagnosis record
      await _supabase.from('diagnoses').delete().eq('id', diagnosisId);
    } catch (e) {
      print('Error deleting diagnosis: $e');
      rethrow;
    }
  }

  // Retrieves all family members for a user, including bidirectional relationships
  Future<List<Map<String, dynamic>>> getFamilyMembers(String userId) async {
    try {
      final myMembers = await _supabase
          .from('family_members')
          .select('id, user_id, member_user_id, relationship, created_at')
          .eq('user_id', userId);
      
      Set<String> seenMemberIds = {};
      List<Map<String, dynamic>> familyList = [];
      
      for (var member in myMembers) {
        String memberId = member['member_user_id'];
        
        if (memberId == null || memberId == userId || seenMemberIds.contains(memberId)) {
          continue;
        }
        
        seenMemberIds.add(memberId);
        final profile = await _getUserProfile(memberId);
        
        familyList.add({
          'id': member['id'],
          'member_user_id': memberId,
          'email': profile['email'],
          'full_name': profile['full_name'],
          'relationship': member['relationship'],
          'created_at': member['created_at'],
        });
      }
      
      return familyList;
    } catch (e) {
      print('Error fetching family members: $e');
      return [];
    }
  }

  // Fetches user profile information including email and name
  Future<Map<String, dynamic>> _getUserProfile(String userId) async {
    try {
      final profile = await _supabase
          .from('user_profiles')
          .select('full_name, email')
          .eq('id', userId)
          .maybeSingle();
      
      if (profile != null) {
        return {
          'full_name': profile['full_name'] ?? 'Unknown User',
          'email': profile['email'] ?? 'No email',
        };
      }
      
      return {'full_name': 'Unknown User', 'email': 'No email'};
    } catch (e) {
      print('Error fetching user profile: $e');
      return {'full_name': 'Unknown User', 'email': 'No email'};
    }
  }

  // Deletes family relationship bidirectionally so both users stop seeing each other
  Future<void> deleteFamilyMember({
    required String currentUserId,
    required String memberUserId,
  }) async {
    try {
      // Delete both directions of the relationship
      await _supabase
          .from('family_members')
          .delete()
          .eq('user_id', currentUserId)
          .eq('member_user_id', memberUserId);
      
      await _supabase
          .from('family_members')
          .delete()
          .eq('user_id', memberUserId)
          .eq('member_user_id', currentUserId);
    } catch (e) {
      print('Error deleting family member: $e');
      rethrow;
    }
  }

  // Fetches recent diagnoses for a user within a specified time period
  Future<List<Map<String, dynamic>>> getRecentDiagnoses(
    String userId, {
    int days = 30,
  }) async {
    try {
      final cutoffDate = DateTime.now().subtract(Duration(days: days));
      
      final response = await _supabase
          .from('diagnoses')
          .select()
          .eq('user_id', userId)
          .gte('created_at', cutoffDate.toIso8601String())
          .order('created_at', ascending: false);
      
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      print('Error fetching recent diagnoses: $e');
      return [];
    }
  }

  // Creates a notification for a user using secure RPC function
  Future<void> createNotification({
    required String userId,
    required String message,
    String? type,
    String? diagnosisId,
  }) async {
    try {
      // Check if notification already exists to avoid duplicates
      if (diagnosisId != null) {
        final existing = await _supabase
            .from('notifications')
            .select('id')
            .eq('user_id', userId)
            .eq('diagnosis_id', diagnosisId)
            .maybeSingle();
        
        if (existing != null) return;
      }
      
      try {
        await _supabase.rpc('create_notification', params: {
          'p_user_id': userId,
          'p_message': message,
          'p_diagnosis_id': diagnosisId,
        });
        return;
      } catch (rpcError) {
        if (!rpcError.toString().contains('does not exist')) {
          print('RPC failed: $rpcError');
        }
        
        // Fallback to direct insert
        await _supabase.from('notifications').insert({
          'user_id': userId,
          'message': message,
          'diagnosis_id': diagnosisId,
          'is_read': false,
          'created_at': DateTime.now().toIso8601String(),
        });
      }
    } catch (e) {
      if (!e.toString().contains('row-level security')) {
        print('Error creating notification: $e');
      }
    }
  }

  // Checks for contagious diseases and notifies family members if needed
  Future<void> checkAndNotifyContagious({
    required String userId,
    required Map<String, dynamic> diagnosis,
  }) async {
    try {
      final urgencyLevel = diagnosis['urgency_level']?.toString().toLowerCase();
      
      // Only notify for high/critical urgency
      if (urgencyLevel != 'high' && urgencyLevel != 'critical') return;
      
      final userProfile = await _supabase
          .from('user_profiles')
          .select('full_name')
          .eq('id', userId)
          .maybeSingle();
      
      final userName = userProfile?['full_name'] ?? 'A family member';
      final diseases = diagnosis['diseases'] as List?;
      final topDisease = (diseases != null && diseases.isNotEmpty) ? diseases[0]['name'] : 'a condition';
      
      final familyUserIds = await _getAllFamilyMemberIds(userId);
      
      for (var memberId in familyUserIds) {
        await createNotification(
          userId: memberId,
          message: 'HEALTH ALERT: $userName has been diagnosed with $topDisease '
                   '(${urgencyLevel?.toUpperCase()} urgency). Maintain distance and consult a provider if needed.',
          type: 'contagious_alert',
        );
      }
    } catch (e) {
      print('Error notifying about contagious disease: $e');
    }
  }

  // Gets all unique family member user IDs for notifications
  Future<Set<String>> _getAllFamilyMemberIds(String userId) async {
    try {
      Set<String> familyUserIds = {};
      
      final myMembers = await _supabase
          .from('family_members')
          .select('member_user_id')
          .eq('user_id', userId)
          .not('member_user_id', 'is', null);
      
      for (var member in myMembers) {
        String? memberId = member['member_user_id'];
        if (memberId != null && memberId != userId) {
          familyUserIds.add(memberId);
        }
      }
      
      return familyUserIds;
    } catch (e) {
      print('Error getting family member IDs: $e');
      return {};
    }
  }

  // Retrieves health history from family members for AI analysis
  Future<String> getFamilyHealthHistory(String userId) async {
    try {
      final currentUserProfile = await _supabase
          .from('user_profiles')
          .select('share_health_data')
          .eq('id', userId)
          .maybeSingle();
      
      final familyMemberIds = await _getAllFamilyMemberIds(userId);
      
      if (familyMemberIds.isEmpty) return '';
      
      List<String> healthDetails = [];
      
      for (var memberUserId in familyMemberIds) {
        String relationship = await _getRelationshipForMember(userId, memberUserId);
        final details = await _getMemberHealthDetails(memberUserId, relationship);
        healthDetails.addAll(details);
      }
      
      if (healthDetails.isEmpty) return '';
      
      return '\n\nFAMILY HEALTH HISTORY:\n${healthDetails.join('\n')}';
    } catch (e) {
      print('Error fetching family health history: $e');
      return '';
    }
  }

  // Gets the relationship label between two users
  Future<String> _getRelationshipForMember(String userId, String memberUserId) async {
    try {
      // Check if current user added this member
      final memberRecord = await _supabase
          .from('family_members')
          .select('relationship')
          .eq('user_id', userId)
          .eq('member_user_id', memberUserId)
          .maybeSingle();
      
      if (memberRecord != null && memberRecord['relationship'] != null) {
        return memberRecord['relationship'];
      }
      
      // Check if member added current user (reverse relationship)
      final reverseMemberRecord = await _supabase
          .from('family_members')
          .select('relationship')
          .eq('user_id', memberUserId)
          .eq('member_user_id', userId)
          .maybeSingle();
      
      if (reverseMemberRecord != null && reverseMemberRecord['relationship'] != null) {
        return _getReverseRelationship(reverseMemberRecord['relationship']);
      }
      
      return 'family member';
    } catch (e) {
      print('Error getting relationship: $e');
      return 'family member';
    }
  }

  // Fetches shared health diagnoses for a specific family member
  Future<List<String>> _getMemberHealthDetails(String memberUserId, String relationship) async {
    try {
      final memberProfile = await _supabase
          .from('user_profiles')
          .select('share_health_data')
          .eq('id', memberUserId)
          .maybeSingle();
      
      if (memberProfile == null || memberProfile['share_health_data'] != true) {
        return [];
      }
      
      final diagnoses = await _supabase
          .from('diagnoses')
          .select('diseases, urgency_level, created_at')
          .eq('user_id', memberUserId)
          .eq('share_with_family', true)
          .order('created_at', ascending: false)
          .limit(5);
      
      List<String> details = [];
      
      for (var diagnosis in diagnoses) {
        final diseases = diagnosis['diseases'] as List;
        final urgency = diagnosis['urgency_level'];
        final date = DateTime.parse(diagnosis['created_at']);
        final daysAgo = DateTime.now().difference(date).inDays;
        
        for (var disease in diseases) {
          final entry = '- $relationship had ${disease['name']} '
              '(${disease['percentage']?.toStringAsFixed(0)}% confidence, $urgency urgency, $daysAgo days ago)';
          details.add(entry);
        }
      }
      
      return details;
    } catch (e) {
      print('Error getting member health details: $e');
      return [];
    }
  }

  // Creates bidirectional family relationship so both users can see each other
  Future<void> addFamilyMemberBidirectional({
    required String senderId,
    required String receiverId,
    required String relationship,
  }) async {
    try {
      // Create sender -> receiver relationship
      await _supabase.from('family_members').insert({
        'user_id': senderId,
        'member_user_id': receiverId,
        'relationship': relationship,
        'created_at': DateTime.now().toIso8601String(),
      });
      
      // Create reverse relationship
      String reverseRelationship = _getReverseRelationship(relationship);
      
      await _supabase.from('family_members').insert({
        'user_id': receiverId,
        'member_user_id': senderId,
        'relationship': reverseRelationship,
        'created_at': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      print('Error creating bidirectional relationship: $e');
      rethrow;
    }
  }
  // Converts a relationship to its reverse (parent <-> child, sibling <-> sibling, etc.)
  String _getReverseRelationship(String relationship) {
    final reverseMap = {
      'parent': 'child',
      'child': 'parent',
      'mother': 'child',
      'father': 'child',
      'son': 'parent',
      'daughter': 'parent',
      'sibling': 'sibling',
      'brother': 'sibling',
      'sister': 'sibling',
      'spouse': 'spouse',
      'husband': 'wife',
      'wife': 'husband',
      'grandparent': 'grandchild',
      'grandchild': 'grandparent',
      'uncle': 'nephew/niece',
      'aunt': 'nephew/niece',
      'nephew': 'uncle/aunt',
      'niece': 'uncle/aunt',
      'cousin': 'cousin',
    };
    
    return reverseMap[relationship.toLowerCase()] ?? relationship;
  }

  // Saves a diagnosis with optional location data for disease mapping
  Future<Map<String, dynamic>> saveDiagnosisWithLocation({
    required String userId,
    required String symptoms,
    String? imageUrl,
    required List<Map<String, dynamic>> diseases,
    required String urgencyLevel,
    required String recommendations,
    required String reasoning,
    double? latitude,
    double? longitude,
    bool shareWithFamily = false,
    bool shareLocation = false,
    String? locationName,
  }) async {
    try {
      print('💾 Saving diagnosis with location data...');
      print('📍 Share location: $shareLocation'); // Added from existing code
      if (shareLocation) { // Added from existing code
        print('📍 Location: $locationName ($latitude, $longitude)'); // Added from existing code
      }
      
      final diagnosisData = {
        'user_id': userId,
        'symptoms': symptoms,
        'image_url': imageUrl,
        'diseases': diseases,
        'urgency_level': urgencyLevel,
        'recommendations': recommendations,
        'reasoning': reasoning,
        'share_with_family': shareWithFamily,
        'created_at': DateTime.now().toIso8601String(),
      };
      
      // Add location data if provided and user consented
      if (latitude != null && longitude != null) {
        diagnosisData['latitude'] = latitude;
        diagnosisData['longitude'] = longitude;
      }

      if (shareLocation) {
        diagnosisData['share_location'] = true;
        diagnosisData['location_name'] = locationName;
      }
      
      final response = await _supabase
          .from('diagnoses')
          .insert(diagnosisData)
          .select()
          .single();
      
      // Notify family if diagnosis is critical/high urgency and location is shared
      if (shareLocation && (urgencyLevel == 'high' || urgencyLevel == 'critical')) {
        await checkAndNotifyContagious(
          userId: userId,
          diagnosis: {
            'diseases': diseases,
            'urgency_level': urgencyLevel,
          },
        );
      }
      
      return response;
    } catch (e) {
      print('Error saving diagnosis: $e');
      rethrow;
    }
  }

  // Retrieves disease hotspots in a geographic area from the past 30 days
  Future<List<Map<String, dynamic>>> getDiseaseHotspots({
    double? centerLatitude,
    double? centerLongitude,
    double radiusKm = 50.0,
  }) async {
    try {
      final thirtyDaysAgo = DateTime.now().subtract(const Duration(days: 30));
      
      var query = _supabase
          .from('diagnoses')
          .select('diseases, latitude, longitude, urgency_level, created_at')
          .gte('created_at', thirtyDaysAgo.toIso8601String())
          .inFilter('urgency_level', ['high', 'critical'])
          .not('latitude', 'is', null)
          .not('longitude', 'is', null);
      
      final results = await query;
      
      final Map<String, Map<String, dynamic>> clusters = {};
      
      for (var diagnosis in results) {
        final lat = (diagnosis['latitude'] as num).toDouble();
        final lng = (diagnosis['longitude'] as num).toDouble();
        
        // Round to 2 decimal places for privacy (~1.1km precision)
        final roundedLat = (lat * 100).round() / 100;
        final roundedLng = (lng * 100).round() / 100;
        
        // Filter by radius if center provided
        if (centerLatitude != null && centerLongitude != null) {
          final distance = _calculateDistance(
            centerLatitude,
            centerLongitude,
            roundedLat,
            roundedLng,
          );
          
          if (distance > radiusKm) continue;
        }
        
        final clusterKey = '$roundedLat,$roundedLng';
        
        if (!clusters.containsKey(clusterKey)) {
          clusters[clusterKey] = {
            'latitude': roundedLat,
            'longitude': roundedLng,
            'case_count': 0,
            'diseases': <String>{},
            'urgency_level': diagnosis['urgency_level'],
          };
        }
        
        clusters[clusterKey]!['case_count'] = 
            (clusters[clusterKey]!['case_count'] as int) + 1;
        
        final diseases = diagnosis['diseases'] as List;
        if (diseases.isNotEmpty && diseases[0]['name'] != null) {
          (clusters[clusterKey]!['diseases'] as Set<String>)
              .add(diseases[0]['name']);
        }
        
        final currentUrgency = clusters[clusterKey]!['urgency_level'];
        final newUrgency = diagnosis['urgency_level'];
        if (newUrgency == 'critical' || 
            (newUrgency == 'high' && currentUrgency != 'critical')) {
          clusters[clusterKey]!['urgency_level'] = newUrgency;
        }
      }
      
      final hotspots = clusters.values.map((cluster) {
        return {
          'latitude': cluster['latitude'],
          'longitude': cluster['longitude'],
          'case_count': cluster['case_count'],
          'diseases': (cluster['diseases'] as Set<String>).join(', '),
          'urgency_level': cluster['urgency_level'],
        };
      }).toList();
      
      return hotspots;
    } catch (e) {
      print('Error fetching disease hotspots: $e');
      return [];
    }
  }

  // Calculates distance between two GPS coordinates using Haversine formula
  double _calculateDistance(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const earthRadius = 6371.0; // Earth's radius in kilometers
    
    final dLat = _degreesToRadians(lat2 - lat1);
    final dLon = _degreesToRadians(lon2 - lon1);
    
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_degreesToRadians(lat1)) *
        cos(_degreesToRadians(lat2)) *
        sin(dLon / 2) *
        sin(dLon / 2);
    
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    
    return earthRadius * c;
  }

  // Converts degrees to radians
  double _degreesToRadians(double degrees) {
    return degrees * pi / 180;
  }

  // Gets aggregated disease statistics for a specific geographic area
  Future<Map<String, dynamic>> getDiseaseStatisticsByArea({
    required double latitude,
    required double longitude,
    double radiusKm = 10.0,
    int days = 30,
  }) async {
    try {
      print('📊 Calculating disease statistics for area...');
      
      final cutoffDate = DateTime.now().subtract(Duration(days: days));
      
      final results = await _supabase
          .from('diagnoses')
          .select('diseases, urgency_level, latitude, longitude')
          .gte('created_at', cutoffDate.toIso8601String())
          .not('latitude', 'is', null)
          .not('longitude', 'is', null);
      
      // Filter by radius and aggregate stats
      int totalCases = 0;
      Map<String, int> diseaseBreakdown = {};
      Map<String, int> urgencyDistribution = {};
      
      for (var diagnosis in results) {
        final lat = (diagnosis['latitude'] as num).toDouble();
        final lng = (diagnosis['longitude'] as num).toDouble();
        
        final distance = _calculateDistance(latitude, longitude, lat, lng);
        
        if (distance <= radiusKm) {
          totalCases++;
          
          // Count diseases
          final diseases = diagnosis['diseases'] as List;
          if (diseases.isNotEmpty) {
            final diseaseName = diseases[0]['name'];
            diseaseBreakdown[diseaseName] = 
                (diseaseBreakdown[diseaseName] ?? 0) + 1;
          }
          
          // Count urgency levels
          final urgency = diagnosis['urgency_level'];
          urgencyDistribution[urgency] = 
              (urgencyDistribution[urgency] ?? 0) + 1;
        }
      }
      
      return {
        'total_cases': totalCases,
        'disease_breakdown': diseaseBreakdown,
        'urgency_distribution': urgencyDistribution,
        'radius_km': radiusKm,
        'days': days,
      };
    } catch (e) {
      print('Error calculating statistics: $e');
      return {
        'total_cases': 0,
        'disease_breakdown': {},
        'urgency_distribution': {},
      };
    }
  }
}
