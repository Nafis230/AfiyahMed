import 'package:flutter/material.dart';

class AIReasoningCard extends StatelessWidget {
  final String reasoning;

  const AIReasoningCard({
    super.key,
    required this.reasoning,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Text(
        reasoning,
        style: const TextStyle(fontSize: 15),
      ),
    );
  }
}
