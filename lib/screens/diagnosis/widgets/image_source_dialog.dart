import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class ImageSourceDialog extends StatelessWidget {
  final Function(ImageSource) onSourceSelected;

  const ImageSourceDialog({
    super.key,
    required this.onSourceSelected,
  });

  static Future<void> show(
    BuildContext context,
    Function(ImageSource) onSourceSelected,
  ) {
    return showDialog(
      context: context,
      builder: (_) => ImageSourceDialog(onSourceSelected: onSourceSelected),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      title: const Text('Choose Image Source'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const CircleAvatar(
              backgroundColor: Color(0xFF4ECDC4),
              child: Icon(Icons.camera_alt, color: Colors.white),
            ),
            title: const Text('Camera'),
            subtitle: const Text('Take a photo'),
            onTap: () {
              Navigator.pop(context);
              onSourceSelected(ImageSource.camera);
            },
          ),
          const Divider(),
          ListTile(
            leading: const CircleAvatar(
              backgroundColor: Color(0xFF4ECDC4),
              child: Icon(Icons.photo_library, color: Colors.white),
            ),
            title: const Text('Gallery'),
            subtitle: const Text('Choose from gallery'),
            onTap: () {
              Navigator.pop(context);
              onSourceSelected(ImageSource.gallery);
            },
          ),
        ],
      ),
    );
  }
}
