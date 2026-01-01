import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class DiseaseMapTab extends StatefulWidget {
  const DiseaseMapTab({super.key});

  @override
  State<DiseaseMapTab> createState() => _DiseaseMapTabState();
}

class _DiseaseMapTabState extends State<DiseaseMapTab> {
  LatLng _currentLocation = const LatLng(23.8103, 90.4125);
  bool _isLoading = true;
  bool _hasLocationPermission = false;
  bool _shareLocationConsent = false;
  List<Map<String, dynamic>> _diseaseHotspots = [];
  final MapController _mapController = MapController();

  @override
  void initState() {
    super.initState();
    _initializeMap();
  }

  Future<void> _initializeMap() async {
    await _checkLocationPermission();
    await _loadUserLocationPreference();
    await _getCurrentLocation();
    await _loadDiseaseHotspots();
    setState(() => _isLoading = false);
  }

  Future<void> _checkLocationPermission() async {
    final status = await Permission.location.status;
    
    if (status.isGranted) {
      setState(() => _hasLocationPermission = true);
      return;
    }

    if (status.isDenied || status.isPermanentlyDenied) {
      final result = await Permission.location.request();
      setState(() => _hasLocationPermission = result.isGranted);
    }
  }

  Future<void> _getCurrentLocation() async {
    if (!_hasLocationPermission) return;

    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      
      setState(() {
        _currentLocation = LatLng(position.latitude, position.longitude);
      });
      
      _mapController.move(_currentLocation, 13.0);
    } catch (e) {
      print('Error getting location: $e');
    }
  }

  Future<void> _loadUserLocationPreference() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;

      final profile = await Supabase.instance.client
          .from('user_profiles')
          .select('share_location')
          .eq('id', user.id)
          .maybeSingle();

      if (profile != null) {
        setState(() {
          _shareLocationConsent = profile['share_location'] ?? false;
        });
      }
    } catch (e) {
      print('Error loading location preference: $e');
    }
  }

  Future<void> _loadDiseaseHotspots() async {
    try {
      print('🗺️ Loading disease hotspots from public data...');
      
      final hotspots = await Supabase.instance.client
          .from('diagnoses')
          .select('diseases, latitude, longitude, contagion_level, created_at, share_location')
          .eq('share_location', true)
          .gte('created_at', DateTime.now().subtract(const Duration(days: 30)).toIso8601String())
          .not('latitude', 'is', null)
          .not('longitude', 'is', null)
          .inFilter('contagion_level', ['high', 'critical']);

      print('📊 Found ${hotspots.length} shared disease locations');

      final Map<String, Map<String, dynamic>> grouped = {};
      
      for (var diagnosis in hotspots) {
        final lat = (diagnosis['latitude'] as num).toDouble();
        final lng = (diagnosis['longitude'] as num).toDouble();
        final roundedLat = (lat * 100).round() / 100;
        final roundedLng = (lng * 100).round() / 100;
        final key = '$roundedLat,$roundedLng';

        if (!grouped.containsKey(key)) {
          grouped[key] = {
            'latitude': roundedLat,
            'longitude': roundedLng,
            'cases': 0,
            'diseases': <String>{},
            'contagion_level': diagnosis['contagion_level'],
          };
        }

        grouped[key]!['cases'] = (grouped[key]!['cases'] as int) + 1;
        
        final diseases = diagnosis['diseases'] as List;
        if (diseases.isNotEmpty) {
          grouped[key]!['diseases'].add(diseases[0]['name']);
        }
        
        // Update to highest contagion in cluster
        if (diagnosis['contagion_level'] == 'critical') {
          grouped[key]!['contagion_level'] = 'critical';
        }
      }

      setState(() {
        _diseaseHotspots = grouped.values.map((spot) {
          return {
            'latitude': spot['latitude'],
            'longitude': spot['longitude'],
            'cases': spot['cases'],
            'diseases': (spot['diseases'] as Set<String>).join(', '),
            'contagion_level': spot['contagion_level'],
          };
        }).toList();
      });
      
      print('✅ Loaded ${_diseaseHotspots.length} disease hotspots');
    } catch (e) {
      print('❌ Error loading disease hotspots: $e');
    }
  }

  Future<void> _showLocationConsentDialog() async {
    return showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Share Disease Location Data?'),
          content: const SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Help track disease outbreaks in your area',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 12),
                Text('When you share your location:'),
                SizedBox(height: 8),
                Text('• Your identity remains anonymous'),
                Text('• Location is rounded to ~1km precision'),
                Text('• Only contagious diseases are tracked'),
                Text('• Helps alert others in your area'),
                Text('• Contributes to public health data'),
                SizedBox(height: 12),
                Text(
                  'You can change this setting anytime in your profile.',
                  style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Not Now'),
            ),
            ElevatedButton(
              onPressed: () async {
                final user = Supabase.instance.client.auth.currentUser;
                if (user != null) {
                  await Supabase.instance.client
                      .from('user_profiles')
                      .update({'share_location': true})
                      .eq('id', user.id);
                  
                  setState(() => _shareLocationConsent = true);
                  
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Thank you for helping track disease outbreaks!'),
                        backgroundColor: Color(0xFF4ECDC4),
                      ),
                    );
                  }
                }
                Navigator.of(context).pop();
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

  Color _getMarkerColor(String contagion) {
    // Critical contagion = dark red (public health emergency)
    // High/Moderate contagion = bright red (significant spread risk)
    return contagion == 'critical' ? Colors.red.shade900 : Colors.red;
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Disease Map'),
        backgroundColor: const Color(0xFF4ECDC4),
        actions: [
          IconButton(
            icon: Icon(
              _shareLocationConsent ? Icons.location_on : Icons.location_off,
              color: _shareLocationConsent ? Colors.green : Colors.grey,
            ),
            onPressed: _showLocationConsentDialog,
            tooltip: _shareLocationConsent 
                ? 'Sharing location data' 
                : 'Enable location sharing',
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(() => _isLoading = true);
              _loadDiseaseHotspots().then((_) {
                setState(() => _isLoading = false);
              });
            },
            tooltip: 'Refresh data',
          ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _currentLocation,
              initialZoom: 13.0,
              maxZoom: 18.0,
              minZoom: 5.0,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.afiyahmed.app',
              ),
              
              MarkerLayer(
                markers: _diseaseHotspots.map((hotspot) {
                  final markerColor = _getMarkerColor(hotspot['contagion_level'] ?? 'high');
                  
                  return Marker(
                    point: LatLng(
                      hotspot['latitude'] as double,
                      hotspot['longitude'] as double,
                    ),
                    width: 60,
                    height: 60,
                    child: GestureDetector(
                      onTap: () {
                        showDialog(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: Row(
                              children: [
                                Icon(Icons.warning, color: markerColor),
                                const SizedBox(width: 8),
                                const Text('Disease Hotspot'),
                              ],
                            ),
                            content: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: markerColor.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: markerColor.withOpacity(0.3)),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(Icons.people, color: markerColor, size: 20),
                                      const SizedBox(width: 8),
                                      Text(
                                        '${hotspot['cases']} cases reported',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          color: markerColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  'Diseases:',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 4),
                                Text(hotspot['diseases']),
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.blue.shade50,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(Icons.info_outline, size: 16, color: Colors.blue.shade700),
                                      const SizedBox(width: 8),
                                      const Expanded(
                                        child: Text(
                                          'Data from last 30 days. All information is anonymous.',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontStyle: FontStyle.italic,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.of(context).pop(),
                                child: const Text('Close'),
                              ),
                            ],
                          ),
                        );
                      },
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              color: markerColor.withOpacity(0.2),
                              shape: BoxShape.circle,
                            ),
                          ),
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: markerColor,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                '${hotspot['cases']}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
              
              if (_hasLocationPermission)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _currentLocation,
                      width: 40,
                      height: 40,
                      child: const Icon(
                        Icons.my_location,
                        color: Color(0xFF4ECDC4),
                        size: 40,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          
          Positioned(
            bottom: 20,
            right: 20,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.15),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.info_outline, size: 16, color: Color(0xFF4ECDC4)),
                      const SizedBox(width: 6),
                      const Text(
                        'Map',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Container(
                        width: 18,
                        height: 18,
                        decoration: const BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text('High Risk', style: TextStyle(fontSize: 12)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: Colors.red.shade900,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text('Critical', style: TextStyle(fontSize: 12)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(
                        Icons.my_location,
                        color: Color(0xFF4ECDC4),
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      const Text('You', style: TextStyle(fontSize: 12)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          
          if (!_shareLocationConsent)
            Positioned(
              top: 20,
              left: 20,
              right: 20,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info, color: Colors.white),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Enable location sharing to help track disease outbreaks',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                    TextButton(
                      onPressed: _showLocationConsentDialog,
                      child: const Text(
                        'Enable',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          
          Positioned(
            top: 20,
            right: 20,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF4ECDC4),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.15),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.location_on, color: Colors.white, size: 16),
                  const SizedBox(width: 6),
                  Text(
                    '${_diseaseHotspots.length} hotspots',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
