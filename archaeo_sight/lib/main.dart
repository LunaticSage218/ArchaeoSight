import 'package:archaeo_sight/pages/landing_page.dart';
import 'package:flutter/material.dart';
import 'screens/splash_screen.dart';
import 'pages/login_page.dart';
import 'pages/projects_overview.dart';
import 'pages/sync_page.dart';


void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ArchaeoSight',
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blue),
      // 👇 This determines what page opens after login or on startup
      initialRoute: '/',

      routes: {
        '/': (_) => const SplashScreen(),
        '/login': (_) => const LogInPage(),
        '/landing': (_) => const LandingPage(),
        '/projects': (_) => const ProjectsOverviewPage(),
        // '/projects/new': (_) => const CreateProjectPage(),
        // '/import': (_) => const ImportDataPage(),
        // '/map': (_) => const MapHeatmapPage(),
        // '/pxrf': (_) => const PXRFEntryPage(),
        // '/pxrf/new': (_) => const PXRFNewEntryPage(),
        // '/images': (_) => const ImageGalleryPage(),
        // '/predictions': (_) => const PredictionsPage(),
        '/sync': (_) => const SyncPage(),
        // '/settings': (_) => const SettingsPage(),
        // '/help': (_) => const HelpPage(),
        // '/profile': (_) => const ProfilePage(),
        // '/search': (_) => const GlobalSearchPage(),
        // '/gps/new': (_) => const NewGPSPointPage(),
      }
    );
  }
}
