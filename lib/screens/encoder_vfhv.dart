import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'encoder_vprofiles.dart';

class EncoderVfhvPage extends StatefulWidget {
  const EncoderVfhvPage({super.key});

  @override
  State<EncoderVfhvPage> createState() => _EncoderVfhvPageState();
}

class _EncoderVfhvPageState extends State<EncoderVfhvPage> {
  final TextEditingController _searchCtrl = TextEditingController();

  String searchText = '';
  int? selectedYear;
  int? selectedMonth;

  static const _monthNames = [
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

  bool matchesSearch(Map<String, dynamic> data) {
    if (searchText.isEmpty) return true;
    final q = searchText.toLowerCase();
    final owner = (data['vehicle_owner'] ?? '').toString().toLowerCase();
    final driver = (data['driver_name'] ?? '').toString().toLowerCase();
    final plate = (data['plate_number'] ?? '').toString().toLowerCase();
    final license =
        (data['driver_license_number'] ?? '').toString().toLowerCase();
    return owner.contains(q) ||
        driver.contains(q) ||
        plate.contains(q) ||
        license.contains(q);
  }

  bool matchesDate(Map<String, dynamic> data) {
    final ts = data['registered_at'];
    if (ts == null) return true;
    final date = (ts as Timestamp).toDate();
    if (selectedYear != null && date.year != selectedYear) return false;
    if (selectedMonth != null && date.month != selectedMonth) return false;
    return true;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // ── Avatar: photo if available, letter fallback ───
  Widget _buildAvatar(Map<String, dynamic> data) {
    final photoUrl = (data['owner_photo_url'] ?? '').toString().trim();
    final owner = (data['vehicle_owner'] ?? '').toString();
    final letter = owner.isNotEmpty ? owner[0].toUpperCase() : '?';

    if (photoUrl.isNotEmpty) {
      return CircleAvatar(
        radius: 22,
        backgroundColor: Colors.blue.shade100,
        child: ClipOval(
          child: Image.network(
            photoUrl,
            width: 44,
            height: 44,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _letterAvatar(letter),
          ),
        ),
      );
    }
    return _letterAvatar(letter);
  }

  Widget _letterAvatar(String letter) => CircleAvatar(
    radius: 22,
    backgroundColor: Colors.blue,
    child: Text(
      letter,
      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
    ),
  );

  // ── Filter bottom sheet ───────────────────────────
  void _openFilter(List<QueryDocumentSnapshot> allDocs) {
    // Collect available years from docs
    final years =
        allDocs
            .map((d) {
              final ts = (d.data() as Map)['registered_at'];
              if (ts == null) return null;
              return (ts as Timestamp).toDate().year;
            })
            .whereType<int>()
            .toSet()
            .toList()
          ..sort((a, b) => b.compareTo(a));

    int? tempYear = selectedYear;
    int? tempMonth = selectedMonth;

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
                      // Handle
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
                        'Filter Records',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                        ),
                      ),
                      const SizedBox(height: 20),

                      // ── Year dropdown ──
                      const Text(
                        'Year',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey,
                        ),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<int?>(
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
                          const DropdownMenuItem<int?>(
                            value: null,
                            child: Text('All years'),
                          ),
                          ...years.map(
                            (y) => DropdownMenuItem<int?>(
                              value: y,
                              child: Text('$y'),
                            ),
                          ),
                        ],
                        onChanged:
                            (v) => setSheet(() {
                              tempYear = v;
                              tempMonth = null; // reset month when year changes
                            }),
                      ),
                      const SizedBox(height: 16),

