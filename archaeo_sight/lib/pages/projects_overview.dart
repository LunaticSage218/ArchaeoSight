import 'package:flutter/material.dart';
import 'package:csv/csv.dart';

import '../services/asset_indexer.dart';
import 'project_hub.dart';
import '../widgets/nav_cards.dart';
import '../widgets/data_upload.dart';

class ProjectsOverviewPage extends StatefulWidget {
  const ProjectsOverviewPage({super.key});
  @override
  State<ProjectsOverviewPage> createState() => _ProjectsOverviewPageState();
}

class _ProjectsOverviewPageState extends State<ProjectsOverviewPage> {
  late Future<List<ProjectAssets>> _future;
  List<ProjectAssets> _cachedProjects = const [];
  int? _activeIndex;

  @override
  void initState() {
    super.initState();
    _future = AssetIndexer.listProjectAssets();
  }

  Future<void> _refresh() async {
    setState(() => _future = AssetIndexer.listProjectAssets());
  }

  void _openInline(int index) => setState(() => _activeIndex = index);

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _activeIndex == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _activeIndex != null) {
          setState(() => _activeIndex = null);
        }
      },
      child: Scaffold(
        body: FutureBuilder<List<ProjectAssets>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final projects = snap.data ?? const [];
            _cachedProjects = projects;

            if (projects.isEmpty) {
              return const Center(
                child: Text('No projects found in /files/projects/.'),
              );
            }

            final showingEmbedded = _activeIndex != null;
            if (showingEmbedded) {
              final idx = _activeIndex!.clamp(0, projects.length - 1);
              final project = projects[idx];
              return _EmbeddedHost(
                child: ProjectHubPage(
                  projects: projects,
                  initialProject: project,
                ),
              );
            }

            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                itemCount: projects.length,
                separatorBuilder: (_, __) => const SizedBox(height: 3),
                itemBuilder:
                    (_, i) => _ProjectNavRow(
                      project: projects[i],
                      onOpenInline: () => _openInline(i),
                    ),
              ),
            );
          },
        ),
        floatingActionButton: Stack(
          children: [
            Positioned(
              bottom: 1,
              left: 30,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [const AddFileButton()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProjectNavRow extends StatelessWidget {
  const _ProjectNavRow({required this.project, required this.onOpenInline});
  final ProjectAssets project;
  final VoidCallback onOpenInline;

  Future<_ProjectStats> _computeStats() async {
    final csvs = project.csvFiles;
    int rows = 0;
    final cols = <String>{};
    final converter = const CsvToListConverter(
      eol: '\n',
      shouldParseNumbers: false,
    );

    for (final file in csvs) {
      try {
        final raw = await file.readAsString();
        final table = converter.convert(raw);
        if (table.isEmpty) continue;

        for (final h in table.first.map((e) => e.toString())) {
          cols.add(h);
        }
        rows += (table.length > 1) ? (table.length - 1) : 0;
      } catch (e) {
        debugPrint('[_ProjectNavRow] Skipping ${file.path}: $e');
      }
    }

    return _ProjectStats(
      csvCount: csvs.length,
      rowCount: rows,
      uniqueCols: cols.length,
    );
  }

  @override
  Widget build(BuildContext context) {
    final baseTitle = project.name.replaceAll('_', ' ');
    return FutureBuilder<_ProjectStats>(
      future: _computeStats(),
      builder: (context, snap) {
        final s =
            (snap.connectionState == ConnectionState.done &&
                    snap.data != null &&
                    !snap.hasError)
                ? snap.data!
                : _ProjectStats(
                  csvCount: project.csvFiles.length,
                  rowCount: 0,
                  uniqueCols: 0,
                );

        final subtitle =
            snap.connectionState != ConnectionState.done
                ? 'Computing stats…'
                : snap.hasError
                ? 'Could not read project stats'
                : '${s.csvCount} CSV${s.csvCount == 1 ? '' : 's'} • ${s.rowCount} Samples';

        final item = NavItem(
          baseTitle,
          subtitle,
          Icons.folder,
          '/projects/${project.name}',
          (_) => ProjectHubPage(projects: [project], initialProject: project),
        );

        return SizedBox(
          height: 140,
          width: double.infinity,
          child: NavCard(item: item, onOpenInline: onOpenInline),
        );
      },
    );
  }
}

class _ProjectStats {
  final int csvCount;
  final int rowCount;
  final int uniqueCols;
  _ProjectStats({
    required this.csvCount,
    required this.rowCount,
    required this.uniqueCols,
  });
}

class _EmbeddedHost extends StatelessWidget {
  const _EmbeddedHost({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 200),
    switchInCurve: Curves.easeOut,
    switchOutCurve: Curves.easeIn,
    child: KeyedSubtree(key: ValueKey(child.hashCode), child: child),
  );
}
