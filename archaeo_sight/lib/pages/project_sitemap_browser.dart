import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

import '../services/asset_indexer.dart';
import '../widgets/nav_cards.dart';
import 'site_map_viewer.dart';

class ProjectSitemapBrowser extends StatelessWidget {
  final ProjectAssets project;
  final List<ProjectAssets> allProjects;

  const ProjectSitemapBrowser({
    super.key,
    required this.project,
    required this.allProjects,
  });

  bool _isImage(File f) {
    final l = f.path.toLowerCase();
    return l.endsWith('.png') || l.endsWith('.jpg') || l.endsWith('.jpeg') || l.endsWith('.webp');
  }

  Future<Uint8List?> _loadBytes(File file) async {
    try {
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  Future<ui.Size?> _imageSize(File file) async {
    try {
      final bytes = await _loadBytes(file);
      if (bytes == null || bytes.isEmpty) return null;
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      return ui.Size(
        frame.image.width.toDouble(),
        frame.image.height.toDouble(),
      );
    } catch (_) {
      return null;
    }
  }

  String _dimsText(ui.Size s) => '${s.width.toStringAsFixed(0)}×${s.height.toStringAsFixed(0)}';

  ProjectRef _toProjectRef(ProjectAssets p) {
    final slug = p.name.replaceAll(' ', '_');
    return ProjectRef(id: slug, name: p.name, slug: slug);
  }

  List<ProjectRef> _allRefs(List<ProjectAssets> ps) => ps.map(_toProjectRef).toList();

  void _openViewer(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SiteMapViewerPage(
          projects: _allRefs(allProjects),
          initialProject: _toProjectRef(project),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final files = (project.siteMapFiles ?? <File>[])
        .cast<File>()
        .where(_isImage)
        .toList();

    if (files.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(project.name.replaceAll('_', ' '))),
        body: const Center(child: Text('This project has no site maps.')),
      );
    }

    final List<Widget> cards = [];

    for (final file in files) {
      final displayName = file.path.split('/').last;

      cards.add(
        FutureBuilder<ui.Size?>(
          future: _imageSize(file),
          builder: (context, snap) {
            final subtitle = (snap.connectionState == ConnectionState.done && snap.data != null)
                ? 'Image • ${_dimsText(snap.data!)}'
                : (snap.connectionState == ConnectionState.done ? 'Image' : 'Loading preview…');

            final item = NavItem(
              displayName,
              subtitle,
              Icons.map,
              '/projects/${project.name}/$displayName',
              (_) => const SizedBox.shrink(),
            );

            return SizedBox(
              height: 140,
              width: double.infinity,
              child: NavCard(
                item: item,
                onOpenInline: () => _openViewer(context),
              ),
            );
          },
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(project.name.replaceAll('_', ' '))),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        itemCount: cards.length,
        separatorBuilder: (_, __) => const SizedBox(height: 3),
        itemBuilder: (_, i) => cards[i],
      ),
    );
  }
}
