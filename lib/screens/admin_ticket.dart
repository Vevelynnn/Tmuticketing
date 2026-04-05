import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// AdminTicketScreen
/// ─────────────────────────────────────────────────────────────────────────────
/// DATA MODEL CHANGE:
///   Old: users/{uid}.ticketNumbers = [1,2,3,…]   ← flat array, batches merged
///   New: users/{uid}/ticketBatches/{batchId}      ← one doc per batch
///        {
///          start:     1,
///          end:       100,
///          createdAt: Timestamp,
///          note:      "optional label"
///        }
///
/// The tmu_tfovrlist.dart ticket-number lookup reads from the subcollection
/// instead of the flat array — update _assignNextTicketNumber() accordingly
/// (see migration note at bottom of file).
/// ─────────────────────────────────────────────────────────────────────────────
class AdminTicketScreen extends StatefulWidget {
  const AdminTicketScreen({super.key});

  @override
  State<AdminTicketScreen> createState() => _AdminTicketScreenState();
}

class _AdminTicketScreenState extends State<AdminTicketScreen> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  String? _expandedId; // uid of the currently expanded enforcer card

  // Cache: officerId → Set of used ticket numbers (from ordinance_violations)
  final Map<String, Set<int>> _usedCache = {};
  final Map<String, bool> _loadingUsed = {};

  // ── Display name ───────────────────────────────────────────────────────────
  String _displayName(Map<String, dynamic> d) {
    final String first = (d['firstName'] ?? '').toString().trim();
    final String middle = (d['middleName'] ?? '').toString().trim();
    final String last = (d['lastName'] ?? '').toString().trim();
    if (first.isEmpty && last.isEmpty) {
      return (d['fullName'] ?? 'Unknown').toString().trim();
    }
    final String mi = middle.isNotEmpty ? ' ${middle[0].toUpperCase()}.' : '';
    return '$first$mi $last'.trim();
  }

  // ── Load used ticket numbers from ordinance_violations ─────────────────────
  Future<void> _loadUsedTickets(String officerId) async {
    if (_usedCache.containsKey(officerId)) return;
    if (_loadingUsed[officerId] == true) return;
    setState(() => _loadingUsed[officerId] = true);
    try {
      final q =
          await _db
              .collection('ordinance_violations')
              .where('officerId', isEqualTo: officerId)
              .get();
      final Set<int> used = {};
      for (final doc in q.docs) {
        final tn = (doc.data()['ticketNumber'] ?? '').toString().trim();
        final n = int.tryParse(tn);
        if (n != null) used.add(n);
      }
      if (mounted) {
        setState(() {
          _usedCache[officerId] = used;
          _loadingUsed[officerId] = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingUsed[officerId] = false);
    }
  }

  // ── How many tickets in a batch range are already used ─────────────────────
  int _usedInBatch(int start, int end, String officerId) {
    final used = _usedCache[officerId] ?? {};
    int count = 0;
    for (int i = start; i <= end; i++) {
      if (used.contains(i)) count++;
    }
    return count;
  }

  // ── Shared input decoration ────────────────────────────────────────────────
  InputDecoration _inputDeco(String label, {Widget? suffix, String? hint}) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        suffixIcon: suffix,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
      );

  Widget _errorBox(String msg) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: Colors.red.shade50,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: Colors.red.shade200),
    ),
    child: Row(
      children: [
        Icon(Icons.error_outline, color: Colors.red.shade600, size: 16),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            msg,
            style: TextStyle(color: Colors.red.shade700, fontSize: 13),
          ),
        ),
      ],
    ),
  );

  // ═══════════════════════════════════════════════════════════════════════════
  //  ADD BATCH DIALOG — saves as NEW subcollection doc, never touches existing
  // ═══════════════════════════════════════════════════════════════════════════
  Future<void> _showAddDialog({
    required String enforcerUid,
    required String enforcerName,
    required List<_BatchDoc> existingBatches,
  }) async {
    final startCtrl = TextEditingController();
    final endCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    String? errorMsg;
    bool saving = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, setS) => AlertDialog(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
                  title: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.confirmation_number,
                            color: Colors.teal.shade700,
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'Add Ticket Batch',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        enforcerName,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                  content: Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Start
                        TextFormField(
                          controller: startCtrl,
                          keyboardType: TextInputType.number,
                          decoration: _inputDeco('Start number (e.g. 1)'),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty)
                              return 'Required';
                            final n = int.tryParse(v.trim());
                            if (n == null || n < 1)
                              return 'Enter a valid number ≥ 1';
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        // End
                        TextFormField(
                          controller: endCtrl,
                          keyboardType: TextInputType.number,
                          decoration: _inputDeco('End number (e.g. 100)'),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty)
                              return 'Required';
                            final n = int.tryParse(v.trim());
                            if (n == null || n < 1)
                              return 'Enter a valid number ≥ 1';
                            final s = int.tryParse(startCtrl.text.trim());
                            if (s != null && n < s)
                              return 'End must be ≥ start';
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        // Optional note
                        TextFormField(
                          controller: noteCtrl,
                          decoration: _inputDeco(
                            'Note (optional)',
                            hint: 'e.g. January batch',
                          ),
                        ),
                        if (errorMsg != null) ...[
                          const SizedBox(height: 10),
                          _errorBox(errorMsg!),
                        ],
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: saving ? null : () => Navigator.pop(ctx),
                      child: const Text('Cancel'),
                    ),
                    ElevatedButton.icon(
                      icon:
                          saving
                              ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                              : const Icon(
                                Icons.add,
                                size: 18,
                                color: Colors.white,
                              ),
                      label: Text(
                        saving ? 'Saving…' : 'Add',
                        style: const TextStyle(color: Colors.white),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.teal.shade700,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed:
                          saving
                              ? null
                              : () async {
                                if (!formKey.currentState!.validate()) return;
                                final int start = int.parse(
                                  startCtrl.text.trim(),
                                );
                                final int end = int.parse(endCtrl.text.trim());

                                if (end - start + 1 > 500) {
                                  setS(
                                    () =>
                                        errorMsg =
                                            'Range too large. Max 500 per batch.',
                                  );
                                  return;
                                }

                                // Check for overlap with existing batches
                                for (final b in existingBatches) {
                                  final bool overlaps =
                                      start <= b.end && end >= b.start;
                                  if (overlaps) {
                                    setS(
                                      () =>
                                          errorMsg =
                                              'Range overlaps with existing batch '
                                              '${b.start}–${b.end}.',
                                    );
                                    return;
                                  }
                                }

                                setS(() {
                                  saving = true;
                                  errorMsg = null;
                                });
                                try {
                                  // ── Save as NEW doc in subcollection ──────────────
                                  await _db
                                      .collection('users')
                                      .doc(enforcerUid)
                                      .collection('ticketBatches')
                                      .add({
                                        'start': start,
                                        'end': end,
                                        'note': noteCtrl.text.trim(),
                                        'createdAt':
                                            FieldValue.serverTimestamp(),
                                      });
                                  if (mounted) Navigator.pop(ctx);
                                } catch (e) {
                                  setS(() {
                                    saving = false;
                                    errorMsg = 'Failed to save: $e';
                                  });
                                }
                              },
                    ),
                  ],
                ),
          ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  DELETE BATCH — blocked if any ticket in range used, else password confirm
  // ═══════════════════════════════════════════════════════════════════════════
  Future<void> _tryDeleteBatch({
    required String enforcerUid,
    required String officerId,
    required _BatchDoc batch,
  }) async {
    final int usedCount = _usedInBatch(batch.start, batch.end, officerId);

    if (usedCount > 0) {
      showDialog(
        context: context,
        builder:
            (ctx) => AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: Row(
                children: [
                  Icon(Icons.block, color: Colors.red.shade600, size: 22),
                  const SizedBox(width: 8),
                  const Text(
                    'Cannot Delete',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              content: RichText(
                text: TextSpan(
                  style: const TextStyle(
                    color: Colors.black87,
                    fontSize: 14,
                    height: 1.6,
                  ),
                  children: [
                    TextSpan(
                      text: '$usedCount ticket${usedCount == 1 ? '' : 's'} ',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const TextSpan(
                      text:
                          'in this batch have already been used in '
                          'violation records and cannot be deleted.',
                    ),
                  ],
                ),
              ),
              actions: [
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue.shade900,
                  ),
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text(
                    'OK',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            ),
      );
      return;
    }

    // 0 used — show password confirmation
    await _confirmDeleteBatch(
      enforcerUid: enforcerUid,
      officerId: officerId,
      batch: batch,
    );
  }

  Future<void> _confirmDeleteBatch({
    required String enforcerUid,
    required String officerId,
    required _BatchDoc batch,
  }) async {
    final passCtrl = TextEditingController();
    bool obscure = true;
    String? errorMsg;
    bool deleting = false;

    await showDialog(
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
                        Icons.lock_outline,
                        color: Colors.red.shade600,
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Confirm Deletion',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Warning
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              color: Colors.red.shade600,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: RichText(
                                text: TextSpan(
                                  style: TextStyle(
                                    color: Colors.red.shade800,
                                    fontSize: 13,
                                  ),
                                  children: [
                                    const TextSpan(text: 'Delete batch '),
                                    TextSpan(
                                      text:
                                          batch.start == batch.end
                                              ? '${batch.start}'
                                              : '${batch.start} – ${batch.end}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const TextSpan(
                                      text: '? This cannot be undone.',
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Enter your current password to confirm:',
                        style: TextStyle(fontSize: 13, color: Colors.black87),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: passCtrl,
                        obscureText: obscure,
                        decoration: _inputDeco(
                          'Current password',
                          suffix: IconButton(
                            icon: Icon(
                              obscure ? Icons.visibility_off : Icons.visibility,
                              size: 20,
                            ),
                            onPressed: () => setS(() => obscure = !obscure),
                          ),
                        ),
                      ),
                      if (errorMsg != null) ...[
                        const SizedBox(height: 10),
                        _errorBox(errorMsg!),
                      ],
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: deleting ? null : () => Navigator.pop(ctx),
                      child: const Text('Cancel'),
                    ),
                    ElevatedButton.icon(
                      icon:
                          deleting
                              ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                              : const Icon(
                                Icons.delete_forever,
                                size: 18,
                                color: Colors.white,
                              ),
                      label: Text(
                        deleting ? 'Deleting…' : 'Delete',
                        style: const TextStyle(color: Colors.white),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red.shade600,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed:
                          deleting
                              ? null
                              : () async {
                                final String password = passCtrl.text.trim();
                                if (password.isEmpty) {
                                  setS(
                                    () => errorMsg = 'Password is required.',
                                  );
                                  return;
                                }
                                setS(() {
                                  deleting = true;
                                  errorMsg = null;
                                });

                                // Re-authenticate
                                try {
                                  final User user = _auth.currentUser!;
                                  await user.reauthenticateWithCredential(
                                    EmailAuthProvider.credential(
                                      email: user.email!,
                                      password: password,
                                    ),
                                  );
                                } on FirebaseAuthException catch (e) {
                                  setS(() {
                                    deleting = false;
                                    errorMsg =
                                        (e.code == 'wrong-password' ||
                                                e.code == 'invalid-credential')
                                            ? 'Incorrect password. Please try again.'
                                            : 'Authentication failed: ${e.message}';
                                  });
                                  return;
                                }

                                // Delete the batch doc from subcollection
                                try {
                                  await _db
                                      .collection('users')
                                      .doc(enforcerUid)
                                      .collection('ticketBatches')
                                      .doc(batch.docId)
                                      .delete();
                                  if (mounted) {
                                    // Invalidate cache so counts refresh
                                    setState(
                                      () => _usedCache.remove(officerId),
                                    );
                                    Navigator.pop(ctx);
                                  }
                                } catch (e) {
                                  setS(() {
                                    deleting = false;
                                    errorMsg = 'Failed to delete: $e';
                                  });
                                }
                              },
                    ),
                  ],
                ),
          ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  BUILD
  // ═══════════════════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        centerTitle: true,
        title: const Text(
          'Ticket Management',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.blue.shade900,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream:
            _db
                .collection('users')
                .where('role', isEqualTo: 'traffic enforcer')
                .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.error_outline,
                    color: Colors.red.shade400,
                    size: 48,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Error loading enforcers',
                    style: TextStyle(color: Colors.grey.shade700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${snapshot.error}',
                    style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            );
          }

          final List<QueryDocumentSnapshot> docs = List.from(
            snapshot.data?.docs ?? [],
          )..sort((a, b) {
            final aL =
                ((a.data() as Map)['lastName'] ?? '').toString().toLowerCase();
            final bL =
                ((b.data() as Map)['lastName'] ?? '').toString().toLowerCase();
            return aL.compareTo(bL);
          });

          if (docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.people_outline,
                    color: Colors.grey.shade400,
                    size: 64,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No traffic enforcers found.',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 15),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Accounts with role "traffic enforcer" will appear here.',
                    style: TextStyle(color: Colors.grey.shade400, fontSize: 12),
                  ),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final doc = docs[index];
              final data = doc.data() as Map<String, dynamic>;
              final String uid = doc.id;
              final String name = _displayName(data);
              final String officerId =
                  (data['idNumber'] ?? data['officerId'] ?? '')
                      .toString()
                      .trim();
              final bool isExpanded = _expandedId == uid;
              final bool loadingUsed = _loadingUsed[officerId] == true;

              if (isExpanded && officerId.isNotEmpty) {
                _loadUsedTickets(officerId);
              }

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 2,
                child: Column(
                  children: [
                    // ── Card header (tap to expand) ──────────────────────
                    InkWell(
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(14),
                        topRight: const Radius.circular(14),
                        bottomLeft: Radius.circular(isExpanded ? 0 : 14),
                        bottomRight: Radius.circular(isExpanded ? 0 : 14),
                      ),
                      onTap:
                          () => setState(
                            () => _expandedId = isExpanded ? null : uid,
                          ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        child: Row(
                          children: [
                            // Avatar
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.teal.shade100,
                              ),
                              child: Center(
                                child: Text(
                                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.teal.shade800,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.badge_outlined,
                                        size: 13,
                                        color: Colors.grey.shade500,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        officerId.isNotEmpty
                                            ? 'ID No.: $officerId'
                                            : 'No ID Number',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color:
                                              officerId.isNotEmpty
                                                  ? Colors.grey.shade700
                                                  : Colors.orange.shade700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              isExpanded
                                  ? Icons.keyboard_arrow_up
                                  : Icons.keyboard_arrow_down,
                              color: Colors.grey.shade500,
                            ),
                          ],
                        ),
                      ),
                    ),

                    // ── Expanded body ────────────────────────────────────
                    if (isExpanded) ...[
                      const Divider(height: 1, thickness: 1),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Loading indicator
                            if (loadingUsed)
                              const Padding(
                                padding: EdgeInsets.only(bottom: 10),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 1.5,
                                      ),
                                    ),
                                    SizedBox(width: 8),
                                    Text(
                                      'Checking usage…',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                            // ── Batch list from subcollection ─────────────
                            StreamBuilder<QuerySnapshot>(
                              stream:
                                  _db
                                      .collection('users')
                                      .doc(uid)
                                      .collection('ticketBatches')
                                      .orderBy('createdAt', descending: false)
                                      .snapshots(),
                              builder: (context, bSnap) {
                                final batches =
                                    (bSnap.hasData)
                                        ? bSnap.data!.docs.map((d) {
                                          final bd =
                                              d.data() as Map<String, dynamic>;
                                          return _BatchDoc(
                                            docId: d.id,
                                            start: (bd['start'] as int?) ?? 0,
                                            end: (bd['end'] as int?) ?? 0,
                                            note: (bd['note'] as String?) ?? '',
                                            createdAt:
                                                bd['createdAt'] as Timestamp?,
                                          );
                                        }).toList()
                                        : <_BatchDoc>[];

                                // Total tickets across all batches
                                int totalTickets = batches.fold(
                                  0,
                                  (s, b) => s + (b.end - b.start + 1),
                                );
                                int totalUsed = batches.fold(
                                  0,
                                  (s, b) =>
                                      s +
                                      _usedInBatch(b.start, b.end, officerId),
                                );

                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // ── Summary row ─────────────────────
                                    if (batches.isNotEmpty) ...[
                                      Row(
                                        children: [
                                          _summaryChip(
                                            label: '$totalTickets total',
                                            color: Colors.teal.shade700,
                                            bg: Colors.teal.shade50,
                                          ),
                                          const SizedBox(width: 8),
                                          if (_usedCache.containsKey(officerId))
                                            _summaryChip(
                                              label: '$totalUsed used',
                                              color:
                                                  totalUsed > 0
                                                      ? Colors.red.shade600
                                                      : Colors.green.shade700,
                                              bg:
                                                  totalUsed > 0
                                                      ? Colors.red.shade50
                                                      : Colors.green.shade50,
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                    ],

                                    // ── Add button ───────────────────────
                                    SizedBox(
                                      width: double.infinity,
                                      child: ElevatedButton.icon(
                                        icon: const Icon(
                                          Icons.add,
                                          color: Colors.white,
                                          size: 18,
                                        ),
                                        label: const Text(
                                          'Add Ticket Batch',
                                          style: TextStyle(color: Colors.white),
                                        ),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.teal.shade700,
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 10,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                        ),
                                        onPressed:
                                            () => _showAddDialog(
                                              enforcerUid: uid,
                                              enforcerName: name,
                                              existingBatches: batches,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(height: 14),

                                    // ── Empty state ──────────────────────
                                    if (bSnap.connectionState ==
                                        ConnectionState.waiting)
                                      const Center(
                                        child: Padding(
                                          padding: EdgeInsets.all(12),
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        ),
                                      )
                                    else if (batches.isEmpty)
                                      Center(
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 12,
                                          ),
                                          child: Column(
                                            children: [
                                              Icon(
                                                Icons
                                                    .confirmation_number_outlined,
                                                color: Colors.grey.shade300,
                                                size: 36,
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                'No ticket batches assigned yet.',
                                                style: TextStyle(
                                                  color: Colors.grey.shade500,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      )
                                    else ...[
                                      // Section label
                                      Text(
                                        'Batches',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.grey.shade600,
                                          letterSpacing: 0.3,
                                        ),
                                      ),
                                      const SizedBox(height: 8),

                                      // Batch tiles
                                      ...batches.map((batch) {
                                        final int usedCount = _usedInBatch(
                                          batch.start,
                                          batch.end,
                                          officerId,
                                        );
                                        final int total =
                                            batch.end - batch.start + 1;
                                        final bool canDelete = usedCount == 0;
                                        final bool cacheLoaded = _usedCache
                                            .containsKey(officerId);

                                        return Container(
                                          margin: const EdgeInsets.only(
                                            bottom: 8,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 12,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            border: Border.all(
                                              color:
                                                  !cacheLoaded
                                                      ? Colors.teal.shade200
                                                      : canDelete
                                                      ? Colors.teal.shade200
                                                      : Colors.red.shade200,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: Colors.black.withOpacity(
                                                  0.04,
                                                ),
                                                blurRadius: 4,
                                                offset: const Offset(0, 2),
                                              ),
                                            ],
                                          ),
                                          child: Row(
                                            children: [
                                              // Icon
                                              Container(
                                                width: 40,
                                                height: 40,
                                                decoration: BoxDecoration(
                                                  color:
                                                      !cacheLoaded || canDelete
                                                          ? Colors.teal.shade50
                                                          : Colors.red.shade50,
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                child: Icon(
                                                  Icons
                                                      .confirmation_number_outlined,
                                                  color:
                                                      !cacheLoaded || canDelete
                                                          ? Colors.teal.shade600
                                                          : Colors.red.shade400,
                                                  size: 20,
                                                ),
                                              ),
                                              const SizedBox(width: 12),

                                              // Info
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      batch.start == batch.end
                                                          ? 'Ticket No. ${batch.start}'
                                                          : 'Ticket No. ${batch.start} – ${batch.end}',
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 14,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    if (cacheLoaded)
                                                      Text(
                                                        usedCount == 0
                                                            ? '0 used out of $total'
                                                            : '$usedCount used out of $total',
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          color:
                                                              usedCount == 0
                                                                  ? Colors
                                                                      .green
                                                                      .shade600
                                                                  : Colors
                                                                      .red
                                                                      .shade500,
                                                          fontWeight:
                                                              FontWeight.w500,
                                                        ),
                                                      )
                                                    else
                                                      Text(
                                                        '$total tickets',
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          color:
                                                              Colors
                                                                  .grey
                                                                  .shade500,
                                                        ),
                                                      ),
                                                    // Note
                                                    if (batch.note.isNotEmpty)
                                                      Padding(
                                                        padding:
                                                            const EdgeInsets.only(
                                                              top: 2,
                                                            ),
                                                        child: Text(
                                                          batch.note,
                                                          style: TextStyle(
                                                            fontSize: 11,
                                                            color:
                                                                Colors
                                                                    .grey
                                                                    .shade500,
                                                            fontStyle:
                                                                FontStyle
                                                                    .italic,
                                                          ),
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              ),

                                              // Delete button
                                              if (cacheLoaded)
                                                Tooltip(
                                                  message:
                                                      canDelete
                                                          ? 'Delete this batch'
                                                          : 'Cannot delete — tickets in use',
                                                  child: IconButton(
                                                    icon: Icon(
                                                      Icons.delete_outline,
                                                      color:
                                                          canDelete
                                                              ? Colors
                                                                  .red
                                                                  .shade400
                                                              : Colors
                                                                  .grey
                                                                  .shade300,
                                                    ),
                                                    onPressed:
                                                        () => _tryDeleteBatch(
                                                          enforcerUid: uid,
                                                          officerId: officerId,
                                                          batch: batch,
                                                        ),
                                                  ),
                                                )
                                              else
                                                const SizedBox(
                                                  width: 48,
                                                  height: 48,
                                                ),
                                            ],
                                          ),
                                        );
                                      }),

                                      const SizedBox(height: 4),
                                      Text(
                                        'Batches with 0 used tickets can be deleted.',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.grey.shade400,
                                          fontStyle: FontStyle.italic,
                                        ),
                                      ),
                                    ],
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _summaryChip({
    required String label,
    required Color color,
    required Color bg,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withOpacity(0.4)),
    ),
    child: Text(
      label,
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color),
    ),
  );
}

// ── Batch model ───────────────────────────────────────────────────────────────
class _BatchDoc {
  final String docId;
  final int start;
  final int end;
  final String note;
  final Timestamp? createdAt;

  const _BatchDoc({
    required this.docId,
    required this.start,
    required this.end,
    required this.note,
    this.createdAt,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
//  MIGRATION NOTE for tmu_tfovrlist.dart (_assignNextTicketNumber)
//  ─────────────────────────────────────────────────────────────────────────────
//  Replace the old "read ticketNumbers array" block with this:
//
//  Future<void> _assignNextTicketNumber(String uid, String officerId) async {
//    try {
//      // 1. Read all batches from subcollection
//      final batchSnap = await _firestore
//          .collection('users').doc(uid)
//          .collection('ticketBatches')
//          .orderBy('start')
//          .get();
//
//      // Build a flat sorted pool from all batches
//      final List<int> pool = [];
//      for (final doc in batchSnap.docs) {
//        final d = doc.data();
//        final int s = (d['start'] as int?) ?? 0;
//        final int e = (d['end']   as int?) ?? 0;
//        for (int i = s; i <= e; i++) pool.add(i);
//      }
//      pool.sort();
//      if (pool.isEmpty) return;
//
//      // 2. Get already-used ticket numbers
//      final violQuery = await _firestore
//          .collection('ordinance_violations')
//          .where('officerId', isEqualTo: officerId)
//          .get();
//      final Set<int> usedTickets = {};
//      for (final doc in violQuery.docs) {
//        final tn = doc.data()['ticketNumber']?.toString().trim() ?? '';
//        final parsed = int.tryParse(tn);
//        if (parsed != null) usedTickets.add(parsed);
//      }
//
//      // 3. First unused ticket
//      int? nextTicket;
//      for (final t in pool) {
//        if (!usedTickets.contains(t)) { nextTicket = t; break; }
//      }
//      if (nextTicket != null && mounted) {
//        setState(() => _ticketNumberCtrl.text = nextTicket.toString());
//      }
//    } catch (_) {}
//  }
// ─────────────────────────────────────────────────────────────────────────────
