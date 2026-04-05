import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';

// ─────────────────────────────────────────────
//  COLORS
// ─────────────────────────────────────────────
class _C {
  static const primary = Color(0xFF1565C0);
  static const accent = Color(0xFF42A5F5);
  static const danger = Color(0xFFD32F2F);
  static const warn = Color(0xFFF57C00);
  static const success = Color(0xFF2E7D32);
  static const bg = Color(0xFFF0F4F8);
  static const card = Color(0xFFFFFFFF);
  static const border = Color(0xFFCFD8DC);
  static const textDark = Color(0xFF1A237E);
  static const textGrey = Color(0xFF607D8B);
}

// Case-insensitive normalize
String _normalize(String s) =>
    s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

// ═════════════════════════════════════════════
//  FETCH DROPDOWN LISTS FROM FIRESTORE
// ═════════════════════════════════════════════
Future<List<String>> _fetchList(String collection) async {
  final snap = await FirebaseFirestore.instance.collection(collection).get();
  final list =
      snap.docs
          .map((d) => d['name']?.toString() ?? '')
          .where((s) => s.isNotEmpty)
          .toList()
        ..sort();
  return list;
}

// ═════════════════════════════════════════════
//  PASSWORD CONFIRMATION DIALOG
// ═════════════════════════════════════════════
Future<void> _confirmThenAct(
  BuildContext context, {
  required bool isDelete,
  required VoidCallback onConfirmed,
}) async {
  final passCtrl = TextEditingController();
  bool obscure = true;
  String? error;

  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder:
        (ctx) => StatefulBuilder(
          builder:
              (ctx, setS) => AlertDialog(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                title: Row(
                  children: [
                    Icon(
                      isDelete ? Icons.delete_forever : Icons.edit_outlined,
                      color: isDelete ? _C.danger : _C.primary,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      isDelete ? 'Confirm Delete' : 'Confirm Edit',
                      style: TextStyle(
                        color: isDelete ? _C.danger : _C.primary,
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                      ),
                    ),
                  ],
                ),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: (isDelete ? _C.danger : _C.primary).withOpacity(
                          0.07,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        isDelete
                            ? '⚠️  This will PERMANENTLY delete this record.\n\nThis action cannot be undone.'
                            : 'ℹ️  Enter your password to edit this record.',
                        style: TextStyle(
                          color: isDelete ? _C.danger : _C.textGrey,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Your Password',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _C.textGrey,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: passCtrl,
                      obscureText: obscure,
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: 'Enter your password…',
                        filled: true,
                        fillColor: _C.bg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        errorText: error,
                        suffixIcon: IconButton(
                          icon: Icon(
                            obscure ? Icons.visibility_off : Icons.visibility,
                            color: _C.textGrey,
                          ),
                          onPressed: () => setS(() => obscure = !obscure),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(color: _C.textGrey),
                    ),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isDelete ? _C.danger : _C.primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: () async {
                      final user = FirebaseAuth.instance.currentUser;
                      if (user == null || user.email == null) {
                        setS(() => error = 'No user signed in.');
                        return;
                      }
                      try {
                        final cred = EmailAuthProvider.credential(
                          email: user.email!,
                          password: passCtrl.text,
                        );
                        await user.reauthenticateWithCredential(cred);
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } on FirebaseAuthException catch (e) {
                        final msg = switch (e.code) {
                          'wrong-password' => 'Incorrect password. Try again.',
                          'invalid-credential' =>
                            'Incorrect password. Try again.',
                          'too-many-requests' =>
                            'Too many attempts. Please wait.',
                          _ => e.message ?? 'Authentication failed.',
                        };
                        setS(() => error = msg);
                      }
                    },
                    child: Text(
                      isDelete ? 'Delete' : 'Proceed to Edit',
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                ],
              ),
        ),
  );

  passCtrl.dispose();
  if (confirmed == true) onConfirmed();
}

// ═════════════════════════════════════════════
//  MAIN PAGE
// ═════════════════════════════════════════════
class AhvFormPage extends StatelessWidget {
  const AhvFormPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _C.bg,
      appBar: AppBar(
        backgroundColor: _C.primary,
        foregroundColor: Colors.white,
        elevation: 2,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Registration',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            Text(
              'Accredited For-Hire Vehicle',
              style: TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
      ),
      body: const _AddEntryForm(),
    );
  }
}

// ═════════════════════════════════════════════
//  ADD ENTRY FORM
// ═════════════════════════════════════════════
class _AddEntryForm extends StatefulWidget {
  const _AddEntryForm();
  @override
  State<_AddEntryForm> createState() => _AddEntryFormState();
}

class _AddEntryFormState extends State<_AddEntryForm> {
  final _formKey = GlobalKey<FormState>();

  final _ownerFirst = TextEditingController();
  final _ownerMiddle = TextEditingController();
  final _ownerLast = TextEditingController();
  final _driverFirst = TextEditingController();
  final _driverMiddle = TextEditingController();
  final _driverLast = TextEditingController();
  final _mtop = TextEditingController();
  final _license = TextEditingController();
  final _makeUnit = TextEditingController();
  final _cr = TextEditingController();
  final _plate = TextEditingController();
  final _nr = TextEditingController();

  String? _colorCoding, _todaGroup, _fromRoute, _toRoute;

  List<String> _colorList = [];
  List<String> _todaList = [];
  List<String> _routeList = [];
  bool _listsLoaded = false;

  DateTime? _licenseExp;
  bool _isSaving = false;
  final _scrollCtrl = ScrollController();

  // ── Owner photo ──────────────────────────────
  File? _ownerPhoto;
  String? _ownerPhotoUrl;
  final _picker = ImagePicker();

  // ── Duplicate / limit flags ──────────────────
  bool _ownerLimitReached = false;
  bool _ownerDuplicate = false;
  int _ownerCount = 0;
  bool _driverDuplicate = false;
  bool _licenseDuplicate = false;
  bool _crDuplicate = false;
  bool _plateDuplicate = false;

  Timer? _ownerTimer, _driverTimer, _licenseTimer, _crTimer, _plateTimer;

  final _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  @override
  void initState() {
    super.initState();
    _loadLists();
  }

  Future<void> _loadLists() async {
    final results = await Future.wait([
      _fetchList('color_coding'),
      _fetchList('toda_groups'),
      _fetchList('routes'),
    ]);
    if (mounted) {
      setState(() {
        _colorList = results[0];
        _todaList = results[1];
        _routeList = results[2];
        _listsLoaded = true;
      });
    }
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _ownerTimer?.cancel();
    _driverTimer?.cancel();
    _licenseTimer?.cancel();
    _crTimer?.cancel();
    _plateTimer?.cancel();
    for (final c in [
      _ownerFirst,
      _ownerMiddle,
      _ownerLast,
      _driverFirst,
      _driverMiddle,
      _driverLast,
      _mtop,
      _license,
      _makeUnit,
      _cr,
      _plate,
      _nr,
    ])
      c.dispose();
    super.dispose();
  }

