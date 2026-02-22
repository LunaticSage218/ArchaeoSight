import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle, AssetManifest;
import 'package:csv/csv.dart';
import 'dart:typed_data';
import '../widgets/csv_viewer.dart';


/// ------------------------------
/// Asset discovery
/// ------------------------------
class AssetIndexer {
  static const String _root = 'assets/projects/';

  static Future<Map<String, List<String>>> loadProjects() async {
    final paths = await _allAssets();
    // Only files directly under assets/projects/
    final csvs = paths.where((p) =>
        p.startsWith(_root) &&
        !p.substring(_root.length).contains('/') &&
        p.toLowerCase().endsWith('.csv')).toList()
      ..sort();

    final Map<String, List<String>> grouped = {};
    for (final path in csvs) {
      final file = path.substring(_root.length); // e.g., project1__sherds.csv
      final idx = file.indexOf('__');
      final project = idx > 0 ? file.substring(0, idx) : 'default';
      grouped.putIfAbsent(project, () => []).add(path);
    }
    for (final k in grouped.keys) {
      grouped[k]!.sort();
    }
    return grouped;
  }

  static Future<List<String>> _allAssets() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      return manifest.listAssets().toList();
    } catch (_) {
      // Fallback: older schema
      final manifestJson = await rootBundle.loadString('AssetManifest.json');
      final Map<String, dynamic> raw = json.decode(manifestJson);
      return raw.keys.toList();
    }
  }
}

/// ------------------------------
/// CSV loading & merging
/// ------------------------------
class CsvLoader {
  /// Load one CSV asset -> list of row maps
  static Future<List<Map<String, String>>> loadCsv(String assetPath) async {
    final raw = await rootBundle.loadString(assetPath);
    final rows = const CsvToListConverter(eol: '\n').convert(raw);

    if (rows.isEmpty) return <Map<String, String>>[];
    final headers = rows.first.map((e) => e.toString()).toList();
    return rows.skip(1).map((r) {
      final m = <String, String>{};
      for (int i = 0; i < headers.length; i++) {
        m[headers[i]] = (i < r.length ? r[i] : '').toString();
      }
      // include a helper column for source file (nice for “all data”)
      m['__source'] = assetPath;
      return m;
    }).toList();
  }

  /// Merge multiple CSVs (union of columns). Missing cells -> empty string.
  static Future<List<Map<String, String>>> loadAndMerge(List<String> assetPaths) async {
    final all = <Map<String, String>>[];
    final allCols = <String>{};

    // load each file
    for (final p in assetPaths) {
      final rows = await loadCsv(p);
      all.addAll(rows);
      if (rows.isNotEmpty) {
        allCols.addAll(rows.first.keys);
      }
    }

    // ensure consistent schema across rows
    final cols = allCols.toList()..sort();
    return all.map((row) {
      final fixed = <String, String>{};
      for (final c in cols) {
        fixed[c] = row[c] ?? '';
      }
      return fixed;
    }).toList();
  }
}

/// ------------------------------
/// Project list page
/// ------------------------------
class ProjectListPage extends StatelessWidget {
  const ProjectListPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Projects')),
      body: FutureBuilder<Map<String, List<String>>>(
        future: AssetIndexer.loadProjects(),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snap.data ?? {};
          if (data.isEmpty) {
            return const Center(child: Text('No projects found.'));
          }

          final projects = data.keys.toList()..sort();
          return ListView.separated(
            itemCount: projects.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final name = projects[i];
              final csvs = data[name]!;
              return ListTile(
                leading: const Icon(Icons.folder),
                title: Text(name),
                subtitle: Text('${csvs.length} CSV ${csvs.length == 1 ? "file" : "files"}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => ProjectDetailPage(projectName: name, csvAssets: csvs),
                  ));
                },
              );
            },
          );
        },
      ),
    );
  }
}

/// ------------------------------
/// Project detail (choose one CSV or "view all")
/// ------------------------------
class ProjectDetailPage extends StatelessWidget {
  final String projectName;
  final List<String> csvAssets; // full asset paths discovered by AssetIndexer

  const ProjectDetailPage({
    super.key,
    required this.projectName,
    required this.csvAssets,
  });

  Future<Uint8List> _loadAssetBytes(String assetPath) async {
    final data = await rootBundle.load(assetPath);
    return data.buffer.asUint8List();
  }

