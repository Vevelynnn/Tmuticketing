import 'dart:async';
import 'dart:io' show Platform, File;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:signature/signature.dart';
import 'package:image/image.dart' as img;

// ─────────────────────────────────────────────────────────────────────────────
//  _NetImage — downloads via http.get() — works on Web & Windows (no CORS)
// ─────────────────────────────────────────────────────────────────────────────
class _NetImage extends StatefulWidget {
  final String url;
  final BoxFit fit;
  final double? width;
  final double? height;
  const _NetImage({
    required this.url,
    this.fit = BoxFit.contain,
    this.width,
    this.height,
  });

  @override
  State<_NetImage> createState() => _NetImageState();
}

class _NetImageState extends State<_NetImage> {
  Uint8List? _bytes;
  bool _loading = true;
  bool _error = false;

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
    if (mounted)
      setState(() {
        _loading = false;
        _error = true;
      });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return SizedBox(
        width: widget.width,
        height: widget.height,
        child: const Center(
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.green),
        ),
      );
    }
    if (_error || _bytes == null) {
      return SizedBox(
        width: widget.width,
        height: widget.height,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.broken_image_outlined,
                color: Colors.grey.shade400,
                size: 28,
              ),
              const SizedBox(height: 4),
              Text(
                'Failed to load',
                style: TextStyle(color: Colors.grey.shade400, fontSize: 11),
              ),
            ],
          ),
        ),
      );
    }
    return Image.memory(
      _bytes!,
      fit: widget.fit,
      width: widget.width,
      height: widget.height,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Full-screen viewer (photo or signature)
// ─────────────────────────────────────────────────────────────────────────────
class _FullViewer extends StatefulWidget {
  final String title;
  final String? url;
  final Uint8List? bytes;
  const _FullViewer({required this.title, this.url, this.bytes});

  @override
  State<_FullViewer> createState() => _FullViewerState();
}

class _FullViewerState extends State<_FullViewer> {
  final TransformationController _ctrl = TransformationController();
  Uint8List? _bytes;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    if (widget.bytes != null) {
      _bytes = widget.bytes;
      _loading = false;
    } else if (widget.url != null) {
      _loadUrl(widget.url!);
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _loadUrl(String url) async {
    try {
      final res = await http.get(Uri.parse(url));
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
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black87,
        foregroundColor: Colors.white,
        title: Text(
          widget.title,
          style: const TextStyle(color: Colors.white, fontSize: 15),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.zoom_out_map, color: Colors.white),
            tooltip: 'Reset zoom',
            onPressed: () => _ctrl.value = Matrix4.identity(),
          ),
        ],
      ),
      body:
          _loading
              ? const Center(
                child: CircularProgressIndicator(color: Colors.green),
              )
              : _bytes == null
              ? const Center(
                child: Text(
                  'Failed to load image',
                  style: TextStyle(color: Colors.white54),
                ),
              )
              : Stack(
                children: [
                  Center(
                    child: InteractiveViewer(
                      transformationController: _ctrl,
                      minScale: 0.5,
                      maxScale: 6.0,
                      child: Image.memory(_bytes!, fit: BoxFit.contain),
                    ),
                  ),
                  Positioned(
                    bottom: 16,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'Pinch to zoom  •  Drag to pan',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  MAIN OVR FORM
// ─────────────────────────────────────────────────────────────────────────────
class TMUTFOVR extends StatefulWidget {
  const TMUTFOVR({super.key});
  @override
  _TMUTFOVRState createState() => _TMUTFOVRState();
}

class _TMUTFOVRState extends State<TMUTFOVR> {
  final _formKey = GlobalKey<FormState>();
  final _firestore = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  DateTime _violationDate = DateTime.now();
  TimeOfDay _violationTime = TimeOfDay.now();
  bool _accidentOccurred = false;
  bool? _admittedUnderProtest;

  String? _selectedMac;
  String? _selectedDeviceName;
  bool _printerConnected = false;
  bool _saving = false;
  bool _loading = false;

  bool get _btSupported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  // ── Signature ──────────────────────────────────────────
  final SignatureController _sigCtrl = SignatureController(
    penStrokeWidth: 2.5,
    penColor: Colors.black,
    exportBackgroundColor: Colors.white,
    exportPenColor: Colors.black,
  );
  Uint8List? _signaturePng;
  Uint8List? _signaturePreviewBytes; // for preview in confirm dialog

  // ── Auto-fill ──────────────────────────────────────────
  bool _lookingUp = false;
  bool _autoFilled = false;
  String _lookupStatus = '';
  Timer? _lookupDebounce;

  // ── Violation history ──────────────────────────────────
  int _priorViolationCount = 0;
  List<Map<String, dynamic>> _priorViolations = [];
  bool _violationHistoryLoaded = false;
  bool _showViolationBanner = false;
  Timer? _nameDebounce;

  // ── Accident photo ─────────────────────────────────────
  File? _accidentPhoto;
  bool _uploadingPhoto = false;

  // ── FocusNodes ─────────────────────────────────────────
  final _dlFocus = FocusNode();
  final _driverFirstFocus = FocusNode();
  final _driverMiddleFocus = FocusNode();
  final _driverLastFocus = FocusNode();
  final _addressFocus = FocusNode();
  final _plateFocus = FocusNode();
  final _mvrrFocus = FocusNode();
  final _crFocus = FocusNode();
  final _vehicleMakeFocus = FocusNode();
  final _vehicleModelFocus = FocusNode();
  final _vehicleTypeFocus = FocusNode();
  final _ownerFirstFocus = FocusNode();
  final _ownerMiddleFocus = FocusNode();
  final _ownerLastFocus = FocusNode();
  final _ownerAddressFocus = FocusNode();
  final _accidentPlaceFocus = FocusNode();
  final _actionTakenFocus = FocusNode();

  // ── Controllers ────────────────────────────────────────
  final _ticketNumberCtrl = TextEditingController();
  final _officerNameCtrl = TextEditingController();
  final _officerIdCtrl = TextEditingController();
  final _dlPermitNoCtrl = TextEditingController();
  final _driverFirstCtrl = TextEditingController();
  final _driverMiddleCtrl = TextEditingController();
  final _driverLastCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _plateNumberCtrl = TextEditingController();
  final _mvrrNoCtrl = TextEditingController();
  final _crNoCtrl = TextEditingController();
  final _vehicleMakeCtrl = TextEditingController();
  final _vehicleModelCtrl = TextEditingController();
  final _vehicleTypeCtrl = TextEditingController();
  final _ownerNameCtrl = TextEditingController();
  final _ownerMiddleCtrl = TextEditingController();
  final _ownerLastCtrl = TextEditingController();
  final _ownerAddressCtrl = TextEditingController();
  final _otherViolationCtrl = TextEditingController();
  final _accidentPlaceCtrl = TextEditingController();
  final _actionTakenCtrl = TextEditingController(); // ← NEW: not printed

  final List<String> _selectedViolations = [];
  bool _otherViolationChecked = false;

  final List<String> _violations = [
    'UNREGISTERED MV',
    'UNLICENSED DRIVER',
    'COLORUM/UNFRANCHISED OPERATION',
    'INVALID OR SUSPENDED OR REVOKED EXPIRED CR',
    'STUDENT DRIVER NOT ACCOMPANIED BY PROFESSIONAL DRIVER',
    'DISCOURTEOUS DRIVER CONDUCT',
    'OPEN MUFFLER',
    'ILLEGAL PARKING',
    'EXCESS PASSENGER',
    'IGNORING TRAFFIC SIGN OR NOT CARRIED',
    'NO EARLY WARNING DEVICE',
    'NO BODY PLATE # FOR HIRE/UNAUTHORIZED PLATE',
    'RECKLESS DRIVING',
    'OBSTRUCTION',
  ];

  @override
  void initState() {
    super.initState();
    _fetchOfficerInfo();
  }

  @override
  void dispose() {
    _lookupDebounce?.cancel();
    _nameDebounce?.cancel();
    _sigCtrl.dispose();
    if (_btSupported) {
      try {
        PrintBluetoothThermal.disconnect;
      } catch (_) {}
    }
    for (final f in [
      _dlFocus,
      _driverFirstFocus,
      _driverMiddleFocus,
      _driverLastFocus,
      _addressFocus,
      _plateFocus,
      _mvrrFocus,
      _crFocus,
      _vehicleMakeFocus,
      _vehicleModelFocus,
      _vehicleTypeFocus,
      _ownerFirstFocus,
      _ownerMiddleFocus,
      _ownerLastFocus,
      _ownerAddressFocus,
      _accidentPlaceFocus,
      _actionTakenFocus,
    ]) {
      f.dispose();
    }
    for (final c in [
      _ticketNumberCtrl,
      _officerNameCtrl,
      _officerIdCtrl,
      _dlPermitNoCtrl,
      _driverFirstCtrl,
      _driverMiddleCtrl,
      _driverLastCtrl,
      _addressCtrl,
      _plateNumberCtrl,
      _mvrrNoCtrl,
      _crNoCtrl,
      _vehicleMakeCtrl,
      _vehicleModelCtrl,
      _vehicleTypeCtrl,
      _ownerNameCtrl,
      _ownerMiddleCtrl,
      _ownerLastCtrl,
      _ownerAddressCtrl,
      _otherViolationCtrl,
      _accidentPlaceCtrl,
      _actionTakenCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // ═══════════════════════════════════════════════════════
  //  OFFICER INFO + AUTO TICKET NUMBER
  // ═══════════════════════════════════════════════════════
  Future<void> _fetchOfficerInfo() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;
      final doc = await _firestore.collection('users').doc(user.uid).get();
      final data = doc.data();
      if (data != null && mounted) {
        final officerId =
            data['officerId']?.toString() ?? data['idNumber']?.toString() ?? '';
        setState(() {
          _officerNameCtrl.text = data['fullName'] ?? '';
          _officerIdCtrl.text = officerId;
        });
        if (officerId.isNotEmpty) {
          await _assignNextTicketNumber(user.uid, officerId);
        }
      }
    } catch (_) {}
  }

  Future<void> _assignNextTicketNumber(String uid, String officerId) async {
    try {
      // ── Read all batches from the new subcollection ──────────────────────
      final batchSnap =
          await _firestore
              .collection('users')
              .doc(uid)
              .collection('ticketBatches')
              .orderBy('start')
              .get();

      // Build flat sorted pool from all batches
      final List<int> pool = [];
      for (final doc in batchSnap.docs) {
        final d = doc.data();
        final int s = (d['start'] as int?) ?? 0;
        final int e = (d['end'] as int?) ?? 0;
        for (int i = s; i <= e; i++) pool.add(i);
      }
      pool.sort();
      if (pool.isEmpty) return;

      // ── Get already-used ticket numbers ──────────────────────────────────
      final violQuery =
          await _firestore
              .collection('ordinance_violations')
              .where('officerId', isEqualTo: officerId)
              .get();

      final Set<int> usedTickets = {};
      for (final doc in violQuery.docs) {
        final tn = doc.data()['ticketNumber']?.toString().trim() ?? '';
        final parsed = int.tryParse(tn);
        if (parsed != null) usedTickets.add(parsed);
      }

      // ── First unused ticket in pool ───────────────────────────────────────
      int? nextTicket;
      for (final t in pool) {
        if (!usedTickets.contains(t)) {
          nextTicket = t;
          break;
        }
      }

      if (nextTicket != null && mounted) {
        setState(() => _ticketNumberCtrl.text = nextTicket.toString());
      }
    } catch (_) {}
  }

  // ── Check duplicate ticket number ─────────────────────
  Future<bool> _isDuplicateTicket(String ticketNo) async {
    if (ticketNo.isEmpty) return false;
    try {
      final q =
          await _firestore
              .collection('ordinance_violations')
              .where('ticketNumber', isEqualTo: ticketNo)
              .limit(1)
              .get();
      return q.docs.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  // ── Focus first empty ──────────────────────────────────
  void _focusFirstEmpty() {
    final fields = <_FieldCheck>[
      _FieldCheck(_driverFirstCtrl, _driverFirstFocus, 'Driver First Name'),
      _FieldCheck(_driverLastCtrl, _driverLastFocus, 'Driver Last Name'),
      _FieldCheck(_addressCtrl, _addressFocus, 'Address'),
      _FieldCheck(_mvrrNoCtrl, _mvrrFocus, 'MVRR #'),
      _FieldCheck(_crNoCtrl, _crFocus, 'CR No.'),
      _FieldCheck(_vehicleMakeCtrl, _vehicleMakeFocus, 'Vehicle Make'),
      _FieldCheck(_vehicleModelCtrl, _vehicleModelFocus, 'Vehicle Model'),
      _FieldCheck(_vehicleTypeCtrl, _vehicleTypeFocus, 'Vehicle Type'),
      _FieldCheck(_ownerNameCtrl, _ownerFirstFocus, 'Owner First Name'),
      _FieldCheck(_ownerLastCtrl, _ownerLastFocus, 'Owner Last Name'),
      _FieldCheck(_ownerAddressCtrl, _ownerAddressFocus, 'Owner Address'),
      if (_accidentOccurred)
        _FieldCheck(
          _accidentPlaceCtrl,
          _accidentPlaceFocus,
          'Place of Accident',
        ),
    ];
    for (final f in fields) {
      if (f.controller.text.trim().isEmpty) {
        f.focus.requestFocus();
        _snack('Please fill in: ${f.label}', Colors.orange);
        return;
      }
    }
  }

  // ═══════════════════════════════════════════════════════
  //  ACCIDENT PHOTO
  // ═══════════════════════════════════════════════════════
  // ── Permission dialog helper ───────────────────────────
  void _showPermissionDialog(String permissionName, String reason) {
    showDialog(
      context: context,
      builder:
          (_) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: [
                Icon(
                  Icons.lock_outline,
                  color: Colors.orange.shade700,
                  size: 22,
                ),
                const SizedBox(width: 8),
                const Text(
                  'Permission Required',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            content: Text(
              '$permissionName access is required to $reason.\n\n'
              'Please go to App Settings and enable the $permissionName permission.',
              style: const TextStyle(fontSize: 13, height: 1.5),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                icon: const Icon(
                  Icons.settings_outlined,
                  size: 16,
                  color: Colors.white,
                ),
                label: const Text(
                  'Open Settings',
                  style: TextStyle(color: Colors.white),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange.shade700,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: () {
                  Navigator.pop(context);
                  openAppSettings();
                },
              ),
            ],
          ),
    );
  }

  Future<void> _pickAccidentPhoto() async {
    // ── Ask which source first ──────────────────────────
    final source = await showModalBottomSheet<ImageSource>(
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
                  leading: const Icon(Icons.camera_alt, color: Colors.blue),
                  title: const Text('Take Photo'),
                  onTap: () => Navigator.pop(context, ImageSource.camera),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.photo_library,
                    color: Colors.purple,
                  ),
                  title: const Text('Choose from Gallery'),
                  onTap: () => Navigator.pop(context, ImageSource.gallery),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
    );
    if (source == null) return;

    // ── Request the right permission for the chosen source ──
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      PermissionStatus status;
      if (source == ImageSource.camera) {
        status = await Permission.camera.request();
        if (!status.isGranted) {
          if (mounted) _showPermissionDialog('Camera', 'take accident photos');
          return;
        }
      } else {
        // Gallery
        if (Platform.isAndroid) {
          // Android 13+ uses READ_MEDIA_IMAGES (photos), older uses storage
          status = await Permission.photos.request();
          if (!status.isGranted && !status.isLimited) {
            status = await Permission.storage.request();
            if (!status.isGranted && !status.isLimited) {
              if (mounted)
                _showPermissionDialog(
                  'Photo Library',
                  'choose accident photos',
                );
              return;
            }
          }
        } else {
          status = await Permission.photos.request();
          if (!status.isGranted && !status.isLimited) {
            if (mounted)
              _showPermissionDialog('Photo Library', 'choose accident photos');
            return;
          }
        }
      }
    }

    // ── Pick the image ──────────────────────────────────
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 1200,
      );
      if (picked != null && mounted) {
        setState(() => _accidentPhoto = File(picked.path));
      }
    } catch (e) {
      if (mounted) _snack('Could not access photo: $e', Colors.red);
    }
  }

  Future<String?> _uploadAccidentPhoto(String ticketNo) async {
    if (_accidentPhoto == null) return null;
    try {
      setState(() => _uploadingPhoto = true);

      // ── NOTE ──────────────────────────────────────────────────────────────
      // image_picker already handled camera/gallery permissions when the user
      // picked the photo. We do NOT call Permission.storage here because on
      // Android 13+ it is always denied by design — the OS grants access to
      // the specific file the picker returned, not to storage in general.
      // ─────────────────────────────────────────────────────────────────────
      final Uint8List bytes = await _accidentPhoto!.readAsBytes();

      if (bytes.isEmpty) {
        if (mounted)
          _snack('Photo file is empty. Please retake.', Colors.orange);
        return null;
      }

      final ts = DateTime.now().millisecondsSinceEpoch;

      final ref = FirebaseStorage.instance
          .ref()
          .child('accident_photos')
          .child('accident_${ticketNo}_$ts.jpg');

      final task = await ref.putData(
        bytes,
        SettableMetadata(contentType: 'image/jpeg'),
      );
      return await task.ref.getDownloadURL();
    } on FirebaseException catch (e) {
      debugPrint('⚠️ Photo upload [${e.code}]: ${e.message}');
      if (mounted) {
        String msg;
        switch (e.code) {
          case 'storage/unauthorized':
          case 'unauthorized':
            msg = 'Storage permission denied by Firebase. Check Storage rules.';
            break;
          case 'storage/canceled':
            msg = 'Upload cancelled.';
            break;
          case 'storage/retry-limit-exceeded':
            msg = 'Upload timed out. Check your internet connection.';
            break;
          default:
            msg = 'Photo upload failed (${e.code}): ${e.message ?? ""}';
        }
        _snack(msg, Colors.red);
      }
      return null;
    } catch (e) {
      debugPrint('⚠️ Accident photo upload failed: $e');
      if (mounted) {
        _snack(
          'Photo upload failed — violation saved without the photo.',
          Colors.orange,
        );
      }
      return null;
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  // ── Open full-screen viewer ────────────────────────────
  void _openViewer({required String title, String? url, Uint8List? bytes}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _FullViewer(title: title, url: url, bytes: bytes),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════
  //  RESET
  // ═══════════════════════════════════════════════════════
  void _resetAll() {
    _sigCtrl.clear();
    for (final c in [
      _dlPermitNoCtrl,
      _driverFirstCtrl,
      _driverMiddleCtrl,
      _driverLastCtrl,
      _addressCtrl,
      _plateNumberCtrl,
      _mvrrNoCtrl,
      _crNoCtrl,
      _vehicleMakeCtrl,
      _vehicleModelCtrl,
      _vehicleTypeCtrl,
      _ownerNameCtrl,
      _ownerMiddleCtrl,
      _ownerLastCtrl,
      _ownerAddressCtrl,
      _otherViolationCtrl,
      _accidentPlaceCtrl,
      _actionTakenCtrl,
    ]) {
      c.clear();
    }
    setState(() {
      _violationDate = DateTime.now();
      _violationTime = TimeOfDay.now();
      _accidentOccurred = false;
      _admittedUnderProtest = null;
      _selectedViolations.clear();
      _otherViolationChecked = false;
      _autoFilled = false;
      _lookupStatus = '';
      _lookingUp = false;
      _showViolationBanner = false;
      _priorViolationCount = 0;
      _priorViolations = [];
      _violationHistoryLoaded = false;
      _signaturePng = null;
      _signaturePreviewBytes = null;
      _accidentPhoto = null;
    });
    _fetchOfficerInfo();
  }

  // ═══════════════════════════════════════════════════════
  //  AUTO-FILL
  // ═══════════════════════════════════════════════════════
  void _onLicenseChanged(String value) {
    if (_autoFilled)
      setState(() {
        _autoFilled = false;
        _lookupStatus = '';
      });
    _lookupDebounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.length < 4) {
      setState(() {
        _lookupStatus = '';
        _lookingUp = false;
      });
      return;
    }
    setState(() {
      _lookingUp = true;
      _lookupStatus = 'Searching records…';
    });
    _lookupDebounce = Timer(
      const Duration(milliseconds: 700),
      () => _lookupAndFill(trimmed),
    );
  }

  Future<void> _lookupAndFill(String input) async {
    final normalized = input.trim().toLowerCase();
    try {
      QuerySnapshot q =
          await _firestore
              .collection('ahv_entries')
              .where('driver_license_number_normalized', isEqualTo: normalized)
              .limit(1)
              .get();
      if (q.docs.isEmpty) {
        q =
            await _firestore
                .collection('ahv_entries')
                .where('driver_license_number', isEqualTo: input.trim())
                .limit(1)
                .get();
      }
      if (!mounted) return;
      if (q.docs.isEmpty) {
        setState(() {
          _lookingUp = false;
          _lookupStatus = 'No record found — fill in manually.';
          _autoFilled = false;
        });
        return;
      }
      _applyAutoFill(q.docs.first.data()! as Map<String, dynamic>);
      setState(() {
        _lookingUp = false;
        _lookupStatus =
            '✓ Record found and auto-filled. You may edit any field.';
        _autoFilled = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _lookingUp = false;
        _lookupStatus = 'Lookup error — fill in manually.';
        _autoFilled = false;
      });
    }
  }

  void _applyAutoFill(Map<String, dynamic> d) {
    _driverFirstCtrl.text =
        d['driver_first_name'] ?? _splitName(d['driver_name'], 0);
    _driverMiddleCtrl.text = d['driver_middle_name'] ?? '';
    _driverLastCtrl.text =
        d['driver_last_name'] ?? _splitName(d['driver_name'], 1);
    _addressCtrl.text = d['driver_address'] ?? '';
    _plateNumberCtrl.text = d['plate_number'] ?? '';
    _mvrrNoCtrl.text = d['mtop_number'] ?? '';
    _crNoCtrl.text = d['cr_number'] ?? '';
    _vehicleMakeCtrl.text = d['make_unit_name'] ?? '';
    _vehicleModelCtrl.text = d['make_unit_name'] ?? '';
    _vehicleTypeCtrl.text = d['vehicle_type'] ?? '';
    _ownerNameCtrl.text = d['vehicle_owner'] ?? '';
    _ownerAddressCtrl.text =
        d['to_route_zone_barangay'] ?? d['from_route_zone'] ?? '';
  }

  String _splitName(dynamic raw, int index) {
    if (raw == null) return '';
    final parts = raw.toString().trim().split(RegExp(r'\s+'));
    return index < parts.length ? parts[index] : '';
  }

  void _clearAutoFill() {
    for (final c in [
      _dlPermitNoCtrl,
      _driverFirstCtrl,
      _driverMiddleCtrl,
      _driverLastCtrl,
      _addressCtrl,
      _plateNumberCtrl,
      _mvrrNoCtrl,
      _crNoCtrl,
      _vehicleMakeCtrl,
      _vehicleModelCtrl,
      _vehicleTypeCtrl,
      _ownerNameCtrl,
      _ownerMiddleCtrl,
      _ownerLastCtrl,
      _ownerAddressCtrl,
    ]) {
      c.clear();
    }
    setState(() {
      _autoFilled = false;
      _lookupStatus = '';
      _lookingUp = false;
    });
  }

  // ═══════════════════════════════════════════════════════
  //  VIOLATION HISTORY
  // ═══════════════════════════════════════════════════════
  void _onDriverNameChanged() {
    _nameDebounce?.cancel();
    final first = _driverFirstCtrl.text.trim();
    final last = _driverLastCtrl.text.trim();
    if (first.length < 2 && last.length < 2) return;
    _nameDebounce = Timer(
      const Duration(milliseconds: 800),
      () => _lookupViolationHistory(first, last),
    );
  }

  Future<void> _lookupViolationHistory(String first, String last) async {
    if (first.isEmpty && last.isEmpty) return;
    final firstL = first.toLowerCase();
    final lastL = last.toLowerCase();
    try {
      final q =
          await _firestore
              .collection('ordinance_violations')
              .orderBy('violationDate', descending: true)
              .get();
      final matched =
          q.docs
              .where((doc) {
                final d = doc.data();
                final df =
                    (d['driversFirstName'] ?? '').toString().toLowerCase();
                final dl =
                    (d['driversLastName'] ?? '').toString().toLowerCase();
                if (lastL.isNotEmpty && firstL.isNotEmpty) {
                  return df.contains(firstL) && dl.contains(lastL);
                } else if (lastL.isNotEmpty) {
                  return dl.contains(lastL);
                } else {
                  return df.contains(firstL);
                }
              })
              .map((doc) => doc.data())
              .toList();

      if (!mounted) return;
      setState(() {
        _priorViolations = matched;
        _priorViolationCount = matched.length;
        _violationHistoryLoaded = true;
        _showViolationBanner = matched.isNotEmpty;
      });
    } catch (_) {}
  }

  void _showViolationHistorySheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => DraggableScrollableSheet(
            initialChildSize: 0.65,
            maxChildSize: 0.92,
            minChildSize: 0.35,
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
                      Container(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: Colors.grey.shade200),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.red.shade50,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.warning_amber_rounded,
                                color: Colors.red.shade600,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Violation History',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.red.shade700,
                                    ),
                                  ),
                                  Text(
                                    '${_driverFirstCtrl.text.trim()} ${_driverLastCtrl.text.trim()} — '
                                    '$_priorViolationCount prior violation${_priorViolationCount == 1 ? '' : 's'}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () => Navigator.of(context).pop(),
                              splashRadius: 20,
                              color: Colors.grey.shade500,
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child:
                            _priorViolations.isEmpty
                                ? Center(
                                  child: Text(
                                    'No violations found.',
                                    style: TextStyle(
                                      color: Colors.grey.shade500,
                                    ),
                                  ),
                                )
                                : ListView.separated(
                                  controller: scrollCtrl,
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    12,
                                    16,
                                    24,
                                  ),
                                  itemCount: _priorViolations.length,
                                  separatorBuilder:
                                      (_, __) => const SizedBox(height: 10),
                                  itemBuilder: (_, i) {
                                    final v = _priorViolations[i];
                                    final viols =
                                        (v['violations'] as List<dynamic>?) ??
                                        [];
                                    final ts = v['violationDate'] as Timestamp?;
                                    final dateStr =
                                        ts != null
                                            ? DateFormat.yMMMMd().format(
                                              ts.toDate(),
                                            )
                                            : 'Unknown date';
                                    final aup =
                                        (v['admittedUnderProtest'] ?? '')
                                            .toString();
                                    final ticket =
                                        (v['ticketNumber'] ?? '').toString();
                                    return Container(
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        border: Border.all(
                                          color: Colors.red.shade100,
                                        ),
                                        borderRadius: BorderRadius.circular(12),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withOpacity(
                                              0.04,
                                            ),
                                            blurRadius: 6,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.fromLTRB(
                                              14,
                                              10,
                                              14,
                                              10,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.red.shade50,
                                              borderRadius:
                                                  const BorderRadius.vertical(
                                                    top: Radius.circular(12),
                                                  ),
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(
                                                  Icons.receipt_long_outlined,
                                                  size: 16,
                                                  color: Colors.red.shade600,
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    ticket.isNotEmpty
                                                        ? 'Ticket #$ticket'
                                                        : 'Violation #${i + 1}',
                                                    style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 13,
                                                      color:
                                                          Colors.red.shade700,
                                                    ),
                                                  ),
                                                ),
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 3,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color:
                                                        aup == 'ADMITTED'
                                                            ? Colors
                                                                .green
                                                                .shade100
                                                            : Colors
                                                                .orange
                                                                .shade100,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          6,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    aup,
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color:
                                                          aup == 'ADMITTED'
                                                              ? Colors
                                                                  .green
                                                                  .shade800
                                                              : Colors
                                                                  .orange
                                                                  .shade800,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.fromLTRB(
                                              14,
                                              10,
                                              14,
                                              12,
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Icon(
                                                      Icons
                                                          .calendar_today_outlined,
                                                      size: 13,
                                                      color:
                                                          Colors.grey.shade500,
                                                    ),
                                                    const SizedBox(width: 6),
                                                    Text(
                                                      dateStr,
                                                      style: const TextStyle(
                                                        fontSize: 12.5,
                                                        fontWeight:
                                                            FontWeight.w500,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                if (viols.isNotEmpty) ...[
                                                  const SizedBox(height: 8),
                                                  Wrap(
                                                    spacing: 6,
                                                    runSpacing: 4,
                                                    children:
                                                        viols
                                                            .map(
                                                              (vl) => Container(
                                                                padding:
                                                                    const EdgeInsets.symmetric(
                                                                      horizontal:
                                                                          8,
                                                                      vertical:
                                                                          3,
                                                                    ),
                                                                decoration: BoxDecoration(
                                                                  color:
                                                                      Colors
                                                                          .red
                                                                          .shade50,
                                                                  border: Border.all(
                                                                    color:
                                                                        Colors
                                                                            .red
                                                                            .shade200,
                                                                  ),
                                                                  borderRadius:
                                                                      BorderRadius.circular(
                                                                        6,
                                                                      ),
                                                                ),
                                                                child: Text(
                                                                  vl.toString(),
                                                                  style: TextStyle(
                                                                    fontSize:
                                                                        11,
                                                                    color:
                                                                        Colors
                                                                            .red
                                                                            .shade700,
                                                                  ),
                                                                ),
                                                              ),
                                                            )
                                                            .toList(),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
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

  // ═══════════════════════════════════════════════════════
  //  DATE / TIME
  // ═══════════════════════════════════════════════════════
  Future<void> _pickDate() async {
    final p = await showDatePicker(
      context: context,
      initialDate: _violationDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (p != null) setState(() => _violationDate = p);
  }

  Future<void> _pickTime() async {
    final p = await showTimePicker(
      context: context,
      initialTime: _violationTime,
    );
    if (p != null) setState(() => _violationTime = p);
  }

  // ═══════════════════════════════════════════════════════
  //  SIGNATURE
  // ═══════════════════════════════════════════════════════
  Future<Uint8List?> _captureSignature() async {
    if (_sigCtrl.isEmpty) return null;
    final uiImage = await _sigCtrl.toImage();
    if (uiImage == null) return null;
    final byteData = await uiImage.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  }

  // ═══════════════════════════════════════════════════════
  //  CONFIRMATION DIALOG — show all data before saving
  // ═══════════════════════════════════════════════════════
  Future<bool> _showConfirmDialog({
    required List<String> allViolations,
    required String dateFmt,
    required String timeFmt,
    required Uint8List? sigBytes,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder:
          (ctx) => Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Header
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    color: Colors.green.shade700,
                    child: const Row(
                      children: [
                        Icon(
                          Icons.fact_check_outlined,
                          color: Colors.white,
                          size: 22,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Review Before Saving',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Scrollable content
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(context).size.height * 0.65,
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _confSection('Ticket & Date'),
                          _confRow('Ticket No.', _ticketNumberCtrl.text),
                          _confRow('Date', dateFmt),
                          _confRow('Time', timeFmt),

                          _confSection('Officer'),
                          _confRow('Name', _officerNameCtrl.text),
                          _confRow('ID No.', _officerIdCtrl.text),

                          _confSection('Driver Information'),
                          _confRow('First Name', _driverFirstCtrl.text),
                          _confRow('Middle Name', _driverMiddleCtrl.text),
                          _confRow('Last Name', _driverLastCtrl.text),
                          _confRow('Address', _addressCtrl.text),
                          _confRow(
                            'DL/Permit No.',
                            _dlPermitNoCtrl.text.isEmpty
                                ? 'N/A'
                                : _dlPermitNoCtrl.text,
                          ),

                          _confSection('Vehicle Information'),
                          _confRow(
                            'Plate No.',
                            _plateNumberCtrl.text.isEmpty
                                ? 'N/A'
                                : _plateNumberCtrl.text,
                          ),
                          _confRow('MVRR #', _mvrrNoCtrl.text),
                          _confRow('CR No.', _crNoCtrl.text),
                          _confRow('Make', _vehicleMakeCtrl.text),
                          _confRow('Model', _vehicleModelCtrl.text),
                          _confRow('Type', _vehicleTypeCtrl.text),

                          _confSection('Owner Information'),
                          _confRow('First Name', _ownerNameCtrl.text),
                          _confRow('Middle Name', _ownerMiddleCtrl.text),
                          _confRow('Last Name', _ownerLastCtrl.text),
                          _confRow('Address', _ownerAddressCtrl.text),

                          _confSection('Violations'),
                          if (allViolations.isEmpty)
                            Text(
                              'None selected',
                              style: TextStyle(
                                color: Colors.red.shade400,
                                fontSize: 13,
                              ),
                            )
                          else
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children:
                                  allViolations
                                      .map(
                                        (v) => Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.red.shade50,
                                            border: Border.all(
                                              color: Colors.red.shade200,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: Text(
                                            v,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: Colors.red.shade700,
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                            ),

                          if (_accidentOccurred) ...[
                            _confSection('Accident'),
                            _confRow('Place', _accidentPlaceCtrl.text),
                            if (_accidentPhoto != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: GestureDetector(
                                  onTap:
                                      () => _openViewer(
                                        title: 'Accident Photo',
                                        url: null,
                                        bytes: null,
                                      ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Image.file(
                                      _accidentPhoto!,
                                      height: 140,
                                      width: double.infinity,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                ),
                              ),
                          ],

                          _confSection('Acknowledgement'),
                          _confRow(
                            'Status',
                            _admittedUnderProtest == true
                                ? 'ADMITTED'
                                : 'UNDER PROTEST',
                          ),

                          if (_actionTakenCtrl.text.trim().isNotEmpty) ...[
                            _confSection('Action Taken (not printed)'),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.blue.shade50,
                                border: Border.all(color: Colors.blue.shade200),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _actionTakenCtrl.text,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.blue.shade800,
                                ),
                              ),
                            ),
                          ],

                          // Signature preview
                          _confSection("Driver's Signature"),
                          if (sigBytes != null)
                            GestureDetector(
                              onTap:
                                  () => _openViewer(
                                    title: "Driver's Signature",
                                    bytes: sigBytes,
                                  ),
                              child: Stack(
                                children: [
                                  Container(
                                    width: double.infinity,
                                    height: 120,
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      border: Border.all(
                                        color: Colors.deepPurple.shade200,
                                        width: 1.5,
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(9),
                                      child: Image.memory(
                                        sigBytes,
                                        fit: BoxFit.contain,
                                        width: double.infinity,
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    bottom: 5,
                                    right: 7,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black45,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.zoom_in,
                                            color: Colors.white,
                                            size: 11,
                                          ),
                                          SizedBox(width: 3),
                                          Text(
                                            'Tap to zoom',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 9,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            Text(
                              'No signature',
                              style: TextStyle(
                                color: Colors.grey.shade400,
                                fontSize: 13,
                              ),
                            ),

                          const SizedBox(height: 8),
                          Text(
                            'Please review all information carefully before confirming.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade500,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Actions
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(color: Colors.grey.shade200),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              side: BorderSide(color: Colors.grey.shade400),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: const Text('Go Back & Edit'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton.icon(
                            icon: const Icon(
                              Icons.save_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                            label: const Text(
                              'Confirm & Save',
                              style: TextStyle(color: Colors.white),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green.shade700,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: () => Navigator.pop(ctx, true),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
    );
    return result ?? false;
  }

  Widget _confSection(String title) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 6),
    child: Text(
      title,
      style: TextStyle(
        fontWeight: FontWeight.bold,
        fontSize: 12,
        color: Colors.green.shade700,
        letterSpacing: 0.5,
      ),
    ),
  );

  Widget _confRow(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(
            '$label:',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value.isEmpty ? '—' : value,
            style: TextStyle(
              fontSize: 12.5,
              color: value.isEmpty ? Colors.grey.shade400 : Colors.black54,
            ),
          ),
        ),
      ],
    ),
  );

  // ═══════════════════════════════════════════════════════
  //  SAVE
  // ═══════════════════════════════════════════════════════
  Future<void> _saveForm() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) {
      _focusFirstEmpty();
      return;
    }

    final allViolations = List<String>.from(_selectedViolations);
    final otherText = _otherViolationCtrl.text.trim();
    if (_otherViolationChecked && otherText.isNotEmpty) {
      allViolations.add(otherText);
    }
    if (allViolations.isEmpty) {
      _snack('Please select at least one violation.', Colors.orange);
      return;
    }
    if (_admittedUnderProtest == null) {
      _snack('Please select Admitted or Under Protest.', Colors.orange);
      return;
    }
    if (_sigCtrl.isEmpty) {
      _snack('Please have the driver sign before saving.', Colors.orange);
      return;
    }

    final ticketNo = _ticketNumberCtrl.text.trim();

    // ── Duplicate ticket check ─────────────────────────
    if (await _isDuplicateTicket(ticketNo)) {
      _snack(
        'Ticket number $ticketNo already exists. Cannot save duplicate.',
        Colors.red,
      );
      return;
    }

    final savedDateFmt = DateFormat.yMMMMd().format(_violationDate);
    final savedTimeFmt = _violationTime.format(context);

    // ── Capture signature for preview ──────────────────
    final sigBytes = await _captureSignature();
    setState(() => _signaturePreviewBytes = sigBytes);

    // ── Show confirmation dialog ────────────────────────
    final confirmed = await _showConfirmDialog(
      allViolations: allViolations,
      dateFmt: savedDateFmt,
      timeFmt: savedTimeFmt,
      sigBytes: sigBytes,
    );

    if (!confirmed) return;

    setState(() {
      _saving = true;
      _loading = true;
    });

    try {
      setState(() => _signaturePng = sigBytes);

      // Upload signature
      String? driverSignatureUrl;
      if (sigBytes != null && sigBytes.isNotEmpty) {
        try {
          final ts = DateTime.now().millisecondsSinceEpoch;
          final ref = FirebaseStorage.instance
              .ref()
              .child('signatures')
              .child('driver_${ticketNo}_$ts.png');
          final uploadTask = await ref.putData(
            sigBytes,
            SettableMetadata(contentType: 'image/png'),
          );
          driverSignatureUrl = await uploadTask.ref.getDownloadURL();
        } catch (e) {
          debugPrint('⚠️ Signature upload failed: $e');
        }
      }

      // Upload accident photo
      String? accidentPhotoUrl;
      if (_accidentOccurred && _accidentPhoto != null) {
        accidentPhotoUrl = await _uploadAccidentPhoto(ticketNo);
      }

      final user = _auth.currentUser;
      final savedData = <String, dynamic>{
        'ticketNumber': ticketNo,
        'officerName': _officerNameCtrl.text.trim(),
        'officerId': _officerIdCtrl.text.trim(),
        'driversFirstName': _driverFirstCtrl.text.trim(),
        'driversMiddleName': _driverMiddleCtrl.text.trim(),
        'driversLastName': _driverLastCtrl.text.trim(),
        'address': _addressCtrl.text.trim(),
        // DL and plate can be null/empty
        'dlPermitNo':
            _dlPermitNoCtrl.text.trim().isEmpty
                ? null
                : _dlPermitNoCtrl.text.trim(),
        'plateNumber':
            _plateNumberCtrl.text.trim().isEmpty
                ? null
                : _plateNumberCtrl.text.trim(),
        'mvrrNo': _mvrrNoCtrl.text.trim(),
        'crNo': _crNoCtrl.text.trim(),
        'vehicleMake': _vehicleMakeCtrl.text.trim(),
        'vehicleModel': _vehicleModelCtrl.text.trim(),
        'vehicleType': _vehicleTypeCtrl.text.trim(),
        'ownerName': _ownerNameCtrl.text.trim(),
        'ownerMiddleName': _ownerMiddleCtrl.text.trim(),
        'ownerLastName': _ownerLastCtrl.text.trim(),
        'ownerAddress': _ownerAddressCtrl.text.trim(),
        'violations': allViolations,
        'accidentOccurred': _accidentOccurred,
        if (_accidentOccurred) 'accidentPlace': _accidentPlaceCtrl.text.trim(),
        if (accidentPhotoUrl != null) 'accidentPhotoUrl': accidentPhotoUrl,
        'admittedUnderProtest':
            _admittedUnderProtest == true ? 'ADMITTED' : 'UNDER PROTEST',
        if (driverSignatureUrl != null) 'driverSignature': driverSignatureUrl,
        // Action taken — saved to DB but NOT printed
        if (_actionTakenCtrl.text.trim().isNotEmpty)
          'actionTaken': _actionTakenCtrl.text.trim(),
      };

      await _firestore.collection('ordinance_violations').add({
        ...savedData,
        'violationDate': Timestamp.fromDate(
          DateTime(
            _violationDate.year,
            _violationDate.month,
            _violationDate.day,
            _violationTime.hour,
            _violationTime.minute,
          ),
        ),
        'createdBy': user?.uid ?? 'anonymous',
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      await showDialog(
        context: context,
        builder:
            (_) => AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              title: const Row(
                children: [
                  Icon(Icons.check_circle, color: Colors.green),
                  SizedBox(width: 8),
                  Text('Saved!'),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Ordinance Violation saved successfully!'),
                  if (driverSignatureUrl != null) ...[
                    const SizedBox(height: 8),
                    const Row(
                      children: [
                        Icon(Icons.draw, color: Colors.green, size: 16),
                        SizedBox(width: 6),
                        Text(
                          'Signature saved ✓',
                          style: TextStyle(
                            color: Colors.green,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (accidentPhotoUrl != null) ...[
                    const SizedBox(height: 6),
                    const Row(
                      children: [
                        Icon(Icons.photo_camera, color: Colors.blue, size: 16),
                        SizedBox(width: 6),
                        Text(
                          'Accident photo saved ✓',
                          style: TextStyle(
                            color: Colors.blue,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
              actions: [
                if (_btSupported && sigBytes != null)
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      final printData = Map<String, dynamic>.from(savedData);
                      final pDate = savedDateFmt;
                      final pTime = savedTimeFmt;
                      final pSig = sigBytes;
                      _resetAll();
                      _handlePrint(printData, pDate, pTime, pSig);
                    },
                    icon: const Icon(Icons.print, color: Colors.green),
                    label: const Text(
                      'Print',
                      style: TextStyle(
                        color: Colors.green,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ////    TextButton(
                //  onPressed: () {
                //     Navigator.of(context).pop();
                //    _resetAll();
                //   },
                //      child: const Text('OK'),
                //  ),
              ],
            ),
      );
    } catch (e) {
      if (mounted) _snack('Failed to save: $e', Colors.red);
    } finally {
      if (mounted)
        setState(() {
          _saving = false;
          _loading = false;
        });
    }
  }

  void _snack(String msg, Color color) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(msg), backgroundColor: color));
  }

  // ═══════════════════════════════════════════════════════
  //  BLUETOOTH
  // ═══════════════════════════════════════════════════════
  List<int> _txt(String s) =>
      s.runes.map((r) => r < 128 ? r : 0x3F).toList()..add(0x0A);

  Future<void> _safeDisconnect() async {
    if (!_btSupported) return;
    try {
      await PrintBluetoothThermal.disconnect;
      await Future.delayed(const Duration(milliseconds: 500));
    } catch (_) {}
  }

  Future<bool> _requestBtPermissions() async {
    if (!_btSupported) return false;
    try {
      final s =
          await [
            Permission.bluetooth,
            Permission.bluetoothScan,
            Permission.bluetoothConnect,
            Permission.locationWhenInUse,
          ].request();
      return s.values.every((v) => v.isGranted || v.isLimited);
    } catch (_) {
      return false;
    }
  }

  Future<void> _scanAndPickPrinter() async {
    if (!_btSupported) {
      _snack(
        'Bluetooth printing is only available on Android & iOS.',
        Colors.orange,
      );
      return;
    }
    final granted = await _requestBtPermissions();
    if (!granted) {
      if (!mounted) return;
      showDialog(
        context: context,
        builder:
            (_) => AlertDialog(
              title: const Text('Permission Required'),
              content: const Text(
                'Bluetooth permission is required.\nGo to App Settings.',
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    openAppSettings();
                  },
                  child: const Text('Open Settings'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
              ],
            ),
      );
      return;
    }
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder:
          (_) => const AlertDialog(
            title: Text('Scanning...'),
            content: SizedBox(
              height: 60,
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
    );
    List<BluetoothInfo> devices = [];
    try {
      devices = await PrintBluetoothThermal.pairedBluetooths.timeout(
        const Duration(seconds: 6),
        onTimeout: () => [],
      );
    } catch (_) {
      devices = [];
    }
    if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
    if (!mounted) return;
    if (devices.isEmpty) {
      showDialog(
        context: context,
        builder:
            (_) => AlertDialog(
              title: const Text('No Devices Found'),
              content: const Text(
                'No paired Bluetooth devices found.\n1. Printer is ON\n2. Paired in phone Settings',
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    openAppSettings();
                  },
                  child: const Text('Open Settings'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('OK'),
                ),
              ],
            ),
      );
      return;
    }
    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Select Printer'),
            content: SizedBox(
              width: double.maxFinite,
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: devices.length,
                itemBuilder: (_, i) {
                  final d = devices[i];
                  final sel = d.macAdress == _selectedMac;
                  return ListTile(
                    leading: Icon(
                      Icons.print,
                      color: sel ? Colors.green : Colors.grey,
                    ),
                    title: Text(
                      d.name,
                      style: TextStyle(
                        fontWeight: sel ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                    subtitle: Text(d.macAdress),
                    trailing:
                        sel
                            ? const Icon(
                              Icons.check_circle,
                              color: Colors.green,
                            )
                            : null,
                    onTap: () async {
                      Navigator.of(ctx).pop();
                      if (d.macAdress.isEmpty) return;
                      setState(() {
                        _selectedMac = d.macAdress;
                        _selectedDeviceName = d.name;
                        _printerConnected = false;
                      });
                      await _connectToPrinter();
                    },
                  );
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
            ],
          ),
    );
  }

  Future<void> _connectToPrinter() async {
    if (!_btSupported || _selectedMac == null) return;
    final snack = ScaffoldMessenger.of(context);
    try {
      snack.showSnackBar(
        SnackBar(
          content: Text('Connecting to $_selectedDeviceName...'),
          duration: const Duration(seconds: 5),
        ),
      );
      await _safeDisconnect();
      final connected = await PrintBluetoothThermal.connect(
        macPrinterAddress: _selectedMac!,
      ).timeout(const Duration(seconds: 10), onTimeout: () => false);
      if (mounted) {
        setState(() => _printerConnected = connected);
        snack.clearSnackBars();
        snack.showSnackBar(
          SnackBar(
            content: Text(
              connected
                  ? '✅ Connected to $_selectedDeviceName'
                  : '❌ Failed to connect',
            ),
            backgroundColor: connected ? Colors.green : Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _printerConnected = false);
        snack.clearSnackBars();
        _snack('Connection error: $e', Colors.red);
      }
    }
  }

  // ═══════════════════════════════════════════════════════
  //  PRINT  (action taken is NOT printed)
  // ═══════════════════════════════════════════════════════
  void _handlePrint(
    Map<String, dynamic> data,
    String dateFmt,
    String timeFmt,
    Uint8List? sigPng,
  ) {
    if (!_btSupported) return;
    if (_selectedMac == null) {
      showDialog(
        context: context,
        builder:
            (_) => AlertDialog(
              title: const Text('No Printer Selected'),
              content: const Text(
                'Tap the Bluetooth icon to select a printer first.',
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    _scanAndPickPrinter();
                  },
                  child: const Text('Scan Now'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
              ],
            ),
      );
      return;
    }
    _runPrintJob(data, dateFmt, timeFmt, sigPng);
  }

  List<int> _signatureToEscPos(Uint8List pngBytes, {int targetWidth = 384}) {
    final decoded = img.decodeImage(pngBytes);
    if (decoded == null) return [];
    final scale = targetWidth / decoded.width;
    final newH = (decoded.height * scale).round();
    final scaled = img.copyResize(
      decoded,
      width: targetWidth,
      height: newH,
      interpolation: img.Interpolation.average,
    );
    final gray = img.grayscale(scaled);
    final w = gray.width;
    final h = gray.height;
    final bw = (w / 8).ceil();
    final raster = <int>[];
    for (int y = 0; y < h; y++) {
      for (int bx = 0; bx < bw; bx++) {
        int byte = 0;
        for (int bit = 0; bit < 8; bit++) {
          final x = bx * 8 + bit;
          if (x < w) {
            final pixel = gray.getPixel(x, y);
            final lum = pixel.r.toInt();
            if (lum < 128) byte |= (0x80 >> bit);
          }
        }
        raster.add(byte);
      }
    }
    final xL = bw & 0xFF;
    final xH = (bw >> 8) & 0xFF;
    final yL = h & 0xFF;
    final yH = (h >> 8) & 0xFF;
    return [0x1D, 0x76, 0x30, 0x00, xL, xH, yL, yH, ...raster];
  }

  Future<void> _runPrintJob(
    Map<String, dynamic> data,
    String dateFmt,
    String timeFmt,
    Uint8List? sigPng,
  ) async {
    if (!_btSupported) return;
    final statusNotifier = ValueNotifier<String>('Preparing...');
    bool dialogOpen = true;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder:
          (_) => ValueListenableBuilder<String>(
            valueListenable: statusNotifier,
            builder:
                (_, status, __) => AlertDialog(
                  title: const Row(
                    children: [
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 12),
                      Text('Printing...'),
                    ],
                  ),
                  content: Text(status, textAlign: TextAlign.center),
                ),
          ),
    ).then((_) => dialogOpen = false);

    void upd(String msg) {
      if (statusNotifier.hasListeners) statusNotifier.value = msg;
    }

    try {
      upd('Disconnecting...');
      await _safeDisconnect();
      upd('Connecting...');
      final connected = await PrintBluetoothThermal.connect(
        macPrinterAddress: _selectedMac!,
      ).timeout(
        const Duration(seconds: 10),
        onTimeout: () => throw Exception('Connection timed out.'),
      );
      if (!connected)
        throw Exception('Connection failed. Turn printer OFF then ON.');
      if (mounted) setState(() => _printerConnected = true);

      upd('Building receipt...');
      await Future.delayed(const Duration(milliseconds: 600));
      upd('Printing...');

      const ESC = 0x1B;
      const GS = 0x1D;
      const LF = 0x0A;
      final b = <int>[];
      void e(List<int> cmd) => b.addAll(cmd);
      void ln(String s) => b.addAll(_txt(s));

      e([ESC, 0x40]);
      e([ESC, 0x61, 0x01, ESC, 0x45, 0x01, GS, 0x21, 0x11]);
      ln('TMU TICKETER');
      e([GS, 0x21, 0x00]);
      ln('ORDINANCE VIOLATION RECEIPT');
      e([ESC, 0x45, 0x00]);
      ln('================================');

      final ticketNo = (data['ticketNumber'] ?? '').toString().trim();
      if (ticketNo.isNotEmpty) {
        e([ESC, 0x61, 0x01, ESC, 0x45, 0x01]);
        ln('Ticket No.: $ticketNo');
        e([ESC, 0x45, 0x00]);
      }
      e([ESC, 0x61, 0x00, ESC, 0x45, 0x01]);
      ln('Date : $dateFmt');
      ln('Time : $timeFmt');
      e([ESC, 0x45, 0x00]);
      ln('--------------------------------');

      void sec(String title, List<String> rows) {
        e([ESC, 0x45, 0x01]);
        ln(title);
        e([ESC, 0x45, 0x00]);
        for (final r in rows) ln(r);
        ln('--------------------------------');
      }

      sec('OFFICER', [
        'Name  : ${data['officerName'] ?? ''}',
        'ID No.: ${data['officerId'] ?? ''}',
      ]);
      sec('DRIVER INFORMATION', [
        'First  : ${data['driversFirstName'] ?? ''}',
        'Middle : ${data['driversMiddleName'] ?? ''}',
        'Last   : ${data['driversLastName'] ?? ''}',
        'Addr   : ${data['address'] ?? ''}',
        'DL/Prm : ${data['dlPermitNo'] ?? 'N/A'}',
      ]);
      sec('VEHICLE INFORMATION', [
        'Plate  : ${data['plateNumber'] ?? 'N/A'}',
        'MVRR#  : ${data['mvrrNo'] ?? ''}',
        'CR No. : ${data['crNo'] ?? ''}',
        'Make   : ${data['vehicleMake'] ?? ''}',
        'Model  : ${data['vehicleModel'] ?? ''}',
        'Type   : ${data['vehicleType'] ?? ''}',
      ]);
      sec('OWNER INFORMATION', [
        'First  : ${data['ownerName'] ?? ''}',
        'Middle : ${data['ownerMiddleName'] ?? ''}',
        'Last   : ${data['ownerLastName'] ?? ''}',
        'Addr   : ${data['ownerAddress'] ?? ''}',
      ]);

      e([ESC, 0x45, 0x01]);
      ln('VIOLATIONS COMMITTED:');
      e([ESC, 0x45, 0x00]);
      final viols = (data['violations'] as List<dynamic>?) ?? [];
      if (viols.isEmpty) {
        ln('  (none)');
      } else {
        for (final v in viols) ln('* $v');
      }
      ln('--------------------------------');

      final accidentPlace = (data['accidentPlace'] ?? '').toString().trim();
      e([ESC, 0x45, 0x01]);
      ln('Accident: ${data['accidentOccurred'] == true ? 'YES' : 'NO'}');
      e([ESC, 0x45, 0x00]);
      if (data['accidentOccurred'] == true && accidentPlace.isNotEmpty) {
        ln('Place    : $accidentPlace');
      }
      ln('================================');
      b.add(LF);

      for (final l in [
        'I hereby acknowledge the violation',
        'cited above and voluntarily',
        "surrendered my driver's license",
        'to the apprehending officer and',
        'promised to appear for payment of',
        'fine at the Municipality of',
        'Hinigaran before the expiration of',
        'this within 74 hours.',
      ]) {
        ln(l);
      }
      ln('--------------------------------');
      b.add(LF);

      ln("Officer's Signature:");
      b.addAll([LF, LF]);
      ln('________________________________');
      b.add(LF);

      final aup = (data['admittedUnderProtest'] ?? '').toString();
      e([ESC, 0x61, 0x01, ESC, 0x45, 0x01]);
      ln('[ $aup ]');
      e([ESC, 0x45, 0x00, ESC, 0x61, 0x00]);
      b.add(LF);

      ln("Driver's Signature:");
      b.add(LF);

      if (sigPng != null && sigPng.isNotEmpty) {
        upd('Converting signature...');
        final sigBytes = _signatureToEscPos(sigPng, targetWidth: 384);
        if (sigBytes.isNotEmpty) {
          e([ESC, 0x61, 0x01]);
          b.addAll(sigBytes);
          e([ESC, 0x61, 0x00]);
        }
        b.add(LF);
      }

      ln('________________________________');
      final driverFull =
          [
                data['driversFirstName'] ?? '',
                data['driversMiddleName'] ?? '',
                data['driversLastName'] ?? '',
              ]
              .where((s) => s.toString().trim().isNotEmpty)
              .join(' ')
              .toUpperCase();
      if (driverFull.trim().isNotEmpty) {
        final padded =
            driverFull.trim().length < 32
                ? driverFull.trim().padLeft(
                  (32 + driverFull.trim().length) ~/ 2,
                )
                : driverFull.trim();
        ln(padded);
      }
      b.add(LF);

      e([ESC, 0x61, 0x01, ESC, 0x45, 0x01]);
      ln('-- TMU TICKETER APP --');
      e([ESC, 0x45, 0x00, ESC, 0x64, 0x05]);

      upd('Sending to printer...');
      final printed = await PrintBluetoothThermal.writeBytes(b);
      if (!printed)
        throw Exception('Printer did not accept data. Check paper.');

      upd('Done! ✅');
      await Future.delayed(const Duration(milliseconds: 800));
      if (mounted && dialogOpen) {
        Navigator.of(context).pop();
        dialogOpen = false;
      }
    } catch (e, st) {
      debugPrint('[PRINT ERROR] $e\n$st');
      if (mounted) setState(() => _printerConnected = false);
      upd('Failed: $e');
      await Future.delayed(const Duration(seconds: 2));
      if (mounted && dialogOpen) {
        Navigator.of(context).pop();
        dialogOpen = false;
      }
      if (mounted) {
        showDialog(
          context: context,
          builder:
              (_) => AlertDialog(
                title: const Row(
                  children: [
                    Icon(Icons.error_outline, color: Colors.red),
                    SizedBox(width: 8),
                    Text('Print Failed'),
                  ],
                ),
                content: SingleChildScrollView(child: Text(e.toString())),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(foregroundColor: Colors.red),
                    child: const Text('OK'),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      _runPrintJob(data, dateFmt, timeFmt, sigPng);
                    },
                    style: TextButton.styleFrom(foregroundColor: Colors.green),
                    child: const Text('Retry'),
                  ),
                ],
              ),
        );
      }
    }
    statusNotifier.dispose();
  }

  // ═══════════════════════════════════════════════════════
  //  UI HELPERS
  // ═══════════════════════════════════════════════════════
  InputDecoration _dec(String label, {String? helper, IconData? prefixIcon}) =>
      InputDecoration(
        labelText: label,
        helperText: helper,
        prefixIcon: prefixIcon != null ? Icon(prefixIcon, size: 18) : null,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
      );

  InputDecoration _afDec(String label) => InputDecoration(
    labelText: label,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: Colors.grey.shade400, width: 1),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: Colors.green.shade600, width: 2),
    ),
    suffixIcon:
        _autoFilled
            ? const Tooltip(
              message: 'Auto-filled',
              child: Icon(Icons.auto_fix_high, color: Colors.green, size: 18),
            )
            : null,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  );

  Widget _sectionHeader(String title, IconData icon, Color color) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 10),
    child: Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 15,
            color: color,
          ),
        ),
      ],
    ),
  );

  // ═══════════════════════════════════════════════════════
  //  BUILD
  // ═══════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final dateFormatted = DateFormat.yMMMMd().format(_violationDate);
    final timeFormatted = _violationTime.format(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ordinance Violation Receipt'),
        backgroundColor: Colors.green.shade700,
        foregroundColor: Colors.white,
        actions: [
          if (_btSupported)
            Tooltip(
              message:
                  _selectedDeviceName != null
                      ? (_printerConnected
                          ? 'Connected: $_selectedDeviceName'
                          : 'Disconnected: $_selectedDeviceName')
                      : 'Tap to select printer',
              child: IconButton(
                icon: Icon(
                  _selectedMac != null ? Icons.print : Icons.print_outlined,
                  color:
                      _printerConnected
                          ? Colors.white
                          : (_selectedMac != null
                              ? Colors.yellow
                              : Colors.white38),
                ),
                onPressed: _scanAndPickPrinter,
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Platform banner ───────────────────────
                if (!_btSupported)
                  Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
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
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Running on Windows/Web — saving works normally.\n'
                            'Bluetooth printing requires an Android or iOS device.',
                            style: TextStyle(
                              color: Colors.blue.shade800,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // ── Printer status ────────────────────────
                if (_btSupported) ...[
                  if (_selectedMac != null)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color:
                            _printerConnected
                                ? Colors.green.shade50
                                : Colors.orange.shade50,
                        border: Border.all(
                          color:
                              _printerConnected ? Colors.green : Colors.orange,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _printerConnected
                                ? Icons.check_circle
                                : Icons.warning_amber,
                            color:
                                _printerConnected
                                    ? Colors.green
                                    : Colors.orange,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _printerConnected
                                  ? 'Printer ready: $_selectedDeviceName'
                                  : 'Printer not connected: $_selectedDeviceName',
                              style: TextStyle(
                                color:
                                    _printerConnected
                                        ? Colors.green.shade800
                                        : Colors.orange.shade800,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          if (!_printerConnected)
                            TextButton(
                              onPressed: _connectToPrinter,
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(60, 30),
                              ),
                              child: const Text(
                                'Retry',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                        ],
                      ),
                    )
                  else
                    GestureDetector(
                      onTap: _scanAndPickPrinter,
                      child: Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          border: Border.all(color: Colors.blue.shade300),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.bluetooth_searching,
                              color: Colors.blue.shade700,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Tap to scan & select a printer',
                              style: TextStyle(
                                color: Colors.blue.shade700,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],

                // ── Ticket Number ─────────────────────────
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    border: Border.all(
                      color: Colors.green.shade300,
                      width: 1.5,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.confirmation_number_outlined,
                        color: Colors.green.shade700,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Ticket Number',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            ValueListenableBuilder<TextEditingValue>(
                              valueListenable: _ticketNumberCtrl,
                              builder:
                                  (_, val, __) => Text(
                                    val.text.isEmpty ? 'Assigning…' : val.text,
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      color:
                                          val.text.isEmpty
                                              ? Colors.grey.shade400
                                              : Colors.green.shade800,
                                    ),
                                  ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.lock_outline,
                        color: Colors.green.shade300,
                        size: 16,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // ── Date / Time ───────────────────────────
                Row(
                  children: [
                    Expanded(
                      child: ListTile(
                        title: const Text('Violation Date'),
                        subtitle: Text(dateFormatted),
                        trailing: const Icon(Icons.calendar_today),
                        onTap: _pickDate,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ListTile(
                        title: const Text('Violation Time'),
                        subtitle: Text(timeFormatted),
                        trailing: const Icon(Icons.access_time),
                        onTap: _pickTime,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // ── Officer ───────────────────────────────
                TextFormField(
                  controller: _officerNameCtrl,
                  decoration: _dec(
                    'Officer Name',
                    helper: 'Auto-filled from your account',
                  ),
                  readOnly: true,
                  validator:
                      (v) => v!.isEmpty ? 'Officer name is required' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _officerIdCtrl,
                  decoration: _dec(
                    'Officer ID No.',
                    helper: 'Auto-filled from your account',
                  ),
                  readOnly: true,
                ),

                // ── Driver ────────────────────────────────
                _sectionHeader(
                  'Driver Information',
                  Icons.person,
                  Colors.green.shade700,
                ),

                if (_showViolationBanner)
                  GestureDetector(
                    onTap: _showViolationHistorySheet,
                    child: Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        border: Border.all(
                          color: Colors.red.shade400,
                          width: 1.5,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            color: Colors.red.shade600,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: RichText(
                              text: TextSpan(
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.red.shade800,
                                ),
                                children: [
                                  const TextSpan(
                                    text: '⚠ Repeat Offender — ',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  TextSpan(
                                    text:
                                        '$_priorViolationCount prior violation${_priorViolationCount == 1 ? '' : 's'} found.',
                                  ),
                                  const TextSpan(
                                    text: ' Tap to view history.',
                                    style: TextStyle(
                                      decoration: TextDecoration.underline,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              Icons.close,
                              size: 17,
                              color: Colors.red.shade400,
                            ),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            splashRadius: 16,
                            onPressed:
                                () => setState(
                                  () => _showViolationBanner = false,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // ── DL auto-fill ──────────────────────────
                Container(
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    border: Border.all(
                      color: Colors.green.shade300,
                      width: 1.5,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.manage_search,
                            size: 17,
                            color: Colors.green.shade700,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Auto-fill from DL / Permit No.',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: Colors.green.shade800,
                            ),
                          ),
                          const Spacer(),
                          if (_autoFilled)
                            GestureDetector(
                              onTap: _clearAutoFill,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.red.shade50,
                                  border: Border.all(
                                    color: Colors.red.shade300,
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.clear,
                                      size: 12,
                                      color: Colors.red.shade600,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Clear fill',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.red.shade600,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _dlPermitNoCtrl,
                        focusNode: _dlFocus,
                        decoration: InputDecoration(
                          labelText: 'DL / Permit No. (optional)',
                          hintText: 'Type to auto-fill… or leave blank',
                          hintStyle: TextStyle(
                            color: Colors.grey.shade400,
                            fontSize: 13,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          filled: true,
                          fillColor: Colors.white,
                          prefixIcon: const Icon(
                            Icons.credit_card_outlined,
                            size: 18,
                          ),
                          suffixIcon:
                              _lookingUp
                                  ? const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: Colors.green,
                                      ),
                                    ),
                                  )
                                  : _autoFilled
                                  ? const Icon(
                                    Icons.check_circle_rounded,
                                    color: Colors.green,
                                    size: 22,
                                  )
                                  : null,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                        ),
                        textCapitalization: TextCapitalization.characters,
                        onChanged: _onLicenseChanged,
                        // DL is now optional — no validator
                      ),
                      if (_lookupStatus.isNotEmpty) ...[
                        const SizedBox(height: 7),
                        Row(
                          children: [
                            Icon(
                              _autoFilled
                                  ? Icons.check_circle_outline
                                  : Icons.info_outline,
                              size: 14,
                              color:
                                  _autoFilled
                                      ? Colors.green.shade700
                                      : Colors.grey.shade600,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                _lookupStatus,
                                style: TextStyle(
                                  fontSize: 12,
                                  color:
                                      _autoFilled
                                          ? Colors.green.shade700
                                          : Colors.grey.shade600,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // ── Driver Name ───────────────────────────
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _driverFirstCtrl,
                        focusNode: _driverFirstFocus,
                        decoration: _afDec('First Name'),
                        textCapitalization: TextCapitalization.words,
                        onChanged: (_) => _onDriverNameChanged(),
                        validator: (v) => v!.isEmpty ? 'Required' : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _driverMiddleCtrl,
                        focusNode: _driverMiddleFocus,
                        decoration: _afDec('Middle Name'),
                        textCapitalization: TextCapitalization.words,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _driverLastCtrl,
                  focusNode: _driverLastFocus,
                  decoration: _afDec('Last Name'),
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) => _onDriverNameChanged(),
                  validator: (v) => v!.isEmpty ? 'Required' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _addressCtrl,
                  focusNode: _addressFocus,
                  decoration: _afDec('Address'),
                  validator: (v) => v!.isEmpty ? 'Please enter address' : null,
                ),

                // ── Vehicle ───────────────────────────────
                _sectionHeader(
                  'Vehicle Information',
                  Icons.directions_car,
                  Colors.indigo,
                ),
                // Plate — optional
                TextFormField(
                  controller: _plateNumberCtrl,
                  focusNode: _plateFocus,
                  decoration: _afDec('Plate Number (optional)'),
                  textCapitalization: TextCapitalization.characters,
                  // no validator — plate can be null
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _mvrrNoCtrl,
                  focusNode: _mvrrFocus,
                  decoration: _afDec('MVRR #'),
                  validator: (v) => v!.isEmpty ? 'Required' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _crNoCtrl,
                  focusNode: _crFocus,
                  decoration: _afDec('CR No.'),
                  validator: (v) => v!.isEmpty ? 'Required' : null,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _vehicleMakeCtrl,
                        focusNode: _vehicleMakeFocus,
                        decoration: _afDec('Vehicle Make'),
                        textCapitalization: TextCapitalization.words,
                        validator: (v) => v!.isEmpty ? 'Required' : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _vehicleModelCtrl,
                        focusNode: _vehicleModelFocus,
                        decoration: _afDec('Vehicle Model'),
                        textCapitalization: TextCapitalization.words,
                        validator: (v) => v!.isEmpty ? 'Required' : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _vehicleTypeCtrl,
                  focusNode: _vehicleTypeFocus,
                  decoration: _afDec('Vehicle Type'),
                  textCapitalization: TextCapitalization.words,
                  validator: (v) => v!.isEmpty ? 'Required' : null,
                ),

                // ── Owner ─────────────────────────────────
                _sectionHeader(
                  'Owner Information',
                  Icons.badge_outlined,
                  Colors.deepOrange,
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _ownerNameCtrl,
                        focusNode: _ownerFirstFocus,
                        decoration: _afDec('First Name'),
                        textCapitalization: TextCapitalization.words,
                        validator: (v) => v!.isEmpty ? 'Required' : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _ownerMiddleCtrl,
                        focusNode: _ownerMiddleFocus,
                        decoration: _dec('Middle Name'),
                        textCapitalization: TextCapitalization.words,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _ownerLastCtrl,
                  focusNode: _ownerLastFocus,
                  decoration: _dec('Last Name'),
                  textCapitalization: TextCapitalization.words,
                  validator: (v) => v!.isEmpty ? 'Required' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _ownerAddressCtrl,
                  focusNode: _ownerAddressFocus,
                  decoration: _afDec('Owner Address'),
                  validator: (v) => v!.isEmpty ? 'Required' : null,
                ),
                const SizedBox(height: 20),

                // ── Accident ──────────────────────────────
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const Text(
                      'Accident Occurred:',
                      style: TextStyle(fontSize: 14),
                    ),
                    Checkbox(
                      value: _accidentOccurred,
                      onChanged:
                          (v) => setState(() {
                            _accidentOccurred = v ?? false;
                            if (!_accidentOccurred) {
                              _accidentPlaceCtrl.clear();
                              _accidentPhoto = null;
                            }
                          }),
                    ),
                    Text(
                      _accidentOccurred ? 'Yes' : 'No',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color:
                            _accidentOccurred
                                ? Colors.red.shade700
                                : Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),

                if (_accidentOccurred) ...[
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _accidentPlaceCtrl,
                    focusNode: _accidentPlaceFocus,
                    decoration: _dec(
                      'Place of Accident',
                      prefixIcon: Icons.location_on_outlined,
                    ).copyWith(hintText: 'e.g. Brgy. Dancalan, Hinigaran'),
                    textCapitalization: TextCapitalization.sentences,
                    validator: (v) {
                      if (_accidentOccurred &&
                          (v == null || v.trim().isEmpty)) {
                        return 'Please enter the place of accident';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      border: Border.all(
                        color: Colors.orange.shade300,
                        width: 1.5,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.photo_camera,
                              color: Colors.orange.shade700,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Accident Photo',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: Colors.orange.shade800,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              'Saved to database only',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey.shade500,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (_accidentPhoto != null) ...[
                          GestureDetector(
                            onTap: () async {
                              final bytes = await _accidentPhoto!.readAsBytes();
                              _openViewer(
                                title: 'Accident Photo',
                                bytes: bytes,
                              );
                            },
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.file(
                                _accidentPhoto!,
                                width: double.infinity,
                                height: 180,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _pickAccidentPhoto,
                                  icon: const Icon(Icons.refresh, size: 16),
                                  label: const Text('Retake'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.orange.shade700,
                                    side: BorderSide(
                                      color: Colors.orange.shade400,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed:
                                      () =>
                                          setState(() => _accidentPhoto = null),
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 16,
                                  ),
                                  label: const Text('Remove'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.red.shade600,
                                    side: BorderSide(
                                      color: Colors.red.shade300,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ] else
                          GestureDetector(
                            onTap: _pickAccidentPhoto,
                            child: Container(
                              width: double.infinity,
                              height: 120,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                border: Border.all(
                                  color: Colors.orange.shade200,
                                ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.add_a_photo_outlined,
                                    color: Colors.orange.shade400,
                                    size: 36,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Tap to take or choose photo',
                                    style: TextStyle(
                                      color: Colors.orange.shade600,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),

                // ── Violations ────────────────────────────
                const Text(
                  'Select Violations:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children:
                      _violations.map((v) {
                        final sel = _selectedViolations.contains(v);
                        return FilterChip(
                          label: Text(v, style: const TextStyle(fontSize: 12)),
                          selected: sel,
                          selectedColor: Colors.green.shade100,
                          checkmarkColor: Colors.green.shade800,
                          onSelected:
                              (val) => setState(
                                () =>
                                    val
                                        ? _selectedViolations.add(v)
                                        : _selectedViolations.remove(v),
                              ),
                        );
                      }).toList(),
                ),
                const SizedBox(height: 12),

                // ── Other violation ───────────────────────
                Container(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color:
                          _otherViolationChecked
                              ? Colors.green.shade400
                              : Colors.grey.shade300,
                      width: 1.5,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    color: _otherViolationChecked ? Colors.green.shade50 : null,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Checkbox(
                            value: _otherViolationChecked,
                            activeColor: Colors.green.shade700,
                            onChanged:
                                (val) => setState(() {
                                  _otherViolationChecked = val ?? false;
                                  if (!_otherViolationChecked)
                                    _otherViolationCtrl.clear();
                                }),
                          ),
                          const Text(
                            'OTHER VIOLATION',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                      if (_otherViolationChecked) ...[
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: _otherViolationCtrl,
                          decoration: _dec(
                            'Describe the other violation',
                          ).copyWith(hintText: 'e.g. No helmet, Wrong lane...'),
                          maxLines: 2,
                          textCapitalization: TextCapitalization.sentences,
                          validator: (v) {
                            if (_otherViolationChecked &&
                                (v == null || v.trim().isEmpty)) {
                              return 'Please describe the other violation';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // ── Action Taken (not printed) ─────────────
                _sectionHeader(
                  'Action Taken',
                  Icons.assignment_outlined,
                  Colors.blue.shade700,
                ),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    border: Border.all(color: Colors.blue.shade200, width: 1.5),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextFormField(
                        controller: _actionTakenCtrl,
                        focusNode: _actionTakenFocus,
                        decoration: InputDecoration(
                          labelText: 'Action Taken (not printed)',
                          hintText:
                              'e.g. License confiscated, Warning issued...',
                          hintStyle: TextStyle(
                            color: Colors.grey.shade400,
                            fontSize: 13,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                          filled: true,
                          fillColor: Colors.blue.shade50,
                          prefixIcon: Icon(
                            Icons.assignment_outlined,
                            color: Colors.blue.shade600,
                            size: 18,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                        ),
                        maxLines: 3,
                        textCapitalization: TextCapitalization.sentences,
                      ),
                      Padding(
                        padding: const EdgeInsets.only(
                          left: 12,
                          bottom: 8,
                          top: 4,
                        ),
                        child: Text(
                          'This field is saved to the database but will NOT appear on the printed receipt.',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.blue.shade400,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // ── Admitted / Under Protest ──────────────
                const Text(
                  "Driver's Acknowledgement:",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap:
                            () => setState(() => _admittedUnderProtest = true),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          decoration: BoxDecoration(
                            color:
                                _admittedUnderProtest == true
                                    ? Colors.green.shade50
                                    : Colors.white,
                            border: Border.all(
                              color:
                                  _admittedUnderProtest == true
                                      ? Colors.green.shade600
                                      : Colors.grey.shade400,
                              width: _admittedUnderProtest == true ? 2 : 1,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                _admittedUnderProtest == true
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_off,
                                color:
                                    _admittedUnderProtest == true
                                        ? Colors.green.shade600
                                        : Colors.grey.shade500,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'ADMITTED',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  color:
                                      _admittedUnderProtest == true
                                          ? Colors.green.shade700
                                          : Colors.grey.shade600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GestureDetector(
                        onTap:
                            () => setState(() => _admittedUnderProtest = false),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          decoration: BoxDecoration(
                            color:
                                _admittedUnderProtest == false
                                    ? Colors.orange.shade50
                                    : Colors.white,
                            border: Border.all(
                              color:
                                  _admittedUnderProtest == false
                                      ? Colors.orange.shade600
                                      : Colors.grey.shade400,
                              width: _admittedUnderProtest == false ? 2 : 1,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                _admittedUnderProtest == false
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_off,
                                color:
                                    _admittedUnderProtest == false
                                        ? Colors.orange.shade600
                                        : Colors.grey.shade500,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'UNDER PROTEST',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color:
                                      _admittedUnderProtest == false
                                          ? Colors.orange.shade700
                                          : Colors.grey.shade600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_admittedUnderProtest == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6, left: 4),
                    child: Text(
                      'Please select one',
                      style: TextStyle(
                        color: Colors.grey.shade500,
                        fontSize: 12,
                      ),
                    ),
                  ),

                // ── Signature ─────────────────────────────
                const SizedBox(height: 28),
                Row(
                  children: [
                    const Icon(
                      Icons.draw_outlined,
                      size: 18,
                      color: Colors.deepPurple,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      "Driver's Signature",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: Colors.deepPurple,
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () => setState(() => _sigCtrl.clear()),
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text(
                        'Clear',
                        style: TextStyle(fontSize: 13),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.red.shade600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  height: 180,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(
                      color: Colors.deepPurple.shade200,
                      width: 1.8,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.06),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: Stack(
                      children: [
                        Signature(
                          controller: _sigCtrl,
                          width: double.infinity,
                          height: 180,
                          backgroundColor: Colors.white,
                        ),
                        IgnorePointer(
                          child: AnimatedBuilder(
                            animation: _sigCtrl,
                            builder:
                                (_, __) =>
                                    _sigCtrl.isEmpty
                                        ? Center(
                                          child: Text(
                                            'Sign here',
                                            style: TextStyle(
                                              fontSize: 18,
                                              color: Colors.grey.shade300,
                                              fontStyle: FontStyle.italic,
                                            ),
                                          ),
                                        )
                                        : const SizedBox.shrink(),
                          ),
                        ),
                        Positioned(
                          left: 16,
                          right: 16,
                          bottom: 40,
                          child: Container(
                            height: 1,
                            color: Colors.grey.shade200,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 4),
                  child: Text(
                    'Driver must sign above before saving.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade500,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),

                const SizedBox(height: 30),

                // ── Save button ───────────────────────────
                if (_loading || _uploadingPhoto)
                  const Center(child: CircularProgressIndicator())
                else
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _saving ? null : _saveForm,
                      icon: const Icon(Icons.save_rounded, color: Colors.white),
                      label: const Text(
                        'Save',
                        style: TextStyle(fontSize: 18, color: Colors.white),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade700,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Helper ────────────────────────────────────────────────────────────────────
class _FieldCheck {
  final TextEditingController controller;
  final FocusNode focus;
  final String label;
  const _FieldCheck(this.controller, this.focus, this.label);
}
