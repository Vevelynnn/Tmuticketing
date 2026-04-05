import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'encoder_avh.dart';
import 'encoder_vfhv.dart';
import 'encoder_vd.dart';
import 'encoder_profile.dart';

class EncoderDashboard extends StatefulWidget {
  const EncoderDashboard({super.key});

  @override
  _EncoderDashboardState createState() => _EncoderDashboardState();
}

class _EncoderDashboardState extends State<EncoderDashboard> {
  final _auth = FirebaseAuth.instance;
  final _firestore = FirebaseFirestore.instance;

  String _firstName = '';
  String _middleName = '';
  String _lastName = '';
  String _email = '';
  String _photoUrl = '';

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;
      final doc = await _firestore.collection('users').doc(user.uid).get();
      final data = doc.data() ?? {};

      String first = data['firstName'] ?? '';
      String middle = data['middleName'] ?? '';
      String last = data['lastName'] ?? '';

      // Fallback for legacy fullName field
      if (first.isEmpty && data['fullName'] != null) {
        final parts = data['fullName'].toString().trim().split(RegExp(r'\s+'));
        first = parts.isNotEmpty ? parts[0] : '';
        last = parts.length >= 2 ? parts.last : '';
        middle =
            parts.length >= 3
                ? parts.sublist(1, parts.length - 1).join(' ')
                : '';
      }

      if (mounted) {
        setState(() {
          _firstName = first;
          _middleName = middle;
          _lastName = last;
          _email = user.email ?? data['email'] ?? '';
          _photoUrl = data['photoUrl'] ?? user.photoURL ?? '';
        });
      }
    } catch (_) {}
  }

  Future<void> _signOut() async {
    await _auth.signOut();
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  // ── Display name with middle initial ─────────────────
  String get _displayName {
    final mi =
        _middleName.isNotEmpty ? ' ${_middleName[0].toUpperCase()}.' : '';
    return '$_firstName$mi $_lastName'.trim();
  }

  // ── Profile bottom sheet ──────────────────────────────
  void _showProfileMenu() {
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

                // Avatar + name + email
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                  child: Row(
                    children: [
                      // Photo or letter avatar
                      Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.deepOrange.shade700,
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
                                  : 'Encoder',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _email,
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 12.5,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const Divider(height: 1),

                // Edit Profile
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.deepOrange.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.manage_accounts,
                      color: Colors.deepOrange.shade700,
                      size: 20,
                    ),
                  ),
                  title: const Text(
                    'Edit Profile',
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
                      MaterialPageRoute(builder: (_) => const EncoderProfile()),
                    );
                    _loadProfile(); // Refresh after returning
                  },
                ),

                // Sign Out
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
            : _email.isNotEmpty
            ? _email[0].toUpperCase()
            : '?';
    return Container(
      width: size,
      height: size,
      color: Colors.deepOrange.shade100,
      child: Center(
        child: Text(
          letter,
          style: TextStyle(
            fontSize: size * 0.4,
            color: Colors.deepOrange.shade700,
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

  Future<bool> _onWillPop() async => false;

  // ═══════════════════════════════════════════════════════
  //  BUILD
  // ═══════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: _onWillPop,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text(
            'Encoder Dashboard',
            style: TextStyle(color: Colors.white),
          ),
          backgroundColor: Colors.deepOrange.shade700,
          centerTitle: true,
          actions: [
            // Profile button in AppBar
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
                    child: ClipOval(
                      child:
                          _photoUrl.isNotEmpty
                              ? Image.network(
                                _photoUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => _letterAvatar(38),
                              )
                              : _letterAvatar(38),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 40),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(
                    'assets/image/tmu_logo.png',
                    height: 120,
                    fit: BoxFit.contain,
                  ),
                  const SizedBox(height: 16),
                  if (_displayName.isNotEmpty)
                    Text(
                      'Welcome, $_displayName!',
                      style: TextStyle(
                        fontSize: 16,
                        color: Colors.grey.shade700,
                        fontWeight: FontWeight.w500,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  const SizedBox(height: 34),
                  _dashBtn(
                    'Add Record',
                    Icons.add_circle_outline,
                    () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => AhvFormPage()),
                    ),
                  ),
                  const SizedBox(height: 20),
                  _dashBtn(
                    'View Records',
                    Icons.list_alt_rounded,
                    () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const EncoderVfhvPage(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  _dashBtn(
                    'View Data',
                    Icons.bar_chart_rounded,
                    () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const EncoderVdScreen(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dashBtn(String label, IconData icon, VoidCallback onPressed) =>
      SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: onPressed,
          icon: Icon(icon, color: Colors.white, size: 20),
          label: Text(
            label,
            style: const TextStyle(fontSize: 17, color: Colors.white),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.deepOrange.shade700,
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      );
}
