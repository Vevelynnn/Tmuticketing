import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:image/image.dart' as img;
import 'package:permission_handler/permission_handler.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  _NetImage — web/windows safe
// ─────────────────────────────────────────────────────────────────────────────
class _NetImage extends StatefulWidget {
  final String url;
  final BoxFit fit;
  final double? width;
  final double? height;
  const _NetImage({
    required this.url,
    this.fit = BoxFit.cover,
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
    if (_loading)
      return SizedBox(
        width: widget.width,
        height: widget.height,
        child: const Center(
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Colors.orange,
          ),
        ),
      );
    if (_error || _bytes == null)
      return SizedBox(
        width: widget.width,
        height: widget.height,
        child: Center(
          child: Icon(
            Icons.broken_image_outlined,
            color: Colors.grey.shade400,
            size: 28,
          ),
        ),
      );
    return Image.memory(
      _bytes!,
      fit: widget.fit,
      width: widget.width,
      height: widget.height,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  _FullViewer — pinch to zoom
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
  final _ctrl = TransformationController();
  Uint8List? _bytes;
  bool _loading = true;

  static const _navy = Color(0xFF0F1E3C);
  static const _gold = Color(0xFFD4A843);

  @override
  void initState() {
    super.initState();
    if (widget.bytes != null) {
      _bytes = widget.bytes;
      _loading = false;
    } else if (widget.url != null)
      _loadUrl(widget.url!);
    else
      _loading = false;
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
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: _navy,
      foregroundColor: Colors.white,
      title: Text(
        widget.title,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: 15,
        ),
      ),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(3),
        child: Container(height: 3, color: _gold),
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
              child: CircularProgressIndicator(color: Colors.orange),
            )
            : _bytes == null
            ? const Center(
              child: Text(
                'Failed to load',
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

// ─────────────────────────────────────────────────────────────────────────────
//  _PasswordDialog — crash-safe StatefulWidget (no StatefulBuilder)
// ─────────────────────────────────────────────────────────────────────────────
class _PasswordDialog extends StatefulWidget {
  final User user;
  final Color accentColor;
  const _PasswordDialog({required this.user, required this.accentColor});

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
      if (mounted) Navigator.of(context).pop(true);
    } on FirebaseAuthException catch (e) {
      if (mounted)
        setState(() {
          _loading = false;
          _error =
              (e.code == 'wrong-password' || e.code == 'invalid-credential')
                  ? 'Wrong password.'
                  : e.message ?? 'Auth failed.';
        });
    } catch (_) {
      if (mounted)
        setState(() {
          _loading = false;
          _error = 'Unexpected error.';
        });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    title: Row(
      children: [
        Icon(Icons.lock_outline, color: widget.accentColor),
        const SizedBox(width: 8),
        const Text(
          'Confirm Password',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
      ],
    ),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Enter your password to continue.',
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
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            prefixIcon: const Icon(Icons.lock_outline, size: 18),
            suffixIcon: IconButton(
              icon: Icon(
                _obscure ? Icons.visibility_off : Icons.visibility,
                size: 20,
              ),
              onPressed:
                  _loading ? null : () => setState(() => _obscure = !_obscure),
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
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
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
                : const Text('Confirm', style: TextStyle(color: Colors.white)),
      ),
    ],
  );
}

// ─────────────────────────────────────────────────────────────────────────────
//  AdminVProfilePage  — mirrors ViolatorProfileScreen layout
// ─────────────────────────────────────────────────────────────────────────────
class AdminVProfilePage extends StatelessWidget {
  final Map<String, dynamic> violatorData;
  final String docId;

  const AdminVProfilePage({
    super.key,
    required this.violatorData,
    required this.docId,
  });

  static const _navy = Color(0xFF0F1E3C);
  static const _gold = Color(0xFFD4A843);
  static const _green = Color(0xFF1B6B3A);
  static const _bg = Color(0xFFF4F6FB);

  // offense color map identical to ViolatorProfileScreen
  static Map<String, dynamic> _offenseInfo(int n) {
    switch (n) {
      case 1:
        return {
          'label': '1st Offense',
          'color': const Color(0xFF2E7D32),
          'bg': const Color(0xFFE8F5E9),
          'border': const Color(0xFFA5D6A7),
          'icon': Icons.looks_one_rounded,
        };
      case 2:
        return {
          'label': '2nd Offense',
          'color': const Color(0xFFE65100),
          'bg': const Color(0xFFFFF3E0),
          'border': const Color(0xFFFFCC80),
          'icon': Icons.looks_two_rounded,
        };
      case 3:
        return {
          'label': '3rd Offense',
          'color': const Color(0xFFBF360C),
          'bg': const Color(0xFFFBE9E7),
          'border': const Color(0xFFFF8A65),
          'icon': Icons.looks_3_rounded,
        };
      default:
        return {
          'label': '${n}th Offense',
          'color': const Color(0xFFB71C1C),
          'bg': const Color(0xFFFFEBEE),
          'border': const Color(0xFFEF9A9A),
          'icon': Icons.warning_rounded,
        };
    }
  }

  static Map<String, dynamic> _totalSummary(int total) {
    if (total == 1)
      return {
        'label': '1 Violation — 1st Offense',
        'color': const Color(0xFF1B5E20),
        'bg': const Color(0xFFC8E6C9),
      };
    if (total == 2)
      return {
        'label': '$total Violations — 2nd Offense',
        'color': const Color(0xFFE65100),
        'bg': const Color(0xFFFFE0B2),
      };
    if (total == 3)
      return {
        'label': '$total Violations — 3rd Offense',
        'color': const Color(0xFFBF360C),
        'bg': const Color(0xFFFFCCBC),
      };
    return {
      'label': '$total Violations — ${total}th Offense ⚠️',
      'color': const Color(0xFFB71C1C),
      'bg': const Color(0xFFFFCDD2),
    };
  }

  Widget _infoRow(IconData icon, String label, dynamic value, {Color? color}) {
    final text = (value ?? '—').toString().trim();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: color ?? _green),
          const SizedBox(width: 8),
          SizedBox(
            width: 110,
            child: Text(
              '$label:',
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
              ),
            ),
          ),
          Expanded(
            child: Text(
              text.isEmpty ? '—' : text,
              style: TextStyle(
                fontSize: 12.5,
                color:
                    text.isEmpty ? Colors.grey.shade400 : Colors.grey.shade800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _secLabel(String text, IconData icon, Color color) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 5),
    child: Row(
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 6),
        Text(
          text,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 12.5,
            color: color,
          ),
        ),
      ],
    ),
  );

