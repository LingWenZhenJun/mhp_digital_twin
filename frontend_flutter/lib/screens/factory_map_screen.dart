import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';
import 'package:frontend_flutter/screens/dashboard_screen.dart';


class FactoryMapScreen extends StatefulWidget {
  const FactoryMapScreen({super.key});

  @override
  State<FactoryMapScreen> createState() => _FactoryMapScreenState();
}

class _FactoryMapScreenState extends State<FactoryMapScreen> {
  bool isAirRaid = false;
  Timer? _uiRefreshTimer;
  List<dynamic> facilities = [];
  List<dynamic> batches = [];
  bool isLoading = true;
  String errorMessage = "";

  final Map<String, Offset> nodePositions = {
    // ЗАБІЙ ТА ОБРОБКА
    'Лінія Забою №1': const Offset(50, 50), 'Лінія Забою №2': const Offset(50, 180), 'Лінія Забою №3': const Offset(50, 310),
    'Лінія Обробки №1': const Offset(350, 20), 'Лінія Обробки №2': const Offset(350, 130), 'Лінія Обробки №3': const Offset(350, 240), 'Лінія Обробки №4': const Offset(350, 350),
    'Лінія Пакування №1': const Offset(650, 100), 'Лінія Пакування №2': const Offset(650, 250),
    'Резервна Лінія Універсальна': const Offset(50, 430),

    // СКЛАДИ
    'Склад Тушок (Блок А)': const Offset(150, 560), 'Склад Тушок (Блок Б)': const Offset(450, 560), 'Головний Склад Готової Продукції': const Offset(750, 560),
    'Склад Тушок (Резерв)': const Offset(150, 680), 'Склад Напівфабрикатів №1': const Offset(450, 680), 'Склад Напівфабрикатів №2': const Offset(750, 680),

    // РОЗШИРЕНИЙ АВТОПАРК ЛОГІСТИКИ (6 фур)
    'Фура-Рефрижератор АХ 1111': const Offset(950, 50),
    'Фура-Рефрижератор АХ 2222': const Offset(950, 180),
    'Фура-Рефрижератор АХ 3333': const Offset(950, 310),
    'Фура-Рефрижератор АХ 4444': const Offset(950, 440),
    'Фура-Рефрижератор АХ 5555': const Offset(950, 570), // НОВА ФУРА 5
    'Фура-Рефрижератор АХ 6666': const Offset(950, 700), // НОВА ФУРА 6

    // РОЗШИРЕНА МЕРЕЖА ЗБУТУ (6 магазинів)
    'М\'ясомаркет (Київ, Хрещатик)': const Offset(1250, 50),
    'М\'ясомаркет (Львів, Ринок)': const Offset(1250, 180),
    'М\'ясомаркет (Одеса, Центр)': const Offset(1250, 310),
    'М\'ясомаркет (Харків, Центр)': const Offset(1250, 440),
    'М\'ясомаркет (Дніпро, Вокзал)': const Offset(1250, 570),
    'М\'ясомаркет (Полтава, Ринок)': const Offset(1250, 700),
  };

  @override
  void initState() {
    super.initState();
    loadDataFromApi();

    // UI Спостерігач
    _uiRefreshTimer = Timer.periodic(const Duration(milliseconds: 500), (timer) {
      if (mounted && globalIsSimulationRunning) {
        loadDataFromApi();
      }
    });
  }

  @override
  void dispose() {
    _uiRefreshTimer?.cancel();
    super.dispose();
  }

