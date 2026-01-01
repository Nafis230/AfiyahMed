import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../services/database_service.dart';

class ResultScreen extends StatefulWidget {
  final Map<String, dynamic> diagnosis;

  const ResultScreen({super.key, required this.diagnosis});

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  bool _shareWithFamily = false;
  bool _shareLocation = false;
  bool _hasLocationPermission = false;
  Position? _currentPosition;
  String? _locationName;
  bool _isLoading = true;
  bool _isLoadingLocation = false;

  @override
  void initState() {
    super.initState();
    _loadShareStatus();
    _checkLocationPermission();
  }

  Future<void> _loadShareStatus() async {
    try {
      if (widget.diagnosis.containsKey('id')) {
        final response = await Supabase.instance.client
            .from('diagnoses')
            .select('share_with_family')
            .eq('id', widget.diagnosis['id'])
            .maybeSingle();
        
        if (response != null && mounted) {
          setState(() {
            _shareWithFamily = response['share_with_family'] ?? false;
            _isLoading = false;
          });
        }
      } else {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      print('Error loading share status: $e');
      setState(() => _isLoading = false);
    }
  }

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

  Future<void> _checkLocationPermission() async {
    final status = await Permission.location.status;
    setState(() => _hasLocationPermission = status.isGranted);
    
    if (status.isGranted) {
      _getCurrentLocation();
    }
  }

  Future<void> _getCurrentLocation() async {
    if (!_hasLocationPermission) return;
    
    setState(() => _isLoadingLocation = true);
    
    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      
      setState(() {
        _currentPosition = position;
        _locationName = 'Location: ${position.latitude.toStringAsFixed(4)}, ${position.longitude.toStringAsFixed(4)}';
        _isLoadingLocation = false;
      });
    } catch (e) {
      print('Error getting location: $e');
      setState(() => _isLoadingLocation = false);
    }
  }

