import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../services/gemini_service.dart';
import '../../services/storage_service.dart';
import '../../services/database_service.dart';
import 'result_screen.dart';

class DiagnosisScreen extends StatefulWidget {
  const DiagnosisScreen({super.key});

  @override
  State<DiagnosisScreen> createState() => _DiagnosisScreenState();
}

class _DiagnosisScreenState extends State<DiagnosisScreen> {
  final _symptomsController = TextEditingController();
  final _chronicDiseasesController = TextEditingController();
  final _appliedMedicationsController = TextEditingController();
  
  XFile? _selectedImage;
  Uint8List? _imageBytes;
  bool _isAnalyzing = false;
  final _picker = ImagePicker();
  
  bool _hasOtherAffectedAreas = false;
  final Set<String> _selectedBodyParts = {};
  bool _hasNailHairChanges = false;
  String? _nailHairChangeDescription;
  
  // Common body parts
  final List<String> _bodyParts = [
    'Hands',
    'Feet',
    'Armpit',
    'Groin',
    'Face',
    'Scalp',
    'Back',
    'Chest',
    'Arms',
    'Legs',
  ];

  Future<void> _pickImage(ImageSource source) async {
    try {
      final image = await _picker.pickImage(
        source: source,
        imageQuality: 70,
        maxWidth: 1024,
        maxHeight: 1024,
      );
      
      if (image != null) {
        final bytes = await image.readAsBytes();
        
        if (bytes.lengthInBytes > 5 * 1024 * 1024) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Image too large (max 5MB)'),
                backgroundColor: Colors.red,
              ),
            );
          }
          return;
        }
        
        setState(() {
          _selectedImage = image;
          _imageBytes = bytes;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to pick image: $e')),
        );
      }
    }
  }

  Future<void> _analyze() async {
    if (_symptomsController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please describe your symptoms')),
      );
      return;
    }

    setState(() => _isAnalyzing = true);

    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('User not logged in');

      final profileResponse = await Supabase.instance.client
          .from('user_profiles')
          .select()
          .eq('id', user.id)
          .single();

      final dob = DateTime.parse(profileResponse['date_of_birth']);
      final age = DateTime.now().year - dob.year;
      final gender = profileResponse['gender'];

      final familyMembersResponse = await Supabase.instance.client
          .from('family_members')
          .select('member_user_id, family_email, relationship')
          .eq('user_id', user.id);

      List<Map<String, dynamic>> familyMembers = 
          List<Map<String, dynamic>>.from(familyMembersResponse);

      String familyHealthHistory = '';
      
      if (familyMembers.isNotEmpty) {
        List<String> familyHealthDetails = [];
        
        for (var member in familyMembers) {
          final memberUserId = member['member_user_id'];
          
          if (memberUserId != null) {
            try {
              final memberProfile = await Supabase.instance.client
                  .from('user_profiles')
                  .select('share_health_data')
                  .eq('id', memberUserId)
                  .maybeSingle();
              
              if (memberProfile?['share_health_data'] == true) {
                final memberDiagnoses = await Supabase.instance.client
                    .from('diagnoses')
                    .select('diseases, urgency_level, created_at, share_with_family')
                    .eq('user_id', memberUserId)
                    .eq('share_with_family', true)
                    .order('created_at', ascending: false)
                    .limit(5);
                
                if (memberDiagnoses.isNotEmpty) {
                  for (var diagnosis in memberDiagnoses) {
                    final diseases = diagnosis['diseases'] as List;
                    final relationship = member['relationship'] ?? 'family member';
                    
                    for (var disease in diseases) {
                      final diseaseName = disease['name'];
                      final urgency = diagnosis['urgency_level'];
                      final date = DateTime.parse(diagnosis['created_at']);
                      final monthsAgo = DateTime.now().difference(date).inDays ~/ 30;
                      
                      familyHealthDetails.add(
                        '- $relationship had $diseaseName '
                        '(urgency: $urgency, diagnosed $monthsAgo months ago)'
                      );
                    }
                  }
                }
              }
            } catch (e) {
              print('Error fetching family health for ${member['family_email']}: $e');
            }
          }
        }
        
        if (familyHealthDetails.isNotEmpty) {
          familyHealthHistory = '\n\nFAMILY HEALTH HISTORY:\n' + 
              familyHealthDetails.join('\n');
        }
      }

      String enhancedSymptoms = _symptomsController.text.trim();
      
      if (_chronicDiseasesController.text.trim().isNotEmpty) {
        enhancedSymptoms += '\n\nCHRONIC CONDITIONS/COMORBIDITIES: ${_chronicDiseasesController.text.trim()}';
      }
      
      if (_hasOtherAffectedAreas && _selectedBodyParts.isNotEmpty) {
        enhancedSymptoms += '\n\nOTHER AFFECTED BODY PARTS: ${_selectedBodyParts.join(', ')}';
      }
      
      if (_hasNailHairChanges && _nailHairChangeDescription != null) {
        enhancedSymptoms += '\n\nNAIL/HAIR CHANGES: $_nailHairChangeDescription';
      }
      
      if (_appliedMedicationsController.text.trim().isNotEmpty) {
        enhancedSymptoms += '\n\nAPPLIED MEDICATIONS/TREATMENTS: ${_appliedMedicationsController.text.trim()}';
      }

      String? imageBase64;
      String? imagePath;

      if (_selectedImage != null && _imageBytes != null) {
        imageBase64 = base64Encode(_imageBytes!);
        
        try {
          final storageService = StorageService();
          imagePath = await storageService.uploadImage(
            userId: user.id,
            imageFile: kIsWeb ? null : File(_selectedImage!.path),
            imageBytes: kIsWeb ? _imageBytes : null,
          );
        } catch (e) {
          print('Image upload failed: $e');
        }
      }

      final gemini = GeminiService();
      final result = await gemini.analyzeSkinCondition(
        symptoms: enhancedSymptoms,
        imageBase64: imageBase64,
        age: age,
        gender: gender,
      );

      if (result['diseases'] == null || result['urgency_level'] == null || result['contagion_level'] == null) {
        throw Exception('Invalid analysis result from AI');
      }

      final insertResponse = await Supabase.instance.client.from('diagnoses').insert({
        'user_id': user.id,
        'symptoms': enhancedSymptoms,
        'image_url': imagePath,
        'diseases': result['diseases'],
        'urgency_level': result['urgency_level'],
        'contagion_level': result['contagion_level'],
        'recommendations': result['recommendations'] ?? 'Consult a doctor',
        'reasoning': result['reasoning'] ?? 'AI analysis completed',
        'share_with_family': false,
      }).select().single();

      result['id'] = insertResponse['id'];
      
      if (result['urgency_level'] == 'high' || result['urgency_level'] == 'critical') {
        final diseases = result['diseases'] as List;
        final topDisease = diseases.isNotEmpty ? diseases[0]['name'] : 'condition';
        
        for (var member in familyMembers) {
          if (member['member_user_id'] != null) {
            try {
              await Supabase.instance.client.from('notifications').insert({
                'user_id': member['member_user_id'],
                'message': 'Your family member has been diagnosed with $topDisease (${result['urgency_level']} urgency). Please maintain distance and seek medical attention if needed.',
                'is_read': false,
              });
            } catch (e) {
              print('Failed to notify family member: $e');
            }
          }
        }
      }
      
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => ResultScreen(diagnosis: result)),
        );
      }
    } catch (e) {
      print('Analysis error: $e');
      if (mounted) {
        String errorMessage = 'Analysis failed. Please try again.';
        
        if (e.toString().contains('429') || e.toString().contains('rate limit')) {
          errorMessage = 'AI service is busy. Please wait 30 seconds and try again.';
        } else if (e.toString().contains('network')) {
          errorMessage = 'Network error. Check your connection.';
        }
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isAnalyzing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('New Diagnosis', style: TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: const Color(0xFF4ECDC4),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    const Color(0xFF4ECDC4).withOpacity(0.15),
                    const Color(0xFF4ECDC4).withOpacity(0.05),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFF4ECDC4).withOpacity(0.3),
                  width: 1,
                ),
              ),
              child: const Row(
                children: [
                  CircleAvatar(
                    backgroundColor: Color(0xFF4ECDC4),
                    radius: 24,
                    child: Icon(Icons.medical_information, color: Colors.white, size: 28),
                  ),
                  SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Comprehensive Diagnosis',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF2D3748),
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Provide detailed information for accurate analysis',
                          style: TextStyle(
                            fontSize: 14,
                            color: Color(0xFF718096),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            
            _buildSectionHeader('Primary Symptoms', Icons.description, true),
            const SizedBox(height: 12),
            
            TextField(
              controller: _symptomsController,
              maxLines: 5,
              decoration: InputDecoration(
                hintText: 'Describe in detail: location, appearance, duration, intensity, triggers, etc.\n\nExample: Red, itchy rash on inner elbow, started 3 days ago after using new soap...',
                hintStyle: TextStyle(color: Colors.grey[400], fontSize: 14),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey[300]!),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey[300]!),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFF4ECDC4), width: 2),
                ),
                contentPadding: const EdgeInsets.all(16),
              ),
            ),
            const SizedBox(height: 28),
            
            _buildSectionHeader('Photo of Affected Area', Icons.add_a_photo, true),
            const SizedBox(height: 8),
            Text(
              'Clear photo of the affected area helps improve diagnosis accuracy.Try to give new image',
              style: TextStyle(fontSize: 13, color: Colors.grey[600]),
            ),
            const SizedBox(height: 12),
            
            if (_imageBytes == null)
              InkWell(
                onTap: () => _showImageSourceDialog(),
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  height: 180,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF4ECDC4).withOpacity(0.3), width: 2, style: BorderStyle.solid),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFF4ECDC4).withOpacity(0.1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 48,
                          color: Color(0xFF4ECDC4),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Add Photo',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF4ECDC4),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Tap to upload image',
                        style: TextStyle(fontSize: 14, color: Colors.grey[500]),
                      ),
                    ],
                  ),
                ),
              )
            else
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.memory(
                      _imageBytes!,
                      height: 250,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.2),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: IconButton(
                        icon: const Icon(Icons.close, color: Colors.red),
                        onPressed: () {
                          setState(() {
                            _selectedImage = null;
                            _imageBytes = null;
                          });
                        },
                      ),
                    ),
                  ),
                ],
              ),
            
            const SizedBox(height: 28),
            
            _buildSectionHeader('Chronic Conditions (Optional)', Icons.favorite, false),
            const SizedBox(height: 12),
            TextField(
              controller: _chronicDiseasesController,
              maxLines: 2,
              decoration: InputDecoration(
                hintText: 'E.g., Diabetes, Hypertension, Asthma, Thyroid issues, etc.',
                hintStyle: TextStyle(color: Colors.grey[400], fontSize: 14),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey[300]!),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey[300]!),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFF4ECDC4), width: 2),
                ),
                contentPadding: const EdgeInsets.all(16),
              ),
            ),
            const SizedBox(height: 28),
            
            _buildSectionHeader('Affected Body Parts(Optional)', Icons.accessibility_new, false),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey[300]!),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Checkbox(
                        value: _hasOtherAffectedAreas,
                        onChanged: (value) {
                          setState(() {
                            _hasOtherAffectedAreas = value ?? false;
                            if (!_hasOtherAffectedAreas) {
                              _selectedBodyParts.clear();
                            }
                          });
                        },
                        activeColor: const Color(0xFF4ECDC4),
                      ),
                      const Expanded(
                        child: Text(
                          'Same condition appears in other body parts',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                  if (_hasOtherAffectedAreas) ...[
                    const Divider(height: 24),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _bodyParts.map((part) {
                        final isSelected = _selectedBodyParts.contains(part);
                        return FilterChip(
                          label: Text(part),
                          selected: isSelected,
                          onSelected: (selected) {
                            setState(() {
                              if (selected) {
                                _selectedBodyParts.add(part);
                              } else {
                                _selectedBodyParts.remove(part);
                              }
                            });
                          },
                          selectedColor: const Color(0xFF4ECDC4).withOpacity(0.3),
                          checkmarkColor: const Color(0xFF4ECDC4),
                          backgroundColor: Colors.grey[100],
                          labelStyle: TextStyle(
                            color: isSelected ? const Color(0xFF4ECDC4) : Colors.grey[700],
                            fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 28),
            
            _buildSectionHeader('Nail or Hair Changes(Optional)', Icons.face, false),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey[300]!),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Checkbox(
                        value: _hasNailHairChanges,
                        onChanged: (value) {
                          setState(() {
                            _hasNailHairChanges = value ?? false;
                            if (!_hasNailHairChanges) {
                              _nailHairChangeDescription = null;
                            }
                          });
                        },
                        activeColor: const Color(0xFF4ECDC4),
                      ),
                      const Expanded(
                        child: Text(
                          'I have noticed changes in my nails or hair',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                  if (_hasNailHairChanges) ...[
                    const Divider(height: 24),
                    TextField(
                      onChanged: (value) {
                        _nailHairChangeDescription = value;
                      },
                      maxLines: 3,
                      decoration: InputDecoration(
                        hintText: 'Describe changes: color, texture, thickness, brittle nails, hair loss, etc.',
                        hintStyle: TextStyle(color: Colors.grey[400], fontSize: 14),
                        filled: true,
                        fillColor: Colors.grey[50],
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: Colors.grey[300]!),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: Colors.grey[300]!),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: Color(0xFF4ECDC4), width: 2),
                        ),
                        contentPadding: const EdgeInsets.all(12),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 28),
            
            _buildSectionHeader('Applied Treatments(Optional)', Icons.medical_services, false),
            const SizedBox(height: 12),
            TextField(
              controller: _appliedMedicationsController,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'List any creams, ointments, or medications applied to the affected area\n\nE.g., Hydrocortisone cream, Aloe vera gel, etc.',
                hintStyle: TextStyle(color: Colors.grey[400], fontSize: 14),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey[300]!),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey[300]!),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFF4ECDC4), width: 2),
                ),
                contentPadding: const EdgeInsets.all(16),
              ),
            ),
            
            const SizedBox(height: 32),
            
            Container(
              height: 56,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF4ECDC4), Color(0xFF44B8B3)],
                ),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF4ECDC4).withOpacity(0.4),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ElevatedButton(
                onPressed: _isAnalyzing ? null : _analyze,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  foregroundColor: Colors.white,
                  shadowColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _isAnalyzing
                    ? const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          ),
                          SizedBox(width: 16),
                          Text(
                            'Analyzing with AI...',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                        ],
                      )
                    : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.auto_awesome, size: 22),
                          SizedBox(width: 12),
                          Text(
                            'Analyze with AI',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
              ),
            ),
            
            const SizedBox(height: 20),
            
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.orange[50],
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange[200]!, width: 1),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: Colors.orange[700], size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'This is AI-powered analysis and should not replace professional medical advice. Please consult a doctor for accurate diagnosis and treatment.',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.orange[900],
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon, bool isRequired) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFF4ECDC4).withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: const Color(0xFF4ECDC4), size: 20),
        ),
        const SizedBox(width: 12),
        Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 17,
            color: Color(0xFF2D3748),
          ),
        ),
        if (isRequired) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.red[50],
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              'Required',
              style: TextStyle(
                fontSize: 11,
                color: Colors.red[700],
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ],
    );
  }

  void _showImageSourceDialog() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Choose Image Source',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 20),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildImageSourceOption(
              icon: Icons.camera_alt,
              title: 'Camera',
              subtitle: 'Take a new photo',
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.camera);
              },
            ),
            const Divider(height: 1),
            _buildImageSourceOption(
              icon: Icons.photo_library,
              title: 'Gallery',
              subtitle: 'Choose from gallery',
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImageSourceOption({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF4ECDC4).withOpacity(0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: const Color(0xFF4ECDC4)),
      ),
      title: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 13)),
      onTap: onTap,
    );
  }

  @override
  void dispose() {
    _symptomsController.dispose();
    _chronicDiseasesController.dispose();
    _appliedMedicationsController.dispose();
    super.dispose();
  }
}
