import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'admin_vprofile.dart';

class AdminOvrPage extends StatefulWidget {
  const AdminOvrPage({super.key});

  @override
  State<AdminOvrPage> createState() => _AdminOvrPageState();
}

class _AdminOvrPageState extends State<AdminOvrPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  int? _selectedYear;
  int? _selectedMonth;
  final _firestore = FirebaseFirestore.instance;

  static const List<String> _monthNames = [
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
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  DateTime? _parseDate(dynamic d) {
    if (d == null) return null;
    if (d is Timestamp) return d.toDate();
    if (d is DateTime) return d;
    return null;
  }

  bool _matchesSearch(Map<String, dynamic> data) {
    if (_searchQuery.isEmpty) return true;
    final q = _searchQuery.toLowerCase();
    final first = (data['driversFirstName'] ?? '').toString().toLowerCase();
    final middle = (data['driversMiddleName'] ?? '').toString().toLowerCase();
    final last = (data['driversLastName'] ?? '').toString().toLowerCase();
    final owner =
        '${data['ownerName'] ?? ''} ${data['ownerMiddleName'] ?? ''} ${data['ownerLastName'] ?? ''}'
            .toLowerCase();
    final plate = (data['plateNumber'] ?? '').toString().toLowerCase();
    final ticket = (data['ticketNumber'] ?? '').toString().toLowerCase();
    final dl = (data['dlPermitNo'] ?? '').toString().toLowerCase();
    return first.contains(q) ||
        middle.contains(q) ||
        last.contains(q) ||
        owner.contains(q) ||
        plate.contains(q) ||
        ticket.contains(q) ||
        dl.contains(q);
  }

  bool _matchesPeriod(Map<String, dynamic> data) {
    if (_selectedYear == null) return true;
    final dt = _parseDate(data['violationDate']);
    if (dt == null) return false;
    if (dt.year != _selectedYear) return false;
    if (_selectedMonth != null && dt.month != _selectedMonth) return false;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text(
          'Ordinance Violations List',
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: Colors.green.shade700,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SafeArea(
        child: StreamBuilder<QuerySnapshot>(
          stream:
              _firestore
                  .collection('ordinance_violations')
                  .orderBy('violationDate', descending: true)
                  .snapshots(),
          builder: (context, snapshot) {
            final allDocs = snapshot.data?.docs ?? [];
            final allData =
                allDocs.map((doc) {
                  final d = doc.data() as Map<String, dynamic>;
                  return {'docId': doc.id, ...d};
                }).toList();

            return Column(
              children: [
                // ── Year / Month filter bar ──────────────────────────
                _buildFilterBar(allData),
                // ── Search bar ───────────────────────────────────────
                _buildSearchBar(),
                // ── List ─────────────────────────────────────────────
                Expanded(
                  child: Builder(
                    builder: (_) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (snapshot.hasError) {
                        return Center(child: Text('Error: ${snapshot.error}'));
                      }
                      if (allDocs.isEmpty) {
                        return _emptyState('No violation records found.');
                      }

                      final filtered =
                          allData
                              .where(
                                (v) => _matchesSearch(v) && _matchesPeriod(v),
                              )
                              .toList();

                      if (filtered.isEmpty) {
                        return _emptyState('No matching results found.');
                      }

                      return ListView.builder(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final v = filtered[index];
                          final docId = v['docId'] as String;

                          final firstName =
                              (v['driversFirstName'] ?? '').toString().trim();
                          final middleName =
                              (v['driversMiddleName'] ?? '').toString().trim();
                          final lastName =
                              (v['driversLastName'] ?? '').toString().trim();
                          final mi =
                              middleName.isNotEmpty
                                  ? ' ${middleName[0].toUpperCase()}.'
                                  : '';
                          final fullName = '$firstName$mi $lastName'.trim();

                          final date =
                              v['violationDate'] != null
                                  ? DateFormat.yMMMMd().format(
                                    (v['violationDate'] as Timestamp).toDate(),
                                  )
                                  : 'Unknown date';

                          final violations = (v['violations'] as List?) ?? [];
                          final accidentOccurred =
                              v['accidentOccurred'] == true;
                          final plateNumber =
                              (v['plateNumber'] ?? '-').toString();
                          final ticketNo =
                              (v['ticketNumber'] ?? '—').toString();
                          final aup =
                              (v['admittedUnderProtest'] ?? '').toString();
                          final initial =
                              firstName.isNotEmpty
                                  ? firstName[0].toUpperCase()
                                  : '?';
                          final hasSig =
                              (v['driverSignature'] ?? '')
                                  .toString()
                                  .isNotEmpty ||
                              (v['driverSignatureBase64'] ?? '')
                                  .toString()
                                  .isNotEmpty;
                          final hasAccidentPhoto =
                              (v['accidentPhotoUrl'] ?? '')
                                  .toString()
                                  .isNotEmpty;

                          // OR payment status
                          final orNumber =
                              (v['or_number'] ?? '').toString().trim();
                          final isPaid = orNumber.isNotEmpty;

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            elevation: 2,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color:
                                    accidentOccurred
                                        ? Colors.red.shade300
                                        : Colors.transparent,
                                width: 1.5,
                              ),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap:
                                  () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder:
                                          (_) => AdminVProfilePage(
                                            violatorData:
                                                Map<String, dynamic>.from(v)
                                                  ..remove('docId'),
                                            docId: docId,
                                          ),
                                    ),
                                  ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    // ── Avatar ────────────────────────
                                    CircleAvatar(
                                      backgroundColor: Colors.green.shade700,
                                      child: Text(
                                        initial,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),

                                    // ── Content ───────────────────────
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          // Name + ticket badge
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  fullName.isNotEmpty
                                                      ? fullName
                                                      : 'Unknown',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 15,
                                                  ),
                                                ),
                                              ),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 7,
                                                      vertical: 2,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: Colors.green.shade50,
                                                  border: Border.all(
                                                    color:
                                                        Colors.green.shade300,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  ticketNo,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                    color:
                                                        Colors.green.shade700,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),

                                          // Plate + date
                                          Row(
                                            children: [
                                              Icon(
                                                Icons.directions_car,
                                                size: 13,
                                                color: Colors.grey.shade500,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                plateNumber,
                                                style: TextStyle(
                                                  color: Colors.grey.shade600,
                                                  fontSize: 12,
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                '•',
                                                style: TextStyle(
                                                  color: Colors.grey.shade400,
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Expanded(
                                                child: Text(
                                                  date,
                                                  style: TextStyle(
                                                    color: Colors.grey.shade600,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),

                                          // First violation
                                          Text(
                                            violations.isNotEmpty
                                                ? violations.first.toString()
                                                : 'No violations listed',
                                            style: TextStyle(
                                              color: Colors.red.shade600,
                                              fontSize: 12,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 5),

                                          // Badge row
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 4,
                                            children: [
                                              // AUP badge
                                              _badge(
                                                label:
                                                    aup.isEmpty ? 'N/A' : aup,
                                                color:
                                                    aup == 'ADMITTED'
                                                        ? Colors.green.shade700
                                                        : Colors
                                                            .orange
                                                            .shade700,
                                                bg:
                                                    aup == 'ADMITTED'
                                                        ? Colors.green.shade50
                                                        : Colors.orange.shade50,
                                                border:
                                                    aup == 'ADMITTED'
                                                        ? Colors.green.shade300
                                                        : Colors
                                                            .orange
                                                            .shade300,
                                              ),

                                              // Payment badge
                                              _badge(
                                                label:
                                                    isPaid ? 'PAID' : 'UNPAID',
                                                color:
                                                    isPaid
                                                        ? const Color(
                                                          0xFF1B6B3A,
                                                        )
                                                        : Colors.red.shade700,
                                                bg:
                                                    isPaid
                                                        ? const Color(
                                                          0xFFE8F5E9,
                                                        )
                                                        : Colors.red.shade50,
                                                border:
                                                    isPaid
                                                        ? const Color(
                                                          0xFFA5D6A7,
                                                        )
                                                        : Colors.red.shade200,
                                                icon:
                                                    isPaid
                                                        ? Icons.check_circle
                                                        : Icons.cancel_outlined,
                                              ),

                                              // Signed badge
                                              if (hasSig)
                                                _badge(
                                                  label: 'Signed',
                                                  color: Colors.purple.shade600,
                                                  bg: Colors.purple.shade50,
                                                  border:
                                                      Colors.purple.shade200,
                                                  icon: Icons.draw,
                                                ),

                                              // More violations badge
                                              if (violations.length > 1)
                                                _badge(
                                                  label:
                                                      '+${violations.length - 1} more',
                                                  color: Colors.red.shade600,
                                                  bg: Colors.red.shade50,
                                                  border: Colors.red.shade200,
                                                ),

                                              // Accident badge
                                              if (accidentOccurred)
                                                _badge(
                                                  label:
                                                      hasAccidentPhoto
                                                          ? 'Accident 📷'
                                                          : 'Accident',
                                                  color: Colors.red.shade700,
                                                  bg: Colors.red.shade50,
                                                  border: Colors.red.shade300,
                                                  icon:
                                                      Icons
                                                          .warning_amber_rounded,
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    const Icon(
                                      Icons.chevron_right,
                                      color: Colors.grey,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  // ── Badge widget ──────────────────────────────────────────────────────────
  Widget _badge({
    required String label,
    required Color color,
    required Color bg,
    required Color border,
    IconData? icon,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: bg,
      border: Border.all(color: border),
      borderRadius: BorderRadius.circular(5),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 10, color: color),
          const SizedBox(width: 3),
        ],
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    ),
  );

  // ── Year / Month filter bar ───────────────────────────────────────────────
  Widget _buildFilterBar(List<Map<String, dynamic>> all) {
    final years =
        all
            .where((v) => v['violationDate'] != null)
            .map((v) => (_parseDate(v['violationDate']))?.year)
            .whereType<int>()
            .toSet()
            .toList()
          ..sort((a, b) => b.compareTo(a));

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Row(
        children: [
          Expanded(
            child: DropdownButtonFormField<int>(
              value: _selectedYear,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Year',
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              items: [
                const DropdownMenuItem(value: null, child: Text('All years')),
                ...years.map(
                  (y) => DropdownMenuItem(value: y, child: Text('$y')),
                ),
              ],
              onChanged:
                  (v) => setState(() {
                    _selectedYear = v;
                    if (v == null) _selectedMonth = null;
                  }),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: DropdownButtonFormField<int>(
              value: _selectedMonth,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Month',
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              items: [
                const DropdownMenuItem(value: null, child: Text('All months')),
                ...List.generate(
                  12,
                  (i) => DropdownMenuItem(
                    value: i + 1,
                    child: Text(_monthNames[i]),
                  ),
                ),
              ],
              onChanged:
                  _selectedYear == null
                      ? null
                      : (v) => setState(() => _selectedMonth = v),
            ),
          ),
        ],
      ),
    );
  }

  // ── Search bar ────────────────────────────────────────────────────────────
  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: TextField(
        controller: _searchController,
        decoration: InputDecoration(
          labelText: 'Search name, plate, ticket, DL, owner...',
          prefixIcon: Icon(Icons.search, color: Colors.green.shade700),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          suffixIcon:
              _searchQuery.isNotEmpty
                  ? IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                  : null,
        ),
        onChanged: (v) => setState(() => _searchQuery = v),
      ),
    );
  }

  // ── Empty state ───────────────────────────────────────────────────────────
  Widget _emptyState(String msg) => Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.inbox, size: 64, color: Colors.grey.shade400),
        const SizedBox(height: 12),
        Text(msg, style: TextStyle(color: Colors.grey.shade600, fontSize: 15)),
      ],
    ),
  );
}
