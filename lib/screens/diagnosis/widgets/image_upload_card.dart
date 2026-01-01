import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class ImageUploadCard extends StatelessWidget {
  final Uint8List? imageBytes;
  final VoidCallback onImagePick;
  final VoidCallback? onImageRemove;

  const ImageUploadCard({
    super.key,
    this.imageBytes,
    required this.onImagePick,
    this.onImageRemove,
  });

  @override
  Widget build(BuildContext context) {
    if (imageBytes == null) {
      return InkWell(
        onTap: onImagePick,
        child: Container(
          height: 200,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade300, width: 2),
          ),
          child: const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.add_photo_alternate, size: 64, color: Color(0xFF4ECDC4)),
                SizedBox(height: 16),
                Text(
                  'Add Photo',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF4ECDC4),
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  '(Optional but recommended)',
                  style: TextStyle(fontSize: 14, color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.memory(
            imageBytes,
            height: 300,
            width: double.infinity,
            fit: BoxFit.cover,
          ),
        ),
        Positioned(
          top: 12,
          right: 12,
          child: CircleAvatar(
            backgroundColor: Colors.red,
            child: IconButton(
              icon: const Icon(Icons.close, color: Colors.white),
              onPressed: onImageRemove,
            ),
          ),
        ),
      ],
    );
  }
}
