import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FamilyMembersScreen extends StatefulWidget {
  final VoidCallback onUpdate;
  
  const FamilyMembersScreen({super.key, required this.onUpdate});

  @override
  State<FamilyMembersScreen> createState() => _FamilyMembersScreenState();
}

class _FamilyMembersScreenState extends State<FamilyMembersScreen> {
  List<Map<String, dynamic>> _familyMembers = [];
  List<Map<String, dynamic>> _pendingInvitations = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    await Future.wait([
      _loadFamilyMembers(),
      _loadInvitations(),
    ]);
  }

  Future<void> _loadFamilyMembers() async {
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      
      if (userId == null) return;

      // Query family_members where I am the user_id (outgoing)
      final membersIAddedResponse = await Supabase.instance.client
          .from('family_members')
          .select('id, user_id, member_user_id, family_email, relationship')
          .eq('user_id', userId);
      
      // Query family_members where I am the member_user_id (incoming)
      final membersWhoAddedMeResponse = await Supabase.instance.client
          .from('family_members')
          .select('id, user_id, member_user_id, family_email, relationship')
          .eq('member_user_id', userId);
      
      Map<String, Map<String, dynamic>> uniqueMembers = {};
      
      // Process outgoing connections
      for (var member in membersIAddedResponse) {
        member['direction'] = 'outgoing';
        member['actual_member_id'] = member['member_user_id'];
        
        if (member['member_user_id'] != null) {
          try {
            var profile = await Supabase.instance.client
                .from('user_profiles')
                .select('full_name, email')
                .eq('id', member['member_user_id'])
                .maybeSingle();
            
            if (profile != null && profile['full_name'] != null) {
              member['display_name'] = profile['full_name'];
              member['display_email'] = profile['email'] ?? member['family_email'];
            } else {
              String familyEmail = member['family_email'] ?? '';
              member['display_name'] = familyEmail.isNotEmpty ? familyEmail.split('@')[0] : 'Unknown User';
              member['display_email'] = familyEmail.isNotEmpty ? familyEmail : 'No email';
            }
          } catch (e) {
            String familyEmail = member['family_email'] ?? '';
            member['display_name'] = familyEmail.isNotEmpty ? familyEmail.split('@')[0] : 'Unknown User';
            member['display_email'] = familyEmail.isNotEmpty ? familyEmail : 'No email';
          }
        } else {
          member['display_name'] = member['family_email'] ?? 'Unknown User';
          member['display_email'] = member['family_email'] ?? 'No email';
        }
        
        // Use member_user_id as unique key to prevent duplicates
        uniqueMembers[member['member_user_id']] = member;
      }
      
      // Process incoming connections
      for (var member in membersWhoAddedMeResponse) {
        member['direction'] = 'incoming';
        member['actual_member_id'] = member['user_id'];
        
        // Skip if this connection already exists (added by other direction)
        if (uniqueMembers.containsKey(member['user_id'])) {
          continue;
        }
        
        if (member['user_id'] != null) {
          try {
            var profile = await Supabase.instance.client
                .from('user_profiles')
                .select('full_name, email')
                .eq('id', member['user_id'])
                .maybeSingle();
            
            if (profile != null && profile['full_name'] != null) {
              member['display_name'] = profile['full_name'];
              member['display_email'] = profile['email'] ?? member['family_email'];
            } else {
              String familyEmail = member['family_email'] ?? '';
              member['display_name'] = familyEmail.isNotEmpty ? familyEmail.split('@')[0] : 'Unknown User';
              member['display_email'] = familyEmail.isNotEmpty ? familyEmail : 'No email';
            }
          } catch (e) {
            String familyEmail = member['family_email'] ?? '';
            member['display_name'] = familyEmail.isNotEmpty ? familyEmail.split('@')[0] : 'Unknown User';
            member['display_email'] = familyEmail.isNotEmpty ? familyEmail : 'No email';
          }
        } else {
          member['display_name'] = member['family_email'] ?? 'Unknown User';
          member['display_email'] = member['family_email'] ?? 'No email';
        }
        
        // Use user_id as unique key to prevent duplicates
        uniqueMembers[member['user_id']] = member;
      }
      
      List<Map<String, dynamic>> allMembers = uniqueMembers.values.toList();

      setState(() {
        _familyMembers = allMembers;
        _isLoading = false;
      });
    } catch (e) {
      print('Error loading family members: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadInvitations() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;

      final response = await Supabase.instance.client
          .from('family_invitations')
          .select('*')
          .eq('receiver_email', user.email!)
          .eq('status', 'pending');

      if (mounted) {
        setState(() {
          _pendingInvitations = List<Map<String, dynamic>>.from(response);
        });
      }
    } catch (e) {
      print('Error loading invitations: $e');
    }
  }

  Future<bool> _checkIfAlreadyFamilyMember(String email) async {
    try {
      final currentUser = Supabase.instance.client.auth.currentUser!;
      
      // Get the user ID for the email
      final userProfile = await Supabase.instance.client
          .from('user_profiles')
          .select('id')
          .eq('email', email)
          .maybeSingle();
      
      if (userProfile == null) {
        return false; // User doesn't exist, not a family member
      }
      
      final memberId = userProfile['id'];
      
      final existing = await Supabase.instance.client
          .from('family_members')
          .select('id')
          .or('and(user_id.eq.$currentUser.id,member_user_id.eq.$memberId),and(user_id.eq.$memberId,member_user_id.eq.$currentUser.id)')
          .maybeSingle();
      
      return existing != null;
    } catch (e) {
      print('Error checking family member: $e');
      return false;
    }
  }

  Future<bool> _checkIfInvitationExists(String email) async {
    try {
      final currentUser = Supabase.instance.client.auth.currentUser!;
      
      final existing = await Supabase.instance.client
          .from('family_invitations')
          .select('id')
          .eq('sender_id', currentUser.id)
          .eq('receiver_email', email)
          .eq('status', 'pending')
          .maybeSingle();
      
      return existing != null;
    } catch (e) {
      print('Error checking invitation: $e');
      return false;
    }
  }

  void _showAddMemberDialog() {
    final emailController = TextEditingController();
    String relationship = 'Parent';

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Family Member'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: emailController,
              decoration: const InputDecoration(
                labelText: 'Email Address',
                prefixIcon: Icon(Icons.email),
              ),
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: relationship,
              decoration: const InputDecoration(
                labelText: 'Relationship',
                prefixIcon: Icon(Icons.people),
              ),
              items: ['Parent', 'Child', 'Sibling', 'Spouse', 'Other']
                  .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                  .toList(),
              onChanged: (value) => relationship = value!,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final email = emailController.text.trim().toLowerCase();
              if (email.isEmpty) return;

              final currentUser = Supabase.instance.client.auth.currentUser!;
              if (email == currentUser.email?.toLowerCase()) {
                if (mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('You cannot add yourself as a family member'),
                      backgroundColor: Colors.orange,
                    ),
                  );
                }
                return;
              }

              final isAlreadyMember = await _checkIfAlreadyFamilyMember(email);
              if (isAlreadyMember) {
                if (mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('This person is already in your family list'),
                      backgroundColor: Colors.orange,
                    ),
                  );
                }
                return;
              }

              final invitationExists = await _checkIfInvitationExists(email);
              if (invitationExists) {
                if (mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Invitation already sent to this person'),
                      backgroundColor: Colors.orange,
                    ),
                  );
                }
                return;
              }

              try {
                final profile = await Supabase.instance.client
                    .from('user_profiles')
                    .select('full_name')
                    .eq('id', currentUser.id)
                    .maybeSingle();

                await Supabase.instance.client.from('family_invitations').insert({
                  'sender_id': currentUser.id,
                  'sender_name': profile?['full_name'] ?? 'Unknown User',
                  'sender_email': currentUser.email,
                  'receiver_email': email,
                  'relationship': relationship,
                  'status': 'pending',
                });

                if (mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Invitation sent successfully!'),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              } catch (e) {
                if (mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(e.toString().contains('unique_pending_invitation')
                          ? 'Invitation already sent to this person'
                          : 'Failed to send invitation'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4ECDC4)),
            child: const Text('Send Invitation'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleInvitation(Map<String, dynamic> invitation, bool accept) async {
    try {
      final user = Supabase.instance.client.auth.currentUser!;

      if (accept) {
        final senderId = invitation['sender_id'];
        final senderEmail = invitation['sender_email'];
        
        if (senderId == null) {
          throw Exception('Sender ID is missing');
        }
        
        if (senderEmail == null || senderEmail.isEmpty) {
          throw Exception('Sender email is missing');
        }
        
        final currentUserProfile = await Supabase.instance.client
            .from('user_profiles')
            .select('full_name, email')
            .eq('id', user.id)
            .maybeSingle();
        
        final receiverEmail = currentUserProfile?['email'] ?? user.email;
        
        final result = await Supabase.instance.client.rpc('accept_family_invitation', params: {
          'sender_user_id': senderId,
          'receiver_user_id': user.id,
          'sender_email_param': senderEmail,
          'receiver_email_param': receiverEmail,
          'relationship_param': invitation['relationship'],
        });
        
        print('✅ Family invitation result: $result');
        
        // Send notification to sender
        try {
          await Supabase.instance.client.rpc('create_notification', params: {
            'p_user_id': senderId,
            'p_message': '${currentUserProfile?['full_name'] ?? user.email} accepted your family member invitation',
            'p_diagnosis_id': null,
          });
        } catch (e) {
          print('Failed to send notification: $e');
        }
        
        final alreadyExists = result is Map && result['already_exists'] == true;
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(alreadyExists 
                  ? 'Already connected with this family member' 
                  : 'Invitation accepted!'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        await Supabase.instance.client
            .from('family_invitations')
            .update({'status': 'rejected'})
            .eq('id', invitation['id']);
            
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Invitation rejected'),
              backgroundColor: Colors.orange,
            ),
          );
        }
      }

      _loadData();
      widget.onUpdate();

    } catch (e) {
      print('Error handling invitation: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _removeFamilyMember(Map<String, dynamic> member) async {
    try {
      final currentUser = Supabase.instance.client.auth.currentUser;
      if (currentUser == null) return;
      
      final isOutgoing = member['direction'] == 'outgoing';
      
      if (isOutgoing) {
        await Supabase.instance.client
            .from('family_members')
            .delete()
            .eq('user_id', currentUser.id)
            .eq('member_user_id', member['member_user_id']);
        
        await Supabase.instance.client
            .from('family_members')
            .delete()
            .eq('user_id', member['member_user_id'])
            .eq('member_user_id', currentUser.id);
      } else {
        await Supabase.instance.client
            .from('family_members')
            .delete()
            .eq('user_id', member['user_id'])
            .eq('member_user_id', currentUser.id);
        
        await Supabase.instance.client
            .from('family_members')
            .delete()
            .eq('user_id', currentUser.id)
            .eq('member_user_id', member['user_id']);
      }

      _loadData();
      widget.onUpdate();
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Family member removed'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to remove member: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('Family Members'),
        backgroundColor: const Color(0xFF4ECDC4),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Info Banner
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFF4ECDC4).withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF4ECDC4).withOpacity(0.3)),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.info_outline, color: Color(0xFF4ECDC4)),
                            SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Add family members to receive notifications about contagious conditions',
                                style: TextStyle(fontSize: 14),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Pending Invitations
                      if (_pendingInvitations.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        Text(
                          'Pending Invitations (${_pendingInvitations.length})',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        ..._pendingInvitations.map((invitation) => Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.blue.shade200),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.all(12),
                            leading: const CircleAvatar(
                              backgroundColor: Colors.blue,
                              child: Icon(Icons.person_add, color: Colors.white),
                            ),
                            title: Text(
                              invitation['sender_name'] ?? 'Unknown',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text('Wants to add you as ${invitation['relationship']}'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.check_circle, color: Colors.green),
                                  onPressed: () => _handleInvitation(invitation, true),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.cancel, color: Colors.red),
                                  onPressed: () => _handleInvitation(invitation, false),
                                ),
                              ],
                            ),
                          ),
                        )),
                      ],

                      // Family Members List
                      const SizedBox(height: 24),
                      Text(
                        'Family Members (${_familyMembers.length})',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      
                      if (_familyMembers.isEmpty)
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.all(48),
                            child: Column(
                              children: [
                                Icon(Icons.family_restroom, size: 80, color: Colors.grey[400]),
                                const SizedBox(height: 16),
                                Text(
                                  'No family members yet',
                                  style: TextStyle(fontSize: 18, color: Colors.grey[600]),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Tap the button below to invite',
                                  style: TextStyle(color: Colors.grey[500]),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        ..._familyMembers.map((member) {
                          final displayName = member['display_name'] ?? 'Unknown';
                          final displayEmail = member['display_email'] ?? '';
                          final relationship = member['relationship'] ?? 'Family';
                          final isOutgoing = member['direction'] == 'outgoing';
                          
                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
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
                            child: ListTile(
                              contentPadding: const EdgeInsets.all(12),
                              leading: CircleAvatar(
                                backgroundColor: const Color(0xFF4ECDC4),
                                child: Text(
                                  displayName[0].toUpperCase(),
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                ),
                              ),
                              title: Text(
                                displayName,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (displayEmail.isNotEmpty)
                                    Text(
                                      displayEmail,
                                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                                    ),
                                  Text(relationship),
                                  if (!isOutgoing)
                                    const Text(
                                      'Added you to their family',
                                      style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: Colors.grey),
                                    ),
                                ],
                              ),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline, color: Colors.red),
                                onPressed: () async {
                                  final confirm = await showDialog<bool>(
                                    context: context,
                                    builder: (context) => AlertDialog(
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      title: const Text('Remove Family Member?'),
                                      content: const Text('Are you sure you want to remove this family member? Both of you will stop seeing each other in family lists.'),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(context, false),
                                          child: const Text('Cancel'),
                                        ),
                                        ElevatedButton(
                                          onPressed: () => Navigator.pop(context, true),
                                          style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                                          child: const Text('Remove'),
                                        ),
                                      ],
                                    ),
                                  );

                                  if (confirm == true) {
                                    await _removeFamilyMember(member);
                                  }
                                },
                              ),
                            ),
                          );
                        }),
                      
                      const SizedBox(height: 80),
                    ],
                  ),
                ),
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddMemberDialog,
        backgroundColor: const Color(0xFF4ECDC4),
        icon: const Icon(Icons.person_add),
        label: const Text('Invite Member'),
      ),
    );
  }
}
