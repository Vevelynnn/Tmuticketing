import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'admin_fhvprofile.dart';

class AdminVehiclePage extends StatefulWidget {
  const AdminVehiclePage({super.key});

  @override
  State<AdminVehiclePage> createState() => _AdminVehiclePageState();
}

class _AdminVehiclePageState extends State<AdminVehiclePage> {
  final _collection = FirebaseFirestore.instance.collection('ahv_entries');

  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String? _selectedYear;

  static const _navy = Color(0xFF0F1E3C);
  static const _gold = Color(0xFFD4A843);
  static const _bg = Color(0xFFF4F6FB);

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // ── Helpers ───────────────────────────────────────────
  int? _getYear(dynamic ts) {
    if (ts == null) return null;
    try {
      return (ts as Timestamp).toDate().year;
    } catch (_) {
      return null;
    }
  }

  bool _matchesSearch(Map<String, dynamic> d) {
    if (_searchQuery.isEmpty) return true;
    final q = _searchQuery.toLowerCase();
    return (d['vehicle_owner'] ?? '').toString().toLowerCase().contains(q) ||
        (d['driver_name'] ?? '').toString().toLowerCase().contains(q) ||
        (d['driver_license_number'] ?? '').toString().toLowerCase().contains(
          q,
        ) ||
        (d['plate_number'] ?? '').toString().toLowerCase().contains(q) ||
        (d['toda_group'] ?? '').toString().toLowerCase().contains(q);
  }

  bool _matchesYear(Map<String, dynamic> d) {
    if (_selectedYear == null) return true;
    return _getYear(d['registered_at'] ?? d['created_at'])?.toString() ==
        _selectedYear;
  }

  // ── Avatar ────────────────────────────────────────────
  Widget _buildAvatar(Map<String, dynamic> data, {double size = 44}) {
    final photo = (data['owner_photo_url'] ?? '').toString().trim();
    final owner = (data['vehicle_owner'] ?? '').toString();
    final letter = owner.isNotEmpty ? owner[0].toUpperCase() : '?';

    if (photo.isNotEmpty) {
      return CircleAvatar(
        radius: size / 2,
        backgroundColor: Colors.blue.shade100,
        child: ClipOval(
          child: Image.network(
            photo,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _letterAvatar(letter, size),
          ),
        ),
      );
    }
    return _letterAvatar(letter, size);
  }

