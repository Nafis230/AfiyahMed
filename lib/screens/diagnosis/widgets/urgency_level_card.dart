import 'package:flutter/material.dart';

class UrgencyLevelCard extends StatelessWidget {
  final String urgencyLevel;

  const UrgencyLevelCard({
    super.key,
    required this.urgencyLevel,
  });

  Color _getUrgencyColor(String level) {
    switch (level.toLowerCase()) {
      case 'low':
        return Colors.green;
      case 'medium':
        return Colors.orange;
      case 'high':
        return const Color(0xFFFF6B6B);
      case 'critical':
        return Colors.red.shade900;
      default:
        return Colors.orange;
    }
  }

  @override
  Widget build(BuildContext context) {
    final urgencyColor = _getUrgencyColor(urgencyLevel);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: urgencyColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: urgencyColor.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: urgencyColor, size: 40),
          const SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Urgency Level',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              Text(
                urgencyLevel.toUpperCase(),
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: urgencyColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