  Widget _pillBadge({
    required String label,
    required IconData icon,
    required Color fg,
    required Color bg,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: fg.withOpacity(0.3)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: fg),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            color: fg,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final firstName = (violatorData['driversFirstName'] ?? '').toString();
    final lastName = (violatorData['driversLastName'] ?? '').toString();
    final fullName = '$firstName $lastName'.trim();

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _navy,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Violator Profile',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: Container(height: 4, color: _gold),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        // ── Query by name — same as ViolatorProfileScreen ──────────────────
        stream:
            FirebaseFirestore.instance
                .collection('ordinance_violations')
                .where('driversFirstName', isEqualTo: firstName)
                .where('driversLastName', isEqualTo: lastName)
                .snapshots(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting &&
              !snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('Error: ${snap.error}'));
          }

          final allDocs = snap.data?.docs ?? [];

          // Sort ascending by violationDate
          final sortedDocs = List.of(allDocs)..sort((a, b) {
            final da = (a.data() as Map)['violationDate'];
            final db = (b.data() as Map)['violationDate'];
            if (da == null && db == null) return 0;
            if (da == null) return -1;
            if (db == null) return 1;
            final ta = da is Timestamp ? da.millisecondsSinceEpoch : 0;
            final tb = db is Timestamp ? db.millisecondsSinceEpoch : 0;
            return ta.compareTo(tb);
          });

          final total = sortedDocs.length;
          final summary = _totalSummary(total);
          final latest =
              total > 0
                  ? sortedDocs.last.data() as Map<String, dynamic>
                  : <String, dynamic>{};

          final paidCount =
              sortedDocs
                  .where(
                    (d) =>
                        ((d.data() as Map)['or_number']?.toString().trim() ??
                                '')
                            .isNotEmpty,
                  )
                  .length;
          final unpaidCount = total - paidCount;

          // ── Detect duplicates by ticket number ───────────────────────────
          final Map<String, List<String>> ticketMap = {};
          for (final doc in sortedDocs) {
            final tn =
                ((doc.data() as Map)['ticketNumber'] ?? '').toString().trim();
            if (tn.isNotEmpty) {
              ticketMap.putIfAbsent(tn, () => []).add(doc.id);
            }
          }
          final duplicateTickets =
              ticketMap.entries
                  .where((e) => e.value.length > 1)
                  .map((e) => e.key)
                  .toSet();

