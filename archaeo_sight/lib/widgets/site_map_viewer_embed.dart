// lib/pages/site_map_viewer_embed.dart

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

import '../heatmap/heatmap_config.dart';
import '../heatmap/heatmap_generator.dart';
import '../heatmap/heatmap_painter.dart';

/// --- Public embed widget -----------------------------------------------------

class SiteMapViewerEmbed extends StatefulWidget {
  /// preselect a project by id (folder name or asset basename).
  final String? initialProjectId;

  /// fixed height for the viewer box (helpful when embedding in lists).
  final double? height;

  /// Show the toolbar (reset/fit/rotate + picker).
  final bool showControls;

  const SiteMapViewerEmbed({
    super.key,
    this.initialProjectId,
    this.height,
    this.showControls = true,
  });

  @override
  State<SiteMapViewerEmbed> createState() => _SiteMapViewerEmbedState();
}

/// --- Internal model ---------------------------------------------------------

class ProjectRef {
  final String id; // documents folder name OR asset basename
  final String name; // display name
  final String? slug; // preferred basename for files
  const ProjectRef({required this.id, required this.name, this.slug});

  String get imageBasename {
    final base = (slug?.trim().isNotEmpty == true) ? slug!.trim() : name.trim();
    return base
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_\-]+'), '_'); // filesystem-safe
  }
}

enum _ImageKind { file, asset, missing }

class _ResolvedImage {
  final _ImageKind kind;
  final File? file;
  final String? assetPath;
  final List<String> triedFiles;
  final List<String> triedAssets;

  _ResolvedImage._(
    this.kind,
    this.file,
    this.assetPath,
    this.triedFiles,
    this.triedAssets,
  );

  factory _ResolvedImage.file(File f) =>
      _ResolvedImage._(_ImageKind.file, f, null, const [], const []);
  factory _ResolvedImage.asset(String a) =>
      _ResolvedImage._(_ImageKind.asset, null, a, const [], const []);
  factory _ResolvedImage.missing({
    required List<String> triedFiles,
    required List<String> triedAssets,
  }) =>
      _ResolvedImage._(
        _ImageKind.missing,
        null,
        null,
        triedFiles,
        triedAssets,
      );
}

/// --- State ------------------------------------------------------------------

class _SiteMapViewerEmbedState extends State<SiteMapViewerEmbed> {
  static const _candidateExts = ['png', 'jpg', 'jpeg'];

  final TransformationController _tc = TransformationController();
  double _rotationTurns = 0.0;
  List<ProjectRef> _projects = const [];
  ProjectRef? _selected;
  Future<_ResolvedImage>? _imageFuture;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    final discovered = await _discoverProjects();
    ProjectRef? initial;

    if (discovered.isNotEmpty) {
      if (widget.initialProjectId != null) {
        initial = discovered.firstWhere(
          (p) => p.id == widget.initialProjectId,
          orElse: () => discovered.first,
        );
      } else {
        initial = discovered.first;
      }
    }

