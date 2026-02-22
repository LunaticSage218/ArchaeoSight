import 'package:flutter/material.dart';
import '../services/logto_client.dart';
import '../services/session_storage.dart';
import '../services/session.dart';

class LogInPage extends StatefulWidget {
  const LogInPage({Key? key}) : super(key: key);

  @override
  State<LogInPage> createState() => _LogInPageState();
}

class _LogInPageState extends State<LogInPage> with TickerProviderStateMixin {
  bool isLoading = true;

  final redirectUri = 'archaeosight://callback';

  late final AnimationController _logoController;
  late final AnimationController _buttonController;

  @override
  void initState() {
    super.initState();
    _logoController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _buttonController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );

    _initLogin();
  }

  @override
  void dispose() {
    _logoController.dispose();
    _buttonController.dispose();
    super.dispose();
  }

  Future<void> _initLogin() async {
    try {
      final logtoAuth = await logto.isAuthenticated;
      final githubAuth = Session().githubToken != null;

      if (logtoAuth) {
        await SessionStorage.saveSession();
      }

      if (logtoAuth && githubAuth) {
        _navigateToLanding();
      } else {
        if (mounted) {
          setState(() => isLoading = false);
          _startAnimations();
        }
      }
    } catch (e) {
      print("Init login error: $e");
      if (mounted) setState(() => isLoading = false);
    }
  }

  void _startAnimations() {
    _logoController.forward().then((_) => _buttonController.forward());
  }

  Future<void> _saveLogtoUserInfo() async {
    final userInfo = await logto.getUserInfo();

    final session = Session();
    session.sub = userInfo.sub;
    session.displayName = userInfo.name;
    session.avatarUrl = userInfo.picture;
    session.githubToken = ''; // TODO: secure this later. shouldn't be hardcoded

    await SessionStorage.saveSession();
  }

  Future<void> _logIn() async {
    try {
      if (mounted) setState(() => isLoading = true);

      await logto.signIn(redirectUri);
      await _saveLogtoUserInfo();
      _navigateToLanding();
    } catch (e, stackTrace) {
      print("Log in error: $e");
      print("Stack trace: $stackTrace");

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Login failed: ${e.toString()}')),
        );
        setState(() => isLoading = false);
      }
    }
  }

  void _navigateToLanding() {
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, '/landing');
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;

    if (isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 60),
              FadeTransition(
                opacity: _logoController,
                child: SizedBox(
                  width: screenWidth * 0.80,
                  child: Image.asset('assets/archaeosight-logo4x.png'),
                ),
              ),
              const SizedBox(height: 40),
              FadeTransition(
                opacity: _buttonController,
                child: ElevatedButton(
                  onPressed: _logIn,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 16),
                    textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  child: const Text('Log in'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
