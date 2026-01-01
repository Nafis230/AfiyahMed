import 'package:flutter/material.dart';
import 'disease.dart'; // Ensure this path is correct

class Diagnosis {
  final String id;
  final String userId;
  final String symptoms;
  final String? imageUrl;
  final List<Disease> diseases;
  final String urgencyLevel;
  final String recommendations;
  final String reasoning;
  final DateTime createdAt;

  Diagnosis({
    required this.id,
    required this.userId,
    required this.symptoms,
    this.imageUrl,
    required this.diseases,
    required this.urgencyLevel,
    required this.recommendations,
    required this.reasoning,
    required this.createdAt,
  });

  // --- 🎯 THE FIX: Implement copyWith method ---
  Diagnosis copyWith({
    String? id,
    String? userId,
    String? symptoms,
    String? imageUrl,
    List<Disease>? diseases,
    String? urgencyLevel,
    String? recommendations,
    String? reasoning,
    DateTime? createdAt,
  }) {
    // Returns a new instance, using the provided value if it's not null, 
    // otherwise using the current instance's value.
    return Diagnosis(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      symptoms: symptoms ?? this.symptoms,
      imageUrl: imageUrl ?? this.imageUrl,
      diseases: diseases ?? this.diseases,
      urgencyLevel: urgencyLevel ?? this.urgencyLevel,
      recommendations: recommendations ?? this.recommendations,
      reasoning: reasoning ?? this.reasoning,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory Diagnosis.fromJson(Map<String, dynamic> json) {
    final diseasesJson = json['diseases'] as List<dynamic>;

    return Diagnosis(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      symptoms: json['symptoms'] as String,
      imageUrl: json['image_url'] as String?,
      diseases: diseasesJson
          .map((d) => Disease.fromJson(d as Map<String, dynamic>))
          .toList(),
      urgencyLevel: json['urgency_level'] as String,
      recommendations: json['recommendations'] as String,
      reasoning: json['reasoning'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'symptoms': symptoms,
      'image_url': imageUrl,
      'diseases': diseases.map((d) => d.toJson()).toList(),
      'urgency_level': urgencyLevel,
      'recommendations': recommendations,
      'reasoning': reasoning,
      'created_at': createdAt.toIso8601String(),
    };
  }

  Color get urgencyColor {
    switch (urgencyLevel.toLowerCase()) {
      case 'low':
        return Colors.green;
      case 'medium':
        return Colors.orange;
      case 'high':
        return Colors.deepOrange;
      case 'critical': // Using 'critical' instead of 'emergency' based on your code
        return Colors.red;
      default:
        return Colors.grey;
    }
  }
}