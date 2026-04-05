import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';

import '../utils/cloudinary_uploader.dart';

class TMUTFProfile extends StatefulWidget {
  const TMUTFProfile({super.key});

  @override
  State<TMUTFProfile> createState() => _TMUTFProfileState();
}

class _TMUTFProfileState extends State<TMUTFProfile> {
  final _auth = FirebaseAuth.instance;
  final _firestore = FirebaseFirestore.instance;
  final _picker = ImagePicker();

  // Controllers
  final _firstNameCtrl = TextEditingController();
  final _middleNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _currentPassCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _showCurrentPw = false;
  bool _showNewPw = false;
  bool _showConfirmPw = false;

  String? _photoUrl;
  File? _pickedImage;

  static const _green = Color(0xFF2E7D32);
  static const _bg = Color(0xFFF4F6FB);

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _middleNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _emailCtrl.dispose();
    _currentPassCtrl.dispose();
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  // ── Load profile from Firestore ───────────────────────
  Future<void> _loadProfile() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      final doc = await _firestore.collection('users').doc(user.uid).get();
      final data = doc.data() ?? {};

      setState(() {
        _firstNameCtrl.text =
            data['firstName'] ??
            data['fullName']?.toString().split(' ').first ??
            '';
        _middleNameCtrl.text = data['middleName'] ?? '';
        _lastNameCtrl.text =
            data['lastName'] ??
            data['fullName']?.toString().split(' ').last ??
            '';
        _emailCtrl.text = user.email ?? '';
        _photoUrl = data['photoUrl'] ?? user.photoURL ?? '';
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
      _snack('Failed to load profile: $e', Colors.red);
    }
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
                  leading: const Icon(Icons.camera_alt, color: _green),
                  title: const Text('Take Photo'),
                  onTap: () async {
                    Navigator.pop(context);
                    final x = await _picker.pickImage(
                      source: ImageSource.camera,
                      imageQuality: 80,
                    );
                    if (x != null) setState(() => _pickedImage = File(x.path));
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library, color: _green),
                  title: const Text('Choose from Gallery'),
                  onTap: () async {
                    Navigator.pop(context);
                    final x = await _picker.pickImage(
                      source: ImageSource.gallery,
                      imageQuality: 80,
                    );
                    if (x != null) setState(() => _pickedImage = File(x.path));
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
      _snack(e.message ?? 'Re-authentication failed.', Colors.red);
      return false;
    }
  }

