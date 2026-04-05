import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'admin_ovr.dart';
import 'admin_vehicle.dart';
import 'admin_monthlyvio.dart';
import 'admin_account.dart';
import 'admin_profile.dart';
import 'admin_edit.dart';
import 'admin_ticket.dart'; // ← NEW
import 'sign_in_screen.dart';

class TmuHeadDashboard extends StatefulWidget {
  const TmuHeadDashboard({super.key});

  @override
  State<TmuHeadDashboard> createState() => _TmuHeadDashboardState();
}

class _TmuHeadDashboardState extends State<TmuHeadDashboard> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  String _firstName = '';
  String _middleName = '';
  String _lastName = '';
  String _role = '';
  String _photoUrl = '';

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _checkAccess();
  }

  Future<void> _loadProfile() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    final doc = await _firestore.collection('users').doc(uid).get();
    if (!doc.exists) return;
    final data = doc.data() as Map<String, dynamic>;

    String first = data['firstName'] ?? '';
    String middle = data['middleName'] ?? '';
    String last = data['lastName'] ?? '';

    if (first.isEmpty && data['fullName'] != null) {
      final parts = data['fullName'].toString().trim().split(RegExp(r'\s+'));
      first = parts.isNotEmpty ? parts[0] : '';
      last = parts.length >= 2 ? parts.last : '';
      middle =
          parts.length >= 3 ? parts.sublist(1, parts.length - 1).join(' ') : '';
    }

    if (mounted) {
      setState(() {
        _firstName = first;
        _middleName = middle;
        _lastName = last;
        _role = data['role'] ?? '';
        _photoUrl = data['photoUrl'] ?? _auth.currentUser?.photoURL ?? '';
      });
    }
  }

  Future<void> _checkAccess() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    final doc = await _firestore.collection('users').doc(uid).get();
    if (!doc.exists) {
      await _auth.signOut();
      _goSignIn();
      return;
    }
    final data = doc.data() as Map<String, dynamic>;
    if (!data.containsKey('isActive')) {
      await _firestore.collection('users').doc(uid).update({'isActive': true});
    }
    if ((data['isActive'] ?? true) == false) {
      await _auth.signOut();
      _goSignIn();
    }
  }

  void _goSignIn() => Navigator.pushReplacement(
    context,
    MaterialPageRoute(builder: (_) => const SignInScreen()),
  );

  Future<void> _signOut() async {
    await _auth.signOut();
    _goSignIn();
  }

  String get _displayName {
    final mi =
        _middleName.isNotEmpty ? ' ${_middleName[0].toUpperCase()}.' : '';
    return '$_firstName$mi $_lastName'.trim();
  }

  void _showProfileMenu() {
    final user = _auth.currentUser;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder:
          (_) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Handle
                Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 4),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),

                // Profile header
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                  child: Row(
                    children: [
                      Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.blue.shade900,
                            width: 2.5,
                          ),
                        ),
                        child: ClipOval(child: _buildAvatarWidget(60)),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _displayName.isNotEmpty
                                  ? _displayName
                                  : 'Administrator',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              user?.email ?? '',
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 12.5,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            if (_role.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.blue.shade50,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: Colors.blue.shade200,
                                  ),
                                ),
                                child: Text(
                                  _role.toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.blue.shade800,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const Divider(height: 1),

                // Profile
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.manage_accounts,
                      color: Colors.blue.shade900,
                      size: 20,
                    ),
                  ),
                  title: const Text(
                    'Profile',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Update name, photo, email & password',
                    style: TextStyle(fontSize: 12),
                  ),
                  trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                  onTap: () async {
                    Navigator.pop(context);
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const AdminProfile()),
                    );
                    _loadProfile();
                  },
                ),

                // Account
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.indigo.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.admin_panel_settings_outlined,
                      color: Colors.indigo.shade700,
                      size: 20,
                    ),
                  ),
                  title: const Text(
                    'Account',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const AdminAccountScreen(),
                      ),
                    );
                  },
                ),

                // ── Ticket Management (NEW) ──────────────────────────────
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.teal.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.confirmation_number_outlined,
                      color: Colors.teal.shade700,
                      size: 20,
                    ),
                  ),
                  title: const Text(
                    'Ticket Management',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Assign ticket numbers per enforcer',
                    style: TextStyle(fontSize: 12),
                  ),
                  trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const AdminTicketScreen(),
                      ),
                    );
                  },
                ),

                // Edit Vehicle
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.directions_car_outlined,
                      color: Colors.green.shade700,
                      size: 20,
                    ),
                  ),
                  title: const Text(
                    'Edit Vehicle Infos',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const AdminEditVehicle(),
                      ),
                    );
                  },
                ),

                // Sign out
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.logout,
                      color: Colors.red.shade600,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    'Sign Out',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Colors.red.shade600,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    _confirmSignOut();
                  },
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
    );
  }

  Widget _buildAvatarWidget(double size) {
    if (_photoUrl.isNotEmpty) {
      return Image.network(
        _photoUrl,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _letterAvatar(size),
      );
    }
    return _letterAvatar(size);
  }

  Widget _letterAvatar(double size) {
    final letter =
        _firstName.isNotEmpty
            ? _firstName[0].toUpperCase()
            : (_auth.currentUser?.email?.isNotEmpty == true
                ? _auth.currentUser!.email![0].toUpperCase()
                : 'A');
    return Container(
      width: size,
      height: size,
      color: Colors.blue.shade100,
      child: Center(
        child: Text(
          letter,
          style: TextStyle(
            fontSize: size * 0.4,
            color: Colors.blue.shade900,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  void _confirmSignOut() {
    showDialog(
      context: context,
      builder:
          (_) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            title: const Text('Sign Out'),
            content: const Text('Are you sure you want to sign out?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                onPressed: () {
                  Navigator.pop(context);
                  _signOut();
                },
                child: const Text(
                  'Sign Out',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Colors.blue.shade900;

    return WillPopScope(
      onWillPop: () async => false,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          centerTitle: true,
          title: const Text(
            'TMU Head Dashboard',
            style: TextStyle(color: Colors.white),
          ),
          backgroundColor: primaryColor,
          actions: [
            GestureDetector(
              onTap: _showProfileMenu,
              child: Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Center(
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: ClipOval(child: _buildAvatarWidget(38)),
                  ),
                ),
              ),
            ),
          ],
        ),

        body: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [primaryColor, Colors.blue.shade300],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: Column(
            children: [
              const SizedBox(height: 20),

              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.apartment, size: 90, color: Colors.white),
                    const SizedBox(height: 10),
                    Text(
                      _displayName.isNotEmpty
                          ? 'Welcome, $_displayName'
                          : 'Welcome!',
                      style: const TextStyle(fontSize: 18, color: Colors.white),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 40),

              _button(
                'List of Violations',
                Icons.gavel,
                Colors.orange,
                () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AdminOvrPage()),
                ),
              ),
              const SizedBox(height: 15),

              _button(
                'List of For Hire Vehicle',
                Icons.directions_car,
                Colors.green,
                () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AdminVehiclePage()),
                ),
              ),
              const SizedBox(height: 15),

              _button(
                'Data Analytics',
                Icons.calendar_month,
                Colors.purple,
                () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const AdminMonthlyViolations(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _button(String label, IconData icon, Color color, VoidCallback onTap) {
    return Material(
      elevation: 5,
      color: color,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 60,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Icon(icon, color: Colors.white),
              const SizedBox(width: 15),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const Icon(Icons.arrow_forward_ios, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}
