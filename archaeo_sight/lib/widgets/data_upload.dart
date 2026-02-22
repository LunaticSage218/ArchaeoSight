import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:csv/csv.dart';
import '../services/asset_indexer.dart';

// List of expected elememnts, used as header in cleaned CSV. Missing elements are filled with 0.0
const List<String> expectedElements = [
  'Ag',
  'Al',
  'As',
  'Au',
  'Ca',
  'Cr',
  'Cu',
  'Fe',
  'K',
  'Mg',
  'Mn',
  'Ni',
  'P',
  'Pb',
  'Sr',
  'Ti',
  'V',
  'Zn',
];

// Floating action button for file upload
class AddFileButton extends StatelessWidget {
  const AddFileButton({super.key});

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton(
      heroTag: 'addFileFab',
      onPressed: () => handleUpload(context),
      tooltip: 'Add File',
      child: const Icon(Icons.add),
    );
  }
}

// Prompts project selection, file picking, CSV parsing, cleaning, and saving
Future<void> handleUpload(BuildContext context) async {
  // Prompt project selection
  final projectName = await promptProjectSelection(context);
  if (projectName == null) return;

  // Pick CSV file
  final selectedCsv = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['csv'],
  );

  if (selectedCsv == null) return;

  // Parse and clean CSV
  final originalPath = selectedCsv.files.single.path;
  if (originalPath == null) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selected file path unavailable')),
      );
    }
    return;
  }

  final originalFile = File(originalPath);
  final rawData = await parseCsv(originalFile);
  if (rawData.isEmpty) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('CSV file is empty or invalid')),
      );
    }
    return;
  }

  // Extract headers and rows
  final headers = rawData.first;
  final rows = rawData.skip(1);
  final Set<String> allElementsSet = Set.from(expectedElements);

  // Cleans rows and fills missing columns
  final cleanedRows =
      rows
          .map((row) => extractCleanedRow(headers, row, allElementsSet))
          .toList();
  final sortedElements = List<String>.from(expectedElements);

  // Reconstructs cleaned CSV
  String _formatVal(dynamic v) {
    if (v is num) return v.toStringAsFixed(2);
    final parsed = double.tryParse(v?.toString() ?? '');
    return (parsed != null) ? parsed.toStringAsFixed(2) : '0.00';
  }

  final List<List<dynamic>> csvRows = [
    sortedElements,
    ...cleanedRows.map(
      (row) => sortedElements.map((e) => _formatVal(row[e])).toList(),
    ),
  ];

  final csvContent = const ListToCsvConverter().convert(csvRows);
  await saveCsvToProject(projectName, csvContent);

  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Cleaned file saved to project "$projectName"')),
    );
  }
}

// Converts units to PPM
double normalizeToPPM(dynamic value, String header) {
  if (value is! num) return 0.0;
  final doubleVal = value.toDouble();
  final headerLower = header.toLowerCase();

  if (headerLower.contains('%')) return doubleVal * 10000.0;
  if (headerLower.contains('mg/kg') || headerLower.contains('ppm'))
    return doubleVal;
  if (doubleVal < 100.0) return doubleVal * 10000.0;

  return doubleVal;
}

// Cleans single row of CSV data, normalizes values, and fills missing elements with 0.0
Map<String, dynamic> extractCleanedRow(
  List<dynamic> headers,
  List<dynamic> row,
  Set<String> allElements,
) {
  Map<String, dynamic> cleaned = {for (var e in allElements) e: 0.0};

  for (int i = 0; i < headers.length && i < row.length; i++) {
    String rawHeader = headers[i].toString().trim();
    if (rawHeader.contains('+/-')) continue;
    for (final element in allElements) {
      if (rawHeader.startsWith(element)) {
        final val = row[i];
        if (val is num) {
          cleaned[element] = normalizeToPPM(val, rawHeader);
        } else if (val is String && double.tryParse(val) != null) {
          cleaned[element] = normalizeToPPM(double.parse(val), rawHeader);
        }
        break;
      }
    }
  }

  return cleaned;
}

// Parses a CSV file into a list of rows
Future<List<List<dynamic>>> parseCsv(File file) async {
  final input = file.openRead();
  return await input
      .transform(utf8.decoder)
      .transform(CsvToListConverter(eol: '\n'))
      .toList();
}