                      // ── Month dropdown ──
                      const Text(
                        'Month',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey,
                        ),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<int?>(
                        value: tempMonth,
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
                          const DropdownMenuItem<int?>(
                            value: null,
                            child: Text('All months'),
                          ),
                          ...List.generate(
                            12,
                            (i) => DropdownMenuItem<int?>(
                              value: i + 1,
                              child: Text(_monthNames[i]),
                            ),
                          ),
                        ],
                        onChanged: (v) => setSheet(() => tempMonth = v),
                      ),
                      const SizedBox(height: 24),

                      // ── Buttons ──
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () {
                                setState(() {
                                  selectedYear = null;
                                  selectedMonth = null;
                                });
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
                                setState(() {
                                  selectedYear = tempYear;
                                  selectedMonth = tempMonth;
                                });
                                Navigator.pop(ctx);
                              },
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                              ),
                              child: const Text('Apply'),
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

  Widget _filterChip(String label, VoidCallback onRemove) => Container(
    margin: const EdgeInsets.only(right: 6),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: Colors.blue.shade50,
      border: Border.all(color: Colors.blue.shade200),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 12, color: Colors.blue.shade700),
        ),
        const SizedBox(width: 4),
        GestureDetector(
          onTap: onRemove,
          child: Icon(Icons.close, size: 13, color: Colors.blue.shade400),
        ),
      ],
    ),
  );

  Widget buildRecordCard(String docId, Map<String, dynamic> data) {
    final owner = (data['vehicle_owner'] ?? '—').toString();
    final driver = (data['driver_name'] ?? '—').toString();
    final plate = (data['plate_number'] ?? '—').toString();
    final license = (data['driver_license_number'] ?? '—').toString();
    final toda = (data['toda_group'] ?? '—').toString();
    final date = (data['registered_at_display'] ?? '—').toString();

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap:
            () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => EncoderVProfilePage(docId: docId, data: data),
              ),
            ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _buildAvatar(data),
                  const SizedBox(width: 10),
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
                  infoChip(Icons.directions_car, 'Plate', plate),
                  infoChip(Icons.credit_card, 'License', license),
                  infoChip(Icons.tag, 'TODA', toda),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(Icons.access_time, size: 13, color: Colors.grey),
                  const SizedBox(width: 4),
                  Text(
                    date,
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

  Widget infoChip(IconData icon, String label, String value) => Row(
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

  @override
  Widget build(BuildContext context) {
    final isFiltered = selectedYear != null || selectedMonth != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Vehicle Registry'),
        actions: [
          IconButton(
            icon: Stack(
              children: [
                const Icon(Icons.filter_list),
                if (isFiltered)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
            // We'll pass docs inside stream builder; for now open with empty
            onPressed: () => _openFilter([]),
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream:
            FirebaseFirestore.instance
                .collection('ahv_entries')
                .orderBy('registered_at', descending: true)
                .snapshots(),
        builder: (context, snapshot) {
          final allDocs =
              snapshot.hasData
                  ? snapshot.data!.docs
                  : <QueryDocumentSnapshot>[];

          return Column(
            children: [
              // ── Search bar ──
              Container(
                margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        decoration: InputDecoration(
                          hintText: 'Search owner, driver, license, plate...',
                          prefixIcon: const Icon(Icons.search),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          isDense: true,
                          suffixIcon:
                              searchText.isNotEmpty
                                  ? IconButton(
                                    icon: const Icon(Icons.clear),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() => searchText = '');
                                    },
                                  )
                                  : null,
                        ),
                        onChanged: (v) => setState(() => searchText = v),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Filter button beside search
                    InkWell(
                      onTap: () => _openFilter(allDocs),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color:
                              isFiltered
                                  ? Colors.blue.shade700
                                  : Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color:
                                isFiltered
                                    ? Colors.blue.shade700
                                    : Colors.grey.shade300,
                          ),
                        ),
                        child: Icon(
                          Icons.tune,
                          color:
                              isFiltered ? Colors.white : Colors.grey.shade600,
                          size: 20,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // ── Active filter chips ──
              if (isFiltered)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.filter_alt_outlined,
                        size: 14,
                        color: Colors.grey,
                      ),
                      const SizedBox(width: 4),
                      if (selectedYear != null)
                        _filterChip(
                          'Year: $selectedYear',
                          () => setState(() => selectedYear = null),
                        ),
                      if (selectedMonth != null)
                        _filterChip(
                          _monthNames[selectedMonth! - 1],
                          () => setState(() => selectedMonth = null),
                        ),
                    ],
                  ),
                ),

              // ── List ──
              Expanded(
                child: Builder(
                  builder: (_) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (allDocs.isEmpty) {
                      return const Center(child: Text('No records found'));
                    }

                    final filtered =
                        allDocs.where((doc) {
                          final data = doc.data() as Map<String, dynamic>;
                          return matchesSearch(data) && matchesDate(data);
                        }).toList();

                    if (filtered.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.search_off,
                              size: 56,
                              color: Colors.grey.shade300,
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'No matching results',
                              style: TextStyle(color: Colors.grey),
                            ),
                          ],
                        ),
                      );
                    }

                    return ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final doc = filtered[index];
                        final data = doc.data() as Map<String, dynamic>;
                        return buildRecordCard(doc.id, data);
                      },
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