  Widget _letterAvatar(String letter, double size) => CircleAvatar(
    radius: size / 2,
    backgroundColor: Colors.blue.shade700,
    child: Text(
      letter,
      style: TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.bold,
        fontSize: size * 0.38,
      ),
    ),
  );

  // ── Record card ───────────────────────────────────────
  Widget _buildCard(QueryDocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final owner = (data['vehicle_owner'] ?? '—').toString();
    final driver = (data['driver_name'] ?? '—').toString();
    final plate = (data['plate_number'] ?? '—').toString();
    final license = (data['driver_license_number'] ?? '—').toString();
    final toda = (data['toda_group'] ?? '—').toString();
    final regDate = (data['registered_at_display'] ?? '—').toString();

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap:
            () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => AdminFhvProfile(docId: doc.id, data: data),
              ),
            ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  // Avatar with border
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.blue.shade300, width: 2),
                    ),
                    child: ClipOval(child: _buildAvatar(data, size: 48)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          owner,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          'Driver: $driver',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.arrow_forward_ios,
                    size: 14,
                    color: Colors.grey,
                  ),
                ],
              ),
              const Divider(height: 18),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  _chip(Icons.directions_car, 'Plate', plate),
                  _chip(Icons.credit_card, 'License', license),
                  _chip(Icons.tag, 'TODA', toda),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(Icons.access_time, size: 13, color: Colors.grey),
                  const SizedBox(width: 4),
                  Text(
                    regDate,
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(IconData icon, String label, String value) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 14, color: Colors.grey),
      const SizedBox(width: 4),
      Text(
        '$label: ',
        style: const TextStyle(fontSize: 12, color: Colors.grey),
      ),
      Text(
        value,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    ],
  );

  // ── Filter bottom sheet ───────────────────────────────
  void _openFilter(List<String> years) {
    String? tempYear = _selectedYear;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder:
          (_) => StatefulBuilder(
            builder:
                (ctx, setSheet) => Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade300,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Filter by Year',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                        ),
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String?>(
                        value: tempYear,
                        decoration: InputDecoration(
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('All Years'),
                          ),
                          ...years.map(
                            (y) => DropdownMenuItem<String?>(
                              value: y,
                              child: Text(y),
                            ),
                          ),
                        ],
                        onChanged: (v) => setSheet(() => tempYear = v),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () {
                                setState(() => _selectedYear = null);
                                Navigator.pop(ctx);
                              },
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                              ),
                              child: const Text('Clear'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () {
                                setState(() => _selectedYear = tempYear);
                                Navigator.pop(ctx);
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _navy,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                              ),
                              child: const Text(
                                'Apply',
                                style: TextStyle(color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
          ),
    );
  }

  // ═══════════════════════════════════════════════════════
  //  BUILD
  // ═══════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _navy,
        title: const Text(
          'Vehicle Records',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: Container(height: 4, color: _gold),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream:
            _collection.orderBy('registered_at', descending: true).snapshots(),
        builder: (context, snapshot) {
          final allDocs =
              snapshot.hasData
                  ? snapshot.data!.docs
                  : <QueryDocumentSnapshot>[];

          // Collect years
          final years =
              allDocs
                  .map(
                    (d) =>
                        _getYear(
                          (d.data() as Map)['registered_at'] ??
                              (d.data() as Map)['created_at'],
                        )?.toString(),
                  )
                  .whereType<String>()
                  .toSet()
                  .toList()
                ..sort((a, b) => b.compareTo(a));

          final filtered =
              allDocs.where((doc) {
                final data = doc.data() as Map<String, dynamic>;
                return _matchesSearch(data) && _matchesYear(data);
              }).toList();

          return Column(
            children: [
              // ── Search bar ──────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        decoration: InputDecoration(
                          hintText: 'Search owner, driver, plate, TODA...',
                          prefixIcon: const Icon(Icons.search),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          isDense: true,
                          filled: true,
                          fillColor: Colors.white,
                          suffixIcon:
                              _searchQuery.isNotEmpty
                                  ? IconButton(
                                    icon: const Icon(Icons.clear),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                  )
                                  : null,
                        ),
                        onChanged:
                            (v) => setState(() => _searchQuery = v.trim()),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Filter button
                    InkWell(
                      onTap: () => _openFilter(years),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color:
                              _selectedYear != null
                                  ? _navy
                                  : Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color:
                                _selectedYear != null
                                    ? _navy
                                    : Colors.grey.shade300,
                          ),
                        ),
                        child: Icon(
                          Icons.tune,
                          color:
                              _selectedYear != null
                                  ? Colors.white
                                  : Colors.grey.shade600,
                          size: 20,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Active year chip
              if (_selectedYear != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _navy.withOpacity(0.1),
                          border: Border.all(color: _navy.withOpacity(0.3)),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Year: $_selectedYear',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.blue.shade900,
                              ),
                            ),
                            const SizedBox(width: 4),
                            GestureDetector(
                              onTap: () => setState(() => _selectedYear = null),
                              child: Icon(
                                Icons.close,
                                size: 13,
                                color: Colors.blue.shade400,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

              // ── Summary count ───────────────────────────
              if (snapshot.hasData)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: Row(
                    children: [
                      Text(
                        '${filtered.length} record${filtered.length != 1 ? 's' : ''}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),

              // ── List ────────────────────────────────────
              Expanded(
                child: Builder(
                  builder: (_) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (filtered.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.search_off,
                              size: 60,
                              color: Colors.grey.shade300,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No entries found.',
                              style: TextStyle(color: Colors.grey.shade500),
                            ),
                          ],
                        ),
                      );
                    }
                    return ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (_, i) => _buildCard(filtered[i]),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
