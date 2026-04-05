import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../utils/export_analytics_pdf.dart';

// ═══════════════════════════════════════════════════════════════
//  BAR CHART WIDGET
// ═══════════════════════════════════════════════════════════════
class _BarChart extends StatelessWidget {
  final List<MapEntry<String, int>> data;
  final List<MapEntry<String, int>> accidents;
  final Color barColor;
  final Color accentColor;

  const _BarChart({
    required this.data,
    required this.accidents,
    required this.barColor,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) {
      return SizedBox(
        height: 180,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.bar_chart, size: 40, color: Colors.grey.shade300),
              const SizedBox(height: 8),
              Text(
                'No data available',
                style: TextStyle(color: Colors.grey.shade400),
              ),
            ],
          ),
        ),
      );
    }

    final maxVal = math.max(1, data.map((e) => e.value).reduce(math.max));
    final accMap = {for (var e in accidents) e.key: e.value};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Legend
        Row(
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [barColor, accentColor]),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 5),
            Text(
              'Violations',
              style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
            ),
            const SizedBox(width: 14),
            const Icon(
              Icons.warning_amber_rounded,
              color: Colors.red,
              size: 13,
            ),
            const SizedBox(width: 3),
            Text(
              'Accidents',
              style: TextStyle(fontSize: 10, color: Colors.red.shade600),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 210,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children:
                data.map((entry) {
                  final ratio = entry.value / maxVal;
                  final barH = (130 * ratio).clamp(4.0, 130.0);
                  final accCount = accMap[entry.key] ?? 0;

                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          // Accident indicator — red triangle + count
                          if (accCount > 0)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.warning_amber_rounded,
                                  color: Colors.red,
                                  size: 12,
                                ),
                                const SizedBox(width: 1),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    '$accCount',
                                    style: const TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.red,
                                    ),
                                  ),
                                ),
                              ],
                            )
                          else
                            const SizedBox(height: 14),

                          const SizedBox(height: 2),

                          // Violation count on top of bar
                          if (entry.value > 0)
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '${entry.value}',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                  color: barColor,
                                ),
                              ),
                            )
                          else
                            const SizedBox(height: 11),

                          const SizedBox(height: 2),

                          // Bar
                          Container(
                            height: barH,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                                colors: [barColor, accentColor],
                              ),
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                          const SizedBox(height: 4),

                          // X-axis label
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              entry.key,
                              style: TextStyle(
                                fontSize: 8,
                                color: Colors.grey.shade600,
                                fontWeight: FontWeight.w500,
                              ),
                              textAlign: TextAlign.center,
                              maxLines: 2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════
//  ANALYTICS SCREEN
// ═══════════════════════════════════════════════════════════════
class TMUTFAnalytics extends StatefulWidget {
  const TMUTFAnalytics({super.key});

  @override
  State<TMUTFAnalytics> createState() => _TMUTFAnalyticsState();
}

