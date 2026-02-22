import 'package:flutter/material.dart';
import '../services/logto_client.dart'; 
import '../services/session_storage.dart';
import '../services/session.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _checkAuth();
  }

  Future<void> _checkAuth() async {
    await SessionStorage.loadSession();

    final isAuthenticated = await logto.isAuthenticated;
    if (!mounted) return;

    if (isAuthenticated && Session().sub != null) {
      Navigator.pushReplacementNamed(context, '/landing');
    } else {
      Navigator.pushReplacementNamed(context, '/login');
    }
  }


  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}
