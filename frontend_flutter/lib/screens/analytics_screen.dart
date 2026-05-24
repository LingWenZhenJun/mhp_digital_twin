import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:fl_chart/fl_chart.dart';
import 'dart:async';
import 'dart:html' as html;

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  Map<String, dynamic>? analyticsData;
  bool isLoading = true;
  Timer? _refreshTimer;

  DateTime? startDateTime;
  DateTime? endDateTime;

  @override
  void initState() {
    super.initState();
    fetchDeepAnalytics();
    _refreshTimer = Timer.periodic(const Duration(seconds: 3), (timer) {
      if (mounted) fetchDeepAnalytics();
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  String _formatDateTimeForApi(DateTime dt) {
    return "${dt.year}-${dt.month.toString().padLeft(2,'0')}-${dt.day.toString().padLeft(2,'0')} ${dt.hour.toString().padLeft(2,'0')}:${dt.minute.toString().padLeft(2,'0')}:00";
  }

  Future<void> fetchDeepAnalytics() async {
    try {
      String url = 'http://localhost:8000/analytics/dashboard';
      if (startDateTime != null && endDateTime != null) {
        url += '?start_time=${_formatDateTimeForApi(startDateTime!)}&end_time=${_formatDateTimeForApi(endDateTime!)}';
      }

      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        setState(() {
          analyticsData = json.decode(utf8.decode(response.bodyBytes));
          isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> _selectDateTimeRange() async {
    final DateTime? pickedStartDate = await showDatePicker(context: context, initialDate: DateTime.now(), firstDate: DateTime(2024), lastDate: DateTime.now());
    if (pickedStartDate == null) return;

    final TimeOfDay? pickedStartTime = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 0, minute: 0));
    if (pickedStartTime == null) return;

    final DateTime? pickedEndDate = await showDatePicker(context: context, initialDate: pickedStartDate, firstDate: pickedStartDate, lastDate: DateTime.now());
    if (pickedEndDate == null) return;

    final TimeOfDay? pickedEndTime = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 23, minute: 59));
    if (pickedEndTime == null) return;

    setState(() {
      startDateTime = DateTime(pickedStartDate.year, pickedStartDate.month, pickedStartDate.day, pickedStartTime.hour, pickedStartTime.minute);
      endDateTime = DateTime(pickedEndDate.year, pickedEndDate.month, pickedEndDate.day, pickedEndTime.hour, pickedEndTime.minute);
      isLoading = true;
    });
    fetchDeepAnalytics();
  }

  void _downloadExcel() {
    String url = 'http://localhost:8000/analytics/export';
    if (startDateTime != null && endDateTime != null) {
      url += '?start_time=${_formatDateTimeForApi(startDateTime!)}&end_time=${_formatDateTimeForApi(endDateTime!)}';
    }
    html.window.open(url, "_blank");
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) return const Center(child: CircularProgressIndicator());
    if (analyticsData == null || !analyticsData!.containsKey('financials')) return const Center(child: Text("Дані завантажуються..."));

    final fin = analyticsData!['financials'];
    final logs = analyticsData!['logs'] as List<dynamic>? ?? [];
    final timeline = analyticsData!['timeline'] as List<dynamic>? ?? [];
    final statuses = analyticsData!['facility_status'] as Map<String, dynamic>? ?? {};

    double getVal(dynamic val) => (val ?? 0).toDouble();

    int op = statuses['OPERATIONAL'] ?? 0;
    int br = statuses['BROKEN'] ?? 0;
    int ar = statuses['AIR_RAID_STOP'] ?? 0;
    List<PieChartSectionData> pieSections = [];
    if (op + br + ar > 0) {
      if (op > 0) pieSections.add(PieChartSectionData(color: Colors.green, value: op.toDouble(), title: '$op', radius: 40, titleStyle: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)));
      if (br > 0) pieSections.add(PieChartSectionData(color: Colors.red, value: br.toDouble(), title: '$br', radius: 45, titleStyle: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)));
      if (ar > 0) pieSections.add(PieChartSectionData(color: Colors.orange, value: ar.toDouble(), title: '$ar', radius: 40, titleStyle: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)));
    } else {
      pieSections.add(PieChartSectionData(color: Colors.grey.shade300, value: 1, title: '0'));
    }

    return Scaffold(
      backgroundColor: Colors.blueGrey.shade50,
      body: RefreshIndicator(
        onRefresh: fetchDeepAnalytics,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Аналітичний центр: Фінанси та Ефективність', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Colors.blueGrey)),
                Row(
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.access_time),
                      label: Text(startDateTime == null ? "Фільтр Дата+Час" : "${startDateTime!.day}.${startDateTime!.month} ${startDateTime!.hour}:${startDateTime!.minute.toString().padLeft(2,'0')} - ${endDateTime!.hour}:${endDateTime!.minute.toString().padLeft(2,'0')}"),
                      onPressed: _selectDateTimeRange,
                    ),
                    if (startDateTime != null) ...[
                      const SizedBox(width: 8),
                      IconButton(icon: const Icon(Icons.clear, color: Colors.red), onPressed: () {
                        setState(() { startDateTime = null; endDateTime = null; });
                        fetchDeepAnalytics();
                      })
                    ],
                    const SizedBox(width: 16),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.download, color: Colors.white),
                      label: const Text("Експорт в Excel", style: TextStyle(color: Colors.white)),
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                      onPressed: _downloadExcel,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 20),

            // РОЗШИРЕНА ЗВЕДЕНА ПАНЕЛЬ
            Row(
              children: [
                _buildMetricCard('Чистий Прибуток', '${getVal(fin['net_profit_uah']).toStringAsFixed(0)} ₴', Icons.account_balance_wallet, Colors.green),
                const SizedBox(width: 12),
                _buildMetricCard('Виручка (Брутто)', '${getVal(fin['total_revenue_uah']).toStringAsFixed(0)} ₴', Icons.point_of_sale, Colors.blue),
                const SizedBox(width: 12),
                _buildMetricCard('Прямі Збитки', '${getVal(fin['total_losses_uah']).toStringAsFixed(0)} ₴', Icons.delete_forever, Colors.red),
                const SizedBox(width: 12),
                _buildMetricCard('Втрачена Маржа', '${getVal(fin['lost_opportunity_uah']).toStringAsFixed(0)} ₴', Icons.warning_amber_rounded, Colors.orange),
              ],
            ),
            const SizedBox(height: 32),

            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Фінансова динаміка', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 12),
                      Container(
                        height: 300,
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10)]),
                        child: timeline.isEmpty
                            ? const Center(child: Text("Недостатньо даних"))
                            : LineChart(
                          LineChartData(
                            gridData: FlGridData(show: true, drawVerticalLine: false),
                            titlesData: FlTitlesData(
                              rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                            ),
                            borderData: FlBorderData(show: false),
                            lineBarsData: [
                              LineChartBarData(
                                spots: timeline.asMap().entries.map((e) => FlSpot(e.key.toDouble(), getVal(e.value['revenue']))).toList(),
                                isCurved: true, preventCurveOverShooting: true, color: Colors.green, barWidth: 3, dotData: FlDotData(show: false),
                              ),
                              LineChartBarData(
                                spots: timeline.asMap().entries.map((e) => FlSpot(e.key.toDouble(), getVal(e.value['losses']))).toList(),
                                isCurved: true, preventCurveOverShooting: true, color: Colors.red, barWidth: 3, dotData: FlDotData(show: false),
                              ),
                              LineChartBarData(
                                spots: timeline.asMap().entries.map((e) => FlSpot(e.key.toDouble(), getVal(e.value['lostOpportunity']))).toList(),
                                isCurved: true, preventCurveOverShooting: true, color: Colors.orange, barWidth: 3, dotData: FlDotData(show: false),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _buildLegendItem(Colors.green, "Виручка"),
                            const SizedBox(width: 16),
                            _buildLegendItem(Colors.red, "Збитки"),
                            const SizedBox(width: 16),
                            _buildLegendItem(Colors.orange, "Втрачена вигода"),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                  flex: 1,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Стан обладнання', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 12),
                      Container(
                        height: 300,
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10)]),
                        child: Column(
                          children: [
                            Expanded(child: PieChart(PieChartData(sectionsSpace: 2, centerSpaceRadius: 40, sections: pieSections))),
                            const SizedBox(height: 16),
                            _buildLegendItem(Colors.green, "Працює ($op)"),
                            _buildLegendItem(Colors.red, "Аварія ($br)"),
                            _buildLegendItem(Colors.orange, "Тривога ($ar)"),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 32),
            const Text('Журнал автоматики (Останні події)', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            logs.isEmpty
                ? const Card(child: Padding(padding: EdgeInsets.all(24), child: Text("Втручання не потрібні. Система стабільна.", textAlign: TextAlign.center)))
                : ListView.builder(
              shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), itemCount: logs.length,
              itemBuilder: (context, index) {
                final log = logs[index];
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: const Icon(Icons.memory, color: Colors.blueGrey, size: 32),
                    title: Text(log['actionTaken'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Тригер: ${log['eventTrigger']}'),
                    trailing: Text(log['decisionTime'] ?? '', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegendItem(Color color, String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4.0),
      child: Row(
        children: [
          Container(width: 12, height: 12, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blueGrey, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _buildMetricCard(String title, String value, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(12),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 4))],
          border: Border(left: BorderSide(color: color, width: 6)),
        ),
        child: Row(
          children: [
            CircleAvatar(backgroundColor: color.withOpacity(0.1), radius: 22, child: Icon(icon, color: color, size: 24)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 12, color: Colors.black54, fontWeight: FontWeight.w500), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            )
          ],
        ),
      ),
    );
  }
}