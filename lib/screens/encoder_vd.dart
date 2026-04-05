import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  EncoderVdScreen  — Vehicle Data with filter + graphs
// ─────────────────────────────────────────────────────────────────────────────
class EncoderVdScreen extends StatefulWidget {
  const EncoderVdScreen({super.key});

  @override
  State<EncoderVdScreen> createState() => _EncoderVdScreenState();
}

class _EncoderVdScreenState extends State<EncoderVdScreen>
    with SingleTickerProviderStateMixin {
  final _firestore = FirebaseFirestore.instance;

  bool _loading = true;
  String? _error;

  // All raw docs loaded once
  List<Map<String, dynamic>> _allDocs = [];

  // Filtered subset used for charts/counts
  List<Map<String, dynamic>> _filtered = [];

  // Active filter
  int? _filterYear;
  int? _filterMonth;

  // Tab controller: 0 = Charts, 1 = Graphs
  late final TabController _tabs;

  // Aggregated data (recomputed on filter change)
  int _totalVehicles = 0;
  List<_BarEntry> _byBarangay = [];
  List<_BarEntry> _byToda = [];
  List<_BarEntry> _byMake = [];
  List<_BarEntry> _byColorCode = [];

  // Graph data: year → count (always from ALL docs, not filtered)
  List<_BarEntry> _byYear = [];
  // Month breakdown for a selected year (null = none selected)
  int? _graphYear;
  List<_BarEntry> _byMonth = [];

  static const _monthShort = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  static const _monthFull = [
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

  // Years present in data
  List<int> get _availableYears {
    final years =
        _allDocs
            .map((d) {
              final ts = d['registered_at'] ?? d['created_at'];
              if (ts == null) return null;
              try {
                return (ts as Timestamp).toDate().year;
              } catch (_) {
                return null;
              }
            })
            .whereType<int>()
            .toSet()
            .toList()
          ..sort((a, b) => b.compareTo(a));
    return years;
  }

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final snap = await _firestore.collection('ahv_entries').get();
      _allDocs = snap.docs.map((d) => d.data()).toList();
      _computeGraphData();
      _applyFilter();
      setState(() => _loading = false);
    } catch (e) {
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  // ── Graph data — always uses ALL docs ────────────────────────
  void _computeGraphData() {
    // Vehicles registered per year
    final yearMap = <int, int>{};
    for (final d in _allDocs) {
      final ts = d['registered_at'] ?? d['created_at'];
      if (ts == null) continue;
      try {
        final year = (ts as Timestamp).toDate().year;
        yearMap[year] = (yearMap[year] ?? 0) + 1;
      } catch (_) {}
    }
    _byYear =
        yearMap.entries
            .map((e) => _BarEntry('${e.key}', e.value, year: e.key))
            .toList()
          ..sort((a, b) => (a.year ?? 0).compareTo(b.year ?? 0));

    // If a graph year is already selected, refresh month data too
    if (_graphYear != null) _computeMonthData(_graphYear!);
  }

  void _computeMonthData(int year) {
    final monthMap = <int, int>{};
    for (final d in _allDocs) {
      final ts = d['registered_at'] ?? d['created_at'];
      if (ts == null) continue;
      try {
        final dt = (ts as Timestamp).toDate();
        if (dt.year != year) continue;
        monthMap[dt.month] = (monthMap[dt.month] ?? 0) + 1;
      } catch (_) {}
    }
    _byMonth = List.generate(12, (i) {
      final m = i + 1;
      return _BarEntry(_monthShort[i], monthMap[m] ?? 0);
    });
  }

  // ── Filter + aggregate ─────────────────────────────────────────
  void _applyFilter() {
    _filtered =
        _allDocs.where((d) {
          if (_filterYear == null && _filterMonth == null) return true;
          final ts = d['registered_at'] ?? d['created_at'];
          if (ts == null) return false;
          try {
            final dt = (ts as Timestamp).toDate();
            if (_filterYear != null && dt.year != _filterYear) return false;
            if (_filterMonth != null && dt.month != _filterMonth) return false;
            return true;
          } catch (_) {
            return false;
          }
        }).toList();

    _totalVehicles = _filtered.length;
    _byBarangay = _aggregate(_filtered, 'to_route_zone_barangay');
    _byToda = _aggregate(_filtered, 'toda_group');
    _byMake = _aggregate(_filtered, 'make_unit_name');
    _byColorCode = _aggregate(_filtered, 'color_coding');
  }

  List<_BarEntry> _aggregate(List<Map<String, dynamic>> docs, String field) {
    final counts = <String, int>{};
    for (final d in docs) {
      final raw = (d[field] ?? '').toString().trim();
      final key = raw.isEmpty ? '(not specified)' : raw;
      counts[key] = (counts[key] ?? 0) + 1;
    }
    return counts.entries.map((e) => _BarEntry(e.key, e.value)).toList()
      ..sort((a, b) => b.count.compareTo(a.count));
  }

  // ── Filter dialog ─────────────────────────────────────────────
  void _showFilterDialog() {
    int? ty = _filterYear, tm = _filterMonth;
    showDialog(
      context: context,
      builder:
          (_) => StatefulBuilder(
            builder:
                (ctx, setD) => Dialog(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: 440,
                      maxHeight: 520,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Header
                        Container(
                          padding: const EdgeInsets.fromLTRB(18, 14, 12, 14),
                          decoration: BoxDecoration(
                            color: Colors.deepOrange.shade700,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(15),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.date_range,
                                color: Colors.white,
                                size: 18,
                              ),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Text(
                                  'Filter by Registration Date',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              IconButton(
                                onPressed: () => Navigator.pop(ctx),
                                icon: const Icon(
                                  Icons.close,
                                  color: Colors.white70,
                                  size: 18,
                                ),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                              ),
                            ],
                          ),
                        ),
                        // Body
                        Flexible(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _sectionLabel('Year'),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    _dlgChip(
                                      'All Years',
                                      ty == null,
                                      () => setD(() {
                                        ty = null;
                                        tm = null;
                                      }),
                                    ),
                                    ..._availableYears.map(
                                      (y) => _dlgChip(
                                        '$y',
                                        ty == y,
                                        () => setD(() => ty = y),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 18),
                                _sectionLabel('Month'),
                                const SizedBox(height: 8),
                                GridView.builder(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  gridDelegate:
                                      const SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: 4,
                                        childAspectRatio: 2.4,
                                        crossAxisSpacing: 8,
                                        mainAxisSpacing: 8,
                                      ),
                                  itemCount: 13,
                                  itemBuilder: (_, i) {
                                    if (i == 0)
                                      return _dlgChip(
                                        'All',
                                        tm == null,
                                        () => setD(() => tm = null),
                                      );
                                    return _dlgChip(
                                      _monthShort[i - 1],
                                      tm == i,
                                      () => setD(() => tm = i),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                        // Footer
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                          child: Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () {
                                    setState(() {
                                      _filterYear = null;
                                      _filterMonth = null;
                                      _applyFilter();
                                    });
                                    Navigator.pop(ctx);
                                  },
                                  child: const Text('Clear All'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.deepOrange.shade700,
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      _filterYear = ty;
                                      _filterMonth = tm;
                                      _applyFilter();
                                    });
                                    Navigator.pop(ctx);
                                  },
                                  child: const Text(
                                    'Apply',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          ),
    );
  }

  Widget _sectionLabel(String text) => Row(
    children: [
      Container(
        width: 3,
        height: 13,
        color: Colors.deepOrange.shade600,
        margin: const EdgeInsets.only(right: 8),
      ),
      Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Colors.grey.shade600,
          letterSpacing: 0.7,
        ),
      ),
    ],
  );

  Widget _dlgChip(
    String label,
    bool selected,
    VoidCallback onTap,
  ) => GestureDetector(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: selected ? Colors.deepOrange.shade700 : const Color(0xFFF4F6FB),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color:
              selected ? Colors.deepOrange.shade700 : const Color(0xFFCFD8DC),
          width: selected ? 1.5 : 1,
        ),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: selected ? Colors.white : Colors.grey.shade700,
          fontWeight: selected ? FontWeight.bold : FontWeight.normal,
          fontSize: 12,
        ),
      ),
    ),
  );

  bool get _hasFilter => _filterYear != null || _filterMonth != null;
  String get _activePeriodLabel {
    final p = <String>[];
    if (_filterYear != null) p.add('$_filterYear');
    if (_filterMonth != null) p.add(_monthFull[_filterMonth! - 1]);
    return p.join(' · ');
  }

  // ── BUILD ──────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FB),
      appBar: AppBar(
        title: const Text(
          'Vehicle Data',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
        backgroundColor: Colors.deepOrange.shade700,
        foregroundColor: Colors.white,
        centerTitle: true,
        actions: [
          // Filter button
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: TextButton.icon(
              onPressed: _showFilterDialog,
              icon: const Icon(
                Icons.filter_list,
                color: Colors.white,
                size: 18,
              ),
              label: Text(
                _hasFilter ? _activePeriodLabel : 'Filter',
                style: TextStyle(
                  color: _hasFilter ? Colors.yellow.shade200 : Colors.white70,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              style: TextButton.styleFrom(
                backgroundColor:
                    _hasFilter
                        ? Colors.white.withOpacity(0.15)
                        : Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(
                    color:
                        _hasFilter
                            ? Colors.yellow.shade200.withOpacity(0.6)
                            : Colors.transparent,
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: _loadData,
          ),
        ],
        // ── Tabs: Charts | Graphs ──
        bottom: TabBar(
          controller: _tabs,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white54,
          indicatorColor: Colors.yellow.shade300,
          indicatorWeight: 3,
          tabs: const [
            Tab(icon: Icon(Icons.bar_chart_rounded, size: 18), text: 'Charts'),
            Tab(icon: Icon(Icons.show_chart_rounded, size: 18), text: 'Graphs'),
          ],
        ),
      ),
      body:
          _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? _buildError()
              : TabBarView(
                controller: _tabs,
                children: [_buildChartsTab(), _buildGraphsTab()],
              ),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  //  TAB 1 — CHARTS  (bar charts per category)
  // ═══════════════════════════════════════════════════════════════
  Widget _buildChartsTab() {
    return RefreshIndicator(
      onRefresh: _loadData,
      color: Colors.deepOrange.shade700,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Active filter banner
            if (_hasFilter) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.deepOrange.shade50,
                  border: Border.all(color: Colors.deepOrange.shade200),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.filter_alt,
                      color: Colors.deepOrange.shade700,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Filtered: $_activePeriodLabel',
                        style: TextStyle(
                          color: Colors.deepOrange.shade800,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap:
                          () => setState(() {
                            _filterYear = null;
                            _filterMonth = null;
                            _applyFilter();
                          }),
                      child: Icon(
                        Icons.close,
                        size: 15,
                        color: Colors.deepOrange.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // Summary cards
            Row(
              children: [
                Expanded(
                  child: _SummaryCard(
                    label: 'Total Vehicles',
                    value: _totalVehicles.toString(),
                    icon: Icons.directions_car_rounded,
                    color: Colors.deepOrange.shade700,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _SummaryCard(
                    label: 'Barangays',
                    value:
                        _byBarangay
                            .where((e) => e.label != '(not specified)')
                            .length
                            .toString(),
                    icon: Icons.location_city_rounded,
                    color: Colors.indigo.shade600,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _SummaryCard(
                    label: 'TODA Groups',
                    value:
                        _byToda
                            .where((e) => e.label != '(not specified)')
                            .length
                            .toString(),
                    icon: Icons.groups_rounded,
                    color: Colors.teal.shade600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            _SectionCard(
              title: 'Vehicles per Barangay',
              subtitle: 'Based on to_route_zone_barangay field',
              icon: Icons.map_outlined,
              accentColor: Colors.indigo.shade600,
              child:
                  _byBarangay.isEmpty
                      ? _emptyMsg('No barangay data recorded yet.')
                      : _BarChart(
                        entries: _byBarangay,
                        color: Colors.indigo.shade400,
                        total: _totalVehicles,
                      ),
            ),
            const SizedBox(height: 16),

            _SectionCard(
              title: 'Vehicles per TODA Group',
              subtitle: 'Based on toda_group field',
              icon: Icons.groups_outlined,
              accentColor: Colors.teal.shade600,
              child:
                  _byToda.isEmpty
                      ? _emptyMsg('No TODA group data recorded yet.')
                      : _BarChart(
                        entries: _byToda,
                        color: Colors.teal.shade400,
                        total: _totalVehicles,
                      ),
            ),
            const SizedBox(height: 16),

            _SectionCard(
              title: 'Vehicles per Make / Unit',
              subtitle: 'Based on make_unit_name field',
              icon: Icons.two_wheeler_rounded,
              accentColor: Colors.orange.shade700,
              child:
                  _byMake.isEmpty
                      ? _emptyMsg('No make/unit data recorded yet.')
                      : _BarChart(
                        entries: _byMake,
                        color: Colors.orange.shade400,
                        total: _totalVehicles,
                      ),
            ),
            const SizedBox(height: 16),

            _SectionCard(
              title: 'Vehicles per Color Coding',
              subtitle: 'Based on color_coding field',
              icon: Icons.palette_outlined,
              accentColor: Colors.purple.shade600,
              child:
                  _byColorCode.isEmpty
                      ? _emptyMsg('No color coding data recorded yet.')
                      : _BarChart(
                        entries: _byColorCode,
                        color: Colors.purple.shade300,
                        total: _totalVehicles,
                      ),
            ),

            const SizedBox(height: 24),
            Center(
              child: Text(
                'Pull down to refresh  •  Data from ahv_entries',
                style: TextStyle(fontSize: 11.5, color: Colors.grey.shade400),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  //  TAB 2 — GRAPHS  (registrations per year + month breakdown)
  // ═══════════════════════════════════════════════════════════════
  Widget _buildGraphsTab() {
    final totalAll = _allDocs.length;

    return RefreshIndicator(
      onRefresh: _loadData,
      color: Colors.deepOrange.shade700,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Info banner (graphs always use ALL data) ────────────
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                border: Border.all(color: Colors.blue.shade200),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    color: Colors.blue.shade700,
                    size: 15,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Graphs show all registrations regardless of the filter above.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.blue.shade800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ── Registrations per Year ──────────────────────────────
            _SectionCard(
              title: 'Registrations per Year',
              subtitle:
                  'Total vehicles registered each year — tap a bar to see months',
              icon: Icons.calendar_month_rounded,
              accentColor: Colors.deepOrange.shade700,
              child:
                  _byYear.isEmpty
                      ? _emptyMsg('No registration date data available.')
                      : _YearBarChart(
                        entries: _byYear,
                        color: Colors.deepOrange.shade400,
                        total: totalAll,
                        selectedYear: _graphYear,
                        onYearTap: (year) {
                          setState(() {
                            if (_graphYear == year) {
                              _graphYear = null;
                              _byMonth = [];
                            } else {
                              _graphYear = year;
                              _computeMonthData(year);
                            }
                          });
                        },
                      ),
            ),
            const SizedBox(height: 16),

            // ── Month breakdown (appears when a year is tapped) ─────
            if (_graphYear != null) ...[
              _SectionCard(
                title: 'Monthly Breakdown — $_graphYear',
                subtitle:
                    'How many vehicles were registered each month in $_graphYear',
                icon: Icons.calendar_view_month_rounded,
                accentColor: Colors.teal.shade700,
                child: _MonthBarChart(
                  entries: _byMonth,
                  color: Colors.teal.shade400,
                  year: _graphYear!,
                  total:
                      _byYear
                          .firstWhere(
                            (e) => e.year == _graphYear,
                            orElse: () => _BarEntry('', 0),
                          )
                          .count,
                ),
              ),
              const SizedBox(height: 16),
            ],

            // ── Cumulative growth line simulation ───────────────────
            if (_byYear.isNotEmpty) ...[
              _SectionCard(
                title: 'Cumulative Growth',
                subtitle: 'Total vehicles registered up to each year',
                icon: Icons.trending_up_rounded,
                accentColor: Colors.green.shade700,
                child: _CumulativeChart(
                  entries: _byYear,
                  color: Colors.green.shade500,
                ),
              ),
              const SizedBox(height: 16),
            ],

            Center(
              child: Text(
                'Tap a year bar to drill down into monthly data',
                style: TextStyle(fontSize: 11.5, color: Colors.grey.shade400),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildError() => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline, color: Colors.red.shade400, size: 48),
          const SizedBox(height: 16),
          Text(
            'Failed to load data',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.red.shade700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.deepOrange.shade700,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _emptyMsg(String msg) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Row(
      children: [
        Icon(Icons.inbox_outlined, color: Colors.grey.shade400, size: 20),
        const SizedBox(width: 8),
        Text(msg, style: TextStyle(color: Colors.grey.shade500, fontSize: 13)),
      ],
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
//  Data model
// ─────────────────────────────────────────────────────────────────────────────
class _BarEntry {
  final String label;
  final int count;
  final int? year; // used for year entries
  const _BarEntry(this.label, this.count, {this.year});
}

// ─────────────────────────────────────────────────────────────────────────────
//  Summary card
// ─────────────────────────────────────────────────────────────────────────────
class _SummaryCard extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color color;
  const _SummaryCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: color.withOpacity(0.18)),
      boxShadow: [
        BoxShadow(
          color: color.withOpacity(0.10),
          blurRadius: 10,
          offset: const Offset(0, 3),
        ),
      ],
    ),
    child: Column(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(height: 10),
        Text(
          value,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 11,
            color: Color(0xFF6B7A99),
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
//  Section card wrapper
// ─────────────────────────────────────────────────────────────────────────────
class _SectionCard extends StatelessWidget {
  final String title, subtitle;
  final IconData icon;
  final Color accentColor;
  final Widget child;
  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xFFE2E6F0)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0C000000),
          blurRadius: 8,
          offset: Offset(0, 2),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: accentColor.withOpacity(0.12),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, color: accentColor, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F1E3C),
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF6B7A99),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const Divider(height: 1, color: Color(0xFFEEF0F5)),
        const SizedBox(height: 14),
        child,
      ],
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
//  Horizontal bar chart  (categories)
// ─────────────────────────────────────────────────────────────────────────────
class _BarChart extends StatelessWidget {
  final List<_BarEntry> entries;
  final Color color;
  final int total;
  const _BarChart({
    required this.entries,
    required this.color,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    final maxCount = entries.isEmpty ? 1 : entries.first.count;
    final visible = entries.take(15).toList();

    return Column(
      children:
          visible.asMap().entries.map((e) {
            final idx = e.key;
            final item = e.value;
            Color? rankColor;
            IconData? rankIcon;
            if (idx == 0) {
              rankColor = const Color(0xFFD4A843);
              rankIcon = Icons.looks_one_rounded;
            } else if (idx == 1) {
              rankColor = const Color(0xFF8C9BB5);
              rankIcon = Icons.looks_two_rounded;
            } else if (idx == 2) {
              rankColor = const Color(0xFFB06A3A);
              rankIcon = Icons.looks_3_rounded;
            }

            final frac = maxCount > 0 ? item.count / maxCount : 0.0;
            final pct =
                total > 0
                    ? (item.count / total * 100).toStringAsFixed(1)
                    : '0.0';

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (rankIcon != null) ...[
                        Icon(rankIcon, color: rankColor, size: 16),
                        const SizedBox(width: 4),
                      ] else ...[
                        SizedBox(
                          width: 20,
                          child: Text(
                            '${idx + 1}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF6B7A99),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          item.label,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF0F1E3C),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${item.count}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: color,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '($pct%)',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF6B7A99),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  LayoutBuilder(
                    builder:
                        (_, c) => Stack(
                          children: [
                            Container(
                              height: 8,
                              width: c.maxWidth,
                              decoration: BoxDecoration(
                                color: color.withOpacity(0.10),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            AnimatedContainer(
                              duration: Duration(milliseconds: 400 + idx * 40),
                              curve: Curves.easeOut,
                              height: 8,
                              width: c.maxWidth * frac,
                              decoration: BoxDecoration(
                                color: idx < 3 ? (rankColor ?? color) : color,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ],
                        ),
                  ),
                ],
              ),
            );
          }).toList(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Year bar chart  (tappable)
// ─────────────────────────────────────────────────────────────────────────────
class _YearBarChart extends StatelessWidget {
  final List<_BarEntry> entries;
  final Color color;
  final int total;
  final int? selectedYear;
  final void Function(int) onYearTap;

  const _YearBarChart({
    required this.entries,
    required this.color,
    required this.total,
    required this.selectedYear,
    required this.onYearTap,
  });

  @override
  Widget build(BuildContext context) {
    final maxCount =
        entries.isEmpty
            ? 1
            : entries.map((e) => e.count).reduce((a, b) => a > b ? a : b);

    return Column(
      children: [
        // Hint
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              Icon(
                Icons.touch_app_outlined,
                size: 14,
                color: Colors.grey.shade500,
              ),
              const SizedBox(width: 6),
              Text(
                'Tap a year to see monthly breakdown',
                style: TextStyle(
                  fontSize: 11.5,
                  color: Colors.grey.shade500,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),
        // Vertical bar graph area
        SizedBox(
          height: 220,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children:
                entries.map((item) {
                  final isSelected = item.year == selectedYear;
                  final frac = maxCount > 0 ? item.count / maxCount : 0.0;
                  final barH = frac * 180;
                  final barColor =
                      isSelected ? Colors.deepOrange.shade700 : color;

                  return Expanded(
                    child: GestureDetector(
                      onTap: () => onYearTap(item.year!),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          // Count label on top
                          Text(
                            '${item.count}',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color:
                                  isSelected
                                      ? Colors.deepOrange.shade700
                                      : Colors.grey.shade600,
                            ),
                          ),
                          const SizedBox(height: 3),
                          // Bar
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 400),
                            curve: Curves.easeOut,
                            height: barH.clamp(4.0, 180.0),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: barColor,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(5),
                              ),
                              boxShadow:
                                  isSelected
                                      ? [
                                        BoxShadow(
                                          color: Colors.deepOrange.withOpacity(
                                            0.4,
                                          ),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                      : [],
                            ),
                          ),
                          // Year label
                          const SizedBox(height: 6),
                          Text(
                            item.label,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight:
                                  isSelected
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                              color:
                                  isSelected
                                      ? Colors.deepOrange.shade700
                                      : Colors.grey.shade700,
                            ),
                          ),
                          // Selected indicator dot
                          AnimatedOpacity(
                            opacity: isSelected ? 1.0 : 0.0,
                            duration: const Duration(milliseconds: 200),
                            child: Container(
                              width: 6,
                              height: 6,
                              margin: const EdgeInsets.only(top: 3),
                              decoration: BoxDecoration(
                                color: Colors.deepOrange.shade700,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
          ),
        ),
        // Total line below
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.deepOrange.shade50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.deepOrange.shade100),
          ),
          child: Row(
            children: [
              Icon(
                Icons.directions_car,
                size: 14,
                color: Colors.deepOrange.shade700,
              ),
              const SizedBox(width: 6),
              Text(
                'Grand total: $total vehicles registered',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.deepOrange.shade800,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Monthly bar chart  (for selected year)
// ─────────────────────────────────────────────────────────────────────────────
class _MonthBarChart extends StatelessWidget {
  final List<_BarEntry> entries; // 12 entries, one per month
  final Color color;
  final int year;
  final int total; // total for that year

  const _MonthBarChart({
    required this.entries,
    required this.color,
    required this.year,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    final maxCount =
        entries.isEmpty
            ? 1
            : entries.map((e) => e.count).reduce((a, b) => a > b ? a : b);
    final safeMax = maxCount == 0 ? 1 : maxCount;

    return Column(
      children: [
        // Vertical bars
        SizedBox(
          height: 200,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children:
                entries.asMap().entries.map((e) {
                  final item = e.value;
                  final frac = item.count / safeMax;
                  final barH = frac * 160;
                  final isEmpty = item.count == 0;

                  return Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (!isEmpty)
                          Text(
                            '${item.count}',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: color,
                            ),
                          ),
                        const SizedBox(height: 2),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 450),
                          curve: Curves.easeOut,
                          height: isEmpty ? 3 : barH.clamp(3.0, 160.0),
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            color: isEmpty ? Colors.grey.shade200 : color,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          item.label,
                          style: TextStyle(
                            fontSize: 9,
                            color:
                                isEmpty
                                    ? Colors.grey.shade400
                                    : Colors.grey.shade700,
                            fontWeight:
                                item.count > 0
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
          ),
        ),
        const SizedBox(height: 10),
        // Stats row
        Row(
          children: [
            Expanded(
              child: _statChip(
                Icons.event_rounded,
                'Year',
                '$year',
                Colors.teal.shade600,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _statChip(
                Icons.directions_car,
                'Registered',
                '$total',
                Colors.teal.shade600,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _statChip(
                Icons.calendar_today,
                'Peak Month',
                entries.reduce((a, b) => a.count >= b.count ? a : b).label,
                Colors.teal.shade600,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _statChip(IconData icon, String label, String value, Color color) =>
      Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(
          color: color.withOpacity(0.07),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withOpacity(0.25)),
        ),
        child: Column(
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(height: 3),
            Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(
              label,
              style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
            ),
          ],
        ),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
//  Cumulative growth chart  (step line using bars)
// ─────────────────────────────────────────────────────────────────────────────
class _CumulativeChart extends StatelessWidget {
  final List<_BarEntry> entries; // sorted by year asc
  final Color color;
  const _CumulativeChart({required this.entries, required this.color});

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return const SizedBox.shrink();

    // Build cumulative totals
    final cumulative = <_BarEntry>[];
    int running = 0;
    for (final e in entries) {
      running += e.count;
      cumulative.add(_BarEntry(e.label, running, year: e.year));
    }
    final maxVal = cumulative.last.count;

    return Column(
      children: [
        SizedBox(
          height: 200,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children:
                cumulative.asMap().entries.map((e) {
                  final idx = e.key;
                  final item = e.value;
                  final frac = maxVal > 0 ? item.count / maxVal : 0.0;
                  final barH = frac * 160;

                  // Gradient intensity by year
                  final shade = (0.4 + 0.6 * (idx + 1) / cumulative.length)
                      .clamp(0.0, 1.0);
                  final barColor =
                      Color.lerp(color.withOpacity(0.4), color, shade)!;

                  return Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          '${item.count}',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            color: barColor,
                          ),
                        ),
                        const SizedBox(height: 2),
                        AnimatedContainer(
                          duration: Duration(milliseconds: 500 + idx * 60),
                          curve: Curves.easeOut,
                          height: barH.clamp(4.0, 160.0),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          decoration: BoxDecoration(
                            color: barColor,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          item.label,
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.green.shade50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.green.shade100),
          ),
          child: Row(
            children: [
              Icon(Icons.trending_up, size: 14, color: Colors.green.shade700),
              const SizedBox(width: 6),
              Text(
                'Cumulative total to ${entries.last.label}: $running vehicles',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.green.shade800,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
