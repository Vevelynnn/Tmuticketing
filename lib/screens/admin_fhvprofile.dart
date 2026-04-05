import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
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
//  _PasswordDialog — proper StatefulWidget
//
//  WHY this fixes the crash:
//  StatefulBuilder calls setState after Navigator.pop disposes the route,
//  which triggers Flutter's _dependents.isEmpty assertion. A real StatefulWidget
//  manages its own lifecycle — we call Navigator.pop(true) FIRST on success,
//  and only call setState when the widget is still alive (on failure).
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
    this.subtitle = 'Enter your password to continue.',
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
      // Widget is still alive here (we haven't popped) — safe to setState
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
//  AdminFhvProfile
// ─────────────────────────────────────────────────────────────────────────────
class AdminFhvProfile extends StatefulWidget {
  final String docId;
  final Map<String, dynamic> data;

  const AdminFhvProfile({super.key, required this.docId, required this.data});

  @override
  State<AdminFhvProfile> createState() => _AdminFhvProfileState();
}

class _AdminFhvProfileState extends State<AdminFhvProfile> {
  File? _imageFile;
  bool _uploading = false;
  late Map<String, dynamic> _currentData;
  Set<String> _processingRequests = {};
  static const _navy = Color(0xFF0F1E3C);
  static const _gold = Color(0xFFD4A843);
  static const _bg = Color(0xFFF4F6FB);

  @override
  void initState() {
    super.initState();
    _currentData = Map<String, dynamic>.from(widget.data);
  }

  // ── Format timestamp ───────────────────────────────────────────────────────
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