  // ── Save profile ──────────────────────────────────────
  Future<void> _saveProfile() async {
    final firstName = _firstNameCtrl.text.trim();
    final middleName = _middleNameCtrl.text.trim();
    final lastName = _lastNameCtrl.text.trim();
    final newEmail = _emailCtrl.text.trim();
    final currentPw = _currentPassCtrl.text;
    final newPw = _newPassCtrl.text;
    final confirmPw = _confirmPassCtrl.text;

    if (firstName.isEmpty || lastName.isEmpty) {
      _snack('First name and last name are required.', Colors.orange);
      return;
    }
    if (newEmail.isEmpty) {
      _snack('Email is required.', Colors.orange);
      return;
    }

    final user = _auth.currentUser;
    if (user == null) return;

    final emailChanged = newEmail != user.email;
    final passwordChanging = newPw.isNotEmpty;

    // Validate new password
    if (passwordChanging) {
      if (newPw.length < 6) {
        _snack('New password must be at least 6 characters.', Colors.orange);
        return;
      }
      if (newPw != confirmPw) {
        _snack('New passwords do not match.', Colors.red);
        return;
      }
    }

    // If sensitive changes, require current password
    if (emailChanged || passwordChanging) {
      if (currentPw.isEmpty) {
        _snack(
          'Enter your current password to make this change.',
          Colors.orange,
        );
        return;
      }
      final ok = await _reAuth(currentPw);
      if (!ok) return;
    }

    setState(() => _saving = true);
    try {
      // Upload photo if picked
      String? uploadedUrl = _photoUrl;
      if (_pickedImage != null) {
        uploadedUrl = await CloudinaryUploader.uploadImage(
          file: _pickedImage,
          fileName: '${user.uid}_${DateTime.now().millisecondsSinceEpoch}.jpg',
          folder: 'tmu_ticketer/profile_photos',
        );
      }

      // Update Firestore
      final mi =
          middleName.isNotEmpty ? ' ${middleName[0].toUpperCase()}.' : '';
      await _firestore.collection('users').doc(user.uid).set({
        'firstName': firstName,
        'middleName': middleName,
        'lastName': lastName,
        'fullName': '$firstName$mi $lastName'.trim(),
        if (uploadedUrl != null && uploadedUrl.isNotEmpty)
          'photoUrl': uploadedUrl,
      }, SetOptions(merge: true));

      // Update Firebase Auth
      if (uploadedUrl != null && uploadedUrl.isNotEmpty) {
        await user.updatePhotoURL(uploadedUrl);
      }
      if (emailChanged) {
        await user.verifyBeforeUpdateEmail(newEmail);
        _snack(
          'Verification email sent to $newEmail. Please verify.',
          Colors.blue,
        );
      }
      if (passwordChanging) {
        await user.updatePassword(newPw);
        _newPassCtrl.clear();
        _confirmPassCtrl.clear();
      }
      _currentPassCtrl.clear();

      setState(() {
        _photoUrl = uploadedUrl;
        _pickedImage = null;
      });

      if (!mounted) return;
      _snack('Profile updated successfully!', _green);
    } on FirebaseAuthException catch (e) {
      _snack(e.message ?? 'Update failed.', Colors.red);
    } catch (e) {
      _snack('Error: $e', Colors.red);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ── Forgot password ───────────────────────────────────
  Future<void> _forgotPassword() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) {
      _snack('Enter your email above first.', Colors.orange);
      return;
    }
    try {
      await _auth.sendPasswordResetEmail(email: email);
      _snack('Password reset email sent to $email.', _green);
    } on FirebaseAuthException catch (e) {
      _snack(e.message ?? 'Failed to send reset email.', Colors.red);
    }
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
        backgroundColor: _green,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
      ),
      body:
          _loading
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Avatar ──────────────────────────────
                    Center(
                      child: Stack(
                        children: [
                          GestureDetector(
                            onTap: _pickPhoto,
                            child: Container(
                              width: 120,
                              height: 120,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: _green, width: 3),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.12),
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: ClipOval(child: _buildAvatar()),
                            ),
                          ),
                          Positioned(
                            bottom: 4,
                            right: 4,
                            child: GestureDetector(
                              onTap: _pickPhoto,
                              child: Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: _green,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 2,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.camera_alt,
                                  color: Colors.white,
                                  size: 16,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: Text(
                        'Tap photo to change',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade500,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),

                    // ── Personal Info ────────────────────────
                    _sectionHeader('Personal Information', Icons.person),
                    const SizedBox(height: 12),
                    _field(_firstNameCtrl, 'First Name', Icons.person_outline),
                    const SizedBox(height: 12),
                    _field(
                      _middleNameCtrl,
                      'Middle Name',
                      Icons.person_outline,
                      required: false,
                    ),
                    const SizedBox(height: 12),
                    _field(_lastNameCtrl, 'Last Name', Icons.person_outline),
                    const SizedBox(height: 28),

                    // ── Account Info ─────────────────────────
                    _sectionHeader('Account', Icons.manage_accounts),
                    const SizedBox(height: 12),
                    _field(
                      _emailCtrl,
                      'Email Address',
                      Icons.email_outlined,
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _forgotPassword,
                        icon: const Icon(Icons.lock_reset, size: 16),
                        label: const Text(
                          'Forgot / Reset Password',
                          style: TextStyle(fontSize: 12),
                        ),
                        style: TextButton.styleFrom(foregroundColor: _green),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ── Change Password ──────────────────────
                    _sectionHeader('Change Password', Icons.lock_outline),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        border: Border.all(color: Colors.blue.shade200),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            color: Colors.blue.shade700,
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Leave blank if you don\'t want to change your password.',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.blue.shade700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _passwordField(
                      _newPassCtrl,
                      'New Password',
                      _showNewPw,
                      () => setState(() => _showNewPw = !_showNewPw),
                    ),
                    const SizedBox(height: 12),
                    _passwordField(
                      _confirmPassCtrl,
                      'Confirm New Password',
                      _showConfirmPw,
                      () => setState(() => _showConfirmPw = !_showConfirmPw),
                    ),
                    const SizedBox(height: 28),

                    // ── Confirm Current Password ─────────────
                    _sectionHeader(
                      'Confirm Identity',
                      Icons.verified_user_outlined,
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade50,
                        border: Border.all(color: Colors.orange.shade200),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.warning_amber_outlined,
                            color: Colors.orange.shade700,
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Required only if you change your email or password.',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.orange.shade700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _passwordField(
                      _currentPassCtrl,
                      'Current Password',
                      _showCurrentPw,
                      () => setState(() => _showCurrentPw = !_showCurrentPw),
                    ),
                    const SizedBox(height: 32),

                    // ── Save button ──────────────────────────
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _saving ? null : _saveProfile,
                        icon:
                            _saving
                                ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                                : const Icon(
                                  Icons.save_rounded,
                                  color: Colors.white,
                                ),
                        label: Text(
                          _saving ? 'Saving...' : 'Save Changes',
                          style: const TextStyle(
                            fontSize: 16,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _green,
                          padding: const EdgeInsets.symmetric(vertical: 15),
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
              ),
    );
  }

  Widget _buildAvatar() {
    if (_pickedImage != null) {
      return Image.file(
        _pickedImage!,
        fit: BoxFit.cover,
        width: 120,
        height: 120,
      );
    }
    if (_photoUrl != null && _photoUrl!.isNotEmpty) {
      return Image.network(
        _photoUrl!,
        fit: BoxFit.cover,
        width: 120,
        height: 120,
        errorBuilder: (_, __, ___) => _defaultAvatar(),
      );
    }
    return _defaultAvatar();
  }

  Widget _defaultAvatar() => Container(
    color: _green.withOpacity(0.1),
    child: const Icon(Icons.person, size: 60, color: _green),
  );

  Widget _sectionHeader(String title, IconData icon) => Row(
    children: [
      Icon(icon, size: 18, color: _green),
      const SizedBox(width: 8),
      Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 15,
          color: _green,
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
  }) => TextFormField(
    controller: ctrl,
    keyboardType: keyboardType,
    textCapitalization: TextCapitalization.words,
    decoration: InputDecoration(
      labelText: label + (required ? '' : ' (optional)'),
      prefixIcon: Icon(icon, size: 18, color: _green),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _green, width: 2),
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
  ) => TextFormField(
    controller: ctrl,
    obscureText: !visible,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: const Icon(Icons.lock_outline, size: 18, color: _green),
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
        borderSide: const BorderSide(color: _green, width: 2),
      ),
      filled: true,
      fillColor: Colors.white,
    ),
  );
}
