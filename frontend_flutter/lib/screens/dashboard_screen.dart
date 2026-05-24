import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';

// ============================================================================
// ГЛОБАЛЬНІ ЗМІННІ (Їх можна імпортувати на Інтерактивну карту)
// ============================================================================
bool globalIsSimulationRunning = false; // Змінюйте це на екрані Карти!
double globalTimeMultiplier = 1.0;      // 1.0x - нормальна швидкість
double globalConsumerActivity = 1.0;    // 1.0 - 100% попиту

bool globalIsEngineActive = false; // Захист від дублювання двигуна

// ============================================================================
// ГЛОБАЛЬНИЙ ДВИГУН СИМУЛЯЦІЇ (Можна викликати з екрану Карти)
// ============================================================================
Future<void> startGlobalSimulationEngine() async {
  if (globalIsEngineActive) return;
  globalIsEngineActive = true;

  while (globalIsSimulationRunning) {
    final int startTime = DateTime.now().millisecondsSinceEpoch;

    // 1. Відправляємо такт у Python
    try {
      final url = Uri.parse('http://localhost:8080/api/v1/system/tick?demand_multiplier=$globalConsumerActivity');
      await http.post(url);
    } catch (e) {
      debugPrint("Помилка фонового такту: $e");
    }

    // 2. ЧУЙНИЙ ТАЙМЕР (Micro-sleeping)
    // Замість довгого сну, ми перевіряємо повзунок кожні 50мс.
    // Це дозволяє миттєво реагувати на зміну швидкості користувачем.
    final int elapsedTime = DateTime.now().millisecondsSinceEpoch - startTime;
    int waitedMs = elapsedTime;

    while (globalIsSimulationRunning) {
      int currentTargetDelay = (1000 / globalTimeMultiplier).toInt();

      if (waitedMs >= currentTargetDelay) {
        break; // Час очікування вийшов, запускаємо наступний такт!
      }

      await Future.delayed(const Duration(milliseconds: 50));
      waitedMs += 50;
    }
  }

  globalIsEngineActive = false;
}