// Saves cleaned CSV to project directory and to public Documents folder
Future<void> saveCsvToProject(String projectName, String content) async {
  final externalDir = await getSafeStorageDir();
  final projectDir = Directory('${externalDir.path}/projects/$projectName');
  if (!await projectDir.exists()) await projectDir.create(recursive: true);

  final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
  final filename = '${projectName}__cleaned_$timestamp.csv';
  final filePath = '${projectDir.path}/$filename';

  final file = File(filePath);
  await file.writeAsString(content);
  debugPrint('Saved to: $filePath');

  final status = await Permission.manageExternalStorage.request();
  if (status.isGranted) {
    final publicDir = Directory('/storage/emulated/0/Documents');
    if (!await publicDir.exists()) await publicDir.create(recursive: true);

    final publicPath = '${publicDir.path}/$filename';
    final publicFile = File(publicPath);
    await publicFile.writeAsString(content);
    debugPrint('Also saved to Documents: $publicPath');
  } else {
    debugPrint('Permission to write to Documents folder denied');
  }
}

// Returns a safe storage directory
Future<Directory> getSafeStorageDir() async {
  if (Platform.isAndroid) {
    final dir = await getExternalStorageDirectory();
    if (dir == null) throw Exception('No external storage available');
    return dir;
  } else {
    return await getApplicationSupportDirectory();
  }
}

// Prompts user to select existing project, create a new one, or delete selected
Future<String?> promptProjectSelection(BuildContext context) async {
  final projects = await AssetIndexer.listProjectAssets();
  final names = projects.map((p) => p.name).toList();

  String? selectedProject = names.isNotEmpty ? names.first : null;

  return await showDialog<String>(
    context: context,
    builder:
        (context) => StatefulBuilder(
          builder:
              (context, setState) => AlertDialog(
                title: const Text('Project Selection'),
                content: SizedBox(
                  width: 300,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (names.isNotEmpty)
                        DropdownButtonFormField<String>(
                          value: selectedProject,
                          items:
                              names
                                  .map(
                                    (name) => DropdownMenuItem(
                                      value: name,
                                      child: SizedBox(
                                        width: 250,
                                        child: Text(
                                          name,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                          onChanged:
                              (value) =>
                                  setState(() => selectedProject = value),
                          decoration: const InputDecoration(
                            labelText: 'Existing Projects',
                          ),
                          isExpanded: true,
                        ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        icon: const Icon(Icons.create_new_folder),
                        label: const Text('Create New Project'),
                        onPressed: () async {
                          final newProject = await createNewProject(context);
                          if (newProject != null) {
                            Navigator.pop(context, newProject);
                          }
                        },
                      ),
                      const SizedBox(height: 8),
                      if (selectedProject != null)
                        ElevatedButton.icon(
                          icon: const Icon(Icons.delete),
                          label: const Text('Delete Project'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red,
                          ),
                          onPressed: () async {
                            final confirm = await showDialog<bool>(
                              context: context,
                              builder:
                                  (context) => AlertDialog(
                                    title: const Text('Confirm Deletion'),
                                    content: Text(
                                      'Delete project "$selectedProject"? This cannot be undone.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed:
                                            () => Navigator.pop(context, false),
                                        child: const Text('Cancel'),
                                      ),
                                      TextButton(
                                        onPressed:
                                            () => Navigator.pop(context, true),
                                        child: const Text('Delete'),
                                      ),
                                    ],
                                  ),
                            );
                            if (confirm == true) {
                              await deleteProject(selectedProject!);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Project "$selectedProject" deleted',
                                    ),
                                  ),
                                );
                              }
                              Navigator.pop(
                                context,
                                null,
                              ); // Close dialog after deletion
                            }
                          },
                        ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, null),
                    child: const Text('Cancel'),
                  ),
                  if (selectedProject != null)
                    TextButton(
                      onPressed: () => Navigator.pop(context, selectedProject),
                      child: const Text('Select'),
                    ),
                ],
              ),
        ),
  );
}

// Deletes a project folder from storage
Future<void> deleteProject(String projectName) async {
  final externalDir = await getSafeStorageDir();
  final projectDir = Directory('${externalDir.path}/projects/$projectName');
  if (await projectDir.exists()) {
    await projectDir.delete(recursive: true);
  }
}

// Creates a new project directory after validating the name
Future<String?> createNewProject(BuildContext context) async {
  final controller = TextEditingController();

  final rawName = await showDialog<String>(
    context: context,
    builder:
        (context) => AlertDialog(
          title: const Text('New Project Name'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Enter project name'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, null),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                final trimmed = controller.text.trim();
                Navigator.pop(context, trimmed.isEmpty ? null : trimmed);
              },
              child: const Text('Create'),
            ),
          ],
        ),
  );

  if (rawName == null || rawName.isEmpty) return null;

  final safeName = rawName.replaceAll(' ', '_');
  final invalidChars = RegExp(r'[<>:"/\\|?*]');
  if (invalidChars.hasMatch(safeName)) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Invalid characters in project name')),
    );
    return null;
  }

  final externalDir = await getSafeStorageDir();
  final newProjectDir = Directory('${externalDir.path}/projects/$safeName');
  if (await newProjectDir.exists()) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Project already exists')));
    return null;
  }

  await newProjectDir.create(recursive: true);
  return safeName;
}
