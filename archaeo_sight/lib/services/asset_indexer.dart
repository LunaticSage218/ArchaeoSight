import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

Future<Directory> getSafeStorageDir() async {
  if (Platform.isAndroid) {
    // Android can use external storage
    final dir = await getExternalStorageDirectory();
    if (dir == null) {
      throw Exception('No external storage available');
    }
    return dir;
  } else if (Platform.isIOS || Platform.isMacOS || Platform.isLinux || Platform.isWindows) {
    // Desktop / iOS should use app support or documents
    return await getApplicationSupportDirectory();
  } else {
    // Web or others if you ever target them
    throw UnsupportedError('No storage directory implemented for this platform');
  }
}

// In asset_indexer.dart, update the ProjectAssets class:
class ProjectAssets {
  final String name;
  final List<File> csvFiles;
  final List<File> siteMapFiles; // Add this line

  ProjectAssets({
    required this.name,
    required this.csvFiles,
    required this.siteMapFiles, // Add this
  });
}

// Update the AssetIndexer.listProjectAssets method:
class AssetIndexer {
  static Future<List<ProjectAssets>> listProjectAssets() async {
    final externalDir = await getSafeStorageDir();
    final projectsRoot = Directory('${externalDir!.path}/projects');

    if (!await projectsRoot.exists()) return [];

    final projectDirs = projectsRoot.listSync().whereType<Directory>();
    final List<ProjectAssets> projects = [];

    for (final dir in projectDirs) {
      final allFiles = dir.listSync().whereType<File>().toList();

      final csvs = allFiles
          .where((f) => f.path.toLowerCase().endsWith('.csv'))
          .toList();

      // Add site map files (common image formats)
      final siteMaps = allFiles
          .where((f) {
        final path = f.path.toLowerCase();
        return path.endsWith('.jpg') ||
            path.endsWith('.jpeg') ||
            path.endsWith('.png') ||
            path.endsWith('.webp') ||
            path.endsWith('.bmp') ||
            path.endsWith('.gif');
      })
          .toList();

      projects.add(ProjectAssets(
        name: p.basename(dir.path),
        csvFiles: csvs,
        siteMapFiles: siteMaps, // Add this
      ));
    }

    return projects;
  }
}