  // --- ЗАХИЩЕНЕ ЗАВАНТАЖЕННЯ ---
  Future<void> loadDataFromApi() async {
    try {
      final resFac = await http.get(Uri.parse('http://localhost:8080/api/v1/factory/facilities'));
      final resBat = await http.get(Uri.parse('http://localhost:8080/api/v1/batches'));

      if (resFac.statusCode == 200 && resBat.statusCode == 200) {
        if(mounted) {
          setState(() {
            facilities = json.decode(utf8.decode(resFac.bodyBytes));
            batches = json.decode(utf8.decode(resBat.bodyBytes));

            // ДОДАНО: Синхронізація кнопки тривоги з реальним станом БД
            isAirRaid = facilities.any((f) => f['status'] == 'AIR_RAID_STOP');

            isLoading = false;
            errorMessage = "";
          });
        }
      } else {
        if(mounted) {
          setState(() {
            errorMessage = "Помилка бекенду! Лінії: ${resFac.statusCode}, Партії: ${resBat.statusCode}";
            isLoading = false;
          });
        }
      }
    } catch (e) {
      if(mounted) {
        setState(() {
          errorMessage = "Відсутній зв'язок з бекендом (Spring Boot вимкнено або падає)";
          isLoading = false;
        });
      }
    }
  }


  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg, style: const TextStyle(fontWeight: FontWeight.bold)), backgroundColor: Colors.red, duration: const Duration(seconds: 4))
    );
  }

  // --- ТРИВОГА З ПЕРЕВІРКОЮ ---
  void toggleAirRaid() async {
    bool newState = !isAirRaid;
    try {
      final res = await http.post(
          Uri.parse('http://localhost:8080/api/v1/system/air-raid'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({"active": newState})
      );

      if (res.statusCode == 200) {
        setState(() {
          isAirRaid = newState;
          // ВИДАЛЕНО: Зупинку симуляції. Тепер час продовжує йти, а м'ясо псується!
        });
        loadDataFromApi();
      } else {
        _showError("Помилка активації тривоги: ${res.body}");
      }
    } catch (e) {
      _showError("Збій мережі: $e");
    }
  }

  int calculateTimeLeft(Map<String, dynamic> batch, Map<String, dynamic>? currentFac) {
    // ВИПРАВЛЕНО: Spring Boot віддає camelCase (totalTicks), а не snake_case!
    // Тепер час ніколи не скидатиметься при зміні локації.
    int totalTicks = batch['totalTicks'] ?? 0;
    String state = batch['state'] ?? 'CARCASS';
    String facCategory = currentFac?['category'] ?? '';

    int maxLifespan;
    if (state == 'CARCASS' || state == 'PROCESSED') {
      maxLifespan = facCategory.startsWith('WH_') ? 150 : 50;
    } else {
      // 450 для головного складу, 200 для перевезення та магазинів
      maxLifespan = facCategory == 'WH_FINISHED' ? 450 : 200;
    }

    int timeLeft = maxLifespan - totalTicks;
    return timeLeft > 0 ? timeLeft : 0;
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) return const Center(child: CircularProgressIndicator());
    if (errorMessage.isNotEmpty) {
      return Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, color: Colors.red, size: 64),
              const SizedBox(height: 16),
              Text(errorMessage, style: const TextStyle(fontSize: 18, color: Colors.red, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              ElevatedButton(onPressed: () { setState(() => isLoading = true); loadDataFromApi(); }, child: const Text("Спробувати знову"))
            ],
          )
      );
    }

    Map<int, int> occupancyCount = {};

    return Scaffold(
      appBar: AppBar(
        title: const Text('Інтерактивна карта'),
        backgroundColor: isAirRaid ? Colors.red.shade900 : Colors.white,
        actions: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10), padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(20)),
            child: Row(children: const [Icon(Icons.trending_up, size: 16, color: Colors.white), SizedBox(width: 6), Text("Попит: АКТИВНИЙ", style: TextStyle(color: Colors.white))]),
          ),
          const SizedBox(width: 16),
          // ОНОВЛЕНА КНОПКА ЗАПУСКУ СИСТЕМИ
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: globalIsSimulationRunning ? Colors.orange : Colors.green,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
            onPressed: isAirRaid ? null : () {
              setState(() {
                globalIsSimulationRunning = !globalIsSimulationRunning;
              });

              if (globalIsSimulationRunning) {
                startGlobalSimulationEngine();
              }
            },
            icon: Icon(globalIsSimulationRunning ? Icons.pause : Icons.play_arrow),
            label: Text(
              globalIsSimulationRunning ? 'Зупинити час' : 'Запустити систему',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 16),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: isAirRaid ? Colors.green : Colors.red, foregroundColor: Colors.white),
            onPressed: toggleAirRaid,
            icon: Icon(isAirRaid ? Icons.security : Icons.warning_amber),
            label: Text(isAirRaid ? 'ВІДБІЙ Тривоги' : 'ПОВІТРЯНА ТРИВОГА'),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: InteractiveViewer(
        constrained: false, boundaryMargin: const EdgeInsets.all(500), minScale: 0.2, maxScale: 2.0,
        child: Container(
          width: 1600, height: 1000, color: Colors.white,
          child: Stack(
            children: [
              ...facilities.map((fac) {
                final name = fac['name'] ?? 'Unknown';
                final pos = nodePositions[name] ?? const Offset(-1000, -1000);
                int load = fac['currentLoadKg'] ?? 0;
                int cap = (fac['productionCapacityKgHour'] ?? 0) > 0 ? fac['productionCapacityKgHour'] : fac['maxCapacityKg'] ?? 5000;
                String status = fac['status'] ?? 'OPERATIONAL';

                Color col = status == 'BROKEN' ? Colors.red : status == 'AIR_RAID_STOP' ? Colors.orange : name.contains('Лінія') ? Colors.blueGrey : name.contains('Склад') ? Colors.blue : Colors.purple;

                return Positioned(
                  left: pos.dx, top: pos.dy,
                  child: Container(
                    width: 135, height: 105,
                    decoration: BoxDecoration(color: status == 'BROKEN' ? Colors.red.shade50 : Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: col, width: status == 'BROKEN' ? 4 : 2)),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (status == 'BROKEN') const Icon(Icons.build_circle, color: Colors.red),
                        Text(name, textAlign: TextAlign.center, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: col)),
                        const SizedBox(height: 4),
                        Text('$load / $cap кг', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                        Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), child: LinearProgressIndicator(value: load/cap > 1 ? 1 : load/cap, color: col))
                      ],
                    ),
                  ),
                );
              }),

              // 2. РУХОМІ ПАРТІЇ З ДАТАМИ ВИГОТОВЛЕННЯ ТА ЗБЕРІГАННЯ
              ...batches.map((batch) {
                int facId = batch['currentFacilityId'] ?? 0;
                final currentFac = facilities.firstWhere((f) => f['id'] == facId, orElse: () => null);
                if (currentFac == null) return const SizedBox.shrink();

                int order = occupancyCount[facId] ?? 0;
                occupancyCount[facId] = order + 1;
                final basePos = nodePositions[currentFac['name']] ?? const Offset(-1000, -1000);

                double x = basePos.dx + 45 + (order * 10);
                double y = basePos.dy - 15 + (order * 10);
                String state = batch['state'] ?? 'CARCASS';
                Color color = state == 'CARCASS' ? Colors.red : state == 'PROCESSED' ? Colors.orange : state == 'PACKAGED' ? Colors.green : Colors.blue;

                // --- ГЕНЕРАЦІЯ "СТІКЕРІВ" ЧАСУ НА ЕТАПІ ---
                int ticks = batch['ticksInStage'] ?? 0;
                String stickers = List.filled(ticks > 10 ? 10 : ticks, "⏳").join("");
                if (ticks == 0) stickers = "Щойно прибуло";

                // --- РОЗРАХУНОК СТРОКУ ПРИДАТНОСТІ ---
                String spoilageText = "Невідомо";
                if (batch['spoilageDate'] != null) {
                  try {
                    DateTime spoilDate = DateTime.parse(batch['spoilageDate']);
                    Duration diff = spoilDate.difference(DateTime.now());
                    if (diff.inHours > 0) {
                      spoilageText = "Ще ${diff.inHours} год. (до ${spoilDate.hour}:${spoilDate.minute.toString().padLeft(2, '0')})";
                    } else {
                      spoilageText = "КРИТИЧНО! Менше години";
                    }
                  } catch (e) {
                    spoilageText = "Помилка формату";
                  }
                }

                return AnimatedPositioned(
                  key: ValueKey(batch['id'].toString()),
                  duration: const Duration(milliseconds: 1500),
                  curve: Curves.easeInOutCubic,
                  left: x,
                  top: y,
                  child: Tooltip(
                    padding: const EdgeInsets.all(12),
                    message: "ПАСПОРТ ПРОДУКЦІЇ [ID: ${batch['id']}]\n"
                        "• Поточний етап: $state\n"
                        "• Об'єм партії: ${batch['volumeKg']} кг\n"
                        "• Поточна температура цеху: ${currentFac['currentTemp'] ?? '4.0'}°C\n"
                        "• Час перебування на етапі: $ticks тактів\n"
                        "• До списання: ${calculateTimeLeft(batch, currentFac)} тактів",
                    textStyle: const TextStyle(fontSize: 13, color: Colors.white, height: 1.4, fontWeight: FontWeight.w600),
                    child: Container(
                      width: 38, height: 38,
                      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.white, width: 2), boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)]),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('${batch['id']}', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                          Text(ticks > 2 ? "⏳" : "⚡", style: const TextStyle(fontSize: 8)),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ],
          ),
        ),
      ),
    );
  }
}