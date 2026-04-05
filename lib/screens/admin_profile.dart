import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/foundation.dart';

import '../utils/cloudinary_uploader.dart';

class AdminProfile extends StatefulWidget {
  const AdminProfile({super.key});

  @override
  State<AdminProfile> createState() => _AdminProfileState();
}

class _AdminProfileState extends State<AdminProfile>
    with SingleTickerProviderStateMixin {
  final _auth = FirebaseAuth.instance;
  final _firestore = FirebaseFirestore.instance;
  final _picker = ImagePicker();

  late TabController _tabCtrl;

  // Profile fields
  final _firstCtrl = TextEditingController();
  final _middleCtrl = TextEditingController();
  final _lastCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();

  // Password fields
  final _currentPwCtrl = TextEditingController();
  final _newPwCtrl = TextEditingController();
  final _confirmPwCtrl = TextEditingController();

  // Re-auth for email change
  final _reAuthCtrl = TextEditingController();

  bool _loading = true;
  bool _savingProfile = false;
  bool _savingPw = false;

  bool _hideReAuth = true;
  bool _hideCurrent = true;
  bool _hideNew = true;
  bool _hideConfirm = true;

  String? _photoUrl;
  Uint8List? _webImage;
  File? _pickedImage;

  String? _profileError;
  String? _profileSuccess;
  String? _pwError;
  String? _pwSuccess;

  // Admin color scheme — deep indigo/blue
  static const _primary = Color(0xFF1A237E);
  static const _bg = Color(0xFFF3F4FA);

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
    _loadProfile();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _firstCtrl.dispose();
    _middleCtrl.dispose();
    _lastCtrl.dispose();
    _emailCtrl.dispose();
    _currentPwCtrl.dispose();
    _newPwCtrl.dispose();
    _confirmPwCtrl.dispose();
    _reAuthCtrl.dispose();
    super.dispose();
  }

  // ── Load from Firestore ───────────────────────────────
  Future<void> _loadProfile() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;
      final doc = await _firestore.collection('users').doc(user.uid).get();
      final data = doc.data() ?? {};

      String first = data['firstName'] ?? '';
      String middle = data['middleName'] ?? '';
      String last = data['lastName'] ?? '';
      if (first.isEmpty && data['fullName'] != null) {
        final parts = data['fullName'].toString().trim().split(RegExp(r'\s+'));
        first = parts.isNotEmpty ? parts[0] : '';
        last = parts.length >= 2 ? parts.last : '';
        middle =
            parts.length >= 3
                ? parts.sublist(1, parts.length - 1).join(' ')
                : '';
      }

      setState(() {
        _firstCtrl.text = first;
        _middleCtrl.text = middle;
        _lastCtrl.text = last;
        _emailCtrl.text = user.email ?? data['email'] ?? '';
        _photoUrl = data['photoUrl'] ?? user.photoURL ?? '';
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
      _snack('Failed to load profile: $e', Colors.red);
    }
  }

  // ── Display name with middle initial ─────────────────
  String get _displayName {
    final first = _firstCtrl.text.trim();
    final middle = _middleCtrl.text.trim();
    final last = _lastCtrl.text.trim();
    final mi = middle.isNotEmpty ? ' ${middle[0].toUpperCase()}.' : '';
    return '$first$mi $last'.trim();
  }

  // ── Pick photo ────────────────────────────────────────
  Future<void> _pickPhoto() async {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder:
          (_) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 4),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.camera_alt, color: _primary),
                  title: const Text('Take Photo'),
                  onTap: () async {
                    Navigator.pop(context);
                    final x = await _picker.pickImage(
                      source: ImageSource.camera,
                      imageQuality: 80,
                    );
                    if (x != null) {
                      if (kIsWeb) {
                        final bytes = await x.readAsBytes();
                        setState(() {
                          _webImage = bytes;
                          _pickedImage = null;
                        });
                      } else {
                        setState(() {
                          _pickedImage = File(x.path);
                          _webImage = null;
                        });
                      }
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library, color: _primary),
                  title: const Text('Choose from Gallery'),
                  onTap: () async {
                    Navigator.pop(context);
                    final x = await _picker.pickImage(
                      source: ImageSource.gallery,
                      imageQuality: 80,
                    );
                    if (x != null) {
                      if (kIsWeb) {
                        final bytes = await x.readAsBytes();
                        setState(() {
                          _webImage = bytes;
                          _pickedImage = null;
                        });
                      } else {
                        setState(() {
                          _pickedImage = File(x.path);
                          _webImage = null;
                        });
                      }
                    }
                  },
                ),
                if (_photoUrl != null && _photoUrl!.isNotEmpty)
                  ListTile(
                    leading: const Icon(
                      Icons.delete_outline,
                      color: Colors.red,
                    ),
                    title: const Text(
                      'Remove Photo',
                      style: TextStyle(color: Colors.red),
                    ),
                    onTap: () {
                        Navigator.pop(context);
                        setState(() {
                          _pickedImage = null;
                          _webImage = null;
                          _photoUrl = '';
                        });
                      },
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
    );
  }

  // ── Re-authenticate ───────────────────────────────────
  Future<bool> _reAuth(String password) async {
    try {
      final user = _auth.currentUser;
      if (user == null || user.email == null) return false;
      final cred = EmailAuthProvider.credential(
        email: user.email!,
        password: password,
      );
      await user.reauthenticateWithCredential(cred);
      return true;
    } on FirebaseAuthException catch (e) {
      String msg;
      switch (e.code) {
        case 'wrong-password':
        case 'invalid-credential':
          msg = 'Current password is incorrect.';
          break;
        default:
          msg = e.message ?? 'Re-authentication failed.';
      }
      _snack(msg, Colors.red);
      return false;
    }
  }

  // ── Save profile ──────────────────────────────────────
  Future<void> _saveProfile() async {
    final first = _firstCtrl.text.trim();
    final middle = _middleCtrl.text.trim();
    final last = _lastCtrl.text.trim();
    final newEmail = _emailCtrl.text.trim();

    if (first.isEmpty || last.isEmpty) {
      setState(() {
        _profileError = 'First name and last name are required.';
        _profileSuccess = null;
      });
      return;
    }
    if (newEmail.isEmpty) {
      setState(() {
        _profileError = 'Email is required.';
        _profileSuccess = null;
      });
      return;
    }

    final user = _auth.currentUser;
    if (user == null) return;

    final emailChanged =
        newEmail.toLowerCase() != (user.email ?? '').toLowerCase();

    if (emailChanged) {
      if (_reAuthCtrl.text.trim().isEmpty) {
        setState(() {
          _profileError =
              'Enter your current password to confirm the email change.';
          _profileSuccess = null;
        });
        return;
      }
      final ok = await _reAuth(_reAuthCtrl.text);
      if (!ok) return;
    }

    setState(() {
      _savingProfile = true;
      _profileError = null;
      _profileSuccess = null;
    });

    try {
      String? uploadedUrl = _photoUrl;
      if (_pickedImage != null || _webImage != null) {
        uploadedUrl = await CloudinaryUploader.uploadImage(
          file: _pickedImage,
          bytes: _webImage,
          fileName: '${user.uid}_${DateTime.now().millisecondsSinceEpoch}.jpg',
          folder: 'tmu_ticketer/profile_photos',
        );
      }

      final mi = middle.isNotEmpty ? ' ${middle[0].toUpperCase()}.' : '';
      final fullName = '$first$mi $last'.trim();

      final update = <String, dynamic>{
        'firstName': first,
        'middleName': middle,
        'lastName': last,
        'fullName': fullName,
        if (uploadedUrl != null && uploadedUrl.isNotEmpty)
          'photoUrl': uploadedUrl,
      };
      if (emailChanged) update['email'] = newEmail;

      await _firestore
          .collection('users')
          .doc(user.uid)
          .set(update, SetOptions(merge: true));

      if (uploadedUrl != null && uploadedUrl.isNotEmpty) {
        await user.updatePhotoURL(uploadedUrl);
      }
      if (emailChanged) {
        await user.verifyBeforeUpdateEmail(newEmail);
      }

      _reAuthCtrl.clear();
      setState(() {
        _photoUrl = uploadedUrl;
        _pickedImage = null;
        _webImage = null;
        _profileSuccess =
            emailChanged
                ? 'Profile saved! A verification link was sent to $newEmail.'
                : 'Profile updated successfully!';
      });
    } on FirebaseAuthException catch (e) {
      String msg;
      switch (e.code) {
        case 'wrong-password':
        case 'invalid-credential':
          msg = 'Current password is incorrect.';
          break;
        case 'email-already-in-use':
          msg = 'That email is already in use.';
          break;
        case 'invalid-email':
          msg = 'Invalid email address.';
          break;
        case 'requires-recent-login':
          msg = 'Session expired — sign out and back in, then retry.';
          break;
        default:
          msg = e.message ?? 'Failed to update profile.';
      }
      setState(() => _profileError = msg);
    } catch (e) {
      setState(() => _profileError = 'Error: $e');
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  // ── Change password ───────────────────────────────────
  Future<void> _changePassword() async {
    final current = _currentPwCtrl.text;
    final newPw = _newPwCtrl.text;
    final confirm = _confirmPwCtrl.text;

    if (current.isEmpty) {
      setState(() {
        _pwError = 'Enter your current password.';
        _pwSuccess = null;
      });
      return;
    }
    if (newPw.length < 6) {
      setState(() {
        _pwError = 'New password must be at least 6 characters.';
        _pwSuccess = null;
      });
      return;
    }
    if (newPw != confirm) {
      setState(() {
        _pwError = 'New passwords do not match.';
        _pwSuccess = null;
      });
      return;
    }
    if (newPw == current) {
      setState(() {
        _pwError = 'New password must differ from current password.';
        _pwSuccess = null;
      });
      return;
    }

    setState(() {
      _savingPw = true;
      _pwError = null;
      _pwSuccess = null;
    });
    try {
      final ok = await _reAuth(current);
      if (!ok) {
        setState(() => _savingPw = false);
        return;
      }
      await _auth.currentUser!.updatePassword(newPw);
      _currentPwCtrl.clear();
      _newPwCtrl.clear();
      _confirmPwCtrl.clear();
      setState(() => _pwSuccess = 'Password changed successfully!');
    } on FirebaseAuthException catch (e) {
      String msg;
      switch (e.code) {
        case 'weak-password':
          msg = 'New password is too weak.';
          break;
        case 'requires-recent-login':
          msg = 'Session expired — sign out and back in, then retry.';
          break;
        default:
          msg = e.message ?? 'Failed to change password.';
      }
      setState(() => _pwError = msg);
    } catch (e) {
      setState(() => _pwError = 'Error: $e');
    } finally {
      if (mounted) setState(() => _savingPw = false);
    }
  }

  // ── Forgot password ───────────────────────────────────
  void _forgotPassword() {
    final ctrl = TextEditingController(text: _emailCtrl.text.trim());
    String? sent, err;

    showDialog(
      context: context,
      builder:
          (_) => StatefulBuilder(
            builder:
                (ctx, setDlg) => AlertDialog(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  title: Row(
                    children: [
                      const Icon(Icons.lock_reset_rounded, color: _primary),
                      const SizedBox(width: 10),
                      const Text(
                        'Reset Password',
                        style: TextStyle(fontSize: 17),
                      ),
                    ],
                  ),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'A reset link will be sent to your email.',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: ctrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          labelText: 'Email',
                          prefixIcon: const Icon(
                            Icons.email_outlined,
                            color: _primary,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      if (sent != null) ...[
                        const SizedBox(height: 10),
                        _statusBox(
                          sent!,
                          Colors.green,
                          Icons.check_circle_outline,
                        ),
                      ],
                      if (err != null) ...[
                        const SizedBox(height: 10),
                        _statusBox(err!, Colors.red, Icons.error_outline),
                      ],
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(
                        'Close',
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    ),
                    ElevatedButton(
                      onPressed:
                          sent != null
                              ? null
                              : () async {
                                try {
                                  await _auth.sendPasswordResetEmail(
                                    email: ctrl.text.trim(),
                                  );
                                  setDlg(
                                    () =>
                                        sent =
                                            'Reset link sent! Check your inbox.',
                                  );
                                } on FirebaseAuthException catch (e) {
                                  setDlg(() => err = e.message ?? 'Failed.');
                                }
                              },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _primary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Text(
                        'Send Link',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
          ),
    );
  }

  void _snack(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(msg), backgroundColor: color));
  }

  // ═══════════════════════════════════════════════════════
  //  BUILD
  // ═══════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: const Text(
          'My Profile',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: _primary,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        bottom: TabBar(
          controller: _tabCtrl,
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          labelStyle: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
          tabs: const [
            Tab(icon: Icon(Icons.person_outline, size: 18), text: 'Profile'),
            Tab(icon: Icon(Icons.edit_outlined, size: 18), text: 'Edit'),
            Tab(icon: Icon(Icons.lock_outline, size: 18), text: 'Password'),
          ],
        ),
      ),
      body:
          _loading
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(
                controller: _tabCtrl,
                children: [
                  _buildViewTab(),
                  _buildEditTab(),
                  _buildPasswordTab(),
                ],
              ),
    );
  }

  // ══════════════════════════════════════════════════════
  //  TAB 1 — View Profile
  // ══════════════════════════════════════════════════════
  Widget _buildViewTab() {
    final user = _auth.currentUser;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          // Avatar
          Center(
            child: Stack(
              children: [
                Container(
                  width: 110,
                  height: 110,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: _primary, width: 3),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.1),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipOval(child: _buildAvatarImage(110)),
                ),
                Positioned(
                  bottom: 4,
                  right: 4,
                  child: GestureDetector(
                    onTap: () => _tabCtrl.animateTo(1),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: _primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: const Icon(
                        Icons.edit,
                        color: Colors.white,
                        size: 14,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            _displayName.isNotEmpty ? _displayName : 'Admin',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            user?.email ?? '',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFFE8EAF6),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF9FA8DA)),
            ),
            child: const Text(
              'Administrator',
              style: TextStyle(
                color: _primary,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(height: 28),

          _infoCard([
            _infoRow(
              Icons.badge_outlined,
              'First Name',
              _firstCtrl.text.isNotEmpty ? _firstCtrl.text : '—',
            ),
            _infoRow(
              Icons.person_outline,
              'Middle Name',
              _middleCtrl.text.isNotEmpty ? _middleCtrl.text : '—',
            ),
            _infoRow(
              Icons.badge_outlined,
              'Last Name',
              _lastCtrl.text.isNotEmpty ? _lastCtrl.text : '—',
            ),
          ]),
          const SizedBox(height: 12),
          _infoCard([
            _infoRow(Icons.email_outlined, 'Email', user?.email ?? '—'),
          ]),
          const SizedBox(height: 20),

          OutlinedButton.icon(
            onPressed: _forgotPassword,
            icon: const Icon(
              Icons.lock_reset_rounded,
              color: _primary,
              size: 17,
            ),
            label: const Text(
              'Forgot Password?',
              style: TextStyle(color: _primary, fontWeight: FontWeight.w600),
            ),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Color(0xFF9FA8DA)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════
  //  TAB 2 — Edit Profile
  // ══════════════════════════════════════════════════════
  Widget _buildEditTab() {
    final user = _auth.currentUser;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Photo
          Center(
            child: Stack(
              children: [
                GestureDetector(
                  onTap: _pickPhoto,
                  child: Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: _primary, width: 3),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.1),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: ClipOval(child: _buildAvatarImage(100)),
                  ),
                ),
                Positioned(
                  bottom: 2,
                  right: 2,
                  child: GestureDetector(
                    onTap: _pickPhoto,
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: _primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: const Icon(
                        Icons.camera_alt,
                        color: Colors.white,
                        size: 14,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Center(
            child: TextButton(
              onPressed: _pickPhoto,
              style: TextButton.styleFrom(foregroundColor: _primary),
              child: const Text('Change Photo', style: TextStyle(fontSize: 12)),
            ),
          ),
          const SizedBox(height: 8),

          _sectionHeader('Personal Information', Icons.person),
          const SizedBox(height: 10),
          _field(_firstCtrl, 'First Name', Icons.badge_outlined),
          const SizedBox(height: 10),
          _field(
            _middleCtrl,
            'Middle Name',
            Icons.person_outline,
            required: false,
          ),
          const SizedBox(height: 10),
          _field(_lastCtrl, 'Last Name', Icons.badge_outlined),
          const SizedBox(height: 20),

          _sectionHeader('Account', Icons.manage_accounts),
          const SizedBox(height: 10),
          _field(
            _emailCtrl,
            'Email Address',
            Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
          ),

          // Re-auth shown only when email changes
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _emailCtrl,
            builder: (_, val, __) {
              final changed =
                  val.text.trim().toLowerCase() !=
                  (user?.email ?? '').toLowerCase();
              if (!changed) return const SizedBox.shrink();
              return Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      border: Border.all(color: Colors.orange.shade300),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          color: Colors.orange.shade700,
                          size: 15,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Enter your current password to confirm the email change. '
                            'A verification link will be sent to the new address.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.orange.shade800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  _passwordField(
                    _reAuthCtrl,
                    'Current Password (required)',
                    _hideReAuth,
                    () => setState(() => _hideReAuth = !_hideReAuth),
                  ),
                ],
              );
            },
          ),

          const SizedBox(height: 20),

          if (_profileError != null)
            _statusBox(_profileError!, Colors.red, Icons.error_outline),
          if (_profileSuccess != null)
            _statusBox(
              _profileSuccess!,
              Colors.green,
              Icons.check_circle_outline,
            ),

          const SizedBox(height: 14),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _savingProfile ? null : _saveProfile,
              icon:
                  _savingProfile
                      ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                      : const Icon(Icons.save_rounded, color: Colors.white),
              label: Text(
                _savingProfile ? 'Saving...' : 'Save Changes',
                style: const TextStyle(
                  fontSize: 16,
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _primary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                disabledBackgroundColor: Colors.grey.shade400,
              ),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════
  //  TAB 3 — Change Password
  // ══════════════════════════════════════════════════════
  Widget _buildPasswordTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader('Change Password', Icons.lock_outline),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              border: Border.all(color: Colors.blue.shade200),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: Colors.blue.shade700, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Enter your current password, then your new password twice.',
                    style: TextStyle(fontSize: 12, color: Colors.blue.shade700),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          _passwordField(
            _currentPwCtrl,
            'Current Password',
            _hideCurrent,
            () => setState(() => _hideCurrent = !_hideCurrent),
          ),
          const SizedBox(height: 12),
          _passwordField(
            _newPwCtrl,
            'New Password',
            _hideNew,
            () => setState(() => _hideNew = !_hideNew),
          ),
          const SizedBox(height: 12),
          _passwordField(
            _confirmPwCtrl,
            'Confirm New Password',
            _hideConfirm,
            () => setState(() => _hideConfirm = !_hideConfirm),
          ),
          const SizedBox(height: 20),

          if (_pwError != null)
            _statusBox(_pwError!, Colors.red, Icons.error_outline),
          if (_pwSuccess != null)
            _statusBox(_pwSuccess!, Colors.green, Icons.check_circle_outline),

          const SizedBox(height: 14),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _savingPw ? null : _changePassword,
              icon:
                  _savingPw
                      ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                      : const Icon(Icons.lock_reset, color: Colors.white),
              label: Text(
                _savingPw ? 'Saving...' : 'Save New Password',
                style: const TextStyle(
                  fontSize: 16,
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _primary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                disabledBackgroundColor: Colors.grey.shade400,
              ),
            ),
          ),
          const SizedBox(height: 8),

          Center(
            child: TextButton.icon(
              onPressed: _forgotPassword,
              icon: const Icon(
                Icons.lock_reset_rounded,
                size: 15,
                color: _primary,
              ),
              label: const Text(
                'Forgot current password?',
                style: TextStyle(
                  fontSize: 12.5,
                  color: _primary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  // ── Widget helpers ─────────────────────────────────────
  Widget _buildAvatarImage(double size) {
    if (_webImage != null) {
      return Image.memory(
        _webImage!,
        width: size,
        height: size,
        fit: BoxFit.cover,
      );
    }
    if (_pickedImage != null) {
      return Image.file(
        _pickedImage!,
        width: size,
        height: size,
        fit: BoxFit.cover,
      );
    }
    if (_photoUrl != null && _photoUrl!.isNotEmpty) {
      return Image.network(
        _photoUrl!,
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
    color: const Color(0xFFE8EAF6),
    child: Icon(Icons.person, size: size * 0.55, color: _primary),
  );

  Widget _sectionHeader(String title, IconData icon) => Row(
    children: [
      Icon(icon, size: 17, color: _primary),
      const SizedBox(width: 8),
      Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 14,
          color: _primary,
        ),
      ),
    ],
  );

  Widget _field(
    TextEditingController ctrl,
    String label,
    IconData icon, {
    TextInputType? keyboardType,
    bool required = true,
  }) => TextField(
    controller: ctrl,
    keyboardType: keyboardType,
    textCapitalization: TextCapitalization.words,
    decoration: InputDecoration(
      labelText: label + (required ? '' : ' (optional)'),
      prefixIcon: Icon(icon, size: 18, color: _primary),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _primary, width: 2),
      ),
      filled: true,
      fillColor: Colors.white,
    ),
  );

  Widget _passwordField(
    TextEditingController ctrl,
    String label,
    bool visible,
    VoidCallback toggle,
  ) => TextField(
    controller: ctrl,
    obscureText: !visible,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: const Icon(Icons.lock_outline, size: 18, color: _primary),
      suffixIcon: IconButton(
        icon: Icon(
          visible ? Icons.visibility_off : Icons.visibility,
          size: 18,
          color: Colors.grey,
        ),
        onPressed: toggle,
      ),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _primary, width: 2),
      ),
      filled: true,
      fillColor: Colors.white,
    ),
  );

  Widget _infoCard(List<Widget> rows) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.05),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
    ),
    child: Column(
      children:
          rows
              .expand((w) => [w, if (w != rows.last) const Divider(height: 16)])
              .toList(),
    ),
  );

  Widget _infoRow(IconData icon, String label, String value) => Row(
    children: [
      Icon(icon, size: 17, color: const Color(0xFF7986CB)),
      const SizedBox(width: 12),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: Colors.grey.shade500,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    ],
  );

  static Widget _statusBox(String msg, Color color, IconData icon) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    margin: const EdgeInsets.only(bottom: 4),
    decoration: BoxDecoration(
      color: color.withOpacity(0.08),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: color.withOpacity(0.35)),
    ),
    child: Row(
      children: [
        Icon(icon, color: color, size: 16),
        const SizedBox(width: 8),
        Expanded(
          child: Text(msg, style: TextStyle(color: color, fontSize: 12.5)),
        ),
      ],
    ),
  );
}
