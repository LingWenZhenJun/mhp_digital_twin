import 'package:flutter/material.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _loginController = TextEditingController();
  final _passwordController = TextEditingController();
  String _errorMessage = '';

  void _login() {
    // Симуляція перевірки (MVP)
    if (_loginController.text == 'admin' && _passwordController.text == 'mhp2024') {
      Navigator.pushReplacementNamed(context, '/dashboard');
    } else {
      setState(() => _errorMessage = 'Невірний логін або пароль');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Container(
          width: 400,
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.security, size: 80, color: Colors.green),
              const SizedBox(height: 20),
              const Text('Доступ Адміністратора', style: TextStyle(fontSize: 24)),
              const SizedBox(height: 20),
              TextField(
                controller: _loginController,
                decoration: const InputDecoration(labelText: 'Логін (admin)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _passwordController,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Пароль (mhp2024)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 16),
              if (_errorMessage.isNotEmpty)
                Text(_errorMessage, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _login,
                style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 50)),
                child: const Text('УВІЙТИ'),
              )
            ],
          ),
        ),
      ),
    );
  }
}