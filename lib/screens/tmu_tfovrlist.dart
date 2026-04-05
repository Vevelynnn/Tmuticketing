import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'violator_profile.dart';

class TMUTFOvrList extends StatefulWidget {
  const TMUTFOvrList({super.key});

  @override
  _TMUTFOvrListState createState() => _TMUTFOvrListState();
}

class _TMUTFOvrListState extends State<TMUTFOvrList> {
  final TextEditingController _searchController = TextEditingController();

  String _searchText = '';
  int? _selectedYear;
  int? _selectedMonth;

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

  // ═══════════════════════════════════════════════════════
  //  BUILD
  // ═══════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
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
              FirebaseFirestore.instance
                  .collection('ordinance_violations')
                  .where('createdBy', isEqualTo: user?.uid)
                  .snapshots(),
          builder: (context, snapshot) {
            final allViolations =
                snapshot.hasData
                    ? snapshot.data!.docs.map((doc) {
                      final data = doc.data() as Map<String, dynamic>;
                      return {...data, 'docId': doc.id};
                    }).toList()
                    : <Map<String, dynamic>>[];

            return Column(
              children: [
                _buildFilterBar(allViolations),
                _buildSearchBar(),
                Expanded(
                  child: Builder(
                    builder: (_) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (snapshot.hasError) {
                        return Center(child: Text('Error: ${snapshot.error}'));
                      }
                      if (allViolations.isEmpty) {
                        return const Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.inbox, size: 64, color: Colors.grey),
                              SizedBox(height: 12),
                              Text(
                                'No violations found.',
                                style: TextStyle(color: Colors.grey),
                              ),
                            ],
                          ),
                        );
                      }

                      // ── Filter: search ALL fields + year/month ──
                      final filtered =
                          allViolations.where((v) {
                            // Search across all fields
                            final matchesSearch =
                                _searchText.isEmpty ||
                                (() {
                                  final q = _searchText.toLowerCase();
                                  final first =
                                      (v['driversFirstName'] ?? '')
                                          .toString()
                                          .toLowerCase();
                                  final middle =
                                      (v['driversMiddleName'] ?? '')
                                          .toString()
                                          .toLowerCase();
                                  final last =
                                      (v['driversLastName'] ?? '')
                                          .toString()
                                          .toLowerCase();
                                  final owner =
                                      '${v['ownerName'] ?? ''} ${v['ownerMiddleName'] ?? ''} ${v['ownerLastName'] ?? ''}'
                                          .toLowerCase();
                                  final plate =
                                      (v['plateNumber'] ?? '')
                                          .toString()
                                          .toLowerCase();
                                  final ticket =
                                      (v['ticketNumber'] ?? '')
                                          .toString()
                                          .toLowerCase();
                                  final dl =
                                      (v['dlPermitNo'] ?? '')
                                          .toString()
                                          .toLowerCase();
                                  return first.contains(q) ||
                                      middle.contains(q) ||
                                      last.contains(q) ||
                                      owner.contains(q) ||
                                      plate.contains(q) ||
                                      ticket.contains(q) ||
                                      dl.contains(q);
                                })();

                            // Year / month filter
                            bool matchesPeriod = true;
                            if (_selectedYear != null &&
                                v['violationDate'] != null) {
                              final d =
                                  (v['violationDate'] as Timestamp).toDate();
                              matchesPeriod = d.year == _selectedYear;
                              if (matchesPeriod && _selectedMonth != null) {
                                matchesPeriod = d.month == _selectedMonth;
                              }
                            }

                            return matchesSearch && matchesPeriod;
                          }).toList();

                      filtered.sort((a, b) {
                        final aDate = a['violationDate'];
                        final bDate = b['violationDate'];
                        if (aDate == null || bDate == null) return 0;
                        return (bDate as Timestamp).toDate().compareTo(
                          (aDate as Timestamp).toDate(),
                        );
                      });

                      if (filtered.isEmpty) {
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.search_off,
                                size: 64,
                                color: Colors.grey.shade400,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'No results found.',
                                style: TextStyle(color: Colors.grey.shade600),
                              ),
                            ],
                          ),
                        );
                      }

                      return ListView.builder(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final v = filtered[index];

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
                                          (_) => ViolatorProfileScreen(
                                            driversFirstName:
                                                v['driversFirstName'] ?? '',
                                            driversLastName:
                                                v['driversLastName'] ?? '',
                                            dlPermitNo: v['dlPermitNo'] ?? '',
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
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          // Name + ticket
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  fullName,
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
                                                  '# $ticketNo',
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
                                          // Badges
                                          Row(
                                            children: [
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
                                              if (hasSig) ...[
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 7,
                                                        vertical: 2,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color:
                                                        Colors.purple.shade50,
                                                    border: Border.all(
                                                      color:
                                                          Colors
                                                              .purple
                                                              .shade200,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          5,
                                                        ),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        Icons.draw,
                                                        size: 10,
                                                        color:
                                                            Colors
                                                                .purple
                                                                .shade600,
                                                      ),
                                                      const SizedBox(width: 3),
                                                      Text(
                                                        'Signed',
                                                        style: TextStyle(
                                                          fontSize: 10,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          color:
                                                              Colors
                                                                  .purple
                                                                  .shade600,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                              if (violations.length > 1) ...[
                                                const SizedBox(width: 6),
                                                _badge(
                                                  label:
                                                      '+${violations.length - 1} more',
                                                  color: Colors.red.shade600,
                                                  bg: Colors.red.shade50,
                                                  border: Colors.red.shade200,
                                                ),
                                              ],
                                              if (accidentOccurred) ...[
                                                const SizedBox(width: 6),
                                                const Icon(
                                                  Icons.warning_amber,
                                                  color: Colors.red,
                                                  size: 16,
                                                ),
                                              ],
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

  Widget _badge({
    required String label,
    required Color color,
    required Color bg,
    required Color border,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: bg,
      border: Border.all(color: border),
      borderRadius: BorderRadius.circular(5),
    ),
    child: Text(
      label,
      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color),
    ),
  );

  // ── Year / Month filter bar ───────────────────────────
  Widget _buildFilterBar(List<Map<String, dynamic>> all) {
    final years =
        all
            .where((v) => v['violationDate'] != null)
            .map((v) => (v['violationDate'] as Timestamp).toDate().year)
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

  // ── Single search bar — searches all fields ───────────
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
              _searchText.isNotEmpty
                  ? IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchText = '');
                    },
                  )
                  : null,
        ),
        onChanged: (v) => setState(() => _searchText = v),
      ),
    );
  }
}
