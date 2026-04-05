import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  _NetImage — web/windows safe image loader
// ─────────────────────────────────────────────────────────────────────────────
class _NetImage extends StatefulWidget {
  final String url;
  final double size;
  const _NetImage({required this.url, required this.size});

  @override
  State<_NetImage> createState() => _NetImageState();
}

class _NetImageState extends State<_NetImage> {
  Uint8List? _bytes;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await http.get(Uri.parse(widget.url));
      if (res.statusCode == 200 && mounted) {
        setState(() {
          _bytes = res.bodyBytes;
          _loading = false;
        });
        return;
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return SizedBox(
        width: widget.size,
        height: widget.size,
        child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (_bytes == null) {
      return Container(
        width: widget.size,
        height: widget.size,
        color: Colors.blue.shade100,
        child: Icon(
          Icons.person,
          color: Colors.blue.shade400,
          size: widget.size * 0.5,
        ),
      );
    }
    return Image.memory(
      _bytes!,
      width: widget.size,
      height: widget.size,
      fit: BoxFit.cover,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  _PasswordDialog — proper StatefulWidget, avoids _dependents.isEmpty crash.
//
//  WHY: StatefulBuilder calls setState after Navigator.pop disposes the route,
//  triggering Flutter's assertion. A real StatefulWidget has its own lifecycle
//  so setState is only called while the widget is still alive.
// ─────────────────────────────────────────────────────────────────────────────
class _PasswordDialog extends StatefulWidget {
  final User user;
  final Color accentColor;
  final String title;
  final String subtitle;

  const _PasswordDialog({
    required this.user,
    required this.accentColor,
    this.title = 'Confirm Password',
    this.subtitle = 'Enter your current password to continue.',
  });

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _ctrl = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_ctrl.text.isEmpty) {
      setState(() => _error = 'Password is required.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cred = EmailAuthProvider.credential(
        email: widget.user.email!,
        password: _ctrl.text,
      );
      await widget.user.reauthenticateWithCredential(cred);
      // Pop BEFORE any setState — widget may already be disposed after pop
      if (mounted) Navigator.of(context).pop(true);
    } on FirebaseAuthException catch (e) {
      // Widget still alive here — safe to setState
      if (mounted) {
        setState(() {
          _loading = false;
          _error =
              (e.code == 'wrong-password' || e.code == 'invalid-credential')
                  ? 'Wrong password. Please try again.'
                  : e.message ?? 'Authentication failed.';
        });
      }
    } catch (_) {
      if (mounted)
        setState(() {
          _loading = false;
          _error = 'Unexpected error.';
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          Icon(Icons.lock_outline, color: widget.accentColor),
          const SizedBox(width: 8),
          Text(
            widget.title,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.subtitle,
            style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _ctrl,
            obscureText: _obscure,
            autofocus: true,
            enabled: !_loading,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Password',
              errorText: _error,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              prefixIcon: const Icon(Icons.lock_outline, size: 18),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscure ? Icons.visibility_off : Icons.visibility,
                  size: 20,
                ),
                onPressed:
                    _loading
                        ? null
                        : () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: widget.accentColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          onPressed: _loading ? null : _submit,
          child:
              _loading
                  ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                  : const Text(
                    'Confirm',
                    style: TextStyle(color: Colors.white),
                  ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  EncoderVProfilePage
//
//  Password flow:
//    ✅ Correct password → direct edit dialog (saves immediately to Firestore
//       AND also writes to edit_history with status:'approved' so admin can see)
//    ❌ Approval workflow kept for the "Submit for Approval" path (encoder can
//       still submit changes without a password — those stay pending)
// ─────────────────────────────────────────────────────────────────────────────
class EncoderVProfilePage extends StatefulWidget {
  final String docId;
  final Map<String, dynamic> data;

  const EncoderVProfilePage({
    super.key,
    required this.docId,
    required this.data,
  });

  @override
  State<EncoderVProfilePage> createState() => _EncoderVProfilePageState();
}

class _EncoderVProfilePageState extends State<EncoderVProfilePage> {
  File? _imageFile;
  bool _uploading = false;
  late Map<String, dynamic> _currentData;

  static const Color _primary = Color(0xFFBF360C);
  static const Color _light = Color(0xFFFBE9E7);

  @override
  void initState() {
    super.initState();
    _currentData = Map<String, dynamic>.from(widget.data);
  }

  String _fmt(dynamic ts) {
    if (ts == null) return '—';
    DateTime dt;
    if (ts is Timestamp) {
      dt = ts.toDate();
    } else if (ts is String) {
      try {
        dt = DateTime.parse(ts);
      } catch (_) {
        return ts;
      }
    } else {
      return '—';
    }
    return DateFormat('MMM d, yyyy  h:mm a').format(dt);
  }

  // ── Avatar ─────────────────────────────────────────────────────────────────
  Widget _avatar(double size) {
    final owner = (_currentData['vehicle_owner'] ?? '').toString();
    final letter = owner.isNotEmpty ? owner[0].toUpperCase() : '?';
    final fallback = Container(
      width: size,
      height: size,
      color: Colors.blue.shade100,
      child: Center(
        child: Text(
          letter,
          style: TextStyle(
            fontSize: size * 0.38,
            fontWeight: FontWeight.bold,
            color: Colors.blue.shade700,
          ),
        ),
      ),
    );
    if (_imageFile != null) {
      return Image.file(
        _imageFile!,
        width: size,
        height: size,
        fit: BoxFit.cover,
      );
    }
    final url1 = (_currentData['owner_photo_url'] ?? '').toString().trim();
    if (url1.isNotEmpty) return _NetImage(url: url1, size: size);
    final url2 = (_currentData['profile_photo'] ?? '').toString().trim();
    if (url2.isNotEmpty) return _NetImage(url: url2, size: size);
    return fallback;
  }

  // ── Password confirmation — uses proper StatefulWidget dialog ──────────────
  Future<bool> _confirmPassword() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder:
          (_) => _PasswordDialog(
            user: user,
            accentColor: _primary,
            subtitle: 'Enter your password to edit this record directly.',
          ),
    );
    return result == true;
  }

  // ── Photo picker ───────────────────────────────────────────────────────────
  void _showImageSourcePicker() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder:
          (context) => SafeArea(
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
                const ListTile(
                  title: Text(
                    'Change Owner Photo',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                const Divider(height: 0),
                ListTile(
                  leading: Icon(Icons.camera_alt, color: _primary),
                  title: const Text('Take Photo'),
                  onTap: () {
                    Navigator.pop(context);
                    _pickImage(ImageSource.camera);
                  },
                ),
                ListTile(
                  leading: Icon(Icons.photo_library, color: _primary),
                  title: const Text('Choose from Gallery'),
                  onTap: () {
                    Navigator.pop(context);
                    _pickImage(ImageSource.gallery);
                  },
                ),
                if ((_currentData['owner_photo_url'] ?? '')
                        .toString()
                        .isNotEmpty ||
                    (_currentData['profile_photo'] ?? '').toString().isNotEmpty)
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
                      _removePhoto();
                    },
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
    );
  }

  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      imageQuality: 75,
      maxWidth: 800,
      maxHeight: 800,
    );
    if (picked == null) return;
    setState(() {
      _imageFile = File(picked.path);
      _uploading = true;
    });
    await _uploadImage();
  }

  Future<void> _uploadImage() async {
    if (_imageFile == null) return;
    try {
      final ref = FirebaseStorage.instance
          .ref()
          .child('owner_photos')
          .child('${widget.docId}.jpg');
      final bytes = await _imageFile!.readAsBytes();
      await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
      await Future.delayed(const Duration(milliseconds: 500));
      final url = await ref.getDownloadURL();
      await FirebaseFirestore.instance
          .collection('ahv_entries')
          .doc(widget.docId)
          .update({'owner_photo_url': url, 'profile_photo': url});
      if (mounted) {
        setState(() {
          _currentData['owner_photo_url'] = url;
          _currentData['profile_photo'] = url;
          _uploading = false;
        });
        _snack('Photo updated successfully', Colors.green);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _uploading = false);
        _snack('Upload failed: $e', Colors.red);
      }
    }
  }

  Future<void> _removePhoto() async {
    try {
      await FirebaseFirestore.instance
          .collection('ahv_entries')
          .doc(widget.docId)
          .update({
            'owner_photo_url': FieldValue.delete(),
            'profile_photo': FieldValue.delete(),
          });
      try {
        await FirebaseStorage.instance
            .ref()
            .child('owner_photos')
            .child('${widget.docId}.jpg')
            .delete();
      } on FirebaseException catch (e) {
        if (e.code != 'object-not-found') rethrow;
      }
      if (mounted) {
        setState(() {
          _currentData.remove('owner_photo_url');
          _currentData.remove('profile_photo');
          _imageFile = null;
        });
        _snack('Photo removed', Colors.grey.shade700);
      }
    } catch (e) {
      if (mounted) _snack('Error: $e', Colors.red);
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  DIRECT EDIT DIALOG
  //  Called only after password is confirmed — saves immediately to Firestore.
  //  Also writes to edit_history with status:'approved' so admin can see it.
  // ═══════════════════════════════════════════════════════════════════════════
  void _showDirectEditDialog() {
    final controllers = {
      'vehicle_owner': TextEditingController(
        text: _currentData['vehicle_owner'] ?? '',
      ),
      'plate_number': TextEditingController(
        text: _currentData['plate_number'] ?? '',
      ),
      'mtop_number': TextEditingController(
        text: _currentData['mtop_number'] ?? '',
      ),
      'toda_group': TextEditingController(
        text: _currentData['toda_group'] ?? '',
      ),
      'color_coding': TextEditingController(
        text: _currentData['color_coding'] ?? '',
      ),
      'cr_number': TextEditingController(text: _currentData['cr_number'] ?? ''),
      'driver_name': TextEditingController(
        text: _currentData['driver_name'] ?? '',
      ),
      'driver_license_number': TextEditingController(
        text: _currentData['driver_license_number'] ?? '',
      ),
      'driver_license_expiration_date': TextEditingController(
        text: _currentData['driver_license_expiration_date'] ?? '',
      ),
      'from_route_zone': TextEditingController(
        text: _currentData['from_route_zone'] ?? '',
      ),
      'to_route_zone_barangay': TextEditingController(
        text: _currentData['to_route_zone_barangay'] ?? '',
      ),
      'make_unit_name': TextEditingController(
        text: _currentData['make_unit_name'] ?? '',
      ),
      'nr': TextEditingController(text: _currentData['nr'] ?? ''),
    };

    void disposeAll() {
      for (final c in controllers.values) c.dispose();
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: DraggableScrollableSheet(
              initialChildSize: 0.92,
              maxChildSize: 0.97,
              minChildSize: 0.5,
              builder:
                  (_, scrollCtrl) => Container(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(20),
                      ),
                    ),
                    child: Column(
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
                        // Header
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: _light,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  Icons.edit,
                                  color: _primary,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Edit Vehicle Profile',
                                      style: TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      'Changes save immediately',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close),
                                onPressed: () {
                                  disposeAll();
                                  Navigator.pop(ctx);
                                },
                              ),
                            ],
                          ),
                        ),
                        // Verified badge
                        Container(
                          margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green.shade50,
                            border: Border.all(color: Colors.green.shade300),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.verified_user,
                                color: Colors.green.shade700,
                                size: 16,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Identity verified — editing allowed',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.green.shade800,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        // Form
                        Expanded(
                          child: ListView(
                            controller: scrollCtrl,
                            padding: const EdgeInsets.all(16),
                            children: [
                              _editSection('Vehicle Information', [
                                _fieldWidget(
                                  controllers['vehicle_owner']!,
                                  'Vehicle Owner',
                                  Icons.person_outline,
                                ),
                                _fieldWidget(
                                  controllers['plate_number']!,
                                  'Plate Number',
                                  Icons.confirmation_number_outlined,
                                ),
                                _fieldWidget(
                                  controllers['mtop_number']!,
                                  'MTOP Number',
                                  Icons.numbers,
                                ),
                                _fieldWidget(
                                  controllers['toda_group']!,
                                  'TODA Group',
                                  Icons.group_outlined,
                                ),
                                _fieldWidget(
                                  controllers['color_coding']!,
                                  'Color Coding',
                                  Icons.color_lens_outlined,
                                ),
                                _fieldWidget(
                                  controllers['cr_number']!,
                                  'CR Number',
                                  Icons.article_outlined,
                                ),
                                _fieldWidget(
                                  controllers['from_route_zone']!,
                                  'From Route Zone',
                                  Icons.location_on_outlined,
                                ),
                                _fieldWidget(
                                  controllers['to_route_zone_barangay']!,
                                  'To Route / Barangay',
                                  Icons.place_outlined,
                                ),
                                _fieldWidget(
                                  controllers['make_unit_name']!,
                                  'Make / Unit Name',
                                  Icons.directions_car_outlined,
                                ),
                                _fieldWidget(
                                  controllers['nr']!,
                                  'N/R',
                                  Icons.tag,
                                ),
                              ]),
                              const SizedBox(height: 12),
                              _editSection('Driver Information', [
                                _fieldWidget(
                                  controllers['driver_name']!,
                                  'Driver Name',
                                  Icons.badge_outlined,
                                ),
                                _fieldWidget(
                                  controllers['driver_license_number']!,
                                  'License Number',
                                  Icons.credit_card_outlined,
                                ),
                                _fieldWidget(
                                  controllers['driver_license_expiration_date']!,
                                  'License Expiration',
                                  Icons.calendar_today_outlined,
                                ),
                              ]),
                              const SizedBox(height: 24),
                              // Save button
                              ElevatedButton.icon(
                                icon: const Icon(
                                  Icons.save_rounded,
                                  color: Colors.white,
                                ),
                                label: const Text(
                                  'Save Changes',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _primary,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: () async {
                                  // Build changes map
                                  final Map<String, dynamic> changes = {};
                                  final Map<String, dynamic> updates = {};
                                  controllers.forEach((key, ctrl) {
                                    final oldVal =
                                        (_currentData[key] ?? '').toString();
                                    final newVal = ctrl.text.trim();
                                    if (oldVal != newVal) {
                                      changes[key] = {
                                        'old': oldVal,
                                        'new': newVal,
                                      };
                                      updates[key] = newVal;
                                    }
                                  });

                                  if (changes.isEmpty) {
                                    _snack(
                                      'No changes detected.',
                                      Colors.grey.shade700,
                                    );
                                    disposeAll();
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    return;
                                  }

                                  // Track owner change
                                  final prevOwner =
                                      (_currentData['vehicle_owner'] ?? '')
                                          .toString();
                                  final newOwner =
                                      controllers['vehicle_owner']!.text.trim();
                                  if (prevOwner.isNotEmpty &&
                                      prevOwner != newOwner) {
                                    final prev = List<String>.from(
                                      _currentData['previous_owners'] ?? [],
                                    );
                                    prev.add(prevOwner);
                                    updates['previous_owners'] = prev;
                                  }

                                  try {
                                    final user =
                                        FirebaseAuth.instance.currentUser;
                                    final now = Timestamp.now();
                                    final docRef = FirebaseFirestore.instance
                                        .collection('ahv_entries')
                                        .doc(widget.docId);

                                    final batch =
                                        FirebaseFirestore.instance.batch();

                                    // 1. Apply changes directly to the document
                                    batch.update(docRef, updates);

                                    // 2. Write to edit_history as approved (so admin sees it)
                                    final histRef =
                                        docRef.collection('edit_history').doc();
                                    batch.set(histRef, {
                                      'edited_by': user?.email ?? 'Encoder',
                                      'role': 'encoder',
                                      'edited_at': now,
                                      'changes': changes,
                                      'status': 'approved',
                                      'approved': true,
                                      'note': 'Direct edit — password verified',
                                    });

                                    await batch.commit();

                                    if (mounted) {
                                      setState(
                                        () =>
                                            _currentData = {
                                              ..._currentData,
                                              ...updates,
                                            },
                                      );
                                    }
                                    disposeAll();
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    _snack(
                                      '✅ Changes saved successfully!',
                                      Colors.green,
                                    );
                                  } catch (e) {
                                    _snack('Failed to save: $e', Colors.red);
                                  }
                                },
                              ),
                              const SizedBox(height: 8),
                              // Cancel button
                              OutlinedButton(
                                onPressed: () {
                                  disposeAll();
                                  Navigator.pop(ctx);
                                },
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 13,
                                  ),
                                  side: BorderSide(color: Colors.grey.shade400),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: const Text('Cancel'),
                              ),
                              const SizedBox(height: 16),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
            ),
          ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  APPROVAL WORKFLOW EDIT DIALOG
  //  No password required — submits as pending for admin to approve.
  // ═══════════════════════════════════════════════════════════════════════════
  void _showPendingEditDialog() {
    final controllers = {
      'vehicle_owner': TextEditingController(
        text: _currentData['vehicle_owner'] ?? '',
      ),
      'plate_number': TextEditingController(
        text: _currentData['plate_number'] ?? '',
      ),
      'mtop_number': TextEditingController(
        text: _currentData['mtop_number'] ?? '',
      ),
      'toda_group': TextEditingController(
        text: _currentData['toda_group'] ?? '',
      ),
      'color_coding': TextEditingController(
        text: _currentData['color_coding'] ?? '',
      ),
      'cr_number': TextEditingController(text: _currentData['cr_number'] ?? ''),
      'driver_name': TextEditingController(
        text: _currentData['driver_name'] ?? '',
      ),
      'driver_license_number': TextEditingController(
        text: _currentData['driver_license_number'] ?? '',
      ),
      'driver_license_expiration_date': TextEditingController(
        text: _currentData['driver_license_expiration_date'] ?? '',
      ),
    };

    void disposeAll() {
      for (final c in controllers.values) c.dispose();
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: DraggableScrollableSheet(
              initialChildSize: 0.88,
              maxChildSize: 0.95,
              minChildSize: 0.5,
              builder:
                  (_, scrollCtrl) => Container(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(20),
                      ),
                    ),
                    child: Column(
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
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                          child: Row(
                            children: [
                              Icon(Icons.edit_note, color: _primary),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Text(
                                  'Request Edit',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close),
                                onPressed: () {
                                  disposeAll();
                                  Navigator.pop(ctx);
                                },
                              ),
                            ],
                          ),
                        ),
                        // Approval notice
                        Container(
                          margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade50,
                            border: Border.all(
                              color: Colors.orange.shade300,
                              width: 1.5,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.info_outline,
                                color: Colors.orange.shade700,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Your changes will be submitted for admin approval. '
                                  'The record will only be updated after the admin confirms.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.orange.shade800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        Expanded(
                          child: ListView(
                            controller: scrollCtrl,
                            padding: const EdgeInsets.all(16),
                            children: [
                              _editSection('Vehicle Information', [
                                _fieldWidget(
                                  controllers['vehicle_owner']!,
                                  'Vehicle Owner',
                                  Icons.person_outline,
                                ),
                                _fieldWidget(
                                  controllers['plate_number']!,
                                  'Plate Number',
                                  Icons.confirmation_number_outlined,
                                ),
                                _fieldWidget(
                                  controllers['mtop_number']!,
                                  'MTOP Number',
                                  Icons.numbers,
                                ),
                                _fieldWidget(
                                  controllers['toda_group']!,
                                  'TODA Group',
                                  Icons.group_outlined,
                                ),
                                _fieldWidget(
                                  controllers['color_coding']!,
                                  'Color Coding',
                                  Icons.color_lens_outlined,
                                ),
                                _fieldWidget(
                                  controllers['cr_number']!,
                                  'CR Number',
                                  Icons.article_outlined,
                                ),
                              ]),
                              const SizedBox(height: 12),
                              _editSection('Driver Information', [
                                _fieldWidget(
                                  controllers['driver_name']!,
                                  'Driver Name',
                                  Icons.badge_outlined,
                                ),
                                _fieldWidget(
                                  controllers['driver_license_number']!,
                                  'License Number',
                                  Icons.credit_card_outlined,
                                ),
                                _fieldWidget(
                                  controllers['driver_license_expiration_date']!,
                                  'License Expiration',
                                  Icons.calendar_today_outlined,
                                ),
                              ]),
                              const SizedBox(height: 24),
                              ElevatedButton.icon(
                                icon: const Icon(
                                  Icons.send,
                                  color: Colors.white,
                                ),
                                label: const Text(
                                  'Submit for Approval',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _primary,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: () async {
                                  final Map<String, dynamic> changes = {};
                                  controllers.forEach((key, ctrl) {
                                    final oldVal =
                                        (_currentData[key] ?? '').toString();
                                    final newVal = ctrl.text.trim();
                                    if (oldVal != newVal) {
                                      changes[key] = {
                                        'old': oldVal,
                                        'new': newVal,
                                      };
                                    }
                                  });

                                  if (changes.isEmpty) {
                                    _snack(
                                      'No changes detected.',
                                      Colors.grey.shade700,
                                    );
                                    disposeAll();
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    return;
                                  }

                                  final user =
                                      FirebaseAuth.instance.currentUser;
                                  try {
                                    await FirebaseFirestore.instance
                                        .collection('ahv_entries')
                                        .doc(widget.docId)
                                        .collection('edit_history')
                                        .add({
                                          'edited_by': user?.email ?? 'Encoder',
                                          'role': 'encoder',
                                          'edited_at': Timestamp.now(),
                                          'changes': changes,
                                          'status': 'pending',
                                          'approved': false,
                                        });
                                    disposeAll();
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    _snack(
                                      '✅ Request submitted! Waiting for admin approval.',
                                      Colors.green,
                                    );
                                  } catch (e) {
                                    _snack('Failed to submit: $e', Colors.red);
                                  }
                                },
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton(
                                onPressed: () {
                                  disposeAll();
                                  Navigator.pop(ctx);
                                },
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 13,
                                  ),
                                  side: BorderSide(color: Colors.grey.shade400),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: const Text('Cancel'),
                              ),
                              const SizedBox(height: 16),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
            ),
          ),
    );
  }

  // ── My submitted requests sheet ────────────────────────────────────────────
  void _showMyRequests() {
    final user = FirebaseAuth.instance.currentUser;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder:
          (ctx) => SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.85,
            child: Column(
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
                const SizedBox(height: 12),
                const Text(
                  'My Edit Requests',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const Divider(),
                Expanded(
                  child: StreamBuilder<QuerySnapshot>(
                    stream:
                        FirebaseFirestore.instance
                            .collection('ahv_entries')
                            .doc(widget.docId)
                            .collection('edit_history')
                            .where('edited_by', isEqualTo: user?.email)
                            .orderBy('edited_at', descending: true)
                            .snapshots(),
                    builder: (context, snap) {
                      if (!snap.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final docs = snap.data!.docs;
                      if (docs.isEmpty) {
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.history,
                                size: 48,
                                color: Colors.grey.shade300,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'No requests submitted yet.',
                                style: TextStyle(color: Colors.grey.shade500),
                              ),
                            ],
                          ),
                        );
                      }
                      return ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: docs.length,
                        itemBuilder: (_, i) {
                          final h = docs[i].data() as Map<String, dynamic>;
                          final changes =
                              (h['changes'] as Map<String, dynamic>?) ?? {};
                          final status = (h['status'] ?? 'pending').toString();
                          final at = _fmt(h['edited_at']);
                          final note = (h['note'] ?? '').toString();

                          Color statusColor;
                          String statusLabel;
                          IconData statusIcon;
                          switch (status) {
                            case 'approved':
                              statusColor = Colors.green.shade700;
                              statusLabel = 'APPROVED';
                              statusIcon = Icons.check_circle;
                              break;
                            case 'rejected':
                              statusColor = Colors.red.shade600;
                              statusLabel = 'REJECTED';
                              statusIcon = Icons.cancel;
                              break;
                            default:
                              statusColor = Colors.orange.shade700;
                              statusLabel = 'PENDING';
                              statusIcon = Icons.hourglass_top;
                          }

                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: statusColor.withOpacity(0.3),
                                width: 1.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.04),
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    10,
                                    14,
                                    10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: statusColor.withOpacity(0.08),
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(11),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        statusIcon,
                                        color: statusColor,
                                        size: 16,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        statusLabel,
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: statusColor,
                                          fontSize: 12,
                                        ),
                                      ),
                                      if (note.isNotEmpty) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.grey.shade100,
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                          child: Text(
                                            note,
                                            style: TextStyle(
                                              fontSize: 10,
                                              color: Colors.grey.shade600,
                                            ),
                                          ),
                                        ),
                                      ],
                                      const Spacer(),
                                      Text(
                                        at,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.grey.shade500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    8,
                                    14,
                                    12,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children:
                                        changes.entries.map((e) {
                                          final old =
                                              e.value['old']?.toString() ?? '—';
                                          final newVal =
                                              e.value['new']?.toString() ?? '—';
                                          return Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 6,
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  _friendlyKey(e.key),
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: Colors.black54,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        old,
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          color:
                                                              Colors
                                                                  .red
                                                                  .shade600,
                                                          decoration:
                                                              TextDecoration
                                                                  .lineThrough,
                                                          decorationColor:
                                                              Colors.red,
                                                        ),
                                                      ),
                                                    ),
                                                    const Icon(
                                                      Icons.arrow_forward,
                                                      size: 13,
                                                      color: Colors.grey,
                                                    ),
                                                    Expanded(
                                                      child: Text(
                                                        newVal,
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          color:
                                                              Colors
                                                                  .green
                                                                  .shade700,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          );
                                        }).toList(),
                                  ),
                                ),
                                if (h['resolved_by'] != null)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      14,
                                      0,
                                      14,
                                      10,
                                    ),
                                    child: Text(
                                      '${status == 'approved' ? 'Approved' : 'Rejected'} by: ${h['resolved_by']}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey.shade500,
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
    );
  }

  // ── Owner vehicles sheet ───────────────────────────────────────────────────
  void _showOwnerVehicles() {
    final ownerNorm =
        (_currentData['vehicle_owner_normalized'] ??
                _currentData['vehicle_owner'] ??
                '')
            .toString();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder:
          (context) => SizedBox(
            height: MediaQuery.of(context).size.height * 0.82,
            child: Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Vehicles Under This Owner',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const Divider(),
                Expanded(
                  child: StreamBuilder<QuerySnapshot>(
                    stream:
                        FirebaseFirestore.instance
                            .collection('ahv_entries')
                            .where(
                              'vehicle_owner_normalized',
                              isEqualTo: ownerNorm,
                            )
                            .snapshots(),
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final docs = snapshot.data!.docs;
                      if (docs.isEmpty) {
                        return const Center(child: Text('No vehicles found'));
                      }
                      return ListView.builder(
                        itemCount: docs.length,
                        itemBuilder: (context, i) {
                          final d = docs[i].data() as Map<String, dynamic>;
                          final photoUrl =
                              (d['owner_photo_url'] ?? '').toString();
                          final isCurrent = docs[i].id == widget.docId;
                          final owner = (d['vehicle_owner'] ?? '?').toString();
                          return Card(
                            margin: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 6,
                            ),
                            color: isCurrent ? Colors.blue.shade50 : null,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side:
                                  isCurrent
                                      ? BorderSide(color: Colors.blue.shade300)
                                      : BorderSide.none,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.blue.shade200,
                                      ),
                                    ),
                                    child: ClipOval(
                                      child:
                                          photoUrl.isNotEmpty
                                              ? _NetImage(
                                                url: photoUrl,
                                                size: 44,
                                              )
                                              : Container(
                                                color: Colors.blue.shade100,
                                                child: Center(
                                                  child: Text(
                                                    owner.isNotEmpty
                                                        ? owner[0].toUpperCase()
                                                        : '?',
                                                    style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color:
                                                          Colors.blue.shade700,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (isCurrent)
                                          Container(
                                            margin: const EdgeInsets.only(
                                              bottom: 4,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.blue,
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: const Text(
                                              'Current',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        Text(
                                          'Plate: ${d['plate_number'] ?? '—'}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          'Driver: ${d['driver_name'] ?? '—'}',
                                        ),
                                        Text(
                                          'MTOP: ${d['mtop_number'] ?? '—'}',
                                        ),
                                        Text('CR #: ${d['cr_number'] ?? '—'}'),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
    );
  }

  // ── Delete ─────────────────────────────────────────────────────────────────
  Future<void> _deleteRecord() async {
    final confirmed = await _confirmPassword();
    if (!confirmed) return;
    try {
      await FirebaseFirestore.instance
          .collection('ahv_entries')
          .doc(widget.docId)
          .delete();
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Record deleted')));
    } catch (e) {
      _snack('Error deleting: $e', Colors.red);
    }
  }

  // ── Helpers ────────────────────────────────────────────────────────────────
  String _friendlyKey(String key) {
    const map = {
      'vehicle_owner': 'Vehicle Owner',
      'plate_number': 'Plate Number',
      'mtop_number': 'MTOP Number',
      'toda_group': 'TODA Group',
      'color_coding': 'Color Coding',
      'cr_number': 'CR Number',
      'driver_name': 'Driver Name',
      'driver_license_number': 'License Number',
      'driver_license_expiration_date': 'License Expiration',
      'from_route_zone': 'From Route Zone',
      'to_route_zone_barangay': 'To Route / Barangay',
      'make_unit_name': 'Make / Unit Name',
      'nr': 'N/R',
    };
    return map[key] ?? key;
  }

  Widget _editSection(String title, List<Widget> fields) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: _primary,
        ),
      ),
      const SizedBox(height: 8),
      ...fields,
    ],
  );

  Widget _fieldWidget(
    TextEditingController ctrl,
    String label,
    IconData icon,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: ctrl,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        border: const OutlineInputBorder(),
        filled: true,
        fillColor: Colors.grey.shade50,
      ),
    ),
  );

  Widget _infoRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        SizedBox(
          width: 160,
          child: Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
        ),
        Expanded(child: Text(value.isNotEmpty ? value : '—')),
      ],
    ),
  );

  Widget _section(String title, List<Widget> children) => Card(
    elevation: 2,
    margin: const EdgeInsets.only(bottom: 16),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const Divider(),
          ...children,
        ],
      ),
    ),
  );

  void _snack(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(msg), backgroundColor: color));
  }

  // ── BUILD ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot>(
      stream:
          FirebaseFirestore.instance
              .collection('ahv_entries')
              .doc(widget.docId)
              .snapshots(),
      builder: (context, snap) {
        if (snap.hasData && snap.data!.exists) {
          final live = snap.data!.data() as Map<String, dynamic>;
          for (final f in ['owner_photo_url', 'profile_photo']) {
            if (live.containsKey(f))
              _currentData[f] = live[f];
            else
              _currentData.remove(f);
          }
        }

        final data = _currentData;
        final owner = (data['vehicle_owner'] ?? '—').toString();
        final prevOwner = data['previous_owner']?.toString() ?? '';

        return Scaffold(
          backgroundColor: _light,
          appBar: AppBar(
            title: const Text('Vehicle Profile'),
            backgroundColor: _primary,
            foregroundColor: Colors.white,
            actions: [
              // Pending requests badge
              StreamBuilder<QuerySnapshot>(
                stream:
                    FirebaseFirestore.instance
                        .collection('ahv_entries')
                        .doc(widget.docId)
                        .collection('edit_history')
                        .where(
                          'edited_by',
                          isEqualTo: FirebaseAuth.instance.currentUser?.email,
                        )
                        .where('status', isEqualTo: 'pending')
                        .snapshots(),
                builder: (_, snap) {
                  final count = snap.data?.docs.length ?? 0;
                  return Stack(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.pending_actions),
                        tooltip: 'My Requests',
                        onPressed: _showMyRequests,
                      ),
                      if (count > 0)
                        Positioned(
                          right: 8,
                          top: 8,
                          child: Container(
                            width: 16,
                            height: 16,
                            decoration: const BoxDecoration(
                              color: Colors.orange,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                '$count',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),

              // Edit button — shows choice: direct (password) or pending (no password)
              PopupMenuButton<String>(
                icon: const Icon(Icons.edit_outlined),
                tooltip: 'Edit',
                onSelected: (v) async {
                  if (v == 'direct') {
                    // Confirm password first, then open direct edit
                    final ok = await _confirmPassword();
                    if (ok && mounted) _showDirectEditDialog();
                  } else {
                    // No password — goes to approval queue
                    _showPendingEditDialog();
                  }
                },
                itemBuilder:
                    (_) => [
                      const PopupMenuItem(
                        value: 'direct',
                        child: Row(
                          children: [
                            Icon(
                              Icons.lock_open,
                              size: 20,
                              color: Colors.green,
                            ),
                            SizedBox(width: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Edit Now',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  'Password required · saves immediately',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const PopupMenuDivider(),
                      const PopupMenuItem(
                        value: 'pending',
                        child: Row(
                          children: [
                            Icon(Icons.send, size: 20, color: Colors.orange),
                            SizedBox(width: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Request Edit',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  'No password · admin must approve',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
              ),

              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'vehicles') _showOwnerVehicles();
                  if (value == 'delete') _deleteRecord();
                },
                itemBuilder:
                    (_) => [
                      const PopupMenuItem(
                        value: 'vehicles',
                        child: Row(
                          children: [
                            Icon(Icons.directions_car, size: 20),
                            SizedBox(width: 10),
                            Text("Owner's Vehicles"),
                          ],
                        ),
                      ),
                      const PopupMenuDivider(),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_outline,
                              size: 20,
                              color: Colors.red,
                            ),
                            SizedBox(width: 10),
                            Text(
                              'Delete Record',
                              style: TextStyle(color: Colors.red),
                            ),
                          ],
                        ),
                      ),
                    ],
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // ── Header card ──────────────────────────────────────────────────
              Card(
                elevation: 3,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          Container(
                            width: 100,
                            height: 100,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _primary.withOpacity(0.5),
                                width: 3,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.1),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: ClipOval(child: _avatar(100)),
                          ),
                          if (_uploading)
                            Positioned(
                              bottom: 0,
                              right: 0,
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.blue.shade200,
                                  ),
                                ),
                                child: const Padding(
                                  padding: EdgeInsets.all(6),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              ),
                            )
                          else
                            Positioned(
                              bottom: 0,
                              right: 0,
                              child: GestureDetector(
                                onTap: _showImageSourcePicker,
                                child: Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: _primary,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.camera_alt,
                                    size: 16,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        owner,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (prevOwner.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade50,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.orange.shade200),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.history,
                                size: 14,
                                color: Colors.orange.shade700,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Prev. Owner: $prevOwner',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.orange.shade700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        'Driver: ${data['driver_name'] ?? '—'}',
                        style: const TextStyle(color: Colors.grey),
                      ),
                      const SizedBox(height: 10),
                      ElevatedButton.icon(
                        icon: const Icon(Icons.directions_car, size: 18),
                        label: const Text("Show Owner's Vehicles"),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _primary,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: _showOwnerVehicles,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // ── Sections ────────────────────────────────────────────────────
              _section('Vehicle Information', [
                _infoRow('Plate Number', data['plate_number'] ?? ''),
                _infoRow('MTOP', data['mtop_number'] ?? ''),
                _infoRow('TODA', data['toda_group'] ?? ''),
                _infoRow('Color Coding', data['color_coding'] ?? ''),
                _infoRow('CR Number', data['cr_number'] ?? ''),
                _infoRow('From Route', data['from_route_zone'] ?? ''),
                _infoRow('To Route', data['to_route_zone_barangay'] ?? ''),
                _infoRow('Make / Unit', data['make_unit_name'] ?? ''),
                _infoRow('N/R', data['nr'] ?? ''),
              ]),

              _section('Driver Information', [
                _infoRow('Driver Name', data['driver_name'] ?? ''),
                _infoRow('License #', data['driver_license_number'] ?? ''),
                _infoRow(
                  'Expiration',
                  data['driver_license_expiration_date'] ?? '',
                ),
              ]),

              _section('Registration', [
                _infoRow(
                  'Registered At',
                  _fmt(data['registered_at'] ?? data['registered_at_display']),
                ),
              ]),

              const SizedBox(height: 8),
              ElevatedButton.icon(
                icon: const Icon(Icons.delete),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  foregroundColor: Colors.white,
                ),
                label: const Text(
                  'Delete Record',
                  style: TextStyle(color: Colors.white),
                ),
                onPressed: _deleteRecord,
              ),
              const SizedBox(height: 30),
            ],
          ),
        );
      },
    );
  }
}
