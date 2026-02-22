import 'dart:typed_data';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:csv/csv.dart';

import '../services/asset_indexer.dart';
import '../widgets/csv_viewer.dart';
import '../widgets/nav_cards.dart';

class ProjectCsvBrowser extends StatelessWidget {
  final ProjectAssets project;
  const ProjectCsvBrowser({super.key, required this.project});

  Future<Uint8List> _loadFileBytes(File file) async {
    return await file.readAsBytes();
  }

  Future<Uint8List> _mergeAllCsvsToBytes(List<File> files) async {
    if (files.isEmpty) return Uint8List.fromList(const <int>[]);
    if (files.length == 1) return _loadFileBytes(files.first);

    final converter = const CsvToListConverter(eol: '\n', shouldParseNumbers: false);
    final tables = <List<List<dynamic>>>[];

    for (final file in files) {
      final raw = await file.readAsString();
      final table = converter.convert(raw);
      if (table.isNotEmpty) tables.add(table);
    }

    if (tables.isEmpty) return Uint8List.fromList(const <int>[]);

    final headers = <String>[];
    final seen = <String>{};
    for (final t in tables) {
      for (final h in t.first.map((e) => e.toString())) {
        if (seen.add(h)) headers.add(h);
      }
    }

    final merged = <List<dynamic>>[headers];
    for (final t in tables) {
      final srcHeaders = t.first.map((e) => e.toString()).toList();
      for (final row in t.skip(1)) {
        final map = <String, String>{};
        for (int i = 0; i < srcHeaders.length; i++) {
          map[srcHeaders[i]] = i < row.length ? row[i].toString() : '';
        }
        merged.add(headers.map((h) => map[h] ?? '').toList());
      }
    }

    final csvStr = const ListToCsvConverter().convert(merged);
    return Uint8List.fromList(utf8.encode(csvStr));
  }

  Future<int> _countRows(File file) async {
    try {
      final raw = await file.readAsString();
      final lines = const LineSplitter().convert(raw);
      if (lines.isEmpty) return 0;
      return lines.length - 1;
    } catch (e) {
      debugPrint('[_countRows] Error reading ${file.path}: $e');
      return 0;
    }
  }

  Future<int> _totalSamples(List<File> files) async {
    int total = 0;
    for (final file in files) {
      total += await _countRows(file);
    }
    return total;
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
    final files = project.csvFiles;
    final mergedPath = '/storage/emulated/0/Documents/merged/${project.name}_merged.csv';
    final mergedFile = File(mergedPath);

    if (files.isEmpty && !mergedFile.existsSync()) {
      return Scaffold(
        appBar: AppBar(title: Text(project.name)),
        body: const Center(child: Text('This project has no CSV files.')),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(project.name.replaceAll('_', ' '))),
      body: FutureBuilder<int>(
        future: _totalSamples(files),
        builder: (context, snap) {
          final totalSamples = snap.data ?? 0;
          final totalCsvs = files.length;

          final List<Widget> cards = [];

          if (mergedFile.existsSync()) {
            cards.add(
              SizedBox(
                height: 140,
                width: double.infinity,
                child: NavCard(
                  item: NavItem(
                    'Cleaned Merged CSV',
                    'Saved to Documents • ${project.name}_merged.csv',
                    Icons.table_view,
                    '/documents/merged/${project.name}_merged.csv',
                        (_) => const SizedBox.shrink(),
                  ),
                  onOpenInline: () async {
                    final bytes = await _loadFileBytes(mergedFile);
                    if (context.mounted) {
                      _openCsv(context, '${project.name} — Cleaned Merged', bytes);
                    }
                  },
                ),
              ),
            );
          }

          // Optional: keep dynamic merge card
          final mergedSubtitle = snap.connectionState == ConnectionState.done
              ? '$totalCsvs CSV${totalCsvs == 1 ? '' : 's'} • $totalSamples Samples'
              : 'Loading sample count…';

          final mergedItem = NavItem(
            'View all data (merged)',
            mergedSubtitle,
            Icons.table_view,
            '/projects/${project.name}/merged',
                (_) => const SizedBox.shrink(),
          );

          cards.add(
            SizedBox(
              height: 140,
              width: double.infinity,
              child: NavCard(
                item: mergedItem,
                onOpenInline: () async {
                  final bytes = await _mergeAllCsvsToBytes(files);
                  if (context.mounted) {
                    _openCsv(context, '${project.name} — All CSVs', bytes);
                  }
                },
              ),
            ),
          );

          // Individual CSV cards
          for (final file in files) {
            final fileName = file.path.split('/').last;
            final displayName = fileName.contains('__') ? fileName.split('__').last : fileName;

            cards.add(
              FutureBuilder<int>(
                future: _countRows(file),
                builder: (context, snap) {
                  final rows = snap.data ?? 0;
                  final subtitle = snap.connectionState == ConnectionState.done
                      ? '$rows row${rows == 1 ? '' : 's'}'
                      : 'Counting rows…';

                  final item = NavItem(
                    displayName,
                    subtitle,
                    Icons.insert_drive_file,
                    '/projects/${project.name}/$fileName',
                        (_) => const SizedBox.shrink(),
                  );

                  return SizedBox(
                    height: 140,
                    width: double.infinity,
                    child: NavCard(
                      item: item,
                      onOpenInline: () async {
                        final bytes = await _loadFileBytes(file);
                        if (context.mounted) {
                          _openCsv(context, '${project.name} — $displayName', bytes);
                        }
                      },
                    ),
                  );
                },
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            itemCount: cards.length,
            separatorBuilder: (_, __) => const SizedBox(height: 3),
            itemBuilder: (_, i) => cards[i],
          );
        },
      ),
    );
  }
}
