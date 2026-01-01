import 'package:flutter/material.dart';

class ShareWithFamilyToggle extends StatelessWidget {
  final bool isSharing;
  final bool isLoading;
  final ValueChanged<bool> onChanged;

  const ShareWithFamilyToggle({
    super.key,
    required this.isSharing,
    required this.isLoading,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF4ECDC4).withOpacity(0.1),
            const Color(0xFF5B9BD5).withOpacity(0.1),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isSharing ? const Color(0xFF4ECDC4) : Colors.grey.shade300,
          width: 2,
        ),
      ),
      child: SwitchListTile(
        secondary: Icon(
          Icons.family_restroom,
          color: isSharing ? const Color(0xFF4ECDC4) : Colors.grey.shade600,
          size: 32,
        ),
        title: Text(
          'Share with Family Members',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 16,
            color: Colors.grey.shade800,
          ),
        ),
        subtitle: Text(
          isSharing
              ? 'Your family can see this diagnosis'
              : 'Keep this diagnosis private',
          style: TextStyle(
            fontSize: 13,
            color: Colors.grey.shade600,
          ),
        ),
        value: isSharing,
        activeColor: const Color(0xFF4ECDC4),
        onChanged: isLoading ? null : onChanged,
      ),
    );
  }
}
