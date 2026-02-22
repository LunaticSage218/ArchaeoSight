import 'package:flutter/material.dart';
import 'pages/projects_overview.dart';

void main() => runApp(const ArchaeoSightApp());

class ArchaeoSightApp extends StatelessWidget {
  const ArchaeoSightApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ArchaeoSight',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: const ProjectsOverviewPage(),
    );
  }
}

// Import your actual page implementations
// Make sure to import the files where DataUploadPage and PredictionPage are defined
// Example:
// import 'data_upload_page.dart';
// import 'prediction_page.dart';