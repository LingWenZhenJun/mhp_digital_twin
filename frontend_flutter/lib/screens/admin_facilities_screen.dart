import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:math';

class AdminFacilitiesScreen extends StatefulWidget {
  const AdminFacilitiesScreen({super.key});

  @override
  State<AdminFacilitiesScreen> createState() => _AdminFacilitiesScreenState();
}

class _AdminFacilitiesScreenState extends State<AdminFacilitiesScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  List<dynamic> allFacilities = [];
  List<dynamic> allBatches = [];
  bool isLoading = true;

  String searchQuery = '';
  String statusFilter = 'ALL';
  int sortColumnIndex = 0;
  bool isAscending = true;

  final String facUrl = 'http://localhost:8080/api/v1/factory/facilities';
  final String batchUrl = 'http://localhost:8080/api/v1/batches';

  // Динамічні списки фільтрів
  final List<String> facilityStatuses = ['ALL', 'OPERATIONAL', 'BROKEN', 'MAINTENANCE', 'AIR_RAID_STOP'];
  final List<String> batchStatuses = ['ALL', 'CARCASS', 'PROCESSED', 'PACKAGED', 'IN_TRANSIT', 'DELIVERED', 'SOLD', 'SPOILED'];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    // Змінюємо фільтр при перемиканні вкладок, щоб він був актуальним
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) {
        setState(() => statusFilter = 'ALL');
      }
    });
    loadAllData();
  }

  Future<void> loadAllData() async {
    setState(() => isLoading = true);
    try {
      final resFac = await http.get(Uri.parse(facUrl));
      final resBat = await http.get(Uri.parse(batchUrl));

      if (resFac.statusCode == 200 && resBat.statusCode == 200) {
        setState(() {
          allFacilities = json.decode(utf8.decode(resFac.bodyBytes));
          allBatches = json.decode(utf8.decode(resBat.bodyBytes));
          isLoading = false;
        });
      } else {
        setState(() => isLoading = false);
      }
    } catch (e) {
      setState(() => isLoading = false);
    }
  }

  Future<void> deleteItem(String type, int id) async {
    final url = type == 'facility' ? '$facUrl/$id' : '$batchUrl/$id';
    await http.delete(Uri.parse(url));
    loadAllData();
  }

  List<dynamic> getProcessedData(String entityGroup) {
    List<dynamic> filtered = [];
    if (entityGroup == 'BATCH') {
      // Приховуємо архівні з екрана, але вони є в базі
      filtered = allBatches.where((b) => b['state'] != 'ARCHIVED_SPOILED' && b['state'] != 'ARCHIVED_SOLD').toList();
      if (statusFilter != 'ALL') {
        filtered = filtered.where((item) => item['state'] == statusFilter).toList();
      }
    } else {
      filtered = allFacilities.where((f) {
        if (entityGroup == 'LINE') return f['category'].toString().contains('LINE');
        if (entityGroup == 'WH') return f['category'].toString().contains('WH') || f['category'] == 'STORE';
        if (entityGroup == 'TRUCK') return f['category'].toString() == 'TRUCK';
        return false;
      }).toList();

      if (statusFilter != 'ALL') {
        filtered = filtered.where((item) => item['status'] == statusFilter).toList();
      }
    }

    if (searchQuery.isNotEmpty) {
      filtered = filtered.where((item) => item.toString().toLowerCase().contains(searchQuery.toLowerCase())).toList();
    }

    filtered.sort((a, b) {
      dynamic valA; dynamic valB;
      if (entityGroup == 'BATCH') {
        if (sortColumnIndex == 0) { valA = a['id']; valB = b['id']; }
        else if (sortColumnIndex == 1) { valA = a['state']; valB = b['state']; }
        else if (sortColumnIndex == 2) { valA = a['volumeKg']; valB = b['volumeKg']; }
        else if (sortColumnIndex == 3) { valA = a['totalTicks']; valB = b['totalTicks']; }
      } else {
        if (sortColumnIndex == 0) { valA = a['name']; valB = b['name']; }
        else if (sortColumnIndex == 1) { valA = a['status']; valB = b['status']; }
        else if (sortColumnIndex == 2) { valA = a['currentLoadKg']; valB = b['currentLoadKg']; }
      }
      valA ??= ''; valB ??= '';
      int comparison = valA.compareTo(valB);
      return isAscending ? comparison : -comparison;
    });

    return filtered;
  }

  void _onSort(int columnIndex, bool ascending) {
    setState(() {
      sortColumnIndex = columnIndex;
      isAscending = ascending;
    });
  }

  // ФОРМА РЕДАГУВАННЯ ФАБРИКИ (Залишилась без змін)
  void showFacilityForm(String entityGroup, {Map<String, dynamic>? facility}) {
    final isEditing = facility != null;
    final nameCtrl = TextEditingController(text: facility?['name'] ?? '');
    String status = facility?['status'] ?? 'OPERATIONAL';
    String category = facility?['category'] ?? (entityGroup == 'LINE' ? 'LINE_PROCESSING' : entityGroup == 'WH' ? 'WH_PRE_PROCESSING' : 'TRUCK');

    final capCtrl = TextEditingController(text: facility?['productionCapacityKgHour']?.toString() ?? '0');
    final maxLoadCtrl = TextEditingController(text: facility?['maxCapacityKg']?.toString() ?? '0');
    final currentLoadCtrl = TextEditingController(text: facility?['currentLoadKg']?.toString() ?? '0');

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(isEditing ? 'Редагування [ID: ${facility['id']}]' : 'Додати об\'єкт'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 400,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Назва', prefixIcon: Icon(Icons.title))),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: status,
                    decoration: const InputDecoration(labelText: 'Стан', border: OutlineInputBorder()),
                    items: facilityStatuses.where((s) => s != 'ALL').map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                    onChanged: (v) => setDialogState(() => status = v!),
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: currentLoadCtrl, decoration: const InputDecoration(labelText: 'Поточне завантаження (кг)', prefixIcon: Icon(Icons.scale)), keyboardType: TextInputType.number),

                  if (entityGroup == 'LINE')
                    TextField(controller: capCtrl, decoration: const InputDecoration(labelText: 'Потужність лінії (Впливає на швидкість!)', prefixIcon: Icon(Icons.speed)), keyboardType: TextInputType.number),
                  if (entityGroup == 'WH' || entityGroup == 'TRUCK')
                    TextField(controller: maxLoadCtrl, decoration: const InputDecoration(labelText: 'Макс. місткість (кг)', prefixIcon: Icon(Icons.warehouse)), keyboardType: TextInputType.number),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Скасувати')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
              onPressed: () async {
                final payload = json.encode({
                  "name": nameCtrl.text, "status": status, "category": category,
                  "currentLoadKg": int.tryParse(currentLoadCtrl.text) ?? 0,
                  "productionCapacityKgHour": int.tryParse(capCtrl.text) ?? 0,
                  "maxCapacityKg": int.tryParse(maxLoadCtrl.text) ?? 0,
                });
                if (isEditing) {
                  await http.put(Uri.parse('$facUrl/${facility['id']}'), headers: {'Content-Type': 'application/json'}, body: payload);
                } else {
                  await http.post(Uri.parse(facUrl), headers: {'Content-Type': 'application/json'}, body: payload);
                }
                if (mounted) Navigator.pop(context);
                loadAllData();
              },
              child: const Text('Зберегти зміни'),
            ),
          ],
        ),
      ),
    );
  }

  // НОВА ФОРМА: СТВОРЕННЯ / РЕДАГУВАННЯ ПАРТІЇ
  void showBatchForm({Map<String, dynamic>? batch}) {
    final isEditing = batch != null;
    final volCtrl = TextEditingController(text: batch?['volumeKg']?.toString() ?? '300');

    String state = batch?['state'] ?? 'CARCASS';
    int? selectedFacilityId = batch?['currentFacilityId'];

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(isEditing ? 'Редагувати партію #${batch['id']}' : 'Створити симуляційну партію'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 400,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: volCtrl, decoration: const InputDecoration(labelText: 'Вага (кг)'), keyboardType: TextInputType.number),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: state,
                    decoration: const InputDecoration(labelText: 'Стан продукції'),
                    items: batchStatuses.where((s) => s != 'ALL').map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                    onChanged: (v) => setDialogState(() => state = v!),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int?>(
                    value: selectedFacilityId,
                    decoration: const InputDecoration(labelText: 'Розташування (Цех/Склад)'),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text("Без розташування (NULL)")),
                      ...allFacilities.map((f) => DropdownMenuItem<int?>(
                          value: f['id'],
                          child: Text("${f['id']} - ${f['name']}", overflow: TextOverflow.ellipsis)
                      )).toList()
                    ],
                    onChanged: (v) => setDialogState(() => selectedFacilityId = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Скасувати')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
              onPressed: () async {
                final payload = json.encode({
                  "batchName": isEditing ? batch['batchName'] : "Ручна партія (Симуляція)",
                  "state": state,
                  "volumeKg": int.tryParse(volCtrl.text) ?? 300,
                  "currentFacilityId": selectedFacilityId,
                  "colorCode": isEditing ? batch['colorCode'] : "#${Random().nextInt(0xFFFFFF).toRadixString(16).padLeft(6, '0')}",
                  "ticksInStage": isEditing ? batch['ticksInStage'] : 0,
                  "totalTicks": isEditing ? batch['totalTicks'] : 0,
                  "historyLog": isEditing ? batch['historyLog'] : "🛠️ [Створено вручну] ➡️ "
                });

                if (isEditing) {
                  await http.put(Uri.parse('$batchUrl/${batch['id']}'), headers: {'Content-Type': 'application/json'}, body: payload);
                } else {
                  await http.post(Uri.parse(batchUrl), headers: {'Content-Type': 'application/json'}, body: payload);
                }
                if (mounted) Navigator.pop(context);
                loadAllData();
              },
              child: const Text('Зберегти'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Визначаємо, який список фільтрів показувати
    List<String> currentFilters = _tabController.index == 3 ? batchStatuses : facilityStatuses;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Керування базою даних'),
        backgroundColor: Colors.blueGrey,
        foregroundColor: Colors.white,
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          indicatorColor: Colors.greenAccent,
          isScrollable: true,
          tabs: const [
            Tab(icon: Icon(Icons.precision_manufacturing), text: "Виробничі лінії"),
            Tab(icon: Icon(Icons.kitchen), text: "Склади / Магазини"),
            Tab(icon: Icon(Icons.local_shipping), text: "Автопарк"),
            Tab(icon: Icon(Icons.inventory), text: "Партії продукції"),
          ],
        ),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16.0),
            color: Colors.blueGrey.shade50,
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    decoration: InputDecoration(
                      labelText: 'Глобальний пошук...',
                      prefixIcon: const Icon(Icons.search),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onChanged: (val) => setState(() => searchQuery = val),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  flex: 1,
                  child: DropdownButtonFormField<String>(
                    decoration: InputDecoration(
                      labelText: 'Фільтр статусу',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    value: statusFilter,
                    items: currentFilters.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                    onChanged: (val) => setState(() => statusFilter = val!),
                  ),
                ),
                const SizedBox(width: 16),
                IconButton(icon: const Icon(Icons.refresh, color: Colors.blue), onPressed: loadAllData)
              ],
            ),
          ),

          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(
              controller: _tabController,
              children: [
                // ТУТ ВСТАВТЕ ВАШУ ФУНКЦІЮ _buildTableTab З ПОПЕРЕДНЬОГО КОДУ
                _buildTableTab('LINE', ['Назва', 'Статус', 'Завантаження', 'Потужність', 'Дії']),
                _buildTableTab('WH', ['Назва', 'Статус', 'Завантаження', 'Місткість', 'Дії']),
                _buildTableTab('TRUCK', ['Номер Фури', 'Статус', 'Вантаж', 'Місткість', 'Дії']),
                _buildBatchesTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTableTab(String type, List<String> columns) {
    List<dynamic> items = getProcessedData(type);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showFacilityForm(type),
        backgroundColor: Colors.blueGrey,
        icon: const Icon(Icons.add, color: Colors.white),
        label: Text("Додати об'єкт", style: const TextStyle(color: Colors.white)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: SizedBox(
          width: double.infinity,
          child: Card(
            elevation: 3,
            child: DataTable(
              sortColumnIndex: sortColumnIndex,
              sortAscending: isAscending,
              headingRowColor: MaterialStateProperty.all(Colors.blueGrey.shade50),
              columns: columns.asMap().entries.map((entry) {
                int idx = entry.key;
                String name = entry.value;
                return DataColumn(
                  label: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
                  onSort: (name == 'Дії') ? null : _onSort,
                );
              }).toList(),
              rows: items.map((item) {
                return DataRow(cells: [
                  DataCell(Text(item['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.w600))),
                  DataCell(
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: item['status'] == 'OPERATIONAL' ? Colors.green.shade100 : Colors.red.shade100,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(item['status'] ?? '', style: TextStyle(color: item['status'] == 'OPERATIONAL' ? Colors.green.shade900 : Colors.red.shade900, fontWeight: FontWeight.bold)),
                      )
                  ),
                  DataCell(Text('${item['currentLoadKg'] ?? 0} кг')),
                  if (type == 'LINE') DataCell(Text('${item['productionCapacityKgHour'] ?? 0} кг/год')),
                  if (type == 'WH' || type == 'TRUCK') DataCell(Text('${item['maxCapacityKg'] ?? 0} кг')),
                  DataCell(Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(icon: const Icon(Icons.edit, color: Colors.blue), onPressed: () => showFacilityForm(type, facility: item), tooltip: 'Редагувати'),
                      IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => deleteItem('facility', item['id']), tooltip: 'Видалити'),
                    ],
                  )),
                ]);
              }).toList(),
            ),
          ),
        ),
      ),
    );
  }

  // ОНОВЛЕНА ВКЛАДКА ПАРТІЙ
  Widget _buildBatchesTab() {
    List<dynamic> items = getProcessedData('BATCH');
    int spoiledCount = items.where((b) => b['state'] == 'SPOILED').length;

    return Scaffold(
      floatingActionButton: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          FloatingActionButton.extended(
            heroTag: "btn_add_batch",
            onPressed: () => showBatchForm(),
            backgroundColor: Colors.blueGrey,
            icon: const Icon(Icons.add_box, color: Colors.white),
            label: const Text("Створити партію", style: TextStyle(color: Colors.white)),
          ),
          if (spoiledCount > 0) ...[
            const SizedBox(width: 16),
            FloatingActionButton.extended(
              heroTag: "btn_archive",
              onPressed: () async {
                for (var b in items.where((b) => b['state'] == 'SPOILED')) {
                  final payload = json.encode({"state": "ARCHIVED_SPOILED"});
                  await http.put(Uri.parse('$batchUrl/${b['id']}'), headers: {'Content-Type': 'application/json'}, body: payload);
                }
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Брак відправлено в архів!"), backgroundColor: Colors.green));
                loadAllData();
              },
              backgroundColor: Colors.red.shade900,
              icon: const Icon(Icons.archive, color: Colors.white),
              label: Text("Архівувати брак ($spoiledCount)", style: const TextStyle(color: Colors.white)),
            ),
          ]
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: SizedBox(
          width: double.infinity,
          child: Card(
            elevation: 3,
            child: DataTable(
              sortColumnIndex: sortColumnIndex,
              sortAscending: isAscending,
              headingRowColor: MaterialStateProperty.all(Colors.blueGrey.shade50),
              columns: [
                DataColumn(label: const Text('ID', style: TextStyle(fontWeight: FontWeight.bold)), onSort: _onSort),
                DataColumn(label: const Text('Стан', style: TextStyle(fontWeight: FontWeight.bold)), onSort: _onSort),
                DataColumn(label: const Text('Вага', style: TextStyle(fontWeight: FontWeight.bold)), onSort: _onSort),
                DataColumn(label: const Text('Вік', style: TextStyle(fontWeight: FontWeight.bold)), onSort: _onSort),
                const DataColumn(label: Text('Історія маршруту', style: TextStyle(fontWeight: FontWeight.bold))),
                const DataColumn(label: Text('Дії', style: TextStyle(fontWeight: FontWeight.bold))),
              ],
              rows: items.map((b) {
                final bool isSpoiled = b['state'] == 'SPOILED';
                String history = b['historyLog'] ?? 'Історія відсутня...';
                int totalTicks = b['totalTicks'] ?? 0;
                String stateText = b['state'] ?? 'UNKNOWN';

                return DataRow(
                    color: MaterialStateProperty.resolveWith<Color?>((Set<MaterialState> states) {
                      if (isSpoiled) return Colors.red.shade50;
                      if (stateText == 'SOLD') return Colors.green.shade50;
                      return null;
                    }),
                    cells: [
                      DataCell(Text(b['id'].toString(), style: const TextStyle(fontWeight: FontWeight.bold))),
                      DataCell(
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: isSpoiled ? Colors.red.shade100 : Colors.blueGrey.shade100,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(stateText, style: TextStyle(color: isSpoiled ? Colors.red.shade900 : Colors.blueGrey.shade900, fontWeight: FontWeight.bold, fontSize: 11)),
                          )
                      ),
                      DataCell(Text('${b['volumeKg'] ?? 0} кг')),
                      DataCell(Text('$totalTicks т.')),
                      DataCell(
                        Row(
                          children: [
                            SizedBox(
                              width: 250,
                              child: Text(history, overflow: TextOverflow.ellipsis, maxLines: 1, style: const TextStyle(fontSize: 11, fontFamily: 'monospace')),
                            ),
                            IconButton(
                              icon: const Icon(Icons.info_outline, color: Colors.blue),
                              tooltip: 'Повна історія',
                              onPressed: () {
                                showDialog(
                                    context: context,
                                    builder: (context) => AlertDialog(
                                      title: Text('Маршрут партії #${b['id']}'),
                                      content: Text(history, style: const TextStyle(fontFamily: 'monospace', height: 1.5)),
                                    )
                                );
                              },
                            )
                          ],
                        ),
                      ),
                      DataCell(Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(icon: const Icon(Icons.edit, color: Colors.blue), onPressed: () => showBatchForm(batch: b)),
                          IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => deleteItem('batch', b['id'])),
                        ],
                      )),
                    ]
                );
              }).toList(),
            ),
          ),
        ),
      ),
    );
  }
}