          // Display newest first
          final displayDocs = List.of(sortedDocs.reversed);

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Profile card ─────────────────────────────────────────────
                Card(
                  elevation: 3,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 38,
                          backgroundColor: _green,
                          child: Text(
                            firstName.isNotEmpty
                                ? firstName[0].toUpperCase()
                                : '?',
                            style: const TextStyle(
                              fontSize: 34,
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          fullName.isNotEmpty ? fullName : 'Unknown',
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: summary['bg'] as Color,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            summary['label'] as String,
                            style: TextStyle(
                              color: summary['color'] as Color,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (total > 0)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _pillBadge(
                                label: '$paidCount Paid',
                                icon: Icons.check_circle,
                                fg: _green,
                                bg: const Color(0xFFE8F5E9),
                              ),
                              const SizedBox(width: 10),
                              _pillBadge(
                                label: '$unpaidCount Unpaid',
                                icon: Icons.cancel_outlined,
                                fg: const Color(0xFFB71C1C),
                                bg: const Color(0xFFFFEBEE),
                              ),
                            ],
                          ),
                        // Duplicate warning banner
                        if (duplicateTickets.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.red.shade50,
                              border: Border.all(
                                color: Colors.red.shade300,
                                width: 1.5,
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.warning_amber_rounded,
                                  color: Colors.red.shade700,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '⚠ Duplicate ticket number${duplicateTickets.length > 1 ? 's' : ''} detected: '
                                    '${duplicateTickets.join(', ')}. Admin can delete duplicates.',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.red.shade800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        const Divider(),
                        const SizedBox(height: 6),
                        _infoRow(
                          Icons.badge,
                          'DL/Permit No.',
                          latest['dlPermitNo'],
                        ),
                        _infoRow(Icons.home, 'Address', latest['address']),
                        _infoRow(
                          Icons.directions_car,
                          'Plate No.',
                          latest['plateNumber'],
                        ),
                        _infoRow(
                          Icons.car_repair,
                          'Make',
                          latest['vehicleMake'],
                        ),
                        _infoRow(
                          Icons.directions_car,
                          'Model',
                          latest['vehicleModel'],
                        ),
                        _infoRow(
                          Icons.local_shipping,
                          'Type',
                          latest['vehicleType'],
                        ),
                        _infoRow(
                          Icons.person_outline,
                          'Owner',
                          latest['ownerName'],
                        ),
                        _infoRow(
                          Icons.home_outlined,
                          'Owner Address',
                          latest['ownerAddress'],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // ── History header ────────────────────────────────────────────
                Row(
                  children: [
                    const Icon(Icons.history, color: Color(0xFF2E7D32)),
                    const SizedBox(width: 8),
                    const Text(
                      'Violation History',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1B5E20),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '$total Record${total != 1 ? 's' : ''}',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                if (displayDocs.isEmpty)
                  const Center(child: Text('No violation history found.'))
                else
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: displayDocs.length,
                    itemBuilder: (context, index) {
                      final doc = displayDocs[index] as QueryDocumentSnapshot;
                      // offense number: newest = highest number
                      final offenseNumber = total - index;
                      final offense = _offenseInfo(offenseNumber);
                      final ticketNo =
                          ((doc.data() as Map)['ticketNumber'] ?? '')
                              .toString()
                              .trim();
                      final isDuplicate = duplicateTickets.contains(ticketNo);
                      return _AdminOffenseTile(
                        key: ValueKey(doc.id),
                        docId: doc.id,
                        initialData: doc.data() as Map<String, dynamic>,
                        offenseNumber: offenseNumber,
                        offense: offense,
                        isCurrent: doc.id == docId,
                        isDuplicate: isDuplicate,
                        infoRow: _infoRow,
                        secLabel: _secLabel,
                      );
                    },
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  _AdminOffenseTile — mirrors _OffenseTile from ViolatorProfileScreen
//  + admin delete + thermal print
// ─────────────────────────────────────────────────────────────────────────────
class _AdminOffenseTile extends StatefulWidget {
  final String docId;
  final Map<String, dynamic> initialData;
  final int offenseNumber;
  final Map<String, dynamic> offense;
  final bool isCurrent;
  final bool isDuplicate;
  final Widget Function(IconData, String, dynamic, {Color? color}) infoRow;
  final Widget Function(String, IconData, Color) secLabel;

  const _AdminOffenseTile({
    super.key,
    required this.docId,
    required this.initialData,
    required this.offenseNumber,
    required this.offense,
    required this.isCurrent,
    required this.isDuplicate,
    required this.infoRow,
    required this.secLabel,
  });

  @override
  State<_AdminOffenseTile> createState() => _AdminOffenseTileState();
}

class _AdminOffenseTileState extends State<_AdminOffenseTile> {
  static const _navy = Color(0xFF0F1E3C);
  static const _gold = Color(0xFFD4A843);
  static const _green = Color(0xFF1B6B3A);
  static const _paidColor = Color(0xFF1B6B3A);
  static const _unpaidColor = Color(0xFFB71C1C);

  bool get _btSupported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  String _fmt(dynamic ts) {
    if (ts == null) return 'Unknown date';
    if (ts is! Timestamp) return ts.toString();
    return DateFormat('MMM d, y — h:mm a').format(ts.toDate());
  }

  String get _ordinal {
    const suf = ['th', 'st', 'nd', 'rd'];
    final n = widget.offenseNumber;
    final mod = n % 100;
    final s = (mod >= 11 && mod <= 13) ? 'th' : suf[n % 10 < 4 ? n % 10 : 0];
    return '$n$s Offense';
  }

  void _openViewer(
    BuildContext context, {
    required String title,
    String? url,
    Uint8List? bytes,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _FullViewer(title: title, url: url, bytes: bytes),
      ),
    );
  }

  // ── OR dialog ──────────────────────────────────────────────────────────────
  void _showOrDialog(BuildContext context, Map<String, dynamic> live) {
    final orCtrl = TextEditingController(
      text: live['or_number']?.toString() ?? '',
    );
    final amtCtrl = TextEditingController(
      text: live['or_amount']?.toString() ?? '',
    );
    final isPaid = (live['or_number']?.toString() ?? '').isNotEmpty;

    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: [
                const Icon(Icons.receipt_long, color: _green),
                const SizedBox(width: 8),
                Text(
                  'Payment – $_ordinal',
                  style: const TextStyle(fontSize: 15),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: orCtrl,
                  decoration: const InputDecoration(
                    labelText: 'OR Number',
                    prefixIcon: Icon(Icons.numbers),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amtCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Amount Paid (optional)',
                    prefixIcon: Icon(Icons.payments_outlined),
                    prefixText: '₱ ',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
            actions: [
              if (isPaid)
                TextButton(
                  onPressed: () async {
                    await FirebaseFirestore.instance
                        .collection('ordinance_violations')
                        .doc(widget.docId)
                        .update({
                          'or_number': FieldValue.delete(),
                          'or_amount': FieldValue.delete(),
                        });
                    Navigator.pop(ctx);
                  },
                  child: const Text(
                    'Remove Payment',
                    style: TextStyle(color: Colors.red),
                  ),
                ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: _green),
                onPressed: () async {
                  final or = orCtrl.text.trim();
                  if (or.isEmpty) return;
                  final Map<String, dynamic> update = {'or_number': or};
                  final amt = amtCtrl.text.trim();
                  if (amt.isNotEmpty) update['or_amount'] = amt;
                  await FirebaseFirestore.instance
                      .collection('ordinance_violations')
                      .doc(widget.docId)
                      .update(update);
                  Navigator.pop(ctx);
                },
                child: const Text(
                  'Save',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
    );
  }

  // ── Admin delete (password required) ──────────────────────────────────────
  Future<void> _deleteRecord(BuildContext context) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder:
          (_) => _PasswordDialog(user: user, accentColor: Colors.red.shade700),
    );
    if (confirmed != true || !context.mounted) return;

    // Final confirm
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (_) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: [
                Icon(Icons.delete_forever, color: Colors.red.shade700),
                const SizedBox(width: 8),
                const Text(
                  'Delete Violation?',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            content: Text(
              'This will permanently delete Ticket #${widget.initialData['ticketNumber'] ?? widget.docId}.\n'
              'This action cannot be undone.',
              style: const TextStyle(fontSize: 14),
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

    if (ok == true && context.mounted) {
      try {
        await FirebaseFirestore.instance
            .collection('ordinance_violations')
            .doc(widget.docId)
            .delete();
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Violation record deleted.'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  // ── Thermal print ──────────────────────────────────────────────────────────
  List<int> _txt(String s) =>
      s.runes.map((r) => r < 128 ? r : 0x3F).toList()..add(0x0A);

  List<int> _sigToEscPos(Uint8List pngBytes, {int targetWidth = 384}) {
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
          if (x < w && gray.getPixel(x, y).r.toInt() < 128)
            byte |= (0x80 >> bit);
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

  Future<void> _printOffense(
    BuildContext context,
    Map<String, dynamic> live,
  ) async {
    if (!_btSupported) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bluetooth printing requires Android or iOS.'),
        ),
      );
      return;
    }

    // Permission
    try {
      await [
        Permission.bluetooth,
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.locationWhenInUse,
      ].request();
    } catch (_) {}

    // Pick printer
    List<BluetoothInfo> devices = [];
    try {
      devices = await PrintBluetoothThermal.pairedBluetooths.timeout(
        const Duration(seconds: 6),
        onTimeout: () => [],
      );
    } catch (_) {}

    if (!context.mounted) return;
    if (devices.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No paired Bluetooth printers found.')),
      );
      return;
    }

    String? selectedMac;
    await showDialog(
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
                  return ListTile(
                    leading: const Icon(Icons.print),
                    title: Text(d.name),
                    subtitle: Text(d.macAdress),
                    onTap: () {
                      selectedMac = d.macAdress;
                      Navigator.pop(ctx);
                    },
                  );
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
            ],
          ),
    );

    if (selectedMac == null || !context.mounted) return;

    final statusNotifier = ValueNotifier<String>('Connecting…');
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
                      Text('Printing…'),
                    ],
                  ),
                  content: Text(status, textAlign: TextAlign.center),
                ),
          ),
    ).then((_) => dialogOpen = false);

    void upd(String m) {
      if (statusNotifier.hasListeners) statusNotifier.value = m;
    }

    try {
      try {
        await PrintBluetoothThermal.disconnect;
      } catch (_) {}
      await Future.delayed(const Duration(milliseconds: 500));

      final connected = await PrintBluetoothThermal.connect(
        macPrinterAddress: selectedMac!,
      ).timeout(const Duration(seconds: 10), onTimeout: () => false);
      if (!connected) throw Exception('Connection failed.');

      upd('Building receipt…');

      // Load signature bytes for printing
      Uint8List? sigBytes;
      final sigUrl = live['driverSignature']?.toString() ?? '';
      final sigB64 = live['driverSignatureBase64']?.toString() ?? '';
      if (sigUrl.isNotEmpty && sigUrl.startsWith('http')) {
        try {
          final res = await http.get(Uri.parse(sigUrl));
          if (res.statusCode == 200) sigBytes = res.bodyBytes;
        } catch (_) {}
      } else if (sigB64.isNotEmpty) {
        try {
          sigBytes = base64Decode(sigB64);
        } catch (_) {}
      }

      const ESC = 0x1B;
      const GS = 0x1D;
      const LF = 0x0A;
      final b = <int>[];
      void e(List<int> cmd) => b.addAll(cmd);
      void ln(String s) => b.addAll(_txt(s));

      final viols = (live['violations'] as List<dynamic>?) ?? [];
      final tickNo = (live['ticketNumber'] ?? '').toString();
      final dateTs = live['violationDate'];
      final dateFmt =
          dateTs is Timestamp
              ? DateFormat('MMM dd, yyyy').format(dateTs.toDate())
              : 'N/A';
      final timeFmt =
          dateTs is Timestamp
              ? DateFormat('h:mm a').format(dateTs.toDate())
              : '';
      final aup = (live['admittedUnderProtest'] ?? '').toString();
      final isPaid = (live['or_number']?.toString() ?? '').isNotEmpty;

      e([ESC, 0x40]);
      e([ESC, 0x61, 0x01, ESC, 0x45, 0x01, GS, 0x21, 0x11]);
      ln('TMU TICKETER');
      e([GS, 0x21, 0x00]);
      ln('ORDINANCE VIOLATION RECEIPT');
      e([ESC, 0x45, 0x00]);
      ln('================================');

      if (tickNo.isNotEmpty) {
        e([ESC, 0x61, 0x01, ESC, 0x45, 0x01]);
        ln('Ticket No.: $tickNo');
        e([ESC, 0x45, 0x00]);
      }
      e([ESC, 0x61, 0x00, ESC, 0x45, 0x01]);
      ln('Date : $dateFmt');
      if (timeFmt.isNotEmpty) ln('Time : $timeFmt');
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
        'Name  : ${live['officerName'] ?? ''}',
        'ID No.: ${live['officerId'] ?? ''}',
      ]);
      sec('DRIVER INFORMATION', [
        'First  : ${live['driversFirstName'] ?? ''}',
        'Middle : ${live['driversMiddleName'] ?? ''}',
        'Last   : ${live['driversLastName'] ?? ''}',
        'Addr   : ${live['address'] ?? ''}',
        'DL/Prm : ${live['dlPermitNo'] ?? 'N/A'}',
      ]);
      sec('VEHICLE INFORMATION', [
        'Plate  : ${live['plateNumber'] ?? 'N/A'}',
        'MVRR#  : ${live['mvrrNo'] ?? ''}',
        'CR No. : ${live['crNo'] ?? ''}',
        'Make   : ${live['vehicleMake'] ?? ''}',
        'Model  : ${live['vehicleModel'] ?? ''}',
        'Type   : ${live['vehicleType'] ?? ''}',
      ]);
      sec('OWNER INFORMATION', [
        'First  : ${live['ownerName'] ?? ''}',
        'Middle : ${live['ownerMiddleName'] ?? ''}',
        'Last   : ${live['ownerLastName'] ?? ''}',
        'Addr   : ${live['ownerAddress'] ?? ''}',
      ]);

      e([ESC, 0x45, 0x01]);
      ln('VIOLATIONS COMMITTED:');
      e([ESC, 0x45, 0x00]);
      if (viols.isEmpty) {
        ln('  (none)');
      } else {
        for (final v in viols) ln('* $v');
      }
      ln('--------------------------------');

      final accPlace = (live['accidentPlace'] ?? '').toString().trim();
      e([ESC, 0x45, 0x01]);
      ln('Accident: ${live['accidentOccurred'] == true ? 'YES' : 'NO'}');
      e([ESC, 0x45, 0x00]);
      if (live['accidentOccurred'] == true && accPlace.isNotEmpty) {
        ln('Place    : $accPlace');
      }

      if (isPaid) {
        ln('--------------------------------');
        e([ESC, 0x45, 0x01]);
        ln('PAYMENT:');
        e([ESC, 0x45, 0x00]);
        ln('OR No. : ${live['or_number']}');
        if ((live['or_amount'] ?? '').toString().isNotEmpty)
          ln('Amount : P${live['or_amount']}');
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

      e([ESC, 0x61, 0x01, ESC, 0x45, 0x01]);
      ln('[ $aup ]');
      e([ESC, 0x45, 0x00, ESC, 0x61, 0x00]);
      b.add(LF);

      ln("Driver's Signature:");
      b.add(LF);

      if (sigBytes != null && sigBytes.isNotEmpty) {
        upd('Converting signature…');
        final escSig = _sigToEscPos(sigBytes, targetWidth: 384);
        if (escSig.isNotEmpty) {
          e([ESC, 0x61, 0x01]);
          b.addAll(escSig);
          e([ESC, 0x61, 0x00]);
        }
        b.add(LF);
      }

      ln('________________________________');
      final driverFull =
          [
                live['driversFirstName'] ?? '',
                live['driversMiddleName'] ?? '',
                live['driversLastName'] ?? '',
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

      upd('Sending to printer…');
      final printed = await PrintBluetoothThermal.writeBytes(b);
      if (!printed) throw Exception('Printer did not accept data.');

      upd('Done! ✅');
      await Future.delayed(const Duration(milliseconds: 800));
    } catch (e) {
      upd('Failed: $e');
      await Future.delayed(const Duration(seconds: 2));
    } finally {
      if (context.mounted && dialogOpen) {
        Navigator.of(context).pop();
        dialogOpen = false;
      }
      statusNotifier.dispose();
    }
  }

  // ── Signature widget ───────────────────────────────────────────────────────
  Widget _sigWidget(BuildContext context, Map<String, dynamic> v) {
    final url = (v['driverSignature'] ?? '').toString();
    final b64 = (v['driverSignatureBase64'] ?? '').toString();
    final hasUrl = url.isNotEmpty && url.startsWith('http');
    final hasB64 = b64.isNotEmpty;
    if (!hasUrl && !hasB64) return _noSig();

    Uint8List? b64Bytes;
    if (hasB64) {
      try {
        b64Bytes = base64Decode(b64);
      } catch (_) {}
    }

    Widget imgContent =
        hasUrl
            ? _NetImage(
              url: url,
              fit: BoxFit.contain,
              width: double.infinity,
              height: 130,
            )
            : b64Bytes != null
            ? Image.memory(
              b64Bytes,
              fit: BoxFit.contain,
              width: double.infinity,
              height: 130,
            )
            : _noSig();

    return GestureDetector(
      onTap:
          () => _openViewer(
            context,
            title: "Driver's Signature",
            url: hasUrl ? url : null,
            bytes: b64Bytes,
          ),
      child: Stack(
        children: [
          Container(
            width: double.infinity,
            height: 130,
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: Colors.deepPurple.shade200, width: 1.5),
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.04),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: imgContent,
            ),
          ),
          Positioned(
            top: 6,
            right: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black45,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.open_in_full, size: 11, color: Colors.white),
                  SizedBox(width: 3),
                  Text(
                    'View',
                    style: TextStyle(color: Colors.white, fontSize: 10),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _noSig() => Container(
    width: double.infinity,
    height: 90,
    decoration: BoxDecoration(
      color: Colors.grey.shade50,
      border: Border.all(color: Colors.deepPurple.shade100, width: 1.5),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.draw_outlined, size: 24, color: Colors.grey.shade300),
          const SizedBox(height: 4),
          Text(
            'No signature on record',
            style: TextStyle(color: Colors.grey.shade400, fontSize: 12),
          ),
        ],
      ),
    ),
  );

  Widget _accidentPhotoWidget(BuildContext context, Map<String, dynamic> v) {
    final url = (v['accidentPhotoUrl'] ?? '').toString();
    if (url.isEmpty || !url.startsWith('http')) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(Icons.photo_camera, size: 14, color: Colors.orange.shade700),
            const SizedBox(width: 6),
            Text(
              'Accident Photo',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12.5,
                color: Colors.orange.shade800,
              ),
            ),
            const Spacer(),
            GestureDetector(
              onTap:
                  () => _openViewer(context, title: 'Accident Photo', url: url),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  border: Border.all(color: Colors.orange.shade300),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.open_in_full,
                      size: 11,
                      color: Colors.orange.shade700,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Full Screen',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.orange.shade700,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        GestureDetector(
          onTap: () => _openViewer(context, title: 'Accident Photo', url: url),
          child: Stack(
            children: [
              Container(
                width: double.infinity,
                height: 180,
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.orange.shade200, width: 1.5),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: _NetImage(
                    url: url,
                    fit: BoxFit.cover,
                    width: double.infinity,
                    height: 180,
                  ),
                ),
              ),
              Positioned(
                bottom: 8,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.touch_app, size: 12, color: Colors.white),
                      SizedBox(width: 4),
                      Text(
                        'Tap to view',
                        style: TextStyle(color: Colors.white, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── helpers ────────────────────────────────────────────────────────────────
  Widget _chip(
    String label,
    Color fg,
    Color bg,
    Color border, {
    IconData? icon,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: bg,
      border: Border.all(color: border),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 10, color: fg),
          const SizedBox(width: 3),
        ],
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: fg,
          ),
        ),
      ],
    ),
  );

  Widget _paymentBadge(bool isPaid, String orNumber, String orAmount) {
    if (isPaid) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: _paidColor,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.check_circle, size: 13, color: Colors.white),
            const SizedBox(width: 5),
            const Text(
              'PAID',
              style: TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              width: 1,
              height: 12,
              color: Colors.white.withOpacity(0.4),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.receipt_long, size: 11, color: Colors.white70),
            const SizedBox(width: 3),
            Text(
              'OR# $orNumber',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (orAmount.isNotEmpty) ...[
              const SizedBox(width: 5),
              Text(
                '• ₱$orAmount',
                style: const TextStyle(color: Colors.white70, fontSize: 10),
              ),
            ],
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEBEE),
        border: Border.all(color: _unpaidColor.withOpacity(0.4)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cancel_outlined, size: 13, color: _unpaidColor),
          SizedBox(width: 5),
          Text(
            'UNPAID',
            style: TextStyle(
              color: _unpaidColor,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoBox({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
    required Color bg,
    required Color border,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: bg,
      border: Border.all(color: border),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Column(
      children: [
        Icon(icon, size: 17, color: color),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(fontSize: 9.5, color: Colors.grey.shade500),
        ),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 12,
            color: color,
          ),
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    ),
  );

  // ── BUILD ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final offColor = widget.offense['color'] as Color;
    final offBg = widget.offense['bg'] as Color;
    final offBorder = widget.offense['border'] as Color;
    final offLabel = widget.offense['label'] as String;
    final offIcon = widget.offense['icon'] as IconData;

    return StreamBuilder<DocumentSnapshot>(
      stream:
          FirebaseFirestore.instance
              .collection('ordinance_violations')
              .doc(widget.docId)
              .snapshots(),
      builder: (context, snap) {
        final live =
            (snap.hasData && snap.data!.exists)
                ? (snap.data!.data() as Map<String, dynamic>)
                : widget.initialData;

        final violations =
            (live['violations'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            [];
        final ticketNo = (live['ticketNumber'] ?? '—').toString();
        final aup = (live['admittedUnderProtest'] ?? '').toString();
        final accidentOccurred = live['accidentOccurred'] == true;
        final accidentPlace = (live['accidentPlace'] ?? '').toString();
        final hasAccidentPhoto =
            (live['accidentPhotoUrl'] ?? '').toString().trim().isNotEmpty;
        final orNumber = (live['or_number'] ?? '').toString().trim();
        final orAmount = (live['or_amount'] ?? '').toString().trim();
        final isPaid = orNumber.isNotEmpty;
        final date = _fmt(live['violationDate']);
        final sigUrl = live['driverSignature']?.toString() ?? '';
        final sigB64 = live['driverSignatureBase64']?.toString() ?? '';
        final hasSig = sigUrl.isNotEmpty || sigB64.isNotEmpty;

        return Card(
          margin: const EdgeInsets.only(bottom: 14),
          elevation: 2,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: widget.isDuplicate ? Colors.red.shade400 : offBorder,
              width: widget.isDuplicate ? 2.0 : 1.5,
            ),
          ),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 6,
            ),
            leading: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: offBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(offIcon, color: offColor, size: 26),
            ),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _chip(offLabel, offColor, offBg, offBorder),
                    const SizedBox(width: 6),
                    _chip(
                      '# $ticketNo',
                      Colors.grey.shade700,
                      Colors.grey.shade100,
                      Colors.grey.shade300,
                      icon: Icons.confirmation_number_outlined,
                    ),
                    if (widget.isDuplicate) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          border: Border.all(color: Colors.red.shade300),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.warning_amber,
                              size: 11,
                              color: Colors.red,
                            ),
                            SizedBox(width: 3),
                            Text(
                              'DUPLICATE',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: Colors.red,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (accidentOccurred) ...[
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.warning_amber,
                        color: Colors.red,
                        size: 15,
                      ),
                    ],
                    if (hasAccidentPhoto) ...[
                      const SizedBox(width: 4),
                      Icon(
                        Icons.photo_camera,
                        color: Colors.orange.shade600,
                        size: 15,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                _paymentBadge(isPaid, orNumber, orAmount),
              ],
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    date,
                    style: TextStyle(
                      color: Colors.grey.shade500,
                      fontSize: 11.5,
                    ),
                  ),
                  if (violations.isNotEmpty)
                    Text(
                      violations.first,
                      style: TextStyle(
                        color: Colors.red.shade600,
                        fontSize: 11.5,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            // trailing action buttons
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Print button (mobile only)
                if (_btSupported)
                  IconButton(
                    icon: const Icon(Icons.print_outlined, size: 20),
                    tooltip: 'Print this offense',
                    onPressed: () => _printOffense(context, live),
                  ),
                // Delete button (admin only)
                IconButton(
                  icon: Icon(
                    Icons.delete_outline,
                    size: 20,
                    color:
                        widget.isDuplicate ? Colors.red : Colors.grey.shade500,
                  ),
                  tooltip: 'Delete this record (admin)',
                  onPressed: () => _deleteRecord(context),
                ),
                const Icon(Icons.expand_more, color: Colors.grey),
              ],
            ),

            // ── Expanded detail ────────────────────────────────────────────
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Divider(color: offBorder.withOpacity(0.5), thickness: 1),

                    // Duplicate warning in expanded
                    if (widget.isDuplicate) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          border: Border.all(
                            color: Colors.red.shade300,
                            width: 1.5,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              color: Colors.red.shade700,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'This record has the same ticket number as another entry. '
                                'Use the delete button to remove the duplicate.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.red.shade800,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.delete_forever,
                                color: Colors.red.shade700,
                              ),
                              tooltip: 'Delete duplicate',
                              onPressed: () => _deleteRecord(context),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // OR payment row
                    Row(
                      children: [
                        Expanded(
                          child: _infoBox(
                            icon: Icons.confirmation_number,
                            label: 'Ticket No.',
                            value: ticketNo,
                            color: Colors.grey.shade700,
                            bg: Colors.grey.shade50,
                            border: Colors.grey.shade200,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _infoBox(
                            icon:
                                aup == 'ADMITTED'
                                    ? Icons.check_circle_outline
                                    : Icons.gavel_outlined,
                            label: 'Acknowledgement',
                            value: aup.isEmpty ? 'N/A' : aup,
                            color:
                                aup == 'ADMITTED'
                                    ? Colors.green.shade700
                                    : Colors.orange.shade700,
                            bg:
                                aup == 'ADMITTED'
                                    ? Colors.green.shade50
                                    : Colors.orange.shade50,
                            border:
                                aup == 'ADMITTED'
                                    ? Colors.green.shade200
                                    : Colors.orange.shade200,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // OR + print button row
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => _showOrDialog(context, live),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    isPaid ? _green : _navy.withOpacity(0.07),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color:
                                      isPaid ? _green : _navy.withOpacity(0.2),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    isPaid
                                        ? Icons.edit
                                        : Icons.add_circle_outline,
                                    size: 13,
                                    color: isPaid ? Colors.white : _navy,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    isPaid ? 'Edit OR' : 'Add OR Number',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isPaid ? Colors.white : _navy,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (_btSupported) ...[
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () => _printOffense(context, live),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: _navy.withOpacity(0.07),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: _navy.withOpacity(0.2),
                                ),
                              ),
                              child: const Row(
                                children: [
                                  Icon(
                                    Icons.print_outlined,
                                    size: 13,
                                    color: _navy,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Print',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: _navy,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),

                    widget.secLabel(
                      'Officer',
                      Icons.badge_outlined,
                      Colors.teal.shade700,
                    ),
                    widget.infoRow(
                      Icons.person,
                      'Name',
                      live['officerName'],
                      color: Colors.teal.shade700,
                    ),
                    widget.infoRow(
                      Icons.badge,
                      'ID No.',
                      live['officerId'],
                      color: Colors.teal.shade700,
                    ),

                    widget.secLabel(
                      'Driver Information',
                      Icons.person,
                      Colors.green.shade700,
                    ),
                    widget.infoRow(
                      Icons.drive_eta,
                      'First Name',
                      live['driversFirstName'],
                    ),
                    widget.infoRow(
                      Icons.drive_eta,
                      'Middle Name',
                      live['driversMiddleName'],
                    ),
                    widget.infoRow(
                      Icons.drive_eta,
                      'Last Name',
                      live['driversLastName'],
                    ),
                    widget.infoRow(Icons.home, 'Address', live['address']),
                    widget.infoRow(
                      Icons.credit_card,
                      'DL/Permit',
                      live['dlPermitNo'],
                    ),

                    widget.secLabel(
                      'Vehicle Information',
                      Icons.directions_car,
                      Colors.indigo,
                    ),
                    widget.infoRow(
                      Icons.pin,
                      'Plate No.',
                      live['plateNumber'],
                      color: Colors.indigo,
                    ),
                    widget.infoRow(
                      Icons.receipt_long,
                      'MVRR #',
                      live['mvrrNo'],
                      color: Colors.indigo,
                    ),
                    widget.infoRow(
                      Icons.receipt,
                      'CR No.',
                      live['crNo'],
                      color: Colors.indigo,
                    ),
                    widget.infoRow(
                      Icons.car_repair,
                      'Make',
                      live['vehicleMake'],
                      color: Colors.indigo,
                    ),
                    widget.infoRow(
                      Icons.directions_car,
                      'Model',
                      live['vehicleModel'],
                      color: Colors.indigo,
                    ),
                    widget.infoRow(
                      Icons.local_shipping,
                      'Type',
                      live['vehicleType'],
                      color: Colors.indigo,
                    ),

                    widget.secLabel(
                      'Owner Information',
                      Icons.person_outline,
                      Colors.deepOrange,
                    ),
                    widget.infoRow(
                      Icons.person,
                      'First Name',
                      live['ownerName'],
                      color: Colors.deepOrange,
                    ),
                    widget.infoRow(
                      Icons.person,
                      'Middle Name',
                      live['ownerMiddleName'],
                      color: Colors.deepOrange,
                    ),
                    widget.infoRow(
                      Icons.person,
                      'Last Name',
                      live['ownerLastName'],
                      color: Colors.deepOrange,
                    ),
                    widget.infoRow(
                      Icons.home,
                      'Address',
                      live['ownerAddress'],
                      color: Colors.deepOrange,
                    ),

                    widget.secLabel(
                      'Violations Committed',
                      Icons.gavel,
                      Colors.red.shade700,
                    ),
                    const SizedBox(height: 4),
                    violations.isEmpty
                        ? Text(
                          'No violations listed',
                          style: TextStyle(
                            color: Colors.grey.shade400,
                            fontSize: 13,
                          ),
                        )
                        : Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children:
                              violations
                                  .map(
                                    (v) => Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.red.shade50,
                                        border: Border.all(
                                          color: Colors.red.shade200,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        v,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.red.shade700,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                        ),

                    if (accidentOccurred) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          border: Border.all(color: Colors.red.shade300),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              color: Colors.red.shade600,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Accident Occurred',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.red.shade700,
                                    ),
                                  ),
                                  if (accidentPlace.isNotEmpty)
                                    Text(
                                      'Place: $accidentPlace',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: Colors.red.shade600,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      _accidentPhotoWidget(context, live),
                    ],

                    // Signature
                    Padding(
                      padding: const EdgeInsets.only(top: 14, bottom: 2),
                      child: Row(
                        children: [
                          Icon(
                            Icons.draw_outlined,
                            size: 14,
                            color: Colors.deepPurple.shade400,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            "Driver's Signature",
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                              color: Colors.deepPurple.shade700,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            'Tap to view full screen',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade400,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    _sigWidget(context, live),

                    if (live['createdAt'] != null) ...[
                      const SizedBox(height: 10),
                      Center(
                        child: Text(
                          'Recorded: ${DateFormat('MMM d, y — h:mm a').format((live['createdAt'] as Timestamp).toDate())}',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade400,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
