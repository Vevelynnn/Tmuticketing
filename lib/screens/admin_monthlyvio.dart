import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  THEME CONSTANTS
// ─────────────────────────────────────────────────────────────────────────────
const _navy = Color(0xFF0F1E3C);
const _gold = Color(0xFFD4A843);
const _green = Color(0xFF1B6B3A);
const _bg = Color(0xFFF4F6FB);
const _red = Color(0xFFB71C1C);

// ─────────────────────────────────────────────────────────────────────────────
//  ROOT SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class AdminMonthlyViolations extends StatefulWidget {
  const AdminMonthlyViolations({super.key});
  @override
  State<AdminMonthlyViolations> createState() => _AdminMonthlyViolationsState();
}

class _AdminMonthlyViolationsState extends State<AdminMonthlyViolations>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      // ── Compact AppBar + TabBar ────────────────────────────────────────────
      appBar: AppBar(
        backgroundColor: _navy,
        iconTheme: const IconThemeData(color: Colors.white),
        titleSpacing: 0,
        toolbarHeight: 46,
        title: const Padding(
          padding: EdgeInsets.only(left: 4),
          child: Text(
            'Monthly Summary',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(38),
          child: Container(
            height: 38,
            color: _navy,
            child: TabBar(
              controller: _tabs,
              labelColor: _gold,
              unselectedLabelColor: Colors.white54,
              indicatorColor: _gold,
              indicatorWeight: 3,
              labelStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
              unselectedLabelStyle: const TextStyle(fontSize: 13),
              tabs: const [
                Tab(text: 'Violations'),
                Tab(text: 'For Hire Vehicles'),
              ],
            ),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: const [_ViolationsTab(), _ForHireTab()],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  TAB 1 — VIOLATIONS  (includes accident count)
// ═════════════════════════════════════════════════════════════════════════════
class _ViolationsTab extends StatefulWidget {
  const _ViolationsTab();
  @override
  State<_ViolationsTab> createState() => _ViolationsTabState();
}

class _ViolationsTabState extends State<_ViolationsTab>
    with SingleTickerProviderStateMixin {
  late final TabController _viewTabs;
  String? _selectedYear;

  @override
  void initState() {
    super.initState();
    _viewTabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _viewTabs.dispose();
    super.dispose();
  }

  DateTime? _parseDate(dynamic d) {
    if (d == null) return null;
    if (d is Timestamp) return d.toDate();
    if (d is DateTime) return d;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream:
          FirebaseFirestore.instance
              .collection('ordinance_violations')
              .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }

        final docs = snapshot.data?.docs ?? [];
        if (docs.isEmpty) return _emptyState('No violations found.');

        // Available years
        final years =
            docs
                .map(
                  (d) =>
                      _parseDate(
                        (d.data() as Map)['violationDate'],
                      )?.year.toString(),
                )
                .whereType<String>()
                .toSet()
                .toList()
              ..sort((a, b) => b.compareTo(a));

        if (_selectedYear == null && years.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => setState(() => _selectedYear = years.first),
          );
        }

        // Filter
        final filtered =
            docs.where((d) {
              final date = _parseDate((d.data() as Map)['violationDate']);
              if (date == null) return false;
              if (_selectedYear != null &&
                  date.year.toString() != _selectedYear)
                return false;
              return true;
            }).toList();

        // Accident count within filtered violations
        final int accidentCount =
            filtered
                .where((d) => (d.data() as Map)['accidentOccurred'] == true)
                .length;

        // Group by month
        final Map<String, List<Map<String, dynamic>>> monthlyMap = {};
        for (final doc in filtered) {
          final data = doc.data() as Map<String, dynamic>;
          final date = _parseDate(data['violationDate']);
          if (date == null) continue;
          final key = DateFormat('yyyy-MM').format(date);
          monthlyMap.putIfAbsent(key, () => []).add(data);
        }
        final sortedMonths =
            monthlyMap.keys.toList()..sort((a, b) => b.compareTo(a));

        // Violation type counts
        final Map<String, int> allTypeCounts = {};
        for (final d in filtered) {
          final v = (d.data() as Map)['violations'];
          if (v is List) {
            for (final item in v) {
              final s = item.toString();
              allTypeCounts[s] = (allTypeCounts[s] ?? 0) + 1;
            }
          }
        }

        // Monthly totals for graph
        final graphEntries =
            sortedMonths.reversed.map((k) {
              final label = DateFormat('MMM').format(DateTime.parse('$k-01'));
              final monthDocs = monthlyMap[k]!;
              final accInMonth =
                  monthDocs.where((d) => d['accidentOccurred'] == true).length;
              return _VEntry(label, monthDocs.length, accInMonth);
            }).toList();

        return Column(
          children: [
            // ── Year filter ──────────────────────────────────────────────
            _YearFilterBar(
              years: years,
              selected: _selectedYear,
              onSelect: (y) => setState(() => _selectedYear = y),
            ),

            // ── Compact summary strip ────────────────────────────────────
            _SummaryStrip(
              items: [
                _SI(Icons.gavel, '${filtered.length}', 'Violations', _navy),
                _SI(
                  Icons.warning_amber_rounded,
                  '$accidentCount',
                  'Accidents',
                  _red,
                ),
                _SI(
                  Icons.calendar_month,
                  '${sortedMonths.length}',
                  'Months',
                  _green,
                ),
                _SI(Icons.list_alt, '${allTypeCounts.length}', 'Types', _gold),
              ],
            ),

            // ── Sub-tabs: Details / Graph ────────────────────────────────
            _CompactSubTabBar(
              controller: _viewTabs,
              labels: const ['Details', 'Graph'],
            ),

            Expanded(
              child: TabBarView(
                controller: _viewTabs,
                children: [
                  // ── DETAILS ────────────────────────────────────────────
                  sortedMonths.isEmpty
                      ? _emptyState('No violations for selected year.')
                      : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                        itemCount: sortedMonths.length,
                        itemBuilder: (_, i) {
                          final key = sortedMonths[i];
                          final name = DateFormat(
                            'MMMM yyyy',
                          ).format(DateTime.parse('$key-01'));
                          final list = monthlyMap[key]!;
                          final int monthAcc =
                              list
                                  .where((d) => d['accidentOccurred'] == true)
                                  .length;
                          final Map<String, int> typeCounts = {};
                          for (final d in list) {
                            final v = d['violations'];
                            if (v is List) {
                              for (final item in v) {
                                final s = item.toString();
                                typeCounts[s] = (typeCounts[s] ?? 0) + 1;
                              }
                            }
                          }
                          final entries =
                              typeCounts.entries.toList()
                                ..sort((a, b) => b.value.compareTo(a.value));
                          return _MonthCard(
                            monthName: name,
                            totalViolations: list.length,
                            accidentCount: monthAcc,
                            sortedEntries: entries,
                            index: i,
                          );
                        },
                      ),

                  // ── GRAPH ──────────────────────────────────────────────
                  graphEntries.isEmpty
                      ? _emptyState('No data for graph.')
                      : SingleChildScrollView(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          children: [
                            _VioGraph(
                              entries: graphEntries,
                              year: _selectedYear ?? 'All',
                            ),
                            const SizedBox(height: 12),
                            _TypeBreakdownChart(typeCounts: allTypeCounts),
                          ],
                        ),
                      ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  TAB 2 — FOR HIRE VEHICLES  (no accident count here)
// ═════════════════════════════════════════════════════════════════════════════
class _ForHireTab extends StatefulWidget {
  const _ForHireTab();
  @override
  State<_ForHireTab> createState() => _ForHireTabState();
}

class _ForHireTabState extends State<_ForHireTab>
    with SingleTickerProviderStateMixin {
  late final TabController _viewTabs;
  String? _selectedYear;
  int? _selectedMonth;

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

  @override
  void initState() {
    super.initState();
    _viewTabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _viewTabs.dispose();
    super.dispose();
  }

  DateTime? _parseDate(dynamic d) {
    if (d == null) return null;
    if (d is Timestamp) return d.toDate();
    if (d is DateTime) return d;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream:
          FirebaseFirestore.instance
              .collection('ahv_entries')
              .orderBy('registered_at', descending: true)
              .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }

        final docs = snapshot.data?.docs ?? [];
        if (docs.isEmpty) return _emptyState('No vehicle records found.');

        final allData =
            docs.map((d) => d.data() as Map<String, dynamic>).toList();

        // Available years
        final years =
            allData
                .map(
                  (d) =>
                      _parseDate(
                        d['registered_at'] ?? d['created_at'],
                      )?.year.toString(),
                )
                .whereType<String>()
                .toSet()
                .toList()
              ..sort((a, b) => b.compareTo(a));

        if (_selectedYear == null && years.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => setState(() => _selectedYear = years.first),
          );
        }

        // Filter
        final filtered =
            allData.where((d) {
              final date = _parseDate(d['registered_at'] ?? d['created_at']);
              if (_selectedYear != null) {
                if (date == null || date.year.toString() != _selectedYear)
                  return false;
              }
              if (_selectedMonth != null) {
                if (date == null || date.month != _selectedMonth) return false;
              }
              return true;
            }).toList();

        // TODA counts
        final Map<String, int> todaCounts = {};
        for (final d in filtered) {
          final t = (d['toda_group'] ?? 'Unknown').toString().trim();
          final key = t.isEmpty ? 'Unknown' : t;
          todaCounts[key] = (todaCounts[key] ?? 0) + 1;
        }
        final todaSorted =
            todaCounts.entries.toList()
              ..sort((a, b) => b.value.compareTo(a.value));

        // Monthly vehicle reg counts for graph
        final Map<int, int> monthVehicleCounts = {};
        for (final d in allData) {
          final date = _parseDate(d['registered_at'] ?? d['created_at']);
          if (date == null) continue;
          if (_selectedYear != null && date.year.toString() != _selectedYear)
            continue;
          monthVehicleCounts[date.month] =
              (monthVehicleCounts[date.month] ?? 0) + 1;
        }

        final graphEntries = List.generate(
          12,
          (i) => _MEntry(
            label: _monthShort[i],
            vehicles: monthVehicleCounts[i + 1] ?? 0,
          ),
        );

        return Column(
          children: [
            _YearFilterBar(
              years: years,
              selected: _selectedYear,
              onSelect:
                  (y) => setState(() {
                    _selectedYear = y;
                    _selectedMonth = null;
                  }),
            ),
            if (_selectedYear != null)
              _MonthFilterBar(
                selected: _selectedMonth,
                onSelect: (m) => setState(() => _selectedMonth = m),
              ),

            _SummaryStrip(
              items: [
                _SI(
                  Icons.directions_car,
                  '${filtered.length}',
                  'Vehicles',
                  _navy,
                ),
                _SI(
                  Icons.groups,
                  '${todaCounts.length}',
                  'TODA Groups',
                  _green,
                ),
                _SI(
                  Icons.calendar_today,
                  _selectedYear ?? 'All',
                  'Year',
                  _gold,
                ),
              ],
            ),

            _CompactSubTabBar(
              controller: _viewTabs,
              labels: const ['Details', 'Graph'],
            ),

            Expanded(
              child: TabBarView(
                controller: _viewTabs,
                children: [
                  // Details
                  filtered.isEmpty
                      ? _emptyState('No vehicles for selected filter.')
                      : ListView(
                        padding: const EdgeInsets.all(12),
                        children: [
                          _VehicleDetailCard(
                            filtered: filtered,
                            todaSorted: todaSorted,
                            totalAll: allData.length,
                          ),
                        ],
                      ),

                  // Graph
                  SingleChildScrollView(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        _VehicleMonthGraph(
                          entries: graphEntries,
                          year: _selectedYear ?? 'All',
                        ),
                        const SizedBox(height: 12),
                        _TodaBarChart(
                          todaSorted: todaSorted,
                          total: filtered.length,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  VIOLATION GRAPH — violations bar + accident overlay dots
// ─────────────────────────────────────────────────────────────────────────────
class _VioGraph extends StatelessWidget {
  final List<_VEntry> entries;
  final String year;
  const _VioGraph({required this.entries, required this.year});

  @override
  Widget build(BuildContext context) {
    final maxV =
        entries.isEmpty
            ? 1
            : entries.map((e) => e.violations).reduce((a, b) => a > b ? a : b);
    final safeMax = maxV == 0 ? 1 : maxV;
    final total = entries.fold(0, (s, e) => s + e.violations);
    final totalAcc = entries.fold(0, (s, e) => s + e.accidents);
    final avg = entries.isEmpty ? 0 : (total / entries.length).round();

    return _GraphCard(
      title: 'Monthly Violations — $year',
      subtitle:
          'Blue = violations  •  ⚠ Red = accidents  •  dashed = avg ($avg/mo)',
      statsRow: Row(
        children: [
          _miniStat('Total', '$total', _navy),
          const SizedBox(width: 6),
          _miniStat('Avg / mo', '$avg', _green),
          const SizedBox(width: 6),
          _miniStat('⚠ Accidents', '$totalAcc', _red),
          const SizedBox(width: 6),
          _miniStat(
            'Peak',
            entries.isEmpty
                ? '—'
                : entries
                    .reduce((a, b) => a.violations >= b.violations ? a : b)
                    .label,
            _gold,
          ),
        ],
      ),
      graph: _BarChart(
        bars:
            entries.map((e) {
              return _BarData(
                label: e.label,
                value: e.violations,
                fraction: e.violations / safeMax,
                color: _navy.withOpacity(0.8),
                topLabel: e.violations > 0 ? '${e.violations}' : '',
                badgeCount: e.accidents,
                badgeColor: _red,
                avgFrac: avg / safeMax,
              );
            }).toList(),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  VIOLATION TYPE BREAKDOWN
// ─────────────────────────────────────────────────────────────────────────────
class _TypeBreakdownChart extends StatelessWidget {
  final Map<String, int> typeCounts;
  const _TypeBreakdownChart({required this.typeCounts});

  @override
  Widget build(BuildContext context) {
    if (typeCounts.isEmpty) return const SizedBox.shrink();
    final sorted =
        typeCounts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final maxVal = sorted.first.value;
    final total = sorted.fold(0, (s, e) => s + e.value);

    return _HorizBarCard(
      title: 'Violations by Type',
      icon: Icons.analytics_outlined,
      entries: sorted,
      maxVal: maxVal,
      total: total,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  VEHICLE DETAIL CARD  (no accidents section)
// ─────────────────────────────────────────────────────────────────────────────
class _VehicleDetailCard extends StatelessWidget {
  final List<Map<String, dynamic>> filtered;
  final List<MapEntry<String, int>> todaSorted;
  final int totalAll;

  const _VehicleDetailCard({
    required this.filtered,
    required this.todaSorted,
    required this.totalAll,
  });

  @override
  Widget build(BuildContext context) {
    final maxToda = todaSorted.isEmpty ? 1 : todaSorted.first.value;
    final total = filtered.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Overview card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _navy,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              _overviewStat('$total', 'Registered\n(filtered)', _gold),
              _divider(),
              _overviewStat('$totalAll', 'Total All\nTime', Colors.white70),
              _divider(),
              _overviewStat(
                '${todaSorted.length}',
                'TODA\nGroups',
                Colors.teal.shade300,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // TODA breakdown
        _HorizBarCard(
          title: 'Registered Vehicles per TODA',
          icon: Icons.groups,
          entries: todaSorted,
          maxVal: maxToda,
          total: total,
        ),
      ],
    );
  }

  Widget _overviewStat(String val, String label, Color color) => Expanded(
    child: Column(
      children: [
        Text(
          val,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 10, color: Colors.white60),
        ),
      ],
    ),
  );

  Widget _divider() => Container(
    width: 1,
    height: 40,
    color: Colors.white24,
    margin: const EdgeInsets.symmetric(horizontal: 4),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
//  VEHICLE MONTHLY GRAPH  (vehicles only, no accidents)
// ─────────────────────────────────────────────────────────────────────────────
class _VehicleMonthGraph extends StatelessWidget {
  final List<_MEntry> entries;
  final String year;
  const _VehicleMonthGraph({required this.entries, required this.year});

  @override
  Widget build(BuildContext context) {
    final maxV =
        entries.isEmpty
            ? 1
            : entries.map((e) => e.vehicles).reduce((a, b) => a > b ? a : b);
    final safeMax = maxV == 0 ? 1 : maxV;
    final total = entries.fold(0, (s, e) => s + e.vehicles);
    final avg = entries.isEmpty ? 0 : (total / entries.length).round();

    return _GraphCard(
      title: 'Registrations — $year',
      subtitle: 'Green = registered vehicles  •  dashed = avg ($avg/mo)',
      statsRow: Row(
        children: [
          _miniStat('Total', '$total', _navy),
          const SizedBox(width: 6),
          _miniStat('Avg / mo', '$avg', _green),
          const SizedBox(width: 6),
          _miniStat(
            'Peak',
            entries.isEmpty
                ? '—'
                : entries
                    .reduce((a, b) => a.vehicles >= b.vehicles ? a : b)
                    .label,
            _gold,
          ),
        ],
      ),
      graph: _BarChart(
        bars:
            entries.map((e) {
              return _BarData(
                label: e.label,
                value: e.vehicles,
                fraction: e.vehicles / safeMax,
                color: _green.withOpacity(0.85),
                topLabel: e.vehicles > 0 ? '${e.vehicles}' : '',
                avgFrac: avg / safeMax,
              );
            }).toList(),
      ),
    );
  }
}

class _TodaBarChart extends StatelessWidget {
  final List<MapEntry<String, int>> todaSorted;
  final int total;
  const _TodaBarChart({required this.todaSorted, required this.total});

  @override
  Widget build(BuildContext context) {
    if (todaSorted.isEmpty) return const SizedBox.shrink();
    return _HorizBarCard(
      title: 'Vehicles per TODA Group',
      icon: Icons.groups,
      entries: todaSorted,
      maxVal: todaSorted.first.value,
      total: total,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  REUSABLE GRAPH CARD SHELL
// ─────────────────────────────────────────────────────────────────────────────
class _GraphCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget graph;
  final Widget statsRow;

  const _GraphCard({
    required this.title,
    required this.subtitle,
    required this.graph,
    required this.statsRow,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 14,
              color: _navy,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
          ),
          const SizedBox(height: 14),
          graph,
          const SizedBox(height: 12),
          statsRow,
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  BAR DATA MODEL
// ─────────────────────────────────────────────────────────────────────────────
class _BarData {
  final String label;
  final int value;
  final double fraction; // 0.0–1.0
  final Color color;
  final String topLabel;
  final int badgeCount; // accident dots on top
  final Color badgeColor;
  final double avgFrac; // where to draw avg dashed line

  const _BarData({
    required this.label,
    required this.value,
    required this.fraction,
    required this.color,
    required this.topLabel,
    this.badgeCount = 0,
    this.badgeColor = _red,
    this.avgFrac = 0,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
//  VERTICAL BAR CHART — improved legibility
// ─────────────────────────────────────────────────────────────────────────────
class _BarChart extends StatelessWidget {
  final List<_BarData> bars;
  const _BarChart({required this.bars});

  static const double _maxBarH = 150.0;

  @override
  Widget build(BuildContext context) {
    if (bars.isEmpty) return const SizedBox.shrink();

    // Y-axis max label
    final maxVal = bars.map((b) => b.value).fold(0, (a, b) => a > b ? a : b);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Y-axis labels ───────────────────────────────────────────────
        SizedBox(
          width: 28,
          height: _maxBarH + 36,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$maxVal',
                style: TextStyle(fontSize: 9, color: Colors.grey.shade500),
              ),
              Text(
                '${(maxVal * 0.75).round()}',
                style: TextStyle(fontSize: 9, color: Colors.grey.shade400),
              ),
              Text(
                '${(maxVal * 0.5).round()}',
                style: TextStyle(fontSize: 9, color: Colors.grey.shade400),
              ),
              Text(
                '${(maxVal * 0.25).round()}',
                style: TextStyle(fontSize: 9, color: Colors.grey.shade400),
              ),
              Text(
                '0',
                style: TextStyle(fontSize: 9, color: Colors.grey.shade400),
              ),
              const SizedBox(height: 18), // space for month label
            ],
          ),
        ),
        const SizedBox(width: 4),

        // ── Bars ─────────────────────────────────────────────────────────
        Expanded(
          child: SizedBox(
            height: _maxBarH + 36,
            child: Stack(
              children: [
                // Grid lines
                Positioned.fill(
                  child: IgnorePointer(
                    child: Column(
                      children: List.generate(5, (i) {
                        return Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              border: Border(
                                top: BorderSide(
                                  color: Colors.grey.shade200,
                                  width: 0.8,
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                ),

                // Avg dashed overlay
                if (bars.first.avgFrac > 0)
                  Positioned(
                    bottom:
                        18 + (bars.first.avgFrac * _maxBarH).clamp(0, _maxBarH),
                    left: 0,
                    right: 0,
                    child: CustomPaint(painter: _DashedLinePainter()),
                  ),

                // Bars row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children:
                      bars.map((bar) {
                        final barH = (bar.fraction * _maxBarH).clamp(
                          bar.value > 0 ? 4.0 : 0.0,
                          _maxBarH,
                        );

                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                // Accident badge above bar
                                if (bar.badgeCount > 0)
                                  Container(
                                    margin: const EdgeInsets.only(bottom: 2),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 3,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: bar.badgeColor.withOpacity(0.15),
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(
                                        color: bar.badgeColor.withOpacity(0.5),
                                        width: 0.8,
                                      ),
                                    ),
                                    child: Text(
                                      '⚠${bar.badgeCount}',
                                      style: TextStyle(
                                        fontSize: 8,
                                        fontWeight: FontWeight.bold,
                                        color: bar.badgeColor,
                                      ),
                                    ),
                                  )
                                else
                                  const SizedBox(height: 16),

                                // Count label
                                if (bar.topLabel.isNotEmpty)
                                  Text(
                                    bar.topLabel,
                                    style: TextStyle(
                                      fontSize: 8,
                                      fontWeight: FontWeight.bold,
                                      color: bar.color,
                                    ),
                                  )
                                else
                                  const SizedBox(height: 10),

                                const SizedBox(height: 1),

                                // Bar body
                                Container(
                                  height: barH,
                                  decoration: BoxDecoration(
                                    color:
                                        bar.value == 0
                                            ? Colors.grey.shade200
                                            : bar.color,
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(4),
                                    ),
                                  ),
                                ),

                                // Month label
                                const SizedBox(height: 3),
                                Text(
                                  bar.label,
                                  style: TextStyle(
                                    fontSize: 9,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// Dashed average line painter
class _DashedLinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint =
        Paint()
          ..color = _red.withOpacity(0.7)
          ..strokeWidth = 1.5
          ..style = PaintingStyle.stroke;
    const dashW = 6.0;
    const gapW = 4.0;
    double x = 0;
    while (x < size.width) {
      canvas.drawLine(Offset(x, 0), Offset(x + dashW, 0), paint);
      x += dashW + gapW;
    }
  }

  @override
  bool shouldRepaint(_) => false;
}

// ─────────────────────────────────────────────────────────────────────────────
//  HORIZONTAL BAR CARD (violation types, TODA)
// ─────────────────────────────────────────────────────────────────────────────
class _HorizBarCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<MapEntry<String, int>> entries;
  final int maxVal;
  final int total;

  const _HorizBarCard({
    required this.title,
    required this.icon,
    required this.entries,
    required this.maxVal,
    required this.total,
  });

  static const _rankColors = [_gold, Color(0xFF9E9E9E), Color(0xFFCD7F32)];

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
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
          Row(
            children: [
              Icon(icon, color: _navy, size: 16),
              const SizedBox(width: 6),
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: _navy,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...entries.asMap().entries.map((e) {
            final i = e.key;
            final entry = e.value;
            final frac = maxVal > 0 ? entry.value / maxVal : 0.0;
            final pct =
                total > 0
                    ? (entry.value / total * 100).toStringAsFixed(1)
                    : '0';
            final color = i < 3 ? _rankColors[i] : _green.withOpacity(0.7);

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${i + 1}',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          entry.key,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '${entry.value}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: color,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '($pct%)',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey.shade500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: frac,
                      minHeight: 7,
                      backgroundColor: Colors.grey.shade200,
                      valueColor: AlwaysStoppedAnimation<Color>(color),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  MONTH CARD  (violations tab detail)
// ─────────────────────────────────────────────────────────────────────────────
class _MonthCard extends StatefulWidget {
  final String monthName;
  final int totalViolations;
  final int accidentCount;
  final List<MapEntry<String, int>> sortedEntries;
  final int index;

  const _MonthCard({
    required this.monthName,
    required this.totalViolations,
    required this.accidentCount,
    required this.sortedEntries,
    required this.index,
  });

  @override
  State<_MonthCard> createState() => _MonthCardState();
}

class _MonthCardState extends State<_MonthCard> {
  bool _expanded = false;

  static const _accentColors = [
    Color(0xFF1B6B3A),
    Color(0xFF0F1E3C),
    Color(0xFF7B3F00),
    Color(0xFF4A235A),
    Color(0xFF1A5276),
    Color(0xFF6E2C00),
  ];

  @override
  Widget build(BuildContext context) {
    final accent = _accentColors[widget.index % _accentColors.length];
    final maxCount =
        widget.sortedEntries.isNotEmpty ? widget.sortedEntries.first.value : 1;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          // Header
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(14),
              topRight: const Radius.circular(14),
              bottomLeft: Radius.circular(_expanded ? 0 : 14),
              bottomRight: Radius.circular(_expanded ? 0 : 14),
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(14),
                  topRight: const Radius.circular(14),
                  bottomLeft: Radius.circular(_expanded ? 0 : 14),
                  bottomRight: Radius.circular(_expanded ? 0 : 14),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.monthName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            _badge('${widget.totalViolations} violations'),
                            if (widget.accidentCount > 0) ...[
                              const SizedBox(width: 6),
                              _badge(
                                '⚠ ${widget.accidentCount} accident'
                                '${widget.accidentCount != 1 ? 's' : ''}',
                                color: _red.withOpacity(0.85),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    color: Colors.white70,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),

          // Expanded detail
          if (_expanded)
            Padding(
              padding: const EdgeInsets.all(14),
              child:
                  widget.sortedEntries.isEmpty
                      ? const Center(
                        child: Text(
                          'No violation types recorded.',
                          style: TextStyle(color: Colors.grey),
                        ),
                      )
                      : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Breakdown by Type',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                              color: accent,
                            ),
                          ),
                          const SizedBox(height: 10),
                          ...widget.sortedEntries.asMap().entries.map((e) {
                            final rank = e.key + 1;
                            final entry = e.value;
                            final pct = entry.value / maxCount;
                            final rankColors = [
                              _gold,
                              Colors.grey.shade400,
                              const Color(0xFFCD7F32),
                            ];
                            final badgeColor =
                                rank <= 3
                                    ? rankColors[rank - 1]
                                    : Colors.grey.shade200;

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 22,
                                        height: 22,
                                        decoration: BoxDecoration(
                                          color: badgeColor,
                                          borderRadius: BorderRadius.circular(
                                            5,
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          '$rank',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color:
                                                rank <= 3
                                                    ? Colors.white
                                                    : Colors.black54,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          entry.key,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w500,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: accent.withOpacity(0.1),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          border: Border.all(
                                            color: accent.withOpacity(0.3),
                                          ),
                                        ),
                                        child: Text(
                                          '${entry.value}',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                            color: accent,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: pct,
                                      minHeight: 6,
                                      backgroundColor: Colors.grey.shade200,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        accent.withOpacity(0.7),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                          // Most common
                          if (widget.sortedEntries.isNotEmpty) ...[
                            const Divider(height: 16),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: _gold.withOpacity(0.08),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: _gold.withOpacity(0.3),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.emoji_events,
                                    color: _gold,
                                    size: 16,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Most common: ${widget.sortedEntries.first.key}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${widget.sortedEntries.first.value}x',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: _gold,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
            ),
        ],
      ),
    );
  }

  Widget _badge(String text, {Color? color}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: (color ?? Colors.white).withOpacity(0.2),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      text,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 11,
        fontWeight: FontWeight.w500,
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
//  SHARED WIDGETS
// ─────────────────────────────────────────────────────────────────────────────

class _CompactSubTabBar extends StatelessWidget {
  final TabController controller;
  final List<String> labels;
  const _CompactSubTabBar({required this.controller, required this.labels});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      height: 36,
      child: TabBar(
        controller: controller,
        labelColor: _navy,
        unselectedLabelColor: Colors.grey,
        indicatorColor: _navy,
        indicatorWeight: 2,
        labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
        unselectedLabelStyle: const TextStyle(fontSize: 12),
        tabs: labels.map((l) => Tab(text: l)).toList(),
      ),
    );
  }
}

class _YearFilterBar extends StatelessWidget {
  final List<String> years;
  final String? selected;
  final void Function(String?) onSelect;
  const _YearFilterBar({
    required this.years,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      child: Row(
        children: [
          const Icon(Icons.calendar_today, color: _navy, size: 14),
          const SizedBox(width: 6),
          const Text(
            'Year:',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: _navy,
              fontSize: 12,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _chip('All', selected == null, () => onSelect(null)),
                  ...years.map(
                    (y) => Padding(
                      padding: const EdgeInsets.only(left: 5),
                      child: _chip(y, selected == y, () => onSelect(y)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, bool sel, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: sel ? _navy : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: sel ? _navy : Colors.grey.shade300),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: sel ? Colors.white : Colors.black87,
          fontWeight: sel ? FontWeight.bold : FontWeight.normal,
          fontSize: 12,
        ),
      ),
    ),
  );
}

class _MonthFilterBar extends StatelessWidget {
  final int? selected;
  final void Function(int?) onSelect;
  static const _short = [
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
  const _MonthFilterBar({required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 7),
      child: Row(
        children: [
          const Icon(Icons.calendar_view_month, color: _navy, size: 14),
          const SizedBox(width: 6),
          const Text(
            'Month:',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: _navy,
              fontSize: 12,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _chip('All', selected == null, () => onSelect(null)),
                  ...List.generate(
                    12,
                    (i) => Padding(
                      padding: const EdgeInsets.only(left: 5),
                      child: _chip(
                        _short[i],
                        selected == i + 1,
                        () => onSelect(i + 1),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, bool sel, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: sel ? _green : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: sel ? _green : Colors.grey.shade300),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: sel ? Colors.white : Colors.black87,
          fontWeight: sel ? FontWeight.bold : FontWeight.normal,
          fontSize: 11,
        ),
      ),
    ),
  );
}

// Stat item model
class _SI {
  final IconData icon;
  final String value;
  final String label;
  final Color color;
  const _SI(this.icon, this.value, this.label, this.color);
}

class _SummaryStrip extends StatelessWidget {
  final List<_SI> items;
  const _SummaryStrip({required this.items});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 7, 12, 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: _navy,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children:
            items.expand((item) sync* {
              yield Expanded(
                child: Column(
                  children: [
                    Icon(item.icon, color: item.color, size: 14),
                    const SizedBox(height: 2),
                    Text(
                      item.value,
                      style: TextStyle(
                        color: item.color,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      item.label,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 9.5,
                      ),
                    ),
                  ],
                ),
              );
              if (item != items.last)
                yield Container(
                  width: 1,
                  height: 30,
                  color: Colors.white24,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                );
            }).toList(),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  DATA MODELS
// ─────────────────────────────────────────────────────────────────────────────
class _VEntry {
  final String label;
  final int violations;
  final int accidents;
  const _VEntry(this.label, this.violations, this.accidents);
}

class _MEntry {
  final String label;
  final int vehicles;
  const _MEntry({required this.label, required this.vehicles});
}

// ─────────────────────────────────────────────────────────────────────────────
//  EMPTY STATE
// ─────────────────────────────────────────────────────────────────────────────
Widget _emptyState(String msg) => Center(
  child: Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Icon(Icons.bar_chart_outlined, size: 56, color: Colors.grey.shade400),
      const SizedBox(height: 10),
      Text(msg, style: TextStyle(fontSize: 14, color: Colors.grey.shade500)),
    ],
  ),
);

Widget _miniStat(String label, String value, Color color) => Expanded(
  child: Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
    decoration: BoxDecoration(
      color: color.withOpacity(0.07),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: color.withOpacity(0.2)),
    ),
    child: Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13,
            color: color,
          ),
        ),
        Text(label, style: const TextStyle(fontSize: 9.5, color: _navy)),
      ],
    ),
  ),
);