    setState(() {
      _projects = discovered;
      _selected = initial;
      _rotationTurns = 0.0;
      _tc.value = Matrix4.identity();
      _imageFuture = (initial != null) ? _resolveImage(initial) : null;
    });
  }

  void _onProjectChanged(ProjectRef p) {
    setState(() {
      _selected = p;
      _rotationTurns = 0.0;
      _tc.value = Matrix4.identity();
      _imageFuture = _resolveImage(p);
    });
  }

  void _resetView() {
    setState(() {
      _tc.value = Matrix4.identity();
      _rotationTurns = 0.0;
    });
  }

  void _fitToScreen() => _resetView();

  void _rotateQuarter() {
    setState(() {
      _rotationTurns = (_rotationTurns + 0.25) % 1.0;
    });
  }

  /// --- Discovery ------------------------------------------------------------

  Future<List<ProjectRef>> _discoverProjects() async {
    final List<ProjectRef> out = [];

    // 1. Look in documents: projects/<id>/sitemaps/<basename>.(png|jpg|jpeg)
    try {
      final docs = await getApplicationDocumentsDirectory();
      final projectsDir = Directory('${docs.path}/projects');
      if (await projectsDir.exists()) {
        final projDirs = projectsDir
            .listSync()
            .whereType<Directory>()
            .where((d) => Directory('${d.path}/sitemaps').existsSync());

        for (final d in projDirs) {
          final id = d.uri.pathSegments.isNotEmpty
              ? d.uri.pathSegments.where((s) => s.isNotEmpty).last
              : d.path.split(Platform.pathSeparator).last;

          final smDir = Directory('${d.path}/sitemaps');
          final img = smDir
              .listSync()
              .whereType<File>()
              .firstWhere(
                (f) => _candidateExts.any(
                  (e) => f.path.toLowerCase().endsWith('.$e'),
                ),
                orElse: () => File(''),
              );

          if (img.path.isNotEmpty) {
            // Use first found image name as slug/display seed
            final base = _basenameNoExt(img.path);
            final display = _prettify(base);
            out.add(ProjectRef(id: id, name: display, slug: base));
          }
        }
      }
    } catch (_) {
      // ignore discovery errors in docs
    }

    // 2. Look in bundled assets: assets/sitemaps/<basename>.(png|jpg|jpeg)
    try {
      final manifest = await rootBundle.loadString('AssetManifest.json');
      final Map<String, dynamic> map =
          json.decode(manifest) as Map<String, dynamic>;
      final assetKeys = map.keys.where((k) {
        final lk = k.toLowerCase();
        return lk.startsWith('assets/sitemaps/') &&
            _candidateExts.any((e) => lk.endsWith('.$e'));
      });

      // De-dupe basenames so .png / .jpg don't double-create
      final seen = <String>{};
      for (final k in assetKeys) {
        final base = _basenameNoExt(k);
        if (seen.add(base)) {
          final display = _prettify(base);
          out.add(ProjectRef(id: base, name: display, slug: base));
        }
      }
    } catch (_) {
      // AssetManifest may not exist in tests/etc.
    }

    // Sort for stable UI
    out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return out;
  }

  String _basenameNoExt(String path) {
    final leaf = path.split(Platform.pathSeparator).last;
    final i = leaf.lastIndexOf('.');
    return (i > 0) ? leaf.substring(0, i) : leaf;
  }

  String _prettify(String snakeOrSlug) {
    final s = snakeOrSlug.replaceAll(RegExp(r'[_\-]+'), ' ').trim();
    if (s.isEmpty) return 'Project';
    return s[0].toUpperCase() + s.substring(1);
  }

  /// --- Image resolution -----------------------------------------------------

  Future<_ResolvedImage> _resolveImage(ProjectRef p) async {
    final base = p.imageBasename;

    // Check local documents first
    final docs = await getApplicationDocumentsDirectory();
    final fileCandidates = <File>[
      for (final ext in _candidateExts)
        File('${docs.path}/projects/${p.id}/sitemaps/$base.$ext')
    ];
    for (final f in fileCandidates) {
      if (await f.exists()) return _ResolvedImage.file(f);
    }

    // Then check bundled assets
    final triedAssets = <String>[];
    try {
      final manifest = await rootBundle.loadString('AssetManifest.json');
      final Map<String, dynamic> map =
          json.decode(manifest) as Map<String, dynamic>;
      for (final ext in _candidateExts) {
        final key = 'assets/sitemaps/$base.$ext';
        triedAssets.add(key);
        if (map.containsKey(key)) {
          // Verify loadable
          await rootBundle.load(key);
          return _ResolvedImage.asset(key);
        }
      }
    } catch (_) {
      // ignore and fall through
    }

    return _ResolvedImage.missing(
      triedFiles: fileCandidates.map((f) => f.path).toList(),
      triedAssets: triedAssets,
    );
  }

  Future<Size> _imageSizeFromProvider(ImageProvider provider) async {
    final c = Completer<Size>();
    final stream = provider.resolve(const ImageConfiguration());
    late ImageStreamListener l;
    l = ImageStreamListener((ImageInfo info, bool _) {
      final w = info.image.width.toDouble();
      final h = info.image.height.toDouble();
      c.complete(Size(w, h));
      stream.removeListener(l);
    }, onError: (dynamic err, StackTrace? st) {
      if (!c.isCompleted) {
        c.completeError(err, st);
      }
      stream.removeListener(l);
    });
    stream.addListener(l);
    return c.future;
  }

  /// --- Sample Point Loader (stub for now) -----------------------------------
  ///
  /// THIS is where you plug in project-specific measured points
  /// from pXRF/GPS/etc. Coordinates must be in 0..gridSize-1.
  List<SamplePoint> _loadSamplePointsForProject(ProjectRef p) {
    // You can branch by p.id, p.slug, whatever.
    return const <SamplePoint>[
      SamplePoint(10, 10, 50.0),
      SamplePoint(40, 42, 80.0),
      SamplePoint(75, 20, 30.0),
    ];
  }

  /// --- Build ---------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final viewer = _buildViewer(context);

    if (widget.height != null) {
      return SizedBox(height: widget.height, child: viewer);
    }
    return viewer;
  }

  Widget _buildViewer(BuildContext context) {
    if (_selected == null) {
      if (_projects.isEmpty) {
        return const _EmptyPane(
          title: 'No site maps found',
          details: '',
        );
      }
      return const Center(child: CircularProgressIndicator());
    }

    final topBar = widget.showControls
        ? _TopControls(
            projects: _projects,
            selected: _selected!,
            onChanged: _onProjectChanged,
            onReset: _resetView,
            onFit: _fitToScreen,
            onRotate: _rotateQuarter,
          )
        : const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showControls) topBar,
        Expanded(
          child: FutureBuilder<_ResolvedImage>(
            future: _imageFuture,
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError) {
                return _ErrorPane(
                  title: 'Failed to load site map',
                  details: snap.error.toString(),
                );
              }
              final resolved = snap.data!;
              if (resolved.kind == _ImageKind.missing) {
                return _MissingPane(
                  project: _selected!,
                  triedFiles: resolved.triedFiles,
                  triedAssets: resolved.triedAssets,
                );
              }

              // Figure out base image provider
              final ImageProvider provider =
                  (resolved.kind == _ImageKind.file)
                      ? FileImage(resolved.file!)
                      : AssetImage(resolved.assetPath!) as ImageProvider;

              // We need actual pixel size to size our overlay correctly
              return FutureBuilder<Size>(
                future: _imageSizeFromProvider(provider),
                builder: (context, sizeSnap) {
                  if (sizeSnap.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final imgSize = sizeSnap.data ?? const Size(0, 0);
                  if (imgSize.width == 0 || imgSize.height == 0) {
                    return const Center(
                      child: Text('Could not read image size.'),
                    );
                  }

                  // 1. Load sample points for this project
                  final samplePoints =
                      _loadSamplePointsForProject(_selected!);

                  // 2. Generate the heat grid from those points
                  final cfg = HeatmapConfig(
                    gridSize: 100,
                    maxValue: 100.0,
                    stampRadius: 3.5,
                    neighborFalloff: 0.8,
                    minPropagationCutoff: 0.10,
                    includeDiagonals: true,
                  );
                  final heatResult = generateHeatmap(
                    samples: samplePoints,
                    config: cfg,
                  );

                  // 3. Base image widget sized to its intrinsic dimensions
                  final imgWidget = (resolved.kind == _ImageKind.file)
                      ? Image.file(
                          resolved.file!,
                          filterQuality: FilterQuality.medium,
                          width: imgSize.width,
                          height: imgSize.height,
                          fit: BoxFit.fill,
                        )
                      : Image.asset(
                          resolved.assetPath!,
                          filterQuality: FilterQuality.medium,
                          width: imgSize.width,
                          height: imgSize.height,
                          fit: BoxFit.fill,
                        );

                  // 4. Heat overlay painted at same size
                  final heatOverlay = CustomPaint(
                    painter: HeatmapPainter(
                      heat: heatResult.heat,
                      maxVal: cfg.maxValue,
                      debugGridLines: false,
                    ),
                    size: imgSize,
                  );

                  // 5. Combine and allow zoom/rotate
                  final content = RotatedBox(
                    quarterTurns: (_rotationTurns * 4).round() % 4,
                    child: Center(
                      child: SizedBox(
                        width: imgSize.width,
                        height: imgSize.height,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            imgWidget,
                            IgnorePointer(child: heatOverlay),
                          ],
                        ),
                      ),
                    ),
                  );

                  return Container(
                    color: Theme.of(context).colorScheme.surface,
                    child: Stack(
                      children: [
                        const _GridBackground(),
                        InteractiveViewer(
                          minScale: 0.25,
                          maxScale: 8.0,
                          boundaryMargin: const EdgeInsets.all(256),
                          transformationController: _tc,
                          child: content,
                        ),
                        Positioned(
                          right: 12,
                          bottom: 12,
                          child: _ScaleChip(controller: _tc),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

/// --- Small UI parts ---------------------------------------------------------

class _TopControls extends StatelessWidget {
  final List<ProjectRef> projects;
  final ProjectRef selected;
  final ValueChanged<ProjectRef> onChanged;
  final VoidCallback onReset;
  final VoidCallback onFit;
  final VoidCallback onRotate;

  const _TopControls({
    required this.projects,
    required this.selected,
    required this.onChanged,
    required this.onReset,
    required this.onFit,
    required this.onRotate,
  });

  @override
  Widget build(BuildContext context) {
    final dd = DropdownButton<ProjectRef>(
      value: selected,
      items: projects
          .map(
            (p) => DropdownMenuItem<ProjectRef>(
              value: p,
              child: Text(p.name, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: (p) {
        if (p != null) onChanged(p);
      },
      underline: const SizedBox.shrink(),
    );

    return Material(
      color: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Reset view',
              onPressed: onReset,
              icon: const Icon(Icons.restore),
            ),
            IconButton(
              tooltip: 'Fit to screen',
              onPressed: onFit,
              icon: const Icon(Icons.fit_screen),
            ),
            IconButton(
              tooltip: 'Rotate 90°',
              onPressed: onRotate,
              icon: const Icon(Icons.rotate_90_degrees_ccw),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  border: Border.all(
                      color: Theme.of(context).dividerColor),
                  borderRadius: BorderRadius.circular(8),
                ),
                height: 40,
                alignment: Alignment.centerLeft,
                child: dd,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MissingPane extends StatelessWidget {
  final ProjectRef project;
  final List<String> triedFiles;
  final List<String> triedAssets;

  const _MissingPane({
    required this.project,
    required this.triedFiles,
    required this.triedAssets,
  });

  @override
  Widget build(BuildContext context) {
    final base = project.imageBasename;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: ListView(
        children: [
          const SizedBox(height: 16),
          Icon(Icons.image_not_supported,
              size: 56, color: Colors.grey[600]),
          const SizedBox(height: 12),
          Text(
            'No site map image found for “${project.name}”.',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            'Expected filenames:\n'
            '  • $base.png  • $base.jpg  • $base.jpeg',
          ),
          const SizedBox(height: 12),
          const Text('Looked in:'),
          const SizedBox(height: 8),
          const Text(
            'Local files:',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          ...triedFiles.map((p) => Text('  • $p')),
          const SizedBox(height: 8),
          const Text(
            'Assets:',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          ...triedAssets.map((p) => Text('  • $p')),
        ],
      ),
    );
  }
}

class _EmptyPane extends StatelessWidget {
  final String title;
  final String details;

  const _EmptyPane({
    required this.title,
    required this.details,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.map_outlined,
                size: 56, color: Colors.grey),
            const SizedBox(height: 8),
            Text(title,
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            SelectableText(
              details,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorPane extends StatelessWidget {
  final String title;
  final String details;
  const _ErrorPane({required this.title, required this.details});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline,
                size: 56, color: Colors.redAccent),
            const SizedBox(height: 8),
            Text(title,
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(details, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

/// Light grid background for spatial context
class _GridBackground extends StatelessWidget {
  const _GridBackground();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _GridPainter(
        major: 200,
        minor: 50,
        lineColor: Theme.of(context)
            .dividerColor
            .withValues(alpha: 0.35),
        thickColor: Theme.of(context)
            .dividerColor
            .withValues(alpha: 0.7),
      ),
      size: Size.infinite,
    );
  }
}

class _GridPainter extends CustomPainter {
  final double major;
  final double minor;
  final Color lineColor;
  final Color thickColor;
  const _GridPainter({
    required this.major,
    required this.minor,
    required this.lineColor,
    required this.thickColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final minorPaint =
        Paint()..color = lineColor..strokeWidth = 1;
    final majorPaint =
        Paint()..color = thickColor..strokeWidth = 1.5;

    for (double x = 0; x <= size.width; x += minor) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        (x % major == 0) ? majorPaint : minorPaint,
      );
    }
    for (double y = 0; y <= size.height; y += minor) {
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        (y % major == 0) ? majorPaint : minorPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter oldDelegate) =>
      oldDelegate.major != major ||
      oldDelegate.minor != minor ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.thickColor != thickColor;
}

class _ScaleChip extends StatefulWidget {
  final TransformationController controller;
  const _ScaleChip({required this.controller});

  @override
  State<_ScaleChip> createState() => _ScaleChipState();
}

class _ScaleChipState extends State<_ScaleChip> {
  late final VoidCallback _listener;
  double _scale = 1.0;

  @override
  void initState() {
    super.initState();
    _listener = () {
      final m = widget.controller.value;
      setState(() => _scale = m.getMaxScaleOnAxis());
    };
    widget.controller.addListener(_listener);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Chip(
      label: Text('${_scale.toStringAsFixed(2)}x'),
      avatar: const Icon(Icons.zoom_in_map),
    );
  }
}
