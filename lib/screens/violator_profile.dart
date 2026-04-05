import 'dart:convert';
import 'dart:io' show File;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import 'package:gal/gal.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  WEB / WINDOWS IMAGE HELPER
//  On Web & Windows, Image.network() can fail due to CORS + missing
//  flutter_web_auth headers. We download the bytes ourselves via http.get()
//  and display with Image.memory() — works on all platforms.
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
      } else {
        if (mounted) setState(() { _loading = false; _error = true; });
      }
    } catch (_) {
      if (mounted) setState(() { _loading = false; _error = true; });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return SizedBox(
        width: widget.width,
        height: widget.height,
        child: const Center(
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.orange),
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
              Icon(Icons.broken_image_outlined,
                  color: Colors.grey.shade400, size: 32),
              const SizedBox(height: 4),
              Text('Failed to load',
                  style: TextStyle(color: Colors.grey.shade400, fontSize: 11)),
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
//  FULL-SCREEN VIEWER  (photo or signature)
//  • Pinch-to-zoom via InteractiveViewer
//  • "Save to Gallery" button
//  • On Web/Windows: opens URL in browser as fallback for saving
// ─────────────────────────────────────────────────────────────────────────────
class _FullScreenViewer extends StatefulWidget {
  final String url;
  final String title;
  final bool isBase64;
  final String base64Data;

  const _FullScreenViewer({
    required this.url,
    required this.title,
    this.isBase64 = false,
    this.base64Data = '',
  });

  @override
  State<_FullScreenViewer> createState() => _FullScreenViewerState();
}

class _FullScreenViewerState extends State<_FullScreenViewer> {
  final TransformationController _ctrl = TransformationController();
  bool _zoomed = false;
  Uint8List? _bytes;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadBytes();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _loadBytes() async {
    try {
      if (widget.isBase64 && widget.base64Data.isNotEmpty) {
        final b = base64Decode(widget.base64Data);
        if (mounted) setState(() { _bytes = b; _loading = false; });
        return;
      }
      if (widget.url.isNotEmpty) {
        final res = await http.get(Uri.parse(widget.url));
        if (res.statusCode == 200 && mounted) {
          setState(() { _bytes = res.bodyBytes; _loading = false; });
          return;
        }
      }
      if (mounted) setState(() => _loading = false);
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveImage() async {
    if (_bytes == null) {
      _snack('Image not loaded yet.', Colors.orange);
      return;
    }

    setState(() => _saving = true);

    try {
      // ── Web / Windows: trigger browser download ────────────────────────────
      if (kIsWeb) {
        // On web, open the URL in a new tab — the browser handles saving
        final uri = Uri.parse(widget.url);
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
          _snack('Opened in browser — use browser Save to download.', Colors.blue);
        } else {
          _snack('Cannot open URL.', Colors.red);
        }
        return;
      }

      // ── Desktop Windows ────────────────────────────────────────────────────
      if (!kIsWeb &&
          (Theme.of(context).platform == TargetPlatform.windows ||
              Theme.of(context).platform == TargetPlatform.macOS ||
              Theme.of(context).platform == TargetPlatform.linux)) {
        final dir = await getDownloadsDirectory() ??
            await getApplicationDocumentsDirectory();
        final ts = DateTime.now().millisecondsSinceEpoch;
        final file = File('${dir.path}/${widget.title.replaceAll(' ', '_')}_$ts.jpg');
        await file.writeAsBytes(_bytes!);
        _snack('Saved to: ${file.path}', Colors.green);
        return;
      }

      // ── Android / iOS: save to Gallery ────────────────────────────────────
      final status = await Permission.storage.request();
      if (!status.isGranted) {
        // Android 13+ uses photos permission instead
        final photos = await Permission.photos.request();
        if (!photos.isGranted) {
          _snack('Storage permission denied.', Colors.red);
          return;
        }
      }

      await Gal.putImageBytes(
        _bytes!,
        name: '${widget.title.replaceAll(' ', '_')}_${DateTime.now().millisecondsSinceEpoch}',
      );
      _snack('Saved to gallery ✓', Colors.green);
    } catch (e) {
      _snack('Error saving: $e', Colors.red);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _snack(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: color,
            duration: const Duration(seconds: 3)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.title,
            style: const TextStyle(color: Colors.white, fontSize: 16)),
        actions: [
          if (_zoomed)
            IconButton(
              icon: const Icon(Icons.zoom_out_map, color: Colors.white),
              tooltip: 'Reset zoom',
              onPressed: () {
                _ctrl.value = Matrix4.identity();
                setState(() => _zoomed = false);
              },
            ),
          // Save button
          _saving
              ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(
                      width: 22, height: 22,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2)))
              : IconButton(
                  icon: const Icon(Icons.save_alt, color: Colors.white),
                  tooltip: kIsWeb
                      ? 'Open in browser to save'
                      : 'Save to gallery / downloads',
                  onPressed: _saveImage,
                ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: Colors.orange))
          : _bytes == null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.broken_image_outlined,
                          color: Colors.white38, size: 64),
                      const SizedBox(height: 12),
                      const Text('Failed to load image',
                          style: TextStyle(color: Colors.white54)),
                      const SizedBox(height: 16),
                      if (widget.url.isNotEmpty)
                        TextButton.icon(
                          onPressed: () async {
                            final uri = Uri.parse(widget.url);
                            if (await canLaunchUrl(uri)) {
                              await launchUrl(uri,
                                  mode: LaunchMode.externalApplication);
                            }
                          },
                          icon: const Icon(Icons.open_in_browser,
                              color: Colors.orange),
                          label: const Text('Open in Browser',
                              style: TextStyle(color: Colors.orange)),
                        ),
                    ],
                  ),
                )
              : Stack(
                  children: [
                    Center(
                      child: InteractiveViewer(
                        transformationController: _ctrl,
                        minScale: 0.5,
                        maxScale: 6.0,
                        onInteractionEnd: (details) {
                          final scale = _ctrl.value.getMaxScaleOnAxis();
                          setState(() => _zoomed = scale > 1.05);
                        },
                        child: Image.memory(_bytes!, fit: BoxFit.contain),
                      ),
                    ),
                    // Bottom hint
                    Positioned(
                      bottom: 16,
                      left: 0, right: 0,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            kIsWeb
                                ? 'Tap ↓ to open in browser for saving'
                                : 'Pinch to zoom  •  Tap ↓ to save',
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 12),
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
//  MAIN SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class ViolatorProfileScreen extends StatelessWidget {
  final String driversFirstName;
  final String driversLastName;
  final String dlPermitNo;

  const ViolatorProfileScreen({
    super.key,
    required this.driversFirstName,
    required this.driversLastName,
    required this.dlPermitNo,
  });

  static const _paidColor = Color(0xFF1B6B3A);
  static const _unpaidColor = Color(0xFFB71C1C);

  Map<String, dynamic> _offenseInfo(int n) {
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

  Map<String, dynamic> _totalSummary(int total) {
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
          Icon(icon, size: 15, color: color ?? const Color(0xFF2E7D32)),
          const SizedBox(width: 8),
          SizedBox(
            width: 110,
            child: Text('$label:',
                style: const TextStyle(
                    fontWeight: FontWeight.w600, fontSize: 12.5)),
          ),
          Expanded(
            child: Text(
              text.isEmpty ? '—' : text,
              style: TextStyle(
                  fontSize: 12.5,
                  color: text.isEmpty
                      ? Colors.grey.shade400
                      : Colors.grey.shade800),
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
            Text(text,
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                    color: color)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final fullName = '$driversFirstName $driversLastName'.trim();

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text('Violator Profile',
            style: TextStyle(color: Colors.white)),
        backgroundColor: const Color(0xFF2E7D32),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('ordinance_violations')
            .where('dlPermitNo', isEqualTo: dlPermitNo)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          final docs = snapshot.data?.docs ?? [];
          final sortedDocs = List.from(docs)
            ..sort((a, b) {
              final aD = (a.data() as Map)['violationDate'];
              final bD = (b.data() as Map)['violationDate'];
              if (aD == null || bD == null) return 0;
              return aD.toDate().compareTo(bD.toDate());
            });

          final total = sortedDocs.length;
          final summary = _totalSummary(total);
          final latest = total > 0
              ? sortedDocs.last.data() as Map<String, dynamic>
              : <String, dynamic>{};

          int paidCount = sortedDocs
              .where((d) =>
                  ((d.data() as Map)['or_number']?.toString().trim() ?? '')
                      .isNotEmpty)
              .length;
          int unpaidCount = total - paidCount;

          final displayDocs = List.from(sortedDocs.reversed);

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Profile card ──────────────────────────────────────────
                Card(
                  elevation: 3,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 38,
                          backgroundColor: const Color(0xFF2E7D32),
                          child: Text(
                            driversFirstName.isNotEmpty
                                ? driversFirstName[0].toUpperCase()
                                : '?',
                            style: const TextStyle(
                                fontSize: 34,
                                color: Colors.white,
                                fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(fullName,
                            style: const TextStyle(
                                fontSize: 21, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 5),
                          decoration: BoxDecoration(
                            color: summary['bg'] as Color,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            summary['label'] as String,
                            style: TextStyle(
                                color: summary['color'] as Color,
                                fontWeight: FontWeight.bold,
                                fontSize: 13),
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
                                fg: _paidColor,
                                bg: const Color(0xFFE8F5E9),
                              ),
                              const SizedBox(width: 10),
                              _pillBadge(
                                label: '$unpaidCount Unpaid',
                                icon: Icons.cancel_outlined,
                                fg: _unpaidColor,
                                bg: const Color(0xFFFFEBEE),
                              ),
                            ],
                          ),
                        const SizedBox(height: 14),
                        const Divider(),
                        const SizedBox(height: 6),
                        _infoRow(Icons.badge, 'DL/Permit No.',
                            latest['dlPermitNo']),
                        _infoRow(Icons.home, 'Address', latest['address']),
                        _infoRow(Icons.directions_car, 'Plate No.',
                            latest['plateNumber']),
                        _infoRow(
                            Icons.car_repair, 'Make', latest['vehicleMake']),
                        _infoRow(Icons.directions_car, 'Model',
                            latest['vehicleModel']),
                        _infoRow(Icons.local_shipping, 'Type',
                            latest['vehicleType']),
                        _infoRow(
                            Icons.person_outline, 'Owner', latest['ownerName']),
                        _infoRow(Icons.home_outlined, 'Owner Address',
                            latest['ownerAddress']),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // ── History header ────────────────────────────────────────
                Row(
                  children: [
                    const Icon(Icons.history, color: Color(0xFF2E7D32)),
                    const SizedBox(width: 8),
                    const Text('Violation History',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1B5E20))),
                    const Spacer(),
                    Text('$total Record${total != 1 ? 's' : ''}',
                        style: TextStyle(
                            fontSize: 13, color: Colors.grey.shade600)),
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
                      final doc =
                          displayDocs[index] as QueryDocumentSnapshot;
                      final offenseNumber = total - index;
                      final offense = _offenseInfo(offenseNumber);
                      return _OffenseTile(
                        key: ValueKey(doc.id),
                        docId: doc.id,
                        initialData: doc.data() as Map<String, dynamic>,
                        offenseNumber: offenseNumber,
                        offense: offense,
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

  Widget _pillBadge({
    required String label,
    required IconData icon,
    required Color fg,
    required Color bg,
  }) =>
      Container(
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
            Text(label,
                style: TextStyle(
                    color: fg,
                    fontWeight: FontWeight.bold,
                    fontSize: 12)),
          ],
        ),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
//  OFFENSE TILE
// ─────────────────────────────────────────────────────────────────────────────
class _OffenseTile extends StatefulWidget {
  final String docId;
  final Map<String, dynamic> initialData;
  final int offenseNumber;
  final Map<String, dynamic> offense;
  final Widget Function(IconData, String, dynamic, {Color? color}) infoRow;
  final Widget Function(String, IconData, Color) secLabel;

  const _OffenseTile({
    super.key,
    required this.docId,
    required this.initialData,
    required this.offenseNumber,
    required this.offense,
    required this.infoRow,
    required this.secLabel,
  });

  @override
  State<_OffenseTile> createState() => _OffenseTileState();
}

class _OffenseTileState extends State<_OffenseTile> {
  static const _paidColor = Color(0xFF1B6B3A);
  static const _unpaidColor = Color(0xFFB71C1C);

  String _fmt(dynamic ts) {
    if (ts == null) return 'Unknown date';
    if (ts is! Timestamp) return ts.toString();
    return DateFormat('MMM d, y — h:mm a').format(ts.toDate());
  }

  // ── Open full-screen viewer ────────────────────────────────────────────────
  void _openViewer(BuildContext context,
      {required String url,
      required String title,
      bool isBase64 = false,
      String base64Data = ''}) {
    Navigator.of(context).push(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _FullScreenViewer(
        url: url,
        title: title,
        isBase64: isBase64,
        base64Data: base64Data,
      ),
    ));
  }

  // ── Signature widget ───────────────────────────────────────────────────────
  Widget _sigWidget(BuildContext context, Map<String, dynamic> v) {
    final url = (v['driverSignature'] ?? '').toString();
    final b64 = (v['driverSignatureBase64'] ?? '').toString();

    final bool hasUrl = url.isNotEmpty && url.startsWith('http');
    final bool hasB64 = b64.isNotEmpty;

    if (!hasUrl && !hasB64) {
      return Container(
        width: double.infinity,
        height: 100,
        decoration: BoxDecoration(
          color: Colors.grey.shade50,
          border: Border.all(color: Colors.deepPurple.shade100, width: 1.5),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.draw_outlined, size: 28, color: Colors.grey.shade300),
              const SizedBox(height: 4),
              Text('No signature on record',
                  style: TextStyle(color: Colors.grey.shade400, fontSize: 12)),
            ],
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: () => _openViewer(
        context,
        url: hasUrl ? url : '',
        title: "Driver's Signature",
        isBase64: hasB64 && !hasUrl,
        base64Data: hasB64 && !hasUrl ? b64 : '',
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
                    offset: const Offset(0, 2))
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: hasUrl
                  ? _NetImage(url: url, fit: BoxFit.contain,
                      width: double.infinity, height: 130)
                  : (() {
                      try {
                        return Image.memory(base64Decode(b64),
                            fit: BoxFit.contain,
                            width: double.infinity,
                            height: 130);
                      } catch (_) {
                        return Center(
                          child: Text('Invalid signature data',
                              style: TextStyle(
                                  color: Colors.grey.shade400, fontSize: 12)),
                        );
                      }
                    })(),
            ),
          ),
          // Tap-to-expand hint
          Positioned(
            top: 6, right: 8,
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
                  Text('View', style: TextStyle(color: Colors.white, fontSize: 10)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Accident photo widget ──────────────────────────────────────────────────
  Widget _accidentPhotoWidget(BuildContext context, Map<String, dynamic> v) {
    final url = (v['accidentPhotoUrl'] ?? '').toString();
    if (url.isEmpty || !url.startsWith('http')) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        // Section header
        Row(
          children: [
            Icon(Icons.photo_camera, size: 14, color: Colors.orange.shade700),
            const SizedBox(width: 6),
            Text('Accident Photo',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                    color: Colors.orange.shade800)),
            const Spacer(),
            GestureDetector(
              onTap: () => _openViewer(context,
                  url: url, title: 'Accident Photo'),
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
                    Icon(Icons.open_in_full, size: 11,
                        color: Colors.orange.shade700),
                    const SizedBox(width: 4),
                    Text('Full Screen',
                        style: TextStyle(
                            fontSize: 11, color: Colors.orange.shade700,
                            fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Photo thumbnail — tap to open full-screen viewer
        GestureDetector(
          onTap: () => _openViewer(context, url: url, title: 'Accident Photo'),
          child: Stack(
            children: [
              Container(
                width: double.infinity,
                height: 200,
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
                    height: 200,
                  ),
                ),
              ),
              // Overlay hint
              Positioned(
                bottom: 8, right: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.touch_app, size: 13, color: Colors.white),
                      SizedBox(width: 4),
                      Text('Tap to view & save',
                          style: TextStyle(
                              color: Colors.white, fontSize: 11)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          kIsWeb
              ? 'Tap photo → opens in browser for saving'
              : 'Tap photo to view full screen & save to gallery',
          style: TextStyle(
              fontSize: 11,
              color: Colors.grey.shade400,
              fontStyle: FontStyle.italic),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final offColor = widget.offense['color'] as Color;
    final offBg = widget.offense['bg'] as Color;
    final offBorder = widget.offense['border'] as Color;
    final offLabel = widget.offense['label'] as String;
    final offIcon = widget.offense['icon'] as IconData;

    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('ordinance_violations')
          .doc(widget.docId)
          .snapshots(),
      builder: (context, snap) {
        final live = (snap.hasData && snap.data!.exists)
            ? (snap.data!.data() as Map<String, dynamic>)
            : widget.initialData;

        final violations = (live['violations'] as List<dynamic>?)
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

        return Card(
          margin: const EdgeInsets.only(bottom: 14),
          elevation: 2,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: offBorder, width: 1.5),
          ),
          child: ExpansionTile(
            tilePadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            leading: Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                color: offBg, borderRadius: BorderRadius.circular(10)),
              child: Icon(offIcon, color: offColor, size: 26),
            ),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _chip(offLabel, offColor, offBg, offBorder),
                    const SizedBox(width: 6),
                    _chip('# $ticketNo', Colors.grey.shade700,
                        Colors.grey.shade100, Colors.grey.shade300,
                        icon: Icons.confirmation_number_outlined),
                    if (accidentOccurred) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.warning_amber,
                          color: Colors.red, size: 15),
                    ],
                    // Photo indicator in collapsed view
                    if (hasAccidentPhoto) ...[
                      const SizedBox(width: 4),
                      Icon(Icons.photo_camera,
                          color: Colors.orange.shade600, size: 15),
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
                  Text(date,
                      style: TextStyle(
                          color: Colors.grey.shade500, fontSize: 11.5)),
                  if (violations.isNotEmpty)
                    Text(violations.first,
                        style: TextStyle(
                            color: Colors.red.shade600, fontSize: 11.5),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                ],
              ),
            ),

            // ── EXPANDED DETAIL ────────────────────────────────────────────
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Divider(color: offBorder.withOpacity(0.5), thickness: 1),

                    _paymentDetailBox(isPaid, orNumber, orAmount),
                    const SizedBox(height: 14),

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
                            icon: aup == 'ADMITTED'
                                ? Icons.check_circle_outline
                                : Icons.gavel_outlined,
                            label: 'Acknowledgement',
                            value: aup.isEmpty ? 'N/A' : aup,
                            color: aup == 'ADMITTED'
                                ? Colors.green.shade700
                                : Colors.orange.shade700,
                            bg: aup == 'ADMITTED'
                                ? Colors.green.shade50
                                : Colors.orange.shade50,
                            border: aup == 'ADMITTED'
                                ? Colors.green.shade200
                                : Colors.orange.shade200,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),

                    widget.secLabel('Officer', Icons.badge_outlined,
                        Colors.teal.shade700),
                    widget.infoRow(Icons.person, 'Name', live['officerName'],
                        color: Colors.teal.shade700),
                    widget.infoRow(Icons.badge, 'ID No.', live['officerId'],
                        color: Colors.teal.shade700),

                    widget.secLabel('Driver Information', Icons.person,
                        Colors.green.shade700),
                    widget.infoRow(
                        Icons.drive_eta, 'First Name', live['driversFirstName']),
                    widget.infoRow(Icons.drive_eta, 'Middle Name',
                        live['driversMiddleName']),
                    widget.infoRow(
                        Icons.drive_eta, 'Last Name', live['driversLastName']),
                    widget.infoRow(Icons.home, 'Address', live['address']),
                    widget.infoRow(Icons.credit_card, 'DL/Permit No.',
                        live['dlPermitNo']),

                    widget.secLabel(
                        'Vehicle Information', Icons.directions_car, Colors.indigo),
                    widget.infoRow(Icons.pin, 'Plate No.', live['plateNumber'],
                        color: Colors.indigo),
                    widget.infoRow(
                        Icons.receipt_long, 'MVRR #', live['mvrrNo'],
                        color: Colors.indigo),
                    widget.infoRow(Icons.receipt, 'CR No.', live['crNo'],
                        color: Colors.indigo),
                    widget.infoRow(
                        Icons.car_repair, 'Make', live['vehicleMake'],
                        color: Colors.indigo),
                    widget.infoRow(
                        Icons.directions_car, 'Model', live['vehicleModel'],
                        color: Colors.indigo),
                    widget.infoRow(
                        Icons.local_shipping, 'Type', live['vehicleType'],
                        color: Colors.indigo),

                    widget.secLabel('Owner Information', Icons.person_outline,
                        Colors.deepOrange),
                    widget.infoRow(Icons.person, 'First Name', live['ownerName'],
                        color: Colors.deepOrange),
                    widget.infoRow(
                        Icons.person, 'Middle Name', live['ownerMiddleName'],
                        color: Colors.deepOrange),
                    widget.infoRow(
                        Icons.person, 'Last Name', live['ownerLastName'],
                        color: Colors.deepOrange),
                    widget.infoRow(Icons.home, 'Address', live['ownerAddress'],
                        color: Colors.deepOrange),

                    widget.secLabel('Violations Committed', Icons.gavel,
                        Colors.red.shade700),
                    const SizedBox(height: 4),
                    violations.isEmpty
                        ? Text('No violations listed',
                            style: TextStyle(
                                color: Colors.grey.shade400, fontSize: 13))
                        : Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: violations
                                .map((v) => Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: Colors.red.shade50,
                                        border: Border.all(
                                            color: Colors.red.shade200),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(v,
                                          style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.red.shade700,
                                              fontWeight: FontWeight.w500)),
                                    ))
                                .toList(),
                          ),

                    // ── Accident box ─────────────────────────────────────
                    if (accidentOccurred) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          border: Border.all(color: Colors.red.shade300),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.warning_amber_rounded,
                                color: Colors.red.shade600, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Accident Occurred',
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: Colors.red.shade700)),
                                  if (accidentPlace.isNotEmpty)
                                    Text('Place: $accidentPlace',
                                        style: TextStyle(
                                            fontSize: 12.5,
                                            color: Colors.red.shade600)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      // ── Accident photo ───────────────────────────────
                      _accidentPhotoWidget(context, live),
                    ],

                    // ── Signature ────────────────────────────────────────
                    Padding(
                      padding: const EdgeInsets.only(top: 14, bottom: 2),
                      child: Row(
                        children: [
                          Icon(Icons.draw_outlined,
                              size: 14, color: Colors.deepPurple.shade400),
                          const SizedBox(width: 6),
                          Text("Driver's Signature",
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12.5,
                                  color: Colors.deepPurple.shade700)),
                          const Spacer(),
                          Text('Tap to view & save',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey.shade400,
                                  fontStyle: FontStyle.italic)),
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
                              fontSize: 11, color: Colors.grey.shade400),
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

  Widget _chip(String label, Color fg, Color bg, Color border,
          {IconData? icon}) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
            color: bg,
            border: Border.all(color: border),
            borderRadius: BorderRadius.circular(8)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 10, color: fg),
              const SizedBox(width: 3),
            ],
            Text(label,
                style: TextStyle(
                    fontSize: 11, fontWeight: FontWeight.bold, color: fg)),
          ],
        ),
      );

  Widget _paymentBadge(bool isPaid, String orNumber, String orAmount) {
    if (isPaid) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
            color: _paidColor, borderRadius: BorderRadius.circular(8)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.check_circle, size: 13, color: Colors.white),
            const SizedBox(width: 5),
            const Text('PAID',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold)),
            const SizedBox(width: 6),
            Container(width: 1, height: 12,
                color: Colors.white.withOpacity(0.4)),
            const SizedBox(width: 6),
            const Icon(Icons.receipt_long, size: 11, color: Colors.white70),
            const SizedBox(width: 3),
            Text('OR# $orNumber',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600)),
            if (orAmount.isNotEmpty) ...[
              const SizedBox(width: 5),
              Text('• ₱$orAmount',
                  style:
                      const TextStyle(color: Colors.white70, fontSize: 10)),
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
          borderRadius: BorderRadius.circular(8)),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cancel_outlined, size: 13, color: _unpaidColor),
          SizedBox(width: 5),
          Text('UNPAID — No OR on record',
              style: TextStyle(
                  color: _unpaidColor,
                  fontSize: 11,
                  fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _paymentDetailBox(bool isPaid, String orNumber, String orAmount) {
    if (isPaid) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: const Color(0xFFE8F5E9),
            borderRadius: BorderRadius.circular(12),
            border:
                Border.all(color: _paidColor.withOpacity(0.3))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.check_circle, color: _paidColor, size: 18),
                SizedBox(width: 8),
                Text('PAID',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: _paidColor)),
              ],
            ),
            const SizedBox(height: 10),
            const Divider(height: 1, color: Color(0xFFA5D6A7)),
            const SizedBox(height: 10),
            _orRow(Icons.receipt_long, 'OR Number', orNumber),
            if (orAmount.isNotEmpty) ...[
              const SizedBox(height: 6),
              _orRow(Icons.payments_outlined, 'Amount Paid', '₱ $orAmount'),
            ],
          ],
        ),
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
          color: const Color(0xFFFFEBEE),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _unpaidColor.withOpacity(0.25))),
      child: const Row(
        children: [
          Icon(Icons.cancel_outlined, color: _unpaidColor, size: 20),
          SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('UNPAID',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: _unpaidColor)),
                SizedBox(height: 2),
                Text('No Official Receipt number recorded yet.',
                    style: TextStyle(fontSize: 12, color: _unpaidColor)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _orRow(IconData icon, String label, String value) => Row(
        children: [
          Icon(icon, size: 16, color: _paidColor),
          const SizedBox(width: 8),
          SizedBox(
              width: 100,
              child: Text('$label:',
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600))),
          Expanded(
              child: Text(value,
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: _paidColor))),
        ],
      );

  Widget _infoBox({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
    required Color bg,
    required Color border,
  }) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
            color: bg,
            border: Border.all(color: border),
            borderRadius: BorderRadius.circular(8)),
        child: Column(
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(height: 2),
            Text(label,
                style: TextStyle(fontSize: 9.5, color: Colors.grey.shade500)),
            Text(value,
                style: TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 12, color: color),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis),
          ],
        ),
      );
}