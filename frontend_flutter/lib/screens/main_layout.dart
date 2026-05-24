import 'package:flutter/material.dart';

// Імпортуємо всі наші екрани
import 'dashboard_screen.dart';
import 'admin_facilities_screen.dart';
import 'analytics_screen.dart';
import 'factory_map_screen.dart'; // <-- Наш новий екран Цифрового двійника

class MainLayout extends StatefulWidget {
  const MainLayout({super.key});

  @override
  State<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends State<MainLayout> {
  // Змінна, яка пам'ятає, який екран зараз відкрито (починаємо з 0)
  int _selectedIndex = 0;

  // Список всіх екранів додатку
  final List<Widget> _pages = [
    const FactoryMapScreen(),       // Індекс 0: Нова Інтерактивна карта (Головна)
    const DashboardScreen(),        // Індекс 1: Старий пульт керування (Симуляція помилок)
    const AdminFacilitiesScreen(),  // Індекс 2: База даних (4 таблиці)
    const AnalyticsScreen(),        // Індекс 3: Аналітика ШІ
  ];

  // Функція для перемикання екранів з меню
  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
    // Закриваємо бокове меню після вибору
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('MHP Digital Twin'),
        backgroundColor: Colors.green.shade300,
      ),
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DrawerHeader(
              decoration: BoxDecoration(color: Colors.green.shade700),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Icon(Icons.precision_manufacturing, size: 48, color: Colors.white),
                  SizedBox(height: 8),
                  Text('Цифровий Двійник', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                ],
              ),
            ),

            // 0. Кнопка для нової Інтерактивної карти
            ListTile(
              leading: const Icon(Icons.map, color: Colors.blue),
              title: const Text('Інтерактивна Карта', style: TextStyle(fontWeight: FontWeight.bold)),
              selected: _selectedIndex == 0,
              onTap: () => _onItemTapped(0),
            ),
            const Divider(),

            // 1. Кнопка старого пульта
            ListTile(
              leading: const Icon(Icons.monitor_heart),
              title: const Text('Пульт управління'),
              selected: _selectedIndex == 1,
              onTap: () => _onItemTapped(1),
            ),

            // 2. Кнопка Бази Даних
            ListTile(
              leading: const Icon(Icons.storage),
              title: const Text('База інфраструктури'),
              selected: _selectedIndex == 2,
              onTap: () => _onItemTapped(2),
            ),

            // 3. Кнопка Аналітики
            ListTile(
              leading: const Icon(Icons.analytics),
              title: const Text('Аналітика та Звіти'),
              selected: _selectedIndex == 3,
              onTap: () => _onItemTapped(3),
            ),
          ],
        ),
      ),
      // Відображаємо той екран, який відповідає вибраному індексу
      body: _pages[_selectedIndex],
    );
  }
}