  String get _fullOwner => [
    _ownerFirst.text.trim(),
    _ownerMiddle.text.trim(),
    _ownerLast.text.trim(),
  ].where((s) => s.isNotEmpty).join(' ');

  String get _fullDriver => [
    _driverFirst.text.trim(),
    _driverMiddle.text.trim(),
    _driverLast.text.trim(),
  ].where((s) => s.isNotEmpty).join(' ');

  String get _expStr =>
      _licenseExp == null
          ? ''
          : '${_licenseExp!.day} ${_months[_licenseExp!.month - 1]} ${_licenseExp!.year}';

  // ── Pick owner photo ─────────────────────────
  Future<void> _pickOwnerPhoto() async {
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
                  leading: const Icon(Icons.camera_alt, color: _C.primary),
                  title: const Text('Take Photo'),
                  onTap: () async {
                    Navigator.pop(context);
                    final x = await _picker.pickImage(
                      source: ImageSource.camera,
                      imageQuality: 80,
                    );
                    if (x != null) setState(() => _ownerPhoto = File(x.path));
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library, color: _C.primary),
                  title: const Text('Choose from Gallery'),
                  onTap: () async {
                    Navigator.pop(context);
                    final x = await _picker.pickImage(
                      source: ImageSource.gallery,
                      imageQuality: 80,
                    );
                    if (x != null) setState(() => _ownerPhoto = File(x.path));
                  },
                ),
                if (_ownerPhoto != null)
                  ListTile(
                    leading: const Icon(Icons.delete_outline, color: _C.danger),
                    title: const Text(
                      'Remove Photo',
                      style: TextStyle(color: _C.danger),
                    ),
                    onTap: () {
                      Navigator.pop(context);
                      setState(() => _ownerPhoto = null);
                    },
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
    );
  }

  // ── Owner check: first + middle + last ───────
  void _checkOwner() {
    _ownerTimer?.cancel();
    final f = _ownerFirst.text.trim();
    final m = _ownerMiddle.text.trim();
    final l = _ownerLast.text.trim();
    if (f.isEmpty && l.isEmpty) {
      setState(() {
        _ownerDuplicate = false;
        _ownerLimitReached = false;
        _ownerCount = 0;
      });
      return;
    }
    _ownerTimer = Timer(const Duration(milliseconds: 600), () async {
      final norm = _normalize('$f${m.isNotEmpty ? ' $m' : ''} $l');
      if (norm.trim().length < 3) return;
      final q =
          await FirebaseFirestore.instance
              .collection('ahv_entries')
              .where('vehicle_owner_normalized', isEqualTo: norm)
              .get();
      if (mounted) {
        setState(() {
          _ownerCount = q.docs.length;
          _ownerDuplicate = _ownerCount > 0;
          _ownerLimitReached = _ownerCount >= 3;
        });
      }
    });
  }

  // ── Driver check: first + middle + last ──────
  void _checkDriver() {
    _driverTimer?.cancel();
    final f = _driverFirst.text.trim();
    final m = _driverMiddle.text.trim();
    final l = _driverLast.text.trim();
    if (f.isEmpty && l.isEmpty) {
      setState(() => _driverDuplicate = false);
      return;
    }
    _driverTimer = Timer(const Duration(milliseconds: 600), () async {
      final norm = _normalize('$f${m.isNotEmpty ? ' $m' : ''} $l');
      if (norm.trim().length < 3) return;
      final q =
          await FirebaseFirestore.instance
              .collection('ahv_entries')
              .where('driver_name_normalized', isEqualTo: norm)
              .limit(1)
              .get();
      if (mounted) setState(() => _driverDuplicate = q.docs.isNotEmpty);
    });
  }

  // ── License check ─────────────────────────────
  void _checkLicense() {
    _licenseTimer?.cancel();
    final lic = _license.text.trim();
    if (lic.isEmpty) {
      setState(() => _licenseDuplicate = false);
      return;
    }
    _licenseTimer = Timer(const Duration(milliseconds: 600), () async {
      final norm = _normalize(lic);
      if (norm.length < 4) return;
      final q =
          await FirebaseFirestore.instance
              .collection('ahv_entries')
              .where('driver_license_number_normalized', isEqualTo: norm)
              .limit(1)
              .get();
      if (mounted) setState(() => _licenseDuplicate = q.docs.isNotEmpty);
    });
  }

  // ── CR number check ───────────────────────────
  void _checkCr() {
    _crTimer?.cancel();
    final cr = _cr.text.trim();
    if (cr.isEmpty) {
      setState(() => _crDuplicate = false);
      return;
    }
    _crTimer = Timer(const Duration(milliseconds: 600), () async {
      final norm = _normalize(cr);
      final q =
          await FirebaseFirestore.instance
              .collection('ahv_entries')
              .where('cr_number_normalized', isEqualTo: norm)
              .limit(1)
              .get();
      if (mounted) setState(() => _crDuplicate = q.docs.isNotEmpty);
    });
  }

  // ── Plate number check ────────────────────────
  void _checkPlate() {
    _plateTimer?.cancel();
    final plate = _plate.text.trim();
    if (plate.isEmpty) {
      setState(() => _plateDuplicate = false);
      return;
    }
    _plateTimer = Timer(const Duration(milliseconds: 600), () async {
      final norm = _normalize(plate);
      final q =
          await FirebaseFirestore.instance
              .collection('ahv_entries')
              .where('plate_number_normalized', isEqualTo: norm)
              .limit(1)
              .get();
      if (mounted) setState(() => _plateDuplicate = q.docs.isNotEmpty);
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    int y = _licenseExp?.year ?? now.year;
    int m = _licenseExp?.month ?? now.month;
    int d = _licenseExp?.day ?? now.day;

    await showDialog(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder: (ctx, setS) {
              int maxD = DateTime(y, m + 1, 0).day;
              if (d > maxD) d = maxD;
              return Dialog(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Pick Expiration Date',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: _C.textDark,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.chevron_left),
                            onPressed: () => setS(() => y--),
                          ),
                          Text(
                            '$y',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: _C.primary,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.chevron_right),
                            onPressed: () => setS(() => y++),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 4,
                              childAspectRatio: 2.2,
                              crossAxisSpacing: 6,
                              mainAxisSpacing: 6,
                            ),
                        itemCount: 12,
                        itemBuilder: (_, i) {
                          final sel = m == i + 1;
                          return GestureDetector(
                            onTap: () => setS(() => m = i + 1),
                            child: Container(
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: sel ? _C.primary : _C.bg,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: sel ? _C.primary : _C.border,
                                ),
                              ),
                              child: Text(
                                _months[i].substring(0, 3),
                                style: TextStyle(
                                  color: sel ? Colors.white : _C.textGrey,
                                  fontWeight:
                                      sel ? FontWeight.bold : FontWeight.normal,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 7,
                              childAspectRatio: 1.1,
                              crossAxisSpacing: 4,
                              mainAxisSpacing: 4,
                            ),
                        itemCount: maxD,
                        itemBuilder: (_, i) {
                          final day = i + 1;
                          final sel = day == d;
                          return GestureDetector(
                            onTap: () => setS(() => d = day),
                            child: Container(
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: sel ? _C.accent : Colors.transparent,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                '$day',
                                style: TextStyle(
                                  color: sel ? Colors.white : _C.textDark,
                                  fontWeight:
                                      sel ? FontWeight.bold : FontWeight.normal,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('Cancel'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _C.primary,
                              ),
                              onPressed: () {
                                setState(() => _licenseExp = DateTime(y, m, d));
                                Navigator.pop(ctx);
                              },
                              child: const Text(
                                'Confirm',
                                style: TextStyle(color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
    );
  }

  bool get _canSave =>
      !_ownerLimitReached &&
      !_driverDuplicate &&
      !_licenseDuplicate &&
      !_crDuplicate &&
      !_plateDuplicate;

  Future<void> _save() async {
    // Scroll to top so user sees any validation errors from the beginning
    _scrollCtrl.animateTo(
      0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );

    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_ownerLimitReached) {
      _snack('Owner already has 3 registrations.', _C.danger);
      return;
    }
    if (_driverDuplicate) {
      _snack(
        'Driver already registered. Each driver must be unique.',
        _C.danger,
      );
      return;
    }
    if (_licenseDuplicate) {
      _snack('License number already registered.', _C.danger);
      return;
    }
    if (_crDuplicate) {
      _snack('CR number already registered.', _C.danger);
      return;
    }
    if (_plateDuplicate) {
      _snack('Plate number already registered.', _C.danger);
      return;
    }
    if (_licenseExp == null) {
      _snack('Please pick license expiration date.', _C.warn);
      return;
    }
    // Photo is always optional — no check needed

    setState(() => _isSaving = true);
    try {
      // Upload owner photo if selected
      String? photoUrl;
      if (_ownerPhoto != null) {
        final ref = FirebaseStorage.instance
            .ref()
            .child('owner_photos')
            .child(
              '${_normalize(_fullOwner).replaceAll(' ', '_')}_${DateTime.now().millisecondsSinceEpoch}.jpg',
            );
        final task = await ref.putFile(_ownerPhoto!);
        photoUrl = await task.ref.getDownloadURL();
      }

      final now = DateTime.now();
      await FirebaseFirestore.instance.collection('ahv_entries').add({
        'vehicle_owner': _fullOwner,
        'vehicle_owner_first_name': _ownerFirst.text.trim(),
        'vehicle_owner_middle_name': _ownerMiddle.text.trim(),
        'vehicle_owner_last_name': _ownerLast.text.trim(),
        'vehicle_owner_normalized': _normalize(_fullOwner),
        if (photoUrl != null) 'owner_photo_url': photoUrl,
        'from_route_zone': _fromRoute ?? '',
        'mtop_number': _mtop.text.trim(),
        'make_unit_name': _makeUnit.text.trim(),
        'cr_number': _cr.text.trim(),
        'cr_number_normalized': _normalize(_cr.text.trim()),
        'toda_group': _todaGroup,
        'to_route_zone_barangay': _toRoute ?? '',
        'color_coding': _colorCoding,
        'plate_number': _plate.text.trim(),
        'plate_number_normalized': _normalize(_plate.text.trim()),
        'nr': _nr.text.trim(),
        'driver_name': _fullDriver,
        'driver_first_name': _driverFirst.text.trim(),
        'driver_middle_name': _driverMiddle.text.trim(),
        'driver_last_name': _driverLast.text.trim(),
        'driver_license_number': _license.text.trim(),
        'driver_license_expiration_date': _expStr,
        'driver_license_expiration_timestamp': _licenseExp,
        'driver_name_normalized': _normalize(_fullDriver),
        'driver_license_number_normalized': _normalize(_license.text.trim()),
        'created_at': FieldValue.serverTimestamp(),
        'registered_at': Timestamp.fromDate(now),
        'registered_at_display':
            '${now.day} ${_months[now.month - 1]} ${now.year}  '
            '${now.hour.toString().padLeft(2, '0')}:'
            '${now.minute.toString().padLeft(2, '0')}:'
            '${now.second.toString().padLeft(2, '0')}',
      });
      _snack('Entry saved! ✓', _C.success);
      _clearAll();
    } catch (e) {
      _snack('Save failed: $e', _C.danger);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _clearAll() {
    _formKey.currentState?.reset();
    for (final c in [
      _ownerFirst,
      _ownerMiddle,
      _ownerLast,
      _driverFirst,
      _driverMiddle,
      _driverLast,
      _mtop,
      _license,
      _makeUnit,
      _cr,
      _plate,
      _nr,
    ])
      c.clear();
    setState(() {
      _licenseExp = null;
      _colorCoding = null;
      _todaGroup = null;
      _fromRoute = null;
      _toRoute = null;
      _ownerDuplicate = false;
      _ownerLimitReached = false;
      _ownerCount = 0;
      _driverDuplicate = false;
      _licenseDuplicate = false;
      _crDuplicate = false;
      _plateDuplicate = false;
      _ownerPhoto = null;
      _ownerPhotoUrl = null;
    });
  }

  void _snack(String msg, Color color) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(
    SnackBar(
      content: Text(msg),
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
  );

  // ── Save button label ─────────────────────────
  String get _saveLabel {
    if (_ownerLimitReached) return 'Owner Limit Reached';
    if (_driverDuplicate) return 'Duplicate Driver';
    if (_licenseDuplicate) return 'Duplicate License';
    if (_crDuplicate) return 'Duplicate CR Number';
    if (_plateDuplicate) return 'Duplicate Plate Number';
    return 'Save Entry';
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    if (!_listsLoaded) return const Center(child: CircularProgressIndicator());

    return SingleChildScrollView(
      controller: _scrollCtrl,
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Live clock ──────────────────────────
            _InfoTile(
              icon: Icons.access_time_rounded,
              label: 'Registration Date & Time (auto)',
              child: StreamBuilder<DateTime>(
                stream: Stream.periodic(
                  const Duration(seconds: 1),
                  (_) => DateTime.now(),
                ),
                initialData: now,
                builder: (_, snap) {
                  final t = snap.data ?? now;
                  return Text(
                    '${t.day} ${_months[t.month - 1]} ${t.year}  '
                    '${t.hour.toString().padLeft(2, '0')}:'
                    '${t.minute.toString().padLeft(2, '0')}:'
                    '${t.second.toString().padLeft(2, '0')}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: _C.primary,
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),

            // ── Vehicle Owner ────────────────────────
            _Section(
              icon: Icons.person,
              title: 'Vehicle Owner',
              color: _C.primary,
              children: [
                // ── Owner Photo ──
                Center(
                  child: Stack(
                    children: [
                      GestureDetector(
                        onTap: _pickOwnerPhoto,
                        child: Container(
                          width: 100,
                          height: 100,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: _C.primary, width: 2.5),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.1),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: ClipOval(
                            child:
                                _ownerPhoto != null
                                    ? Image.file(
                                      _ownerPhoto!,
                                      fit: BoxFit.cover,
                                      width: 100,
                                      height: 100,
                                    )
                                    : Container(
                                      color: _C.primary.withOpacity(0.08),
                                      child: const Icon(
                                        Icons.person,
                                        size: 50,
                                        color: _C.primary,
                                      ),
                                    ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 2,
                        right: 2,
                        child: GestureDetector(
                          onTap: _pickOwnerPhoto,
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: _C.primary,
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
                    onPressed: _pickOwnerPhoto,
                    style: TextButton.styleFrom(foregroundColor: _C.primary),
                    child: Text(
                      _ownerPhoto != null
                          ? 'Change Photo'
                          : 'Add Owner Photo (optional)',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                // Duplicate banners
                if (_ownerLimitReached)
                  _Banner(
                    '⛔ This owner already has 3 registrations. No more allowed.',
                    _C.danger,
                  ),
                if (_ownerDuplicate && !_ownerLimitReached)
                  _Banner(
                    '⚠️ Owner has $_ownerCount registration(s). ${3 - _ownerCount} slot(s) left.',
                    _C.warn,
                  ),

                _row2(
                  _Field(
                    'First Name *',
                    _ownerFirst,
                    onChanged: (_) => _checkOwner(),
                    enabled: !_ownerLimitReached,
                    validator: (v) => v!.trim().isEmpty ? 'Required' : null,
                  ),
                  _Field(
                    'Last Name *',
                    _ownerLast,
                    onChanged: (_) => _checkOwner(),
                    enabled: !_ownerLimitReached,
                    validator: (v) => v!.trim().isEmpty ? 'Required' : null,
                  ),
                ),
                const SizedBox(height: 10),
                _Field(
                  'Middle Name (optional)',
                  _ownerMiddle,
                  onChanged: (_) => _checkOwner(),
                  enabled: !_ownerLimitReached,
                ),
                if (_ownerDuplicate || _ownerLimitReached) ...[
                  const SizedBox(height: 8),
                  _SlotsBar(used: _ownerCount),
                ],
              ],
            ),

            // ── Route & Vehicle ──────────────────────
            _Section(
              icon: Icons.directions_car,
              title: 'Route & Vehicle Info',
              color: const Color(0xFF283593),
              children: [
                _row2(
                  _Dropdown(
                    'From Route Zone *',
                    _routeList,
                    _fromRoute,
                    onChanged: (v) => setState(() => _fromRoute = v),
                    validator: (v) => v == null ? 'Required' : null,
                  ),
                  _Field(
                    'MTOP # *',
                    _mtop,
                    validator: (v) => v!.trim().isEmpty ? 'Required' : null,
                  ),
                ),
                const SizedBox(height: 10),
                _row2(
                  _Field(
                    'Make / Unit Name *',
                    _makeUnit,
                    validator: (v) => v!.trim().isEmpty ? 'Required' : null,
                  ),
                  // CR with duplicate check
                  _DuplicateField(
                    label: 'CR # *',
                    ctrl: _cr,
                    isDuplicate: _crDuplicate,
                    onChanged: (_) => _checkCr(),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return 'Required';
                      if (_crDuplicate) return 'Already registered';
                      return null;
                    },
                  ),
                ),
                const SizedBox(height: 10),
                _row2(
                  // Plate with duplicate check
                  _DuplicateField(
                    label: 'Plate Number *',
                    ctrl: _plate,
                    isDuplicate: _plateDuplicate,
                    caps: TextCapitalization.characters,
                    onChanged: (_) => _checkPlate(),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return 'Required';
                      if (_plateDuplicate) return 'Already registered';
                      return null;
                    },
                  ),
                  _Dropdown(
                    'TODA Group *',
                    _todaList,
                    _todaGroup,
                    onChanged: (v) => setState(() => _todaGroup = v),
                    validator: (v) => v == null ? 'Required' : null,
                  ),
                ),
                const SizedBox(height: 10),
                _row2(
                  _Dropdown(
                    'To Route Zone / Brgy *',
                    _routeList,
                    _toRoute,
                    onChanged: (v) => setState(() => _toRoute = v),
                    validator: (v) => v == null ? 'Required' : null,
                  ),
                  _Dropdown(
                    'Color Coding *',
                    _colorList,
                    _colorCoding,
                    onChanged: (v) => setState(() => _colorCoding = v),
                    validator: (v) => v == null ? 'Required' : null,
                  ),
                ),
                const SizedBox(height: 10),
                _Field(
                  'N/R *',
                  _nr,
                  validator: (v) => v!.trim().isEmpty ? 'Required' : null,
                ),
              ],
            ),

            // ── Driver Information ───────────────────
            _Section(
              icon: Icons.drive_eta,
              title: 'Driver Information',
              color: const Color(0xFF0D47A1),
              children: [
                if (_driverDuplicate)
                  _Banner(
                    '⛔ A driver with this name already exists. Each driver must be unique.',
                    _C.danger,
                  ),

                _row2(
                  _Field(
                    'First Name *',
                    _driverFirst,
                    onChanged: (_) => _checkDriver(),
                    validator: (v) => v!.trim().isEmpty ? 'Required' : null,
                  ),
                  _Field(
                    'Last Name *',
                    _driverLast,
                    onChanged: (_) => _checkDriver(),
                    validator: (v) => v!.trim().isEmpty ? 'Required' : null,
                  ),
                ),
                const SizedBox(height: 10),
                _Field(
                  'Middle Name (optional)',
                  _driverMiddle,
                  onChanged: (_) => _checkDriver(),
                ),
                const SizedBox(height: 10),

                if (_licenseDuplicate)
                  _Banner(
                    '⛔ License number already registered. Must be unique.',
                    _C.danger,
                  ),

                // License with duplicate indicator
                _DuplicateField(
                  label: "Driver's License # *",
                  ctrl: _license,
                  isDuplicate: _licenseDuplicate,
                  caps: TextCapitalization.characters,
                  onChanged: (_) {
                    _checkLicense();
                    setState(() {});
                  },
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Required';
                    if (_licenseDuplicate) return 'Already registered';
                    return null;
                  },
                ),
                const SizedBox(height: 10),

                // Date picker
                GestureDetector(
                  onTap: _pickDate,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: _C.bg,
                      border: Border.all(color: _C.border, width: 1.5),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.event, color: _C.textGrey, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _licenseExp == null
                                ? 'Tap to pick license expiry date *'
                                : _expStr,
                            style: TextStyle(
                              color:
                                  _licenseExp == null
                                      ? _C.textGrey
                                      : _C.textDark,
                              fontSize: 14,
                              fontWeight:
                                  _licenseExp == null
                                      ? FontWeight.normal
                                      : FontWeight.bold,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _C.primary,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'Pick',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 8),

            // ── Save button ──────────────────────────
            SizedBox(
              width: double.infinity,
              height: 52,
              child:
                  _isSaving
                      ? const Center(child: CircularProgressIndicator())
                      : ElevatedButton.icon(
                        onPressed: _canSave ? _save : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _C.primary,
                          disabledBackgroundColor: Colors.grey.shade300,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.save, color: Colors.white),
                        label: Text(
                          _saveLabel,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════
//  RECORD CARD
// ═════════════════════════════════════════════
class _RecordCard extends StatefulWidget {
  final String docId;
  final Map<String, dynamic> data;
  const _RecordCard({required this.docId, required this.data});
  @override
  State<_RecordCard> createState() => _RecordCardState();
}

class _RecordCardState extends State<_RecordCard> {
  bool _showHistory = false;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final docId = widget.docId;
    final owner = (data['vehicle_owner'] ?? '—').toString();
    final driver = (data['driver_name'] ?? '—').toString();
    final plate = (data['plate_number'] ?? '—').toString();
    final license = (data['driver_license_number'] ?? '—').toString();
    final regDate = (data['registered_at_display'] ?? '—').toString();
    final mtop = (data['mtop_number'] ?? '—').toString();
    final toda = (data['toda_group'] ?? '—').toString();
    final photoUrl = (data['owner_photo_url'] ?? '').toString();

    final rawHistory = (data['change_history'] as List<dynamic>?) ?? [];
    final history =
        rawHistory.map((e) => e as Map<String, dynamic>).toList()..sort((a, b) {
          final ta = a['changed_at'] as Timestamp?;
          final tb = b['changed_at'] as Timestamp?;
          if (ta == null || tb == null) return 0;
          return tb.compareTo(ta);
        });

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // Owner avatar — photo if available, else letter
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: _C.primary, width: 2),
                  ),
                  child: ClipOval(
                    child:
                        photoUrl.isNotEmpty
                            ? Image.network(
                              photoUrl,
                              fit: BoxFit.cover,
                              errorBuilder:
                                  (_, __, ___) => _letterAvatar(owner),
                            )
                            : _letterAvatar(owner),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        owner,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: _C.textDark,
                        ),
                      ),
                      Text(
                        'Driver: $driver',
                        style: const TextStyle(
                          color: _C.textGrey,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Tooltip(
                  message: 'Edit record',
                  child: IconButton(
                    icon: const Icon(Icons.edit_outlined, color: _C.primary),
                    onPressed:
                        () => _confirmThenAct(
                          context,
                          isDelete: false,
                          onConfirmed:
                              () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder:
                                      (_) => _EditEntryPage(
                                        docId: docId,
                                        data: data,
                                      ),
                                ),
                              ),
                        ),
                  ),
                ),
                Tooltip(
                  message: 'Delete record',
                  child: IconButton(
                    icon: const Icon(Icons.delete_outline, color: _C.danger),
                    onPressed:
                        () => _confirmThenAct(
                          context,
                          isDelete: true,
                          onConfirmed: () async {
                            await FirebaseFirestore.instance
                                .collection('ahv_entries')
                                .doc(docId)
                                .delete();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Record deleted.'),
                                backgroundColor: _C.danger,
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                        ),
                  ),
                ),
              ],
            ),
            const Divider(height: 14),
            Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                _detail(Icons.confirmation_number_outlined, 'Plate', plate),
                _detail(Icons.credit_card_outlined, 'License', license),
                _detail(Icons.tag, 'MTOP', mtop),
                _detail(Icons.groups_outlined, 'TODA', toda),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.access_time, size: 13, color: _C.textGrey),
                const SizedBox(width: 4),
                Text(
                  regDate,
                  style: const TextStyle(fontSize: 11, color: _C.textGrey),
                ),
              ],
            ),
            if (history.isNotEmpty) ...[
              const SizedBox(height: 8),
              GestureDetector(
                onTap: () => setState(() => _showHistory = !_showHistory),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3E0),
                    border: Border.all(color: _C.warn.withOpacity(0.4)),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.history, size: 14, color: _C.warn),
                      const SizedBox(width: 6),
                      Text(
                        '${history.length} previous change${history.length == 1 ? '' : 's'} — tap to view',
                        style: const TextStyle(
                          fontSize: 12,
                          color: _C.warn,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      Icon(
                        _showHistory ? Icons.expand_less : Icons.expand_more,
                        size: 16,
                        color: _C.warn,
                      ),
                    ],
                  ),
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child:
                    _showHistory
                        ? Padding(
                          key: const ValueKey('hist_on'),
                          padding: const EdgeInsets.only(top: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children:
                                history.map((h) {
                                  final isOwner = (h['type'] ?? '') == 'owner';
                                  final prev =
                                      (h['previous_value'] ?? '—').toString();
                                  final next =
                                      (h['new_value'] ?? '—').toString();
                                  final dateStr =
                                      (h['changed_at_display'] ?? '—')
                                          .toString();
                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 6),
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: _C.bg,
                                      border: Border.all(color: _C.border),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 7,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color:
                                                    isOwner
                                                        ? _C.primary
                                                            .withOpacity(0.12)
                                                        : _C.success
                                                            .withOpacity(0.12),
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                isOwner
                                                    ? '👤 Owner changed'
                                                    : '🚗 Driver changed',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                  color:
                                                      isOwner
                                                          ? _C.primary
                                                          : _C.success,
                                                ),
                                              ),
                                            ),
                                            const Spacer(),
                                            Text(
                                              dateStr,
                                              style: const TextStyle(
                                                fontSize: 10,
                                                color: _C.textGrey,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  const Text(
                                                    'Previous',
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      color: _C.textGrey,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    prev,
                                                    style: const TextStyle(
                                                      fontSize: 13,
                                                      color: _C.danger,
                                                      decoration:
                                                          TextDecoration
                                                              .lineThrough,
                                                      decorationColor:
                                                          _C.danger,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const Padding(
                                              padding: EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 2,
                                              ),
                                              child: Icon(
                                                Icons.arrow_forward,
                                                size: 14,
                                                color: _C.textGrey,
                                              ),
                                            ),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  const Text(
                                                    'New',
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      color: _C.textGrey,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    next,
                                                    style: const TextStyle(
                                                      fontSize: 13,
                                                      color: _C.success,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                }).toList(),
                          ),
                        )
                        : const SizedBox.shrink(key: ValueKey('hist_off')),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _letterAvatar(String name) => Container(
    color: _C.primary.withOpacity(0.15),
    child: Center(
      child: Text(
        name.isNotEmpty ? name[0].toUpperCase() : '?',
        style: const TextStyle(
          color: _C.primary,
          fontWeight: FontWeight.bold,
          fontSize: 18,
        ),
      ),
    ),
  );

  Widget _detail(IconData icon, String label, String value) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 13, color: _C.textGrey),
      const SizedBox(width: 3),
      Text(
        '$label: ',
        style: const TextStyle(fontSize: 12, color: _C.textGrey),
      ),
      Text(
        value,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: _C.textDark,
        ),
      ),
    ],
  );
}

// ═════════════════════════════════════════════
//  EDIT PAGE
// ═════════════════════════════════════════════
class _EditEntryPage extends StatefulWidget {
  final String docId;
  final Map<String, dynamic> data;
  const _EditEntryPage({required this.docId, required this.data});
  @override
  State<_EditEntryPage> createState() => _EditEntryPageState();
}

class _EditEntryPageState extends State<_EditEntryPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _ownerFirst, _ownerMiddle, _ownerLast;
  late final TextEditingController _driverFirst, _driverMiddle, _driverLast;
  late final TextEditingController _mtop, _license, _makeUnit, _cr, _plate, _nr;

  String? _colorCoding, _todaGroup, _fromRoute, _toRoute;

  List<String> _colorList = [], _todaList = [], _routeList = [];
  bool _listsLoaded = false;
  bool _isSaving = false;
  final _editScrollCtrl = ScrollController();

  // Edit-time duplicate checks (skip current doc)
  bool _crDuplicate = false;
  bool _plateDuplicate = false;
  Timer? _crTimer, _plateTimer;

  // Owner photo for edit
  File? _ownerPhoto;
  String? _existingPhotoUrl;
  final _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    final d = widget.data;
    _ownerFirst = TextEditingController(
      text: d['vehicle_owner_first_name'] ?? '',
    );
    _ownerMiddle = TextEditingController(
      text: d['vehicle_owner_middle_name'] ?? '',
    );
    _ownerLast = TextEditingController(
      text: d['vehicle_owner_last_name'] ?? '',
    );
    _driverFirst = TextEditingController(text: d['driver_first_name'] ?? '');
    _driverMiddle = TextEditingController(text: d['driver_middle_name'] ?? '');
    _driverLast = TextEditingController(text: d['driver_last_name'] ?? '');
    _mtop = TextEditingController(text: d['mtop_number'] ?? '');
    _license = TextEditingController(text: d['driver_license_number'] ?? '');
    _makeUnit = TextEditingController(text: d['make_unit_name'] ?? '');
    _cr = TextEditingController(text: d['cr_number'] ?? '');
    _plate = TextEditingController(text: d['plate_number'] ?? '');
    _nr = TextEditingController(text: d['nr'] ?? '');
    _colorCoding = d['color_coding']?.toString();
    _todaGroup = d['toda_group']?.toString();
    _fromRoute = d['from_route_zone']?.toString();
    _toRoute = d['to_route_zone_barangay']?.toString();
    _existingPhotoUrl = d['owner_photo_url']?.toString();
    _loadLists();
  }

  Future<void> _loadLists() async {
    final results = await Future.wait([
      _fetchList('color_coding'),
      _fetchList('toda_groups'),
      _fetchList('routes'),
    ]);
    if (mounted) {
      setState(() {
        _colorList = results[0];
        _todaList = results[1];
        _routeList = results[2];
        if (_colorCoding != null && !_colorList.contains(_colorCoding))
          _colorCoding = null;
        if (_todaGroup != null && !_todaList.contains(_todaGroup))
          _todaGroup = null;
        if (_fromRoute != null && !_routeList.contains(_fromRoute))
          _fromRoute = null;
        if (_toRoute != null && !_routeList.contains(_toRoute)) _toRoute = null;
        _listsLoaded = true;
      });
    }
  }

  @override
  void dispose() {
    _editScrollCtrl.dispose();
    _crTimer?.cancel();
    _plateTimer?.cancel();
    for (final c in [
      _ownerFirst,
      _ownerMiddle,
      _ownerLast,
      _driverFirst,
      _driverMiddle,
      _driverLast,
      _mtop,
      _license,
      _makeUnit,
      _cr,
      _plate,
      _nr,
    ])
      c.dispose();
    super.dispose();
  }

  String get _fullOwner => [
    _ownerFirst.text.trim(),
    _ownerMiddle.text.trim(),
    _ownerLast.text.trim(),
  ].where((s) => s.isNotEmpty).join(' ');

  String get _fullDriver => [
    _driverFirst.text.trim(),
    _driverMiddle.text.trim(),
    _driverLast.text.trim(),
  ].where((s) => s.isNotEmpty).join(' ');

  // CR check — exclude current doc
  void _checkCr() {
    _crTimer?.cancel();
    final cr = _cr.text.trim();
    if (cr.isEmpty) {
      setState(() => _crDuplicate = false);
      return;
    }
    // Skip if unchanged
    if (_normalize(cr) ==
        _normalize(widget.data['cr_number']?.toString() ?? '')) {
      setState(() => _crDuplicate = false);
      return;
    }
    _crTimer = Timer(const Duration(milliseconds: 600), () async {
      final norm = _normalize(cr);
      final q =
          await FirebaseFirestore.instance
              .collection('ahv_entries')
              .where('cr_number_normalized', isEqualTo: norm)
              .limit(2)
              .get();
      final others = q.docs.where((d) => d.id != widget.docId).toList();
      if (mounted) setState(() => _crDuplicate = others.isNotEmpty);
    });
  }

  // Plate check — exclude current doc
  void _checkPlate() {
    _plateTimer?.cancel();
    final plate = _plate.text.trim();
    if (plate.isEmpty) {
      setState(() => _plateDuplicate = false);
      return;
    }
    if (_normalize(plate) ==
        _normalize(widget.data['plate_number']?.toString() ?? '')) {
      setState(() => _plateDuplicate = false);
      return;
    }
    _plateTimer = Timer(const Duration(milliseconds: 600), () async {
      final norm = _normalize(plate);
      final q =
          await FirebaseFirestore.instance
              .collection('ahv_entries')
              .where('plate_number_normalized', isEqualTo: norm)
              .limit(2)
              .get();
      final others = q.docs.where((d) => d.id != widget.docId).toList();
      if (mounted) setState(() => _plateDuplicate = others.isNotEmpty);
    });
  }

  Future<void> _pickOwnerPhoto() async {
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
                  leading: const Icon(Icons.camera_alt, color: _C.primary),
                  title: const Text('Take Photo'),
                  onTap: () async {
                    Navigator.pop(context);
                    final x = await _picker.pickImage(
                      source: ImageSource.camera,
                      imageQuality: 80,
                    );
                    if (x != null) setState(() => _ownerPhoto = File(x.path));
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library, color: _C.primary),
                  title: const Text('Choose from Gallery'),
                  onTap: () async {
                    Navigator.pop(context);
                    final x = await _picker.pickImage(
                      source: ImageSource.gallery,
                      imageQuality: 80,
                    );
                    if (x != null) setState(() => _ownerPhoto = File(x.path));
                  },
                ),
                if (_ownerPhoto != null ||
                    (_existingPhotoUrl?.isNotEmpty ?? false))
                  ListTile(
                    leading: const Icon(Icons.delete_outline, color: _C.danger),
                    title: const Text(
                      'Remove Photo',
                      style: TextStyle(color: _C.danger),
                    ),
                    onTap: () {
                      Navigator.pop(context);
                      setState(() {
                        _ownerPhoto = null;
                        _existingPhotoUrl = '';
                      });
                    },
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
    );
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_crDuplicate) {
      _showSnack('CR number already registered.', _C.danger);
      return;
    }
    if (_plateDuplicate) {
      _showSnack('Plate number already registered.', _C.danger);
      return;
    }

    setState(() => _isSaving = true);
    try {
      final now = DateTime.now();
      final prevOwner = (widget.data['vehicle_owner'] ?? '').toString().trim();
      final prevDriver = (widget.data['driver_name'] ?? '').toString().trim();
      final newOwner = _fullOwner.trim();
      final newDriver = _fullDriver.trim();

      final historyEntries = <Map<String, dynamic>>[];
      final dateTag =
          '${now.day} '
          '${['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][now.month - 1]}'
          ' ${now.year}  '
          '${now.hour.toString().padLeft(2, '0')}:'
          '${now.minute.toString().padLeft(2, '0')}';

      if (prevOwner.isNotEmpty && prevOwner != newOwner)
        historyEntries.add({
          'type': 'owner',
          'previous_value': prevOwner,
          'new_value': newOwner,
          'changed_at': Timestamp.fromDate(now),
          'changed_at_display': dateTag,
        });
      if (prevDriver.isNotEmpty && prevDriver != newDriver)
        historyEntries.add({
          'type': 'driver',
          'previous_value': prevDriver,
          'new_value': newDriver,
          'changed_at': Timestamp.fromDate(now),
          'changed_at_display': dateTag,
        });

      // Upload new photo if selected
      String? photoUrl = _existingPhotoUrl;
      if (_ownerPhoto != null) {
        final ref = FirebaseStorage.instance
            .ref()
            .child('owner_photos')
            .child(
              '${widget.docId}_${DateTime.now().millisecondsSinceEpoch}.jpg',
            );
        final task = await ref.putFile(_ownerPhoto!);
        photoUrl = await task.ref.getDownloadURL();
      }

      await FirebaseFirestore.instance
          .collection('ahv_entries')
          .doc(widget.docId)
          .update({
            'vehicle_owner': newOwner,
            'vehicle_owner_first_name': _ownerFirst.text.trim(),
            'vehicle_owner_middle_name': _ownerMiddle.text.trim(),
            'vehicle_owner_last_name': _ownerLast.text.trim(),
            'vehicle_owner_normalized': _normalize(newOwner),
            'owner_photo_url': photoUrl ?? '',
            'from_route_zone': _fromRoute ?? '',
            'mtop_number': _mtop.text.trim(),
            'make_unit_name': _makeUnit.text.trim(),
            'cr_number': _cr.text.trim(),
            'cr_number_normalized': _normalize(_cr.text.trim()),
            'toda_group': _todaGroup,
            'to_route_zone_barangay': _toRoute ?? '',
            'color_coding': _colorCoding,
            'plate_number': _plate.text.trim(),
            'plate_number_normalized': _normalize(_plate.text.trim()),
            'nr': _nr.text.trim(),
            'driver_name': newDriver,
            'driver_first_name': _driverFirst.text.trim(),
            'driver_middle_name': _driverMiddle.text.trim(),
            'driver_last_name': _driverLast.text.trim(),
            'driver_license_number': _license.text.trim(),
            'driver_name_normalized': _normalize(newDriver),
            'driver_license_number_normalized': _normalize(
              _license.text.trim(),
            ),
            'last_edited_at': FieldValue.serverTimestamp(),
            if (historyEntries.isNotEmpty)
              'change_history': FieldValue.arrayUnion(historyEntries),
          });

      if (mounted) {
        _showSnack('Record updated! ✓', _C.success);
        Navigator.pop(context);
      }
    } catch (e) {
      _showSnack('Update failed: $e', _C.danger);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showSnack(String msg, Color color) =>
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _C.bg,
    appBar: AppBar(
      title: const Text('Edit Record', style: TextStyle(color: Colors.white)),
      backgroundColor: _C.primary,
      iconTheme: const IconThemeData(color: Colors.white),
    ),
    body:
        !_listsLoaded
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    // Owner section with photo
                    _Section(
                      icon: Icons.person,
                      title: 'Vehicle Owner',
                      color: _C.primary,
                      children: [
                        Center(
                          child: Stack(
                            children: [
                              GestureDetector(
                                onTap: _pickOwnerPhoto,
                                child: Container(
                                  width: 90,
                                  height: 90,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: _C.primary,
                                      width: 2.5,
                                    ),
                                  ),
                                  child: ClipOval(child: _buildPhotoWidget()),
                                ),
                              ),
                              Positioned(
                                bottom: 2,
                                right: 2,
                                child: GestureDetector(
                                  onTap: _pickOwnerPhoto,
                                  child: Container(
                                    width: 26,
                                    height: 26,
                                    decoration: BoxDecoration(
                                      color: _C.primary,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 2,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.camera_alt,
                                      color: Colors.white,
                                      size: 13,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Center(
                          child: TextButton(
                            onPressed: _pickOwnerPhoto,
                            style: TextButton.styleFrom(
                              foregroundColor: _C.primary,
                            ),
                            child: const Text(
                              'Change Photo',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        _row2(
                          _Field(
                            'First Name *',
                            _ownerFirst,
                            validator:
                                (v) => v!.trim().isEmpty ? 'Required' : null,
                          ),
                          _Field(
                            'Last Name *',
                            _ownerLast,
                            validator:
                                (v) => v!.trim().isEmpty ? 'Required' : null,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _Field('Middle Name (optional)', _ownerMiddle),
                      ],
                    ),

                    _Section(
                      icon: Icons.directions_car,
                      title: 'Route & Vehicle Info',
                      color: const Color(0xFF283593),
                      children: [
                        _row2(
                          _Dropdown(
                            'From Route Zone *',
                            _routeList,
                            _fromRoute,
                            onChanged: (v) => setState(() => _fromRoute = v),
                            validator: (v) => v == null ? 'Required' : null,
                          ),
                          _Field(
                            'MTOP # *',
                            _mtop,
                            validator:
                                (v) => v!.trim().isEmpty ? 'Required' : null,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _row2(
                          _Field(
                            'Make / Unit Name *',
                            _makeUnit,
                            validator:
                                (v) => v!.trim().isEmpty ? 'Required' : null,
                          ),
                          _DuplicateField(
                            label: 'CR # *',
                            ctrl: _cr,
                            isDuplicate: _crDuplicate,
                            onChanged: (_) => _checkCr(),
                            validator: (v) {
                              if (v == null || v.trim().isEmpty)
                                return 'Required';
                              if (_crDuplicate) return 'Already registered';
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(height: 10),
                        _row2(
                          _DuplicateField(
                            label: 'Plate Number *',
                            ctrl: _plate,
                            isDuplicate: _plateDuplicate,
                            caps: TextCapitalization.characters,
                            onChanged: (_) => _checkPlate(),
                            validator: (v) {
                              if (v == null || v.trim().isEmpty)
                                return 'Required';
                              if (_plateDuplicate) return 'Already registered';
                              return null;
                            },
                          ),
                          _Dropdown(
                            'TODA Group *',
                            _todaList,
                            _todaGroup,
                            onChanged: (v) => setState(() => _todaGroup = v),
                            validator: (v) => v == null ? 'Required' : null,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _row2(
                          _Dropdown(
                            'To Route Zone / Brgy *',
                            _routeList,
                            _toRoute,
                            onChanged: (v) => setState(() => _toRoute = v),
                            validator: (v) => v == null ? 'Required' : null,
                          ),
                          _Dropdown(
                            'Color Coding *',
                            _colorList,
                            _colorCoding,
                            onChanged: (v) => setState(() => _colorCoding = v),
                            validator: (v) => v == null ? 'Required' : null,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _Field(
                          'N/R *',
                          _nr,
                          validator:
                              (v) => v!.trim().isEmpty ? 'Required' : null,
                        ),
                      ],
                    ),

                    _Section(
                      icon: Icons.drive_eta,
                      title: 'Driver Information',
                      color: const Color(0xFF0D47A1),
                      children: [
                        _row2(
                          _Field(
                            'First Name *',
                            _driverFirst,
                            validator:
                                (v) => v!.trim().isEmpty ? 'Required' : null,
                          ),
                          _Field(
                            'Last Name *',
                            _driverLast,
                            validator:
                                (v) => v!.trim().isEmpty ? 'Required' : null,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _Field('Middle Name (optional)', _driverMiddle),
                        const SizedBox(height: 10),
                        _Field(
                          'License # *',
                          _license,
                          caps: TextCapitalization.characters,
                          validator:
                              (v) => v!.trim().isEmpty ? 'Required' : null,
                        ),
                      ],
                    ),

                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child:
                          _isSaving
                              ? const Center(child: CircularProgressIndicator())
                              : ElevatedButton.icon(
                                onPressed: _save,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _C.primary,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.save,
                                  color: Colors.white,
                                ),
                                label: const Text(
                                  'Save Changes',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
  );

  Widget _buildPhotoWidget() {
    if (_ownerPhoto != null) {
      return Image.file(_ownerPhoto!, fit: BoxFit.cover, width: 90, height: 90);
    }
    if (_existingPhotoUrl != null && _existingPhotoUrl!.isNotEmpty) {
      return Image.network(
        _existingPhotoUrl!,
        fit: BoxFit.cover,
        width: 90,
        height: 90,
        errorBuilder: (_, __, ___) => _defaultAvatar(),
      );
    }
    return _defaultAvatar();
  }

  Widget _defaultAvatar() => Container(
    color: _C.primary.withOpacity(0.08),
    child: const Icon(Icons.person, size: 44, color: _C.primary),
  );
}

// ═════════════════════════════════════════════
//  DUPLICATE-AWARE FIELD WIDGET
// ═════════════════════════════════════════════
class _DuplicateField extends StatelessWidget {
  final String label;
  final TextEditingController ctrl;
  final bool isDuplicate;
  final void Function(String) onChanged;
  final String? Function(String?)? validator;
  final TextCapitalization caps;

  const _DuplicateField({
    required this.label,
    required this.ctrl,
    required this.isDuplicate,
    required this.onChanged,
    this.validator,
    this.caps = TextCapitalization.words,
  });

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: ctrl,
    textCapitalization: caps,
    onChanged: onChanged,
    decoration: InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: _C.textGrey, fontSize: 13),
      filled: true,
      fillColor: isDuplicate ? _C.danger.withOpacity(0.05) : _C.bg,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _C.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(
          color: isDuplicate ? _C.danger : _C.border,
          width: 1.5,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _C.primary, width: 2),
      ),
      suffixIcon:
          ctrl.text.trim().isEmpty
              ? null
              : Icon(
                isDuplicate ? Icons.cancel : Icons.check_circle,
                color: isDuplicate ? _C.danger : _C.success,
              ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    ),
    validator: validator,
  );
}

// ═════════════════════════════════════════════
//  SHARED WIDGETS
// ═════════════════════════════════════════════
class _Section extends StatelessWidget {
  final IconData icon;
  final String title;
  final Color color;
  final List<Widget> children;
  const _Section({
    required this.icon,
    required this.title,
    required this.color,
    required this.children,
  });

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    decoration: BoxDecoration(
      color: _C.card,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _C.border),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.05),
          blurRadius: 8,
          offset: const Offset(0, 3),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: color,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(13)),
          ),
          child: Row(
            children: [
              Icon(icon, color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(children: children),
        ),
      ],
    ),
  );
}

class _Field extends StatelessWidget {
  final String label;
  final TextEditingController ctrl;
  final String? Function(String?)? validator;
  final void Function(String)? onChanged;
  final bool enabled;
  final TextCapitalization caps;
  const _Field(
    this.label,
    this.ctrl, {
    this.validator,
    this.onChanged,
    this.enabled = true,
    this.caps = TextCapitalization.words,
  });

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: ctrl,
    enabled: enabled,
    textCapitalization: caps,
    decoration: InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: _C.textGrey, fontSize: 13),
      filled: true,
      fillColor: enabled ? _C.bg : Colors.grey.shade100,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _C.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _C.border, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _C.primary, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    ),
    validator: validator,
    onChanged: onChanged,
  );
}

class _Dropdown extends StatelessWidget {
  final String label;
  final List<String> items;
  final String? value;
  final void Function(String?) onChanged;
  final String? Function(String?)? validator;
  const _Dropdown(
    this.label,
    this.items,
    this.value, {
    required this.onChanged,
    this.validator,
  });

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    value: (value != null && items.contains(value)) ? value : null,
    decoration: InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: _C.textGrey, fontSize: 13),
      filled: true,
      fillColor: _C.bg,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _C.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _C.border, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _C.primary, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    ),
    isExpanded: true,
    items:
        items.map((i) => DropdownMenuItem(value: i, child: Text(i))).toList(),
    onChanged: onChanged,
    validator: validator,
  );
}

Widget _row2(Widget a, Widget b) => LayoutBuilder(
  builder: (ctx, c) {
    if (c.maxWidth < 400)
      return Column(children: [a, const SizedBox(height: 10), b]);
    return Row(
      children: [
        Expanded(child: a),
        const SizedBox(width: 10),
        Expanded(child: b),
      ],
    );
  },
);

class _Banner extends StatelessWidget {
  final String msg;
  final Color color;
  const _Banner(this.msg, this.color);
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: color.withOpacity(0.08),
      border: Border.all(color: color.withOpacity(0.4)),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      msg,
      style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w500),
    ),
  );
}

class _InfoTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final Widget child;
  const _InfoTile({
    required this.icon,
    required this.label,
    required this.child,
  });
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: _C.primary.withOpacity(0.06),
      border: Border.all(color: _C.primary.withOpacity(0.2)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Icon(icon, color: _C.primary, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  color: _C.textGrey,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              child,
            ],
          ),
        ),
        const Icon(Icons.lock_outline, size: 13, color: _C.textGrey),
      ],
    ),
  );
}

class _SlotsBar extends StatelessWidget {
  final int used;
  const _SlotsBar({required this.used});
  @override
  Widget build(BuildContext context) {
    const total = 3;
    final pct = used.clamp(0, total) / total;
    final color =
        used >= total
            ? _C.danger
            : used == 2
            ? _C.warn
            : _C.success;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Slots: $used / $total',
              style: TextStyle(
                fontSize: 11,
                color: color,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              '${total - used} remaining',
              style: const TextStyle(fontSize: 11, color: _C.textGrey),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: pct,
            minHeight: 6,
            backgroundColor: _C.border,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}