// ============================================================================
// ЕКРАН ДАШБОРДУ (Лише налаштування та спостереження)
// ============================================================================
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  List<dynamic> facilities = [];
  bool isLoading = true;
  bool isRepairingAll = false;

  Timer? _uiRefreshTimer; // Спостерігач для оновлення графіки

  String searchQuery = '';
  String selectedCategory = 'ALL';
  List<String> categories = ['ALL'];

  @override
  void initState() {
    super.initState();
    fetchFacilities();

    // Дашборд просто оновлює картинку 2 рази на секунду. Він більше не керує часом.
    _uiRefreshTimer = Timer.periodic(const Duration(milliseconds: 500), (timer) {
      if (mounted) fetchFacilities();
    });
  }

  @override
  void dispose() {
    _uiRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> fetchFacilities() async {
    try {
      final response = await http.get(Uri.parse('http://localhost:8080/api/v1/factory/facilities'));
      if (response.statusCode == 200) {
        final List<dynamic> allFacilities = json.decode(utf8.decode(response.bodyBytes));

        if (mounted) {
          setState(() {
            facilities = allFacilities.where((f) => f['category'] != 'STORE').toList();
            final uniqueCategories = facilities.map((f) => f['category'].toString()).toSet().toList();
            categories = ['ALL', ...uniqueCategories];
            isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> toggleFacilityStatus(int id, bool turnOn) async {
    final newStatus = turnOn ? 'OPERATIONAL' : 'BROKEN';
    final index = facilities.indexWhere((f) => f['id'] == id);
    if (index != -1) setState(() => facilities[index]['status'] = newStatus);

    try {
      await http.post(Uri.parse('http://localhost:8080/api/v1/factory/facilities/$id/status?status=$newStatus'));
    } catch (e) {
      if (index != -1) setState(() => facilities[index]['status'] = turnOn ? 'BROKEN' : 'OPERATIONAL');
    }
  }

  Future<void> repairAll() async {
    setState(() => isRepairingAll = true);
    final brokenFacilities = facilities.where((f) => f['status'] == 'BROKEN').toList();
    for (var f in brokenFacilities) {
      await toggleFacilityStatus(f['id'], true);
    }
    setState(() => isRepairingAll = false);
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading && facilities.isEmpty) return const Center(child: CircularProgressIndicator());

    int operationalCount = facilities.where((f) => f['status'] == 'OPERATIONAL').length;
    int brokenCount = facilities.where((f) => f['status'] == 'BROKEN').length;

    final filteredFacilities = facilities.where((f) {
      final matchesSearch = f['name'].toString().toLowerCase().contains(searchQuery.toLowerCase());
      final matchesCategory = selectedCategory == 'ALL' || f['category'] == selectedCategory;
      return matchesSearch && matchesCategory;
    }).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('МХП Двійник: Автоматика та Логістика', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
          const SizedBox(height: 24),

          // --- ПАНЕЛЬ СТАТИСТИКИ ---
          Row(
            children: [
              _buildModernStatCard('В роботі', '$operationalCount', Icons.check_circle_outline, Colors.green),
              const SizedBox(width: 16),
              _buildModernStatCard(
                'Зупинки / Аварії',
                '$brokenCount',
                Icons.warning_amber_rounded,
                brokenCount > 0 ? Colors.red : Colors.grey,
                actionWidget: brokenCount > 0
                    ? ElevatedButton.icon(
                  onPressed: isRepairingAll ? null : repairAll,
                  icon: isRepairingAll ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Icon(Icons.build, size: 16),
                  label: const Text('Відремонтувати всі'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white.withOpacity(0.9),
                    foregroundColor: Colors.red.shade900,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                )
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 32),

          // --- БЛОК ГЛОБАЛЬНИХ НАЛАШТУВАНЬ (БЕЗ КНОПКИ СТАРТУ) ---
          Card(
            elevation: 4,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: Colors.blue.shade100)),
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Глобальні налаштування системи', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      // Візуальний індикатор стану (без можливості натиснути)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: globalIsSimulationRunning ? Colors.green.shade100 : Colors.orange.shade100,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          children: [
                            Icon(globalIsSimulationRunning ? Icons.play_circle : Icons.pause_circle, color: globalIsSimulationRunning ? Colors.green : Colors.orange, size: 18),
                            const SizedBox(width: 8),
                            Text(globalIsSimulationRunning ? 'Система Активна' : 'Очікує запуску', style: TextStyle(color: globalIsSimulationRunning ? Colors.green.shade800 : Colors.orange.shade800, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      )
                    ],
                  ),
                  const Divider(height: 32),

                  Row(
                    children: [
                      const Icon(Icons.speed, color: Colors.blueGrey, size: 32),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Швидкість симуляції: ${globalTimeMultiplier.toStringAsFixed(1)}x', style: const TextStyle(fontWeight: FontWeight.bold)),
                            Slider(
                              value: globalTimeMultiplier,
                              min: 0.1,
                              max: 5.0,
                              divisions: 49,
                              activeColor: Colors.blue,
                              label: '${globalTimeMultiplier.toStringAsFixed(1)}x',
                              onChanged: (val) {
                                setState(() => globalTimeMultiplier = val);
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  Row(
                    children: [
                      const Icon(Icons.shopping_cart, color: Colors.purple, size: 32),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Споживча активність: ${(globalConsumerActivity * 100).toInt()}%', style: const TextStyle(fontWeight: FontWeight.bold)),
                            Slider(
                              value: globalConsumerActivity,
                              min: 0.0,
                              max: 3.0,
                              divisions: 30,
                              activeColor: Colors.purple,
                              label: '${(globalConsumerActivity * 100).toInt()}%',
                              onChanged: (val) {
                                setState(() => globalConsumerActivity = val);
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 40),

          // --- ДЕТАЛЬНИЙ СПИСОК ---
          const Text('Детальний список об\'єктів', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: TextField(
                  decoration: InputDecoration(
                    labelText: 'Пошук за назвою',
                    prefixIcon: const Icon(Icons.search),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onChanged: (value) => setState(() => searchQuery = value),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 1,
                child: DropdownButtonFormField<String>(
                  decoration: InputDecoration(
                    labelText: 'Категорія',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  value: selectedCategory,
                  items: categories.map((cat) => DropdownMenuItem(value: cat, child: Text(cat))).toList(),
                  onChanged: (val) => setState(() => selectedCategory = val!),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filteredFacilities.length,
            itemBuilder: (context, index) {
              final facility = filteredFacilities[index];
              final bool isOperational = facility['status'] == 'OPERATIONAL';

              return Card(
                margin: const EdgeInsets.only(bottom: 8.0),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: isOperational ? Colors.transparent : Colors.red.shade200)),
                child: ListTile(
                  leading: Icon(
                    isOperational ? Icons.check_circle : Icons.warning_rounded,
                    color: isOperational ? Colors.green : Colors.red,
                    size: 32,
                  ),
                  title: Text(facility['name'], style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('Категорія: ${facility['category']}'),
                  trailing: Switch(
                    value: isOperational,
                    activeColor: Colors.green,
                    inactiveThumbColor: Colors.red,
                    inactiveTrackColor: Colors.red.shade100,
                    onChanged: (bool value) {
                      toggleFacilityStatus(facility['id'], value);
                    },
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildModernStatCard(String title, String value, IconData icon, Color color, {Widget? actionWidget}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(20.0),
        decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [color.withOpacity(0.8), color],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(color: color.withOpacity(0.3), blurRadius: 10, offset: const Offset(0, 4)),
            ]
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(title, style: const TextStyle(fontSize: 16, color: Colors.white, fontWeight: FontWeight.w600)),
                Icon(icon, color: Colors.white70, size: 28),
              ],
            ),
            const SizedBox(height: 12),
            Text(value, style: const TextStyle(fontSize: 36, fontWeight: FontWeight.bold, color: Colors.white)),
            if (actionWidget != null) ...[
              const SizedBox(height: 16),
              actionWidget,
            ]
          ],
        ),
      ),
    );
  }
}