  // ── Avatar (web-safe) ──────────────────────────────────────────────────────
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
    final url = (_currentData['owner_photo_url'] ?? '').toString().trim();
    if (url.isNotEmpty) return _NetImage(url: url, size: size);
    return fallback;
  }

  // ── Password confirmation — uses proper StatefulWidget (no StatefulBuilder) ─
  Future<bool> _confirmPassword() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PasswordDialog(user: user, accentColor: _navy),
    );
    return result == true;
  }

  // ── Photo upload ───────────────────────────────────────────────────────────
  Future<void> _showImagePicker() async {
    final ok = await _confirmPassword();
    if (!ok || !mounted) return;
    final picker = ImagePicker();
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
                  leading: const Icon(Icons.camera_alt, color: _navy),
                  title: const Text('Take Photo'),
                  onTap: () async {
                    Navigator.pop(context);
                    final x = await picker.pickImage(
                      source: ImageSource.camera,
                      imageQuality: 80,
                    );
                    if (x != null && mounted) await _uploadPhoto(File(x.path));
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library, color: _navy),
                  title: const Text('Choose from Gallery'),
                  onTap: () async {
                    Navigator.pop(context);
                    final x = await picker.pickImage(
                      source: ImageSource.gallery,
                      imageQuality: 80,
                    );
                    if (x != null && mounted) await _uploadPhoto(File(x.path));
                  },
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
    );
  }

  Future<void> _uploadPhoto(File file) async {
    setState(() {
      _imageFile = file;
      _uploading = true;
    });
    try {
      final ref = FirebaseStorage.instance
          .ref()
          .child('owner_photos')
          .child(
            '${widget.docId}_${DateTime.now().millisecondsSinceEpoch}.jpg',
          );
      final task = await ref.putFile(file);
      final url = await task.ref.getDownloadURL();
      await FirebaseFirestore.instance
          .collection('ahv_entries')
          .doc(widget.docId)
          .update({'owner_photo_url': url});
      if (mounted) {
        setState(() {
          _currentData['owner_photo_url'] = url;
          _uploading = false;
        });
        _snack('Photo updated!', Colors.green);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _uploading = false);
        _snack('Upload failed: $e', Colors.red);
      }
    }
  }

  // ── Edit dialog (admin — saves directly) ───────────────────────────────────
  Future<void> _showEditDialog() async {
    final d = _currentData;
    final ctrls = {
      'vehicle_owner': TextEditingController(text: d['vehicle_owner'] ?? ''),
      'plate_number': TextEditingController(text: d['plate_number'] ?? ''),
      'driver_name': TextEditingController(text: d['driver_name'] ?? ''),
      'driver_license_number': TextEditingController(
        text: d['driver_license_number'] ?? '',
      ),
      'driver_license_expiration_date': TextEditingController(
        text: d['driver_license_expiration_date'] ?? '',
      ),
      'mtop_number': TextEditingController(text: d['mtop_number'] ?? ''),
      'make_unit_name': TextEditingController(text: d['make_unit_name'] ?? ''),
      'cr_number': TextEditingController(text: d['cr_number'] ?? ''),
      'toda_group': TextEditingController(text: d['toda_group'] ?? ''),
      'from_route_zone': TextEditingController(
        text: d['from_route_zone'] ?? '',
      ),
      'to_route_zone_barangay': TextEditingController(
        text: d['to_route_zone_barangay'] ?? '',
      ),
      'color_coding': TextEditingController(text: d['color_coding'] ?? ''),
      'nr': TextEditingController(text: d['nr'] ?? ''),
    };

    await showDialog(
      context: context,
      builder:
          (ctx) => Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: Container(
              width: 520,
              constraints: const BoxConstraints(maxHeight: 620),
              child: Column(
                children: [
                  // Header
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    decoration: const BoxDecoration(
                      color: _navy,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(18),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.edit, color: _gold),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Edit Vehicle Entry',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.white),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),
                  // Form
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children:
                            ctrls.entries
                                .map(
                                  (e) => _formField(
                                    e.value,
                                    _friendlyKey(e.key),
                                    _iconFor(e.key),
                                  ),
                                )
                                .toList(),
                      ),
                    ),
                  ),
                  // Save button
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _navy,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.save, color: _gold),
                        label: const Text(
                          'Save Changes',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        onPressed: () async {
                          if (ctrls['vehicle_owner']!.text.trim().isEmpty ||
                              ctrls['plate_number']!.text.trim().isEmpty) {
                            _snack(
                              'Owner and Plate are required.',
                              Colors.orange,
                            );
                            return;
                          }

                          final Map<String, dynamic> changes = {};
                          final Map<String, dynamic> updates = {};
                          ctrls.forEach((key, ctrl) {
                            final oldVal = (_currentData[key] ?? '').toString();
                            final newVal = ctrl.text.trim();
                            if (oldVal != newVal) {
                              changes[key] = {'old': oldVal, 'new': newVal};
                              updates[key] = newVal;
                            }
                          });

                          if (changes.isEmpty) {
                            if (ctx.mounted) Navigator.pop(ctx);
                            return;
                          }

                          // Track owner change
                          final prevOwner =
                              (_currentData['vehicle_owner'] ?? '').toString();
                          final newOwner = ctrls['vehicle_owner']!.text.trim();
                          if (prevOwner.isNotEmpty && prevOwner != newOwner) {
                            final prev = List<String>.from(
                              _currentData['previous_owners'] ?? [],
                            );
                            prev.add(prevOwner);
                            updates['previous_owners'] = prev;
                          }

                          try {
                            final user = FirebaseAuth.instance.currentUser;
                            final now = Timestamp.now();
                            final batch = FirebaseFirestore.instance.batch();
                            final docRef = FirebaseFirestore.instance
                                .collection('ahv_entries')
                                .doc(widget.docId);

                            batch.update(docRef, updates);

                            // Write to shared edit_history (auto-approved for admin)
                            batch.set(docRef.collection('edit_history').doc(), {
                              'edited_by': user?.email ?? 'Admin',
                              'role': 'admin',
                              'edited_at': now,
                              'changes': changes,
                              'approved': true,
                              'status': 'approved',
                            });

                            await batch.commit();
                            if (mounted)
                              setState(
                                () =>
                                    _currentData = {
                                      ..._currentData,
                                      ...updates,
                                    },
                              );
                            if (ctx.mounted) Navigator.pop(ctx);
                            _snack('Record updated!', Colors.green);
                          } catch (e) {
                            _snack('Error: $e', Colors.red);
                          }
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
    );
    for (final c in ctrls.values) c.dispose();
  }

  // ── Pending approval requests from encoders ────────────────────────────────
  void _showPendingApprovals() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => DraggableScrollableSheet(
            initialChildSize: 0.75,
            maxChildSize: 0.95,
            minChildSize: 0.4,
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
                      const SizedBox(height: 10),

                      const Text(
                        'Pending Edit Requests',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),

                      const Divider(),

                      Expanded(
                        child: StreamBuilder<QuerySnapshot>(
                          stream:
                              FirebaseFirestore.instance
                                  .collection('ahv_entries')
                                  .doc(widget.docId)
                                  .collection('edit_history')
                                  .where('status', isEqualTo: 'pending')
                                  .orderBy('edited_at', descending: true)
                                  .snapshots(),
                          builder: (context, snap) {
                            if (!snap.hasData) {
                              return const Center(
                                child: CircularProgressIndicator(),
                              );
                            }

                            final docs = snap.data!.docs;

                            if (docs.isEmpty) {
                              return const Center(
                                child: Text('No pending requests'),
                              );
                            }

                            return ListView.builder(
                              controller: scrollCtrl,
                              padding: const EdgeInsets.all(16),
                              itemCount: docs.length,
                              itemBuilder: (_, i) {
                                final doc = docs[i];
                                final h = doc.data() as Map<String, dynamic>;
                                final changes =
                                    (h['changes'] as Map<String, dynamic>?) ??
                                    {};

                                // ✅ FIX: prevent flicker
                                if (_processingRequests.contains(doc.id)) {
                                  return const Padding(
                                    padding: EdgeInsets.all(20),
                                    child: Center(
                                      child: CircularProgressIndicator(),
                                    ),
                                  );
                                }

                                return Card(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          h['edited_by'] ?? 'Unknown',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const SizedBox(height: 6),

                                        ...changes.entries.map((e) {
                                          return Text(
                                            "${e.key}: ${e.value['old']} → ${e.value['new']}",
                                          );
                                        }),

                                        const SizedBox(height: 10),

                                        Row(
                                          children: [
                                            Expanded(
                                              child: OutlinedButton(
                                                onPressed: () async {
                                                  setState(
                                                    () => _processingRequests
                                                        .add(doc.id),
                                                  );
                                                  await _resolveRequest(
                                                    doc.id,
                                                    false,
                                                    changes,
                                                  );
                                                  setState(
                                                    () => _processingRequests
                                                        .remove(doc.id),
                                                  );
                                                },
                                                child: const Text('Reject'),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: ElevatedButton(
                                                onPressed: () async {
                                                  setState(
                                                    () => _processingRequests
                                                        .add(doc.id),
                                                  );
                                                  await _resolveRequest(
                                                    doc.id,
                                                    true,
                                                    changes,
                                                  );
                                                  setState(
                                                    () => _processingRequests
                                                        .remove(doc.id),
                                                  );
                                                },
                                                child: const Text('Approve'),
                                              ),
                                            ),
                                          ],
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
          ),
    );
  }

  Future<void> _resolveRequest(
    String histDocId,
    bool approve,
    Map<String, dynamic> changes,
  ) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      final now = Timestamp.now();
      final docRef = FirebaseFirestore.instance
          .collection('ahv_entries')
          .doc(widget.docId);
      final histRef = docRef.collection('edit_history').doc(histDocId);
      final batch = FirebaseFirestore.instance.batch();

      if (approve) {
        final updates = <String, dynamic>{};
        changes.forEach((key, val) => updates[key] = val['new']);
        batch.update(docRef, updates);
        if (mounted)
          setState(() => _currentData = {..._currentData, ...updates});
      }

      batch.update(histRef, {
        'status': approve ? 'approved' : 'rejected',
        'approved': approve,
        'resolved_by': user?.email ?? 'Admin',
        'resolved_at': now,
      });

      await batch.commit();
      _snack(
        approve ? '✅ Changes approved & applied.' : '❌ Request rejected.',
        approve ? Colors.green : Colors.red,
      );
    } catch (e) {
      _snack('Error: $e', Colors.red);
    }
  }

  // ── Edit history (shared — shows all roles) ────────────────────────────────
  void _showEditHistory() {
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
                  'Edit History',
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
                            .orderBy('edited_at', descending: true)
                            .snapshots(),
                    builder: (context, snap) {
                      if (!snap.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final docs = snap.data!.docs;
                      if (docs.isEmpty) {
                        return const Center(
                          child: Text('No edit history found.'),
                        );
                      }
                      return ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: docs.length,
                        itemBuilder: (_, i) {
                          final h = docs[i].data() as Map<String, dynamic>;
                          final changes =
                              (h['changes'] as Map<String, dynamic>?) ?? {};
                          final role = (h['role'] ?? 'admin').toString();
                          final status = (h['status'] ?? 'approved').toString();
                          final by = (h['edited_by'] ?? 'Unknown').toString();
                          final at = _fmt(h['edited_at']);

                          Color statusColor;
                          String statusLabel;
                          IconData statusIcon;
                          switch (status) {
                            case 'pending':
                              statusColor = Colors.orange.shade700;
                              statusLabel = 'PENDING';
                              statusIcon = Icons.hourglass_top;
                              break;
                            case 'rejected':
                              statusColor = Colors.red.shade600;
                              statusLabel = 'REJECTED';
                              statusIcon = Icons.cancel;
                              break;
                            default:
                              statusColor = Colors.green.shade700;
                              statusLabel = 'APPROVED';
                              statusIcon = Icons.check_circle;
                          }

                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.grey.shade200),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.04),
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                            child: ExpansionTile(
                              tilePadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              leading: CircleAvatar(
                                backgroundColor:
                                    role == 'encoder'
                                        ? Colors.deepOrange.shade100
                                        : Colors.blue.shade100,
                                child: Icon(
                                  role == 'encoder'
                                      ? Icons.edit_document
                                      : Icons.shield_outlined,
                                  color:
                                      role == 'encoder'
                                          ? Colors.deepOrange.shade700
                                          : Colors.blue.shade700,
                                  size: 18,
                                ),
                              ),
                              title: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      by,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: statusColor.withOpacity(0.1),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          statusIcon,
                                          size: 11,
                                          color: statusColor,
                                        ),
                                        const SizedBox(width: 3),
                                        Text(
                                          statusLabel,
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: statusColor,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              subtitle: Text(
                                at,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey.shade500,
                                ),
                              ),
                              children:
                                  changes.entries.map((e) {
                                    final old =
                                        e.value['old']?.toString() ?? '—';
                                    final newVal =
                                        e.value['new']?.toString() ?? '—';
                                    return Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        14,
                                        0,
                                        14,
                                        8,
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
                                          const SizedBox(height: 3),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  old,
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: Colors.red.shade600,
                                                    decoration:
                                                        TextDecoration
                                                            .lineThrough,
                                                    decorationColor: Colors.red,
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
                                                        Colors.green.shade700,
                                                    fontWeight: FontWeight.bold,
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

  // ── Owner vehicles ─────────────────────────────────────────────────────────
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
          (ctx) => SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.82,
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
                  "Owner's Vehicles",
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
                    builder: (context, snap) {
                      if (!snap.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final docs = snap.data!.docs;
                      if (docs.isEmpty) {
                        return const Center(child: Text('No vehicles found'));
                      }
                      return ListView.builder(
                        itemCount: docs.length,
                        itemBuilder: (_, i) {
                          final d = docs[i].data() as Map<String, dynamic>;
                          final isCurrent = docs[i].id == widget.docId;
                          final owner = (d['vehicle_owner'] ?? '?').toString();
                          final url = (d['owner_photo_url'] ?? '').toString();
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
                                          url.isNotEmpty
                                              ? _NetImage(url: url, size: 44)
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
                                              color: _navy,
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
    final ok = await _confirmPassword();
    if (!ok || !mounted) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder:
          (_) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            title: const Text('Delete Record'),
            content: const Text(
              'This will permanently delete this vehicle record.\n'
              'This action cannot be undone.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                onPressed: () => Navigator.pop(context, true),
                child: const Text(
                  'Delete',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
    );
    if (confirm == true && mounted) {
      try {
        await FirebaseFirestore.instance
            .collection('ahv_entries')
            .doc(widget.docId)
            .delete();
        if (mounted) {
          _snack('Record deleted.', Colors.green);
          Navigator.pop(context);
        }
      } catch (e) {
        _snack('Error: $e', Colors.red);
      }
    }
  }

  // ── Helpers ────────────────────────────────────────────────────────────────
  String _friendlyKey(String key) {
    const map = {
      'vehicle_owner': 'Vehicle Owner',
      'plate_number': 'Plate Number',
      'driver_name': 'Driver Name',
      'driver_license_number': 'License Number',
      'driver_license_expiration_date': 'License Expiration',
      'mtop_number': 'MTOP #',
      'make_unit_name': 'Make / Unit Name',
      'cr_number': 'CR Number',
      'toda_group': 'TODA Group',
      'from_route_zone': 'From Route Zone',
      'to_route_zone_barangay': 'To Route / Barangay',
      'color_coding': 'Color Coding',
      'nr': 'N/R',
    };
    return map[key] ?? key;
  }

  IconData _iconFor(String key) {
    const map = {
      'vehicle_owner': Icons.person_outline,
      'plate_number': Icons.confirmation_number,
      'driver_name': Icons.badge_outlined,
      'driver_license_number': Icons.credit_card,
      'driver_license_expiration_date': Icons.calendar_today,
      'mtop_number': Icons.numbers_outlined,
      'make_unit_name': Icons.directions_car_outlined,
      'cr_number': Icons.article_outlined,
      'toda_group': Icons.group_outlined,
      'from_route_zone': Icons.location_on_outlined,
      'to_route_zone_barangay': Icons.place_outlined,
      'color_coding': Icons.color_lens_outlined,
      'nr': Icons.tag,
    };
    return map[key] ?? Icons.edit;
  }

  Widget _formField(TextEditingController ctrl, String label, IconData icon) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: ctrl,
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: Icon(icon, color: _navy, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 14,
            ),
          ),
        ),
      );

  Widget _section(String title, List<Widget> rows) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.05),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: const BoxDecoration(
            color: _navy,
            borderRadius: BorderRadius.vertical(top: Radius.circular(13)),
          ),
          child: Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(children: rows),
        ),
      ],
    ),
  );

  Widget _infoRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 130,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              color: Colors.grey.shade500,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value.isNotEmpty ? value : '—',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
          ),
        ),
      ],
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
    final d = _currentData;
    final owner = (d['vehicle_owner'] ?? '—').toString();
    final prevOwners = List<String>.from(d['previous_owners'] ?? []);

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _navy,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          owner,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
          overflow: TextOverflow.ellipsis,
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: Container(height: 4, color: _gold),
        ),
        actions: [
          // Pending requests badge
          StreamBuilder<QuerySnapshot>(
            stream:
                FirebaseFirestore.instance
                    .collection('ahv_entries')
                    .doc(widget.docId)
                    .collection('edit_history')
                    .where('status', isEqualTo: 'pending')
                    .snapshots(),
            builder: (_, snap) {
              final count = snap.data?.docs.length ?? 0;
              return Stack(
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.pending_actions,
                      color: Colors.white,
                    ),
                    tooltip: 'Pending Requests',
                    onPressed: _showPendingApprovals,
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
          IconButton(
            icon: const Icon(Icons.edit_outlined, color: Colors.white),
            tooltip: 'Edit',
            onPressed: () async {
              final ok = await _confirmPassword();
              if (ok && mounted) _showEditDialog();
            },
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Colors.white),
            onSelected: (v) {
              if (v == 'history') _showEditHistory();
              if (v == 'vehicles') _showOwnerVehicles();
              if (v == 'delete') _deleteRecord();
            },
            itemBuilder:
                (_) => [
                  const PopupMenuItem(
                    value: 'history',
                    child: Row(
                      children: [
                        Icon(Icons.history, size: 20),
                        SizedBox(width: 10),
                        Text('Edit History'),
                      ],
                    ),
                  ),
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
                        Icon(Icons.delete_outline, size: 20, color: Colors.red),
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
          // ── Header card ────────────────────────────────────────────────────
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.07),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            padding: const EdgeInsets.all(20),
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
                          color: Colors.blue.shade300,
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
                            border: Border.all(color: Colors.blue.shade200),
                          ),
                          child: const Padding(
                            padding: EdgeInsets.all(6),
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      )
                    else
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: GestureDetector(
                          onTap: _showImagePicker,
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: const BoxDecoration(
                              color: Colors.blue,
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
                if (prevOwners.isNotEmpty) ...[
                  const SizedBox(height: 6),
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
                          'Prev: ${prevOwners.last}',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.orange.shade700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  'Driver: ${d['driver_name'] ?? '—'}',
                  style: const TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _showOwnerVehicles,
                  icon: const Icon(Icons.directions_car, size: 16),
                  label: const Text("Show Owner's Vehicles"),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: Colors.blue.shade300),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ── Sections ──────────────────────────────────────────────────────
          _section('Vehicle Information', [
            _infoRow('Plate Number', d['plate_number'] ?? ''),
            _infoRow('MTOP #', d['mtop_number'] ?? ''),
            _infoRow('TODA Group', d['toda_group'] ?? ''),
            _infoRow('Color Coding', d['color_coding'] ?? ''),
            _infoRow('CR Number', d['cr_number'] ?? ''),
            _infoRow('From Route', d['from_route_zone'] ?? ''),
            _infoRow('To Route / Brgy', d['to_route_zone_barangay'] ?? ''),
            _infoRow('Make / Unit', d['make_unit_name'] ?? ''),
            _infoRow('N/R', d['nr'] ?? ''),
          ]),
          _section('Driver Information', [
            _infoRow('Driver Name', d['driver_name'] ?? ''),
            _infoRow('License #', d['driver_license_number'] ?? ''),
            _infoRow('Expiration', d['driver_license_expiration_date'] ?? ''),
          ]),
          _section('Registration', [
            _infoRow(
              'Registered At',
              _fmt(d['registered_at'] ?? d['created_at']),
            ),
          ]),
          if (prevOwners.isNotEmpty)
            _section('Previous Owners', [
              ...prevOwners.reversed.map(
                (o) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      const Icon(Icons.history, size: 14, color: Colors.grey),
                      const SizedBox(width: 8),
                      Text(o, style: const TextStyle(fontSize: 13)),
                    ],
                  ),
                ),
              ),
            ]),

          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