class _TMUTFAnalyticsState extends State<TMUTFAnalytics>
    with SingleTickerProviderStateMixin {
  static const List<String> _monthNames = [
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
  static const List<String> _monthNamesFull = [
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

  // Charts tab — year only (no month filter)
  int? selectedYear;

  // Details tab
  int? _detailYear;
  int? _detailMonth;

  // Charts data
  Map<int, int> yearlyTotals = {}; // year  → violations
  Map<int, int> yearlyAccidents = {}; // year  → accidents
  Map<int, int> monthlyTotals =
      {}; // month → violations (filtered by selectedYear)
  Map<int, int> monthlyAccidents =
      {}; // month → accidents  (filtered by selectedYear)
  Map<String, Map<String, int>> monthlyData = {};
  Set<int> availableYears = {};
  int _chartTotalAccidents = 0;

  // Details data
  Map<int, Map<String, int>> _detailByMonth = {};
  Map<int, int> _detailMonthTotals = {};
  Map<int, int> _detailMonthAccidents = {};

  late TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  void processData(List<QueryDocumentSnapshot> docs) {
    yearlyTotals.clear();
    yearlyAccidents.clear();
    monthlyTotals.clear();
    monthlyAccidents.clear();
    monthlyData.clear();
    availableYears.clear();
    _detailByMonth.clear();
    _detailMonthTotals.clear();
    _detailMonthAccidents.clear();
    _chartTotalAccidents = 0;

    for (var doc in docs) {
      final data = doc.data() as Map<String, dynamic>;
      final ts = data['violationDate'] as Timestamp?;
      if (ts == null) continue;

      final date = ts.toDate();
      final year = date.year;
      final month = date.month;
      final violations = (data['violations'] as List<dynamic>?) ?? [];
      final accident = data['accidentOccurred'] == true;

      availableYears.add(year);

      // ── Yearly (always, unfiltered) ──
      yearlyTotals[year] = (yearlyTotals[year] ?? 0) + violations.length;
      if (accident) yearlyAccidents[year] = (yearlyAccidents[year] ?? 0) + 1;

      // ── Charts monthly (filter by selectedYear) ──
      if (selectedYear == null || year == selectedYear) {
        monthlyTotals[month] = (monthlyTotals[month] ?? 0) + violations.length;
        if (accident) {
          monthlyAccidents[month] = (monthlyAccidents[month] ?? 0) + 1;
          _chartTotalAccidents++;
        }
        final key = DateFormat('MMMM yyyy').format(date);
        monthlyData.putIfAbsent(key, () => {});
        for (var v in violations) {
          final vs = v.toString();
          monthlyData[key]![vs] = (monthlyData[key]![vs] ?? 0) + 1;
        }
      }

      // ── Details (filter by _detailYear + _detailMonth) ──
      if (_detailYear != null && year != _detailYear) continue;
      if (_detailMonth != null && month != _detailMonth) continue;
      _detailByMonth.putIfAbsent(month, () => {});
      _detailMonthTotals[month] =
          (_detailMonthTotals[month] ?? 0) + violations.length;
      if (accident)
        _detailMonthAccidents[month] = (_detailMonthAccidents[month] ?? 0) + 1;
      for (var v in violations) {
        final vs = v.toString();
        _detailByMonth[month]![vs] = (_detailByMonth[month]![vs] ?? 0) + 1;
      }
    }
  }

  int get _grandTotal => monthlyData.values.fold(
    0,
    (s, m) => s + m.values.fold(0, (a, b) => a + b),
  );
  int get _totalThisYear =>
      yearlyTotals[selectedYear ?? DateTime.now().year] ?? 0;
  int get _detailGrandTotal =>
      _detailMonthTotals.values.fold(0, (a, b) => a + b);
  int get _detailAccTotal =>
      _detailMonthAccidents.values.fold(0, (a, b) => a + b);
  String get _periodLabel =>
      selectedYear != null ? '$selectedYear' : 'All Time';

  String get _topViolation {
    final c = <String, int>{};
    for (final m in monthlyData.values) {
      for (final e in m.entries) c[e.key] = (c[e.key] ?? 0) + e.value;
    }
    if (c.isEmpty) return '—';
    return c.entries.reduce((a, b) => a.value > b.value ? a : b).key;
  }

  // ═══════════════════════════════════════════════════════
  //  BUILD
  // ═══════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      appBar: AppBar(
        title: const Text(
          'Violation Analytics',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.green.shade700,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.picture_as_pdf, color: Colors.white),
            onPressed: () async {
              print("PDF button clicked");
              final path = await exportAnalyticsPDF(
                monthlyData: monthlyData,
                selectedYear: selectedYear,
                selectedMonth: _detailMonth,
              );
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('PDF saved to: $path'),
                  backgroundColor: Colors.green.shade700,
                ),
              );
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabCtrl,
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          labelStyle: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
          tabs: const [
            Tab(icon: Icon(Icons.bar_chart, size: 18), text: 'Charts'),
            Tab(icon: Icon(Icons.list_alt, size: 18), text: 'Details'),
          ],
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream:
            FirebaseFirestore.instance
                .collection('ordinance_violations')
                .where('createdBy', isEqualTo: user?.uid)
                .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData)
            return const Center(child: CircularProgressIndicator());
          processData(snapshot.data!.docs);
          final sortedYears =
              availableYears.toList()..sort((a, b) => b.compareTo(a));
          return TabBarView(
            controller: _tabCtrl,
            children: [
              _buildChartsTab(sortedYears),
              _buildDetailsTab(sortedYears),
            ],
          );
        },
      ),
    );
  }

  // ═══════════════════════════════════════════════════════
  //  CHARTS TAB — year filter only
  // ═══════════════════════════════════════════════════════
  Widget _buildChartsTab(List<int> sortedYears) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildYearFilter(sortedYears),
          const SizedBox(height: 16),
          _buildSummaryCards(),
          const SizedBox(height: 20),
          _buildYearlyChart(),
          const SizedBox(height: 16),
          _buildMonthlyChart(),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildYearFilter(List<int> sortedYears) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
      child: Row(
        children: [
          Icon(Icons.calendar_today, size: 18, color: Colors.green.shade700),
          const SizedBox(width: 10),
          Expanded(
            child: DropdownButtonFormField<int>(
              value: selectedYear,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Filter by Year',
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
                const DropdownMenuItem(value: null, child: Text('All Years')),
                ...sortedYears.map(
                  (y) => DropdownMenuItem(value: y, child: Text('$y')),
                ),
              ],
              onChanged: (v) => setState(() => selectedYear = v),
            ),
          ),
          if (selectedYear != null) ...[
            const SizedBox(width: 8),
            Container(
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: IconButton(
                icon: Icon(Icons.clear, color: Colors.red.shade400, size: 18),
                onPressed: () => setState(() => selectedYear = null),
                splashRadius: 18,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSummaryCards() {
    return Row(
      children: [
        _summaryCard(
          icon: Icons.gavel,
          color: Colors.green.shade700,
          bg: Colors.green.shade50,
          label: 'Total Violations',
          value: '$_grandTotal',
          sub: _periodLabel,
        ),
        const SizedBox(width: 8),
        _summaryCard(
          icon: Icons.warning_amber_rounded,
          color: Colors.red.shade600,
          bg: Colors.red.shade50,
          label: 'Accidents',
          value: '$_chartTotalAccidents',
          sub: _periodLabel,
        ),
        const SizedBox(width: 8),
        _summaryCard(
          icon: Icons.trending_up,
          color: Colors.indigo,
          bg: Colors.indigo.shade50,
          label: 'Top Violation',
          value: '',
          sub: _topViolation,
          isTopViolation: true,
        ),
      ],
    );
  }

  Widget _summaryCard({
    required IconData icon,
    required Color color,
    required Color bg,
    required String label,
    required String value,
    required String sub,
    bool isTopViolation = false,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(11),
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: color, size: 15),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 9,
                color: Colors.grey.shade500,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (!isTopViolation) ...[
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ),
              Text(
                sub,
                style: TextStyle(fontSize: 9, color: Colors.grey.shade400),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ] else
              Text(
                sub,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
      ),
    );
  }

  // ── Yearly chart ──────────────────────────────────────
  Widget _buildYearlyChart() {
    final entries =
        yearlyTotals.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
    final data =
        entries.map((e) => MapEntry(e.key.toString(), e.value)).toList();
    final accidents =
        entries
            .map((e) => MapEntry(e.key.toString(), yearlyAccidents[e.key] ?? 0))
            .toList();

    return _chartCard(
      title: 'Violations Per Year',
      subtitle: 'All years overview',
      icon: Icons.bar_chart,
      color: Colors.green.shade700,
      child: _BarChart(
        data: data,
        accidents: accidents,
        barColor: Colors.green.shade700,
        accentColor: Colors.green.shade400,
      ),
    );
  }

  // ── Monthly chart ─────────────────────────────────────
  Widget _buildMonthlyChart() {
    final data = List.generate(
      12,
      (i) => MapEntry(_monthNames[i], monthlyTotals[i + 1] ?? 0),
    );
    final accidents = List.generate(
      12,
      (i) => MapEntry(_monthNames[i], monthlyAccidents[i + 1] ?? 0),
    );

    return _chartCard(
      title: 'Violations Per Month',
      subtitle: selectedYear != null ? '$selectedYear' : 'All years combined',
      icon: Icons.stacked_bar_chart,
      color: Colors.indigo,
      child: _BarChart(
        data: data,
        accidents: accidents,
        barColor: Colors.indigo,
        accentColor: Colors.indigo.shade300,
      ),
    );
  }

  Widget _chartCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: color,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════
  //  DETAILS TAB
  // ═══════════════════════════════════════════════════════
  Widget _buildDetailsTab(List<int> sortedYears) {
    final monthsWithData = _detailByMonth.keys.toList()..sort();

    return Column(
      children: [
        // Filter row: year + month
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Container(
            padding: const EdgeInsets.all(14),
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
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _detailYear,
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
                      prefixIcon: Icon(
                        Icons.calendar_today,
                        size: 16,
                        color: Colors.green.shade700,
                      ),
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('All Years'),
                      ),
                      ...sortedYears.map(
                        (y) => DropdownMenuItem(value: y, child: Text('$y')),
                      ),
                    ],
                    onChanged:
                        (v) => setState(() {
                          _detailYear = v;
                          _detailMonth = null;
                        }),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _detailMonth,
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
                      prefixIcon: Icon(
                        Icons.date_range,
                        size: 16,
                        color: Colors.green.shade700,
                      ),
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('All Months'),
                      ),
                      ...List.generate(
                        12,
                        (i) => DropdownMenuItem(
                          value: i + 1,
                          child: Text(_monthNamesFull[i]),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() => _detailMonth = v),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: IconButton(
                    icon: Icon(
                      Icons.clear,
                      color: Colors.red.shade400,
                      size: 18,
                    ),
                    onPressed:
                        () => setState(() {
                          _detailYear = null;
                          _detailMonth = null;
                        }),
                    splashRadius: 18,
                  ),
                ),
              ],
            ),
          ),
        ),

        // Grand total + accident banner
        if (_detailGrandTotal > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Colors.green.shade700, Colors.green.shade500],
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.gavel, color: Colors.white, size: 16),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _detailMonth != null
                                ? '${_monthNamesFull[_detailMonth! - 1]}${_detailYear != null ? ' $_detailYear' : ''}'
                                : _detailYear != null
                                ? '$_detailYear'
                                : 'All Time',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '$_detailGrandTotal',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    border: Border.all(color: Colors.red.shade300),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        color: Colors.red,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '$_detailAccTotal',
                        style: TextStyle(
                          color: Colors.red.shade700,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'acc.',
                        style: TextStyle(
                          color: Colors.red.shade400,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

        // Month list
        Expanded(
          child:
              monthsWithData.isEmpty
                  ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.inbox,
                          size: 64,
                          color: Colors.grey.shade300,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No violations found.',
                          style: TextStyle(color: Colors.grey.shade500),
                        ),
                      ],
                    ),
                  )
                  : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                    itemCount: monthsWithData.length,
                    itemBuilder:
                        (_, i) => _buildDetailMonthTile(monthsWithData[i]),
                  ),
        ),
      ],
    );
  }

  Widget _buildDetailMonthTile(int month) {
    final violations = _detailByMonth[month] ?? {};
    final total = _detailMonthTotals[month] ?? 0;
    final accidents = _detailMonthAccidents[month] ?? 0;
    final sorted =
        violations.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final topCount = sorted.isNotEmpty ? sorted.first.value : 1;
    final yearLabel = _detailYear != null ? ' $_detailYear' : '';
    final monthLabel = '${_monthNamesFull[month - 1]}$yearLabel';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          childrenPadding: EdgeInsets.zero,
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Colors.green.shade700, Colors.green.shade500],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: Text(
                _monthNames[month - 1],
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                ),
              ),
            ),
          ),
          title: Text(
            monthLabel,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Row(
            children: [
              Text(
                '$total violation${total == 1 ? '' : 's'}',
                style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
              ),
              if (accidents > 0) ...[
                const SizedBox(width: 8),
                const Icon(
                  Icons.warning_amber_rounded,
                  color: Colors.red,
                  size: 12,
                ),
                const SizedBox(width: 2),
                Text(
                  '$accidents accident${accidents == 1 ? '' : 's'}',
                  style: const TextStyle(
                    color: Colors.red,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              border: Border.all(color: Colors.green.shade300),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '$total',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: Colors.green.shade700,
              ),
            ),
          ),
          children: [
            Container(
              margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Accident badge inside card
                  if (accidents > 0) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        border: Border.all(color: Colors.red.shade200),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            color: Colors.red,
                            size: 16,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '$accidents Accident${accidents == 1 ? '' : 's'} this month',
                            style: TextStyle(
                              color: Colors.red.shade700,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  Row(
                    children: [
                      Icon(Icons.gavel, size: 14, color: Colors.green.shade700),
                      const SizedBox(width: 6),
                      Text(
                        'Violations Breakdown',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          color: Colors.green.shade800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  ...sorted.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final vio = entry.value;
                    final ratio = topCount > 0 ? vio.value / topCount : 0.0;
                    final isTop = idx == 0;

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
                                  color:
                                      isTop
                                          ? Colors.green.shade700
                                          : Colors.grey.shade200,
                                  shape: BoxShape.circle,
                                ),
                                child: Center(
                                  child: Text(
                                    '${idx + 1}',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color:
                                          isTop
                                              ? Colors.white
                                              : Colors.grey.shade600,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  vio.key,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight:
                                        isTop
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                    color: Colors.grey.shade800,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      isTop
                                          ? Colors.green.shade100
                                          : Colors.grey.shade100,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${vio.value}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color:
                                        isTop
                                            ? Colors.green.shade800
                                            : Colors.grey.shade700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: ratio,
                              minHeight: 5,
                              backgroundColor: Colors.grey.shade200,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                isTop
                                    ? Colors.green.shade600
                                    : Colors.green.shade300,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),

                  const Divider(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Total Violations',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: Colors.green.shade800,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          border: Border.all(color: Colors.green.shade300),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '$total',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: Colors.green.shade800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