  Future<Uint8List> _mergeAllCsvsToBytes(List<String> assetPaths) async {
    // If there's only one CSV, just return it unchanged.
    if (assetPaths.length == 1) {
      return _loadAssetBytes(assetPaths.first);
    }

    // Load and parse all CSVs
    final converter = const CsvToListConverter(eol: '\n', shouldParseNumbers: false);
    final tables = <List<List<dynamic>>>[];

    for (final path in assetPaths) {
      final raw = await rootBundle.loadString(path);
      final table = converter.convert(raw);
      if (table.isNotEmpty) {
        tables.add(table);
      }
    }

    if (tables.isEmpty) {
      return Uint8List.fromList(utf8.encode(''));
    }

    // --- Preserve order: first occurrence wins, extras append in discovery order ---
    final headers = <String>[];
    final seen = <String>{};
    for (final t in tables) {
      final hdrs = t.first.map((e) => e.toString());
      for (final h in hdrs) {
        if (seen.add(h)) headers.add(h); // appends only when first seen
      }
    }

    // Rebuild a single merged table: headers + normalized rows
    final merged = <List<dynamic>>[];
    merged.add(headers); // header row

    for (final t in tables) {
      final srcHeaders = t.first.map((e) => e.toString()).toList();
      final srcRows = t.skip(1);
      for (final row in srcRows) {
        // map each source row into the merged header order
        final map = <String, String>{};
        for (int i = 0; i < srcHeaders.length; i++) {
          map[srcHeaders[i]] = i < row.length ? row[i].toString() : '';
        }
        merged.add(headers.map((h) => map[h] ?? '').toList());
      }
    }

    // Serialize back to CSV bytes in that preserved order
    final csvStr = const ListToCsvConverter().convert(merged);
    return Uint8List.fromList(utf8.encode(csvStr));
  }

  void _openCsv(BuildContext context, String title, Uint8List bytes) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: CsvViewer.fromBytes(
            key: ValueKey(title), // optional, helps Flutter cache pages
            bytes: bytes,
            title: title,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(projectName)),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.table_view),
            title: const Text('View all data (merged)'),
            subtitle: Text('${csvAssets.length} CSV${csvAssets.length == 1 ? '' : 's'}'),
            onTap: csvAssets.isEmpty
                ? null
                : () async {
                    final bytes = await _mergeAllCsvsToBytes(csvAssets);
                    if (context.mounted) {
                      _openCsv(context, '$projectName — All CSVs', bytes);
                    }
                  },
          ),
          const Divider(height: 1),
          for (final path in csvAssets)
            ListTile(
              leading: const Icon(Icons.insert_drive_file),
              title: Text(path.split('/').last),
              subtitle: Text(path),
              onTap: () async {
                final bytes = await _loadAssetBytes(path);
                if (context.mounted) {
                  _openCsv(context, '$projectName — ${path.split('/').last}', bytes);
                }
              },
            ),
        ],
      ),
    );
  }
}


/// ------------------------------
/// Simple CSV table viewer
/// ------------------------------
class CsvTablePage extends StatelessWidget {
  final String title;
  final List<Map<String, String>> rows;

  const CsvTablePage({
    super.key,
    required this.title,
    required this.rows,
  });

  @override
  Widget build(BuildContext context) {
    final columns = _collectColumns(rows);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: rows.isEmpty
          ? const Center(child: Text('No rows to display'))
          : Scrollbar(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: MediaQuery.of(context).size.width),
                  child: _buildTable(context, columns, rows),
                ),
              ),
            ),
    );
  }

  static List<String> _collectColumns(List<Map<String, String>> rows) {
    if (rows.isEmpty) return const [];
    final set = <String>{};
    for (final r in rows) {
      set.addAll(r.keys);
    }
    final cols = set.toList()..sort();
    // Keep __source (if present) at the end
    cols.remove('__source');
    if (set.contains('__source')) cols.add('__source');
    return cols;
  }

  Widget _buildTable(BuildContext context, List<String> cols, List<Map<String, String>> data) {
    // Basic, readable table. If you want sticky headers later, we can swap in a custom grid.
    return DataTable(
      headingRowHeight: 48,
      dataRowMinHeight: 40,
      dataRowMaxHeight: 80,
      columns: cols.map((c) => DataColumn(label: Text(c, style: const TextStyle(fontWeight: FontWeight.bold)))).toList(),
      rows: data.map((r) {
        return DataRow(
          cells: cols.map((c) => DataCell(
            SizedBox(
              width: 220, // give cells breathing room; adjust to taste
              child: Text(r[c] ?? ''),
            ),
          )).toList(),
        );
      }).toList(),
    );
  }
}
