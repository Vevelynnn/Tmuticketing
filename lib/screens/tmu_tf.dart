import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'tmu_tfovr.dart';
import 'tmu_tfovrlist.dart';
import 'tmu_tfanalytics.dart';
import 'tmu_tfprofile.dart';

class TMUTFDashboard extends StatefulWidget {
  const TMUTFDashboard({super.key});

  @override
  _TMUTFDashboardState createState() => _TMUTFDashboardState();
}

class _TMUTFDashboardState extends State<TMUTFDashboard> {
  final _auth = FirebaseAuth.instance;
  final _firestore = FirebaseFirestore.instance;

  String _firstName = '';
  String _middleName = '';
  String _lastName = '';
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
      if (mounted) {
        setState(() {
          _firstName = data['firstName'] ?? '';
          _middleName = data['middleName'] ?? '';
          _lastName = data['lastName'] ?? '';
          _photoUrl = data['photoUrl'] ?? user.photoURL ?? '';
        });
      }
    } catch (_) {}
  }

  Future<void> _signOut() async {
    await _auth.signOut();
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  void _navigateTo(Widget dest) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => dest));
  }

  // ── Full display name with middle initial ─────────────
  String get _displayName {
    final mi =
        _middleName.isNotEmpty ? ' ${_middleName[0].toUpperCase()}.' : '';
    return '$_firstName$mi $_lastName'.trim();
  }

  // ── Profile popup menu ────────────────────────────────
  void _showProfileMenu(BuildContext context) {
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

                // Avatar + name block
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                  child: Row(
                    children: [
                      // Photo
                      Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.green.shade700,
                            width: 2.5,
                          ),
                        ),
                        child: ClipOval(child: _buildAvatarWidget(size: 60)),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _displayName.isNotEmpty
                                  ? _displayName
                                  : 'Traffic Enforcer',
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
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.manage_accounts,
                      color: Colors.green.shade700,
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
                      MaterialPageRoute(builder: (_) => const TMUTFProfile()),
                    );
                    // Reload profile after returning
                    _loadProfile();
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

  Widget _buildAvatarWidget({double size = 36}) {
    if (_photoUrl.isNotEmpty) {
      return Image.network(
        _photoUrl,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _defaultAvatar(size),
      );
    }
    return _defaultAvatar(size);
  }

  Widget _defaultAvatar(double size) => Container(
    width: size,
    height: size,
    color: Colors.green.shade100,
    child: Icon(Icons.person, size: size * 0.6, color: Colors.green.shade700),
  );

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
            'TMU Traffic Dashboard',
            style: TextStyle(color: Colors.white),
          ),
          backgroundColor: Colors.green.shade700,
          centerTitle: true,
          actions: [
            // Profile button — shows photo if available, else icon
            GestureDetector(
              onTap: () => _showProfileMenu(context),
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
                                errorBuilder:
                                    (_, __, ___) => const Icon(
                                      Icons.account_circle,
                                      size: 34,
                                      color: Colors.white,
                                    ),
                              )
                              : const Icon(
                                Icons.account_circle,
                                size: 34,
                                color: Colors.white,
                              ),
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
                  const SizedBox(height: 50),
                  const SizedBox(height: 20),
                  _dashButton(
                    'Add OVR',
                    Icons.add_circle_outline,
                    () => _navigateTo(const TMUTFOVR()),
                  ),
                  const SizedBox(height: 20),
                  _dashButton(
                    'View List',
                    Icons.list_alt,
                    () => _navigateTo(const TMUTFOvrList()),
                  ),
                  const SizedBox(height: 20),
                  _dashButton(
                    'Violation Data',
                    Icons.bar_chart,
                    () => _navigateTo(const TMUTFAnalytics()),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dashButton(String label, IconData icon, VoidCallback onTap) =>
      SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: onTap,
          icon: Icon(icon, color: Colors.white),
          label: Text(
            label,
            style: const TextStyle(fontSize: 18, color: Colors.white),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.green.shade700,
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      );
}