  Future<void> _showLocationSharingDialog() async {
    if (!_hasLocationPermission) {
      final result = await Permission.location.request();
      if (result.isGranted) {
        setState(() => _hasLocationPermission = true);
        await _getCurrentLocation();
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Location permission is required to share disease location'),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return;
      }
    }

    return showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.public, color: Color(0xFF4ECDC4)),
              SizedBox(width: 12),
              Text('Share Disease Location?'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Help track disease outbreaks in your area',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 16),
                const Text('When you share your location:'),
                const SizedBox(height: 8),
                _buildBulletPoint('Your identity remains completely anonymous'),
                _buildBulletPoint('Location is rounded to ~1km for privacy'),
                _buildBulletPoint('Helps alert others about contagious diseases nearby'),
                _buildBulletPoint('Contributes to public health monitoring'),
                _buildBulletPoint('Only high/critical urgency cases are shown on map'),
                const SizedBox(height: 12),
                if (_currentPosition != null)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.blue.shade200),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.location_on, color: Colors.blue, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _locationName ?? 'Location detected',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                const Text(
                  'You can change this setting anytime.',
                  style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: Colors.grey),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                setState(() => _shareLocation = false);
                Navigator.of(context).pop();
              },
              child: const Text('Keep Private'),
            ),
            ElevatedButton(
              onPressed: () {
                setState(() => _shareLocation = true);
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Thank you for helping track disease outbreaks!'),
                    backgroundColor: Color(0xFF4ECDC4),
                    duration: Duration(seconds: 2),
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4ECDC4),
              ),
              child: const Text('Share Location'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildBulletPoint(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 8, bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('• ', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final diseases = widget.diagnosis['diseases'] as List? ?? [];
    final urgencyLevel = widget.diagnosis['urgency_level'] ?? 'unknown';
    final urgencyColor = _getUrgencyColor(urgencyLevel);
    final bool isContagious = urgencyLevel == 'high' || urgencyLevel == 'critical';

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('Diagnosis Results'),
        backgroundColor: const Color(0xFF4ECDC4),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Urgency Level Card
            Container(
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
            ),
            const SizedBox(height: 24),
            
            // Share with Family Toggle
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    const Color(0xFF4ECDC4).withOpacity(0.1),
                    const Color(0xFF5B9BD5).withOpacity(0.1),
                  ],
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _shareWithFamily 
                      ? const Color(0xFF4ECDC4) 
                      : Colors.grey.shade300,
                  width: 2,
                ),
              ),
              child: SwitchListTile(
                secondary: Icon(
                  Icons.family_restroom,
                  color: _shareWithFamily 
                      ? const Color(0xFF4ECDC4) 
                      : Colors.grey.shade600,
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
                  _shareWithFamily 
                      ? 'Your family can see this diagnosis'
                      : 'Keep this diagnosis private',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade600,
                  ),
                ),
                value: _shareWithFamily,
                activeColor: const Color(0xFF4ECDC4),
                onChanged: _isLoading ? null : (value) async {
                  setState(() => _shareWithFamily = value);
                  
                  if (widget.diagnosis.containsKey('id')) {
                    try {
                      await Supabase.instance.client
                          .from('diagnoses')
                          .update({'share_with_family': value})
                          .eq('id', widget.diagnosis['id']);
                      
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              value 
                                  ? 'Now shared with family!' 
                                  : 'Now private',
                            ),
                            backgroundColor: const Color(0xFF4ECDC4),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      }
                    } catch (e) {
                      print('Error updating share preference: $e');
                      setState(() => _shareWithFamily = !value);
                    }
                  }
                },
              ),
            ),
            const SizedBox(height: 12),
            
            // Share Location with Public section
            if (isContagious)
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.blue.shade50,
                      Colors.purple.shade50,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _shareLocation 
                        ? Colors.blue.shade400 
                        : Colors.grey.shade300,
                    width: 2,
                  ),
                ),
                child: SwitchListTile(
                  secondary: Icon(
                    Icons.public,
                    color: _shareLocation 
                        ? Colors.blue.shade600 
                        : Colors.grey.shade600,
                    size: 32,
                  ),
                  title: Row(
                    children: [
                      Text(
                        'Share Location Publicly',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                          color: Colors.grey.shade800,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.orange.shade100,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Anonymous',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Colors.orange.shade800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  subtitle: Text(
                    _shareLocation 
                        ? 'Helping track disease outbreaks (Anonymous)'
                        : 'Help alert others about contagious diseases nearby',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  value: _shareLocation,
                  activeColor: Colors.blue.shade600,
                  onChanged: _isLoading || _isLoadingLocation 
                      ? null 
                      : (value) async {
                          if (value) {
                            await _showLocationSharingDialog();
                          } else {
                            setState(() => _shareLocation = false);
                          }
                        },
                ),
              ),
            
            if (isContagious) const SizedBox(height: 12),
            
            if (_shareLocation && _currentPosition != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.green.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.check_circle, color: Colors.green.shade700, size: 20),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Location will be shared anonymously on disease map',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              ),
            
            const SizedBox(height: 24),
            
            // Diseases Section Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Possible Conditions',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                Text(
                  '${diseases.length} found',
                  style: const TextStyle(color: Colors.grey),
                ),
              ],
            ),
            const SizedBox(height: 12),
            
            // Diseases List
            ...diseases.asMap().entries.map((entry) {
              final index = entry.key;
              final disease = entry.value;
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: const Color(0xFF4ECDC4),
                          child: Text(
                            '${index + 1}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            disease['name'] ?? '',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF4ECDC4).withOpacity(0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${disease['percentage'].toStringAsFixed(0)}%',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF4ECDC4),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      disease['description'] ?? '',
                      style: TextStyle(color: Colors.grey[600]),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 24),
            
            // Recommendations Section
            const Text(
              'Recommendations',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.green.shade200),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.lightbulb_outline, color: Colors.green, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.diagnosis['recommendations'] ?? '',
                      style: const TextStyle(fontSize: 15),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            
            // AI Analysis Section
            const Text(
              'AI Analysis',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Container(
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
                widget.diagnosis['reasoning'] ?? '',
                style: const TextStyle(fontSize: 15),
              ),
            ),
            const SizedBox(height: 32),
            
            // Save & Continue Button
            SizedBox(
              height: 56,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4ECDC4),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () async {
                  if (widget.diagnosis.containsKey('id')) {
                    try {
                      // Explicitly type as Map<String, dynamic> to allow mixed types
                      final Map<String, dynamic> updateData = {
                        'share_with_family': _shareWithFamily,
                      };
                      
                      if (_shareLocation && _currentPosition != null) {
                        updateData['share_location'] = true;
                        updateData['latitude'] = _currentPosition!.latitude;
                        updateData['longitude'] = _currentPosition!.longitude;
                        updateData['location_name'] = _locationName;
                      } else {
                        updateData['share_location'] = false;
                      }
                      
                      await Supabase.instance.client
                          .from('diagnoses')
                          .update(updateData)
                          .eq('id', widget.diagnosis['id']);
                      
                      final user = Supabase.instance.client.auth.currentUser;
                      if (user != null) {
                        print('🔔 Triggering contagious disease check...');
                        await DatabaseService().checkAndNotifyContagious(
                          userId: user.id,
                          diagnosis: widget.diagnosis,
                        );
                      }
                      
                      if (mounted) {
                        String message = 'Diagnosis saved';
                        if (_shareWithFamily) message += ' and shared with family';
                        if (_shareLocation) message += ', location shared to help track outbreaks';
                        message += '!';
                        
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(message),
                            backgroundColor: const Color(0xFF4ECDC4),
                          ),
                        );
                        Navigator.of(context).popUntil((route) => route.isFirst);
                      }
                    } catch (e) {
                      print('Error saving diagnosis: $e');
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Error saving diagnosis. Please try again.'),
                            backgroundColor: Colors.red,
                          ),
                        );
                      }
                    }
                  }
                },
                child: const Text(
                  'Save & Continue',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}