import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';

import '../services/asset_indexer.dart';
import '../widgets/nav_cards.dart';
import 'project_csv_browser.dart';
import 'project_sitemap_browser.dart';

class ProjectHubPage extends StatefulWidget {
  final List<ProjectAssets> projects;
  final ProjectAssets? initialProject;

  const ProjectHubPage({
    super.key,
    required this.projects,
    this.initialProject,
  });

  @override
  State<ProjectHubPage> createState() => _ProjectHubPageState();
}

class _ProjectHubPageState extends State<ProjectHubPage> {
  late ProjectAssets _selected;

  @override
  void initState() {
    super.initState();
    if (widget.initialProject != null) {
      _selected = widget.initialProject!;
    } else if (widget.projects.isNotEmpty) {
      _selected = widget.projects.first;
    } else {
      throw Exception('[ProjectHubPage] No project provided.');
    }
  }

  Future<int> _countRows(File file) async {
    try {
      final raw = await file.readAsString();
      final lines = const LineSplitter().convert(raw);
      if (lines.isEmpty) return 0;
      return lines.length - 1;
    } catch (_) {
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

  @override
  Widget build(BuildContext context) {
    final csvs = _selected.csvFiles;
    final maps = _selected.siteMapFiles ?? [];

    return Scaffold(
      appBar: AppBar(
        title: Text(_selected.name.replaceAll('_', ' ')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [
          FutureBuilder<int>(
            future: _totalSamples(csvs),
            builder: (context, snap) {
              final totalSamples = snap.data ?? 0;
              final subtitle = snap.connectionState == ConnectionState.done
                  ? '${csvs.length} CSV${csvs.length == 1 ? '' : 's'} • $totalSamples Samples'
                  : '${csvs.length} CSV${csvs.length == 1 ? '' : 's'} • Counting samples…';

              final item = NavItem(
                'Samples (CSV Viewer)',
                subtitle,
                Icons.table_view,
                '/projects/${_selected.name}/csvs',
                (_) => const SizedBox.shrink(),
              );

              return SizedBox(
                height: 140,
                width: double.infinity,
                child: NavCard(
                  item: item,
                  onOpenInline: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ProjectCsvBrowser(project: _selected),
                      ),
                    );
                  },
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 140,
            width: double.infinity,
            child: NavCard(
              item: NavItem(
                'Site Map + Heatmap',
                '${maps.length} map${maps.length == 1 ? '' : 's'}',
                Icons.map,
                '/projects/${_selected.name}/sitemaps',
                (_) => const SizedBox.shrink(),
              ),
              onOpenInline: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ProjectSitemapBrowser(
                      project: _selected,
                      allProjects: widget.projects,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
