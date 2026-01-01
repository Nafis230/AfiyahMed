import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../services/database_service.dart';
import 'tabs/home_tab.dart';
import 'tabs/history_tab.dart';
import 'tabs/profile_tab.dart';
import 'tabs/disease_map_tab.dart';

class SimpleHomeScreen extends StatefulWidget {
  const SimpleHomeScreen({super.key});

  @override
  State<SimpleHomeScreen> createState() => _SimpleHomeScreenState();
}

class _SimpleHomeScreenState extends State<SimpleHomeScreen> {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _checkForContagiousDiseases();
  }

  Future<void> _checkForContagiousDiseases() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;

      final familyMembers = await DatabaseService().getFamilyMembers(user.id);
      
      for (var member in familyMembers) {
        if (member['member_user_id'] != null) {
          final recentDiagnoses = await DatabaseService().getRecentDiagnoses(
            member['member_user_id'],
            days: 30,
          );
          
          for (var diagnosis in recentDiagnoses) {
            if (diagnosis['urgency_level'] == 'high' || 
                diagnosis['urgency_level'] == 'critical') {
              
              final diseases = diagnosis['diseases'] as List;
              final diseaseName = diseases.isNotEmpty ? diseases[0]['name'] : 'condition';
              
              // Check if notification already exists for this diagnosis (read or unread)
              final existingNotif = await Supabase.instance.client
                  .from('notifications')
                  .select('id')
                  .eq('user_id', user.id)
                  .eq('diagnosis_id', diagnosis['id'])
                  .maybeSingle();
              
              if (existingNotif == null) {
                print('📢 Creating new contagious alert notification for diagnosis: ${diagnosis['id']}');
                await DatabaseService().createNotification(
                  userId: user.id,
                  message: 'ALERT: Family member (${member['relationship']}) has been diagnosed with $diseaseName. Please maintain distance and seek medical attention.',
                  type: 'contagious_alert',
                  diagnosisId: diagnosis['id'],
                );
              } else {
                print('ℹ️ Notification already exists for diagnosis: ${diagnosis['id']}');
              }
            }
          }
        }
      }
    } catch (e) {
      print('Error checking contagious diseases: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          HomeTab(onNotificationChange: () {}),
          const HistoryTab(),
          const DiseaseMapTab(),
          const ProfileTab(),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (index) {
          setState(() => _selectedIndex = index);
        },
        selectedItemColor: const Color(0xFF4ECDC4),
        unselectedItemColor: Colors.grey,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.history),
            label: 'History',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.map),
            label: 'Disease Map',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
