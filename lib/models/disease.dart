import 'package:flutter/material.dart';

class Disease {
  final String name;        // Name of the disease
  final double percentage;  // Probability/confidence (0-100)
  final String description; // Brief description of the disease
  
  Disease({
    required this.name,
    required this.percentage,
    required this.description,
  });
  
  factory Disease.fromJson(Map<String, dynamic> json) {
    return Disease(
      name: json['name'] as String,
      percentage: (json['percentage'] as num).toDouble(),
      description: json['description'] as String,
    );
  }
  
  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'percentage': percentage,
      'description': description,
    };
  }

  // Optional helper: color based on severity %
  Color get severityColor {
    if (percentage < 30) return Colors.green;
    if (percentage < 60) return Colors.orange;
    if (percentage < 85) return Colors.deepOrange;
    return Colors.red;
  }
}
