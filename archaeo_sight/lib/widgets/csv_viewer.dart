// lib/widgets/csv_viewer.dart
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:csv/csv.dart';

import '../filters/filter_preset_controls.dart';
import '../filters/filter_presets.dart';

class CsvViewer extends StatefulWidget {
  final Uint8List csvBytes;
  final String? title;

  const CsvViewer({
    super.key,
    required this.csvBytes,
    this.title,
  });
  
  // Convenience named constructors — corrected (no super.key in redirecting)
  const CsvViewer.fromBytes({
    Key? key,
    required Uint8List bytes,
    String? title,
  }) : this(key: key, csvBytes: bytes, title: title);

  CsvViewer.fromString({
    Key? key,
    required String csvText,
    String? title,
  }) : this(
        key: key,
        csvBytes: Uint8List.fromList(csvText.codeUnits),
        title: title,
      );



  @override
  State<CsvViewer> createState() => _CsvViewerState();
}

class _CsvViewerState extends State<CsvViewer> {
  List<String> _headers = [];
  List<List<dynamic>> _rows = [];
  Set<String> _availableColumns = {};
  Set<String> _visibleColumns = {}; // current active filters

  bool _loading = true;
  String? _parseError;

  @override
  void initState() {
    super.initState();
    _loadCsv();
  }

  Future<void> _loadCsv() async {
    try {
      // Decode bytes to text; try utf8 first, fallback to latin1
      String text;
      try {
        text = utf8.decode(widget.csvBytes, allowMalformed: true);
      } catch (_) {
        text = latin1.decode(widget.csvBytes, allowInvalid: true);
      }

      // Parse CSV
      final rows = const CsvToListConverter(
        eol: '\n',
        shouldParseNumbers: false,
      ).convert(text);

      if (rows.isEmpty) {
        setState(() {
          _parseError = 'CSV appears empty.';
          _loading = false;
        });
        return;
      }

      // First row is header
      final headers = rows.first.map((e) => (e ?? '').toString().trim()).toList();
      final dataRows = rows.skip(1).toList();

      // Initialize sets
      final available = headers.toSet();
      final visible = headers.toSet(); // start with all; preset bar will apply default

      setState(() {
        _headers = headers;
        _rows = dataRows;
        _availableColumns = available;
        _visibleColumns = visible;
        _loading = false;
      });

      // Optional: auto-apply the default once if no selection saved (handled in the control)
      // The FilterPresetControls calls onChange when it applies a chosen preset.
    } catch (e) {
      setState(() {
        _parseError = 'Failed to parse CSV: $e';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_parseError != null) {
      return _ErrorCard(message: _parseError!);
    }
    if (_headers.isEmpty) {
      return const _ErrorCard(message: 'No header row found.');
    }

    final visible = _headers.where(_visibleColumns.contains).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Title
        if (widget.title != null && widget.title!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8.0),
            child: Text(
              widget.title!,
              style: theme.textTheme.titleLarge,
            ),
          ),

        // Preset controls (dropdown + save + delete). This will auto-apply the default preset once.
        FilterPresetControls(
          availableColumns: _availableColumns,
          selectedColumns: _visibleColumns,
          onChange: (newSet) {
            setState(() {
              // Ensure all entries are valid headers
              _visibleColumns = newSet.intersection(_availableColumns);
            });
          },
        ),
        const SizedBox(height: 8),

        // Manual toggles (chips) to refine the visible set before saving as a preset
        _ColumnChips(
          headers: _headers,
          visible: _visibleColumns,
          onToggled: (col, isOn) {
            setState(() {
              if (isOn) {
                _visibleColumns.add(col);
              } else {
                _visibleColumns.remove(col);
              }
            });
          },
        ),

        const SizedBox(height: 8),

        // Table
        Expanded(
          child: _CsvTable(
            headers: visible,
            allHeaders: _headers,
            rows: _rows,
          ),
        ),
      ],
    );
  }
}

/// Compact chip row for toggling columns on/off.
class _ColumnChips extends StatelessWidget {
  final List<String> headers;
  final Set<String> visible;
  final void Function(String col, bool enabled) onToggled;

  const _ColumnChips({
    required this.headers,
    required this.visible,
    required this.onToggled,
  });

  @override
  Widget build(BuildContext context) {
    if (headers.isEmpty) return const SizedBox.shrink();

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: headers.map((h) {
          final on = visible.contains(h);
          return Padding(
            padding: const EdgeInsets.only(right: 6.0),
            child: FilterChip(
              label: Text(h),
              selected: on,
              onSelected: (sel) => onToggled(h, sel),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// Horizontally scrollable DataTable backed by parsed CSV data.
class _CsvTable extends StatelessWidget {
  final List<String> headers;     // visible
  final List<String> allHeaders;  // full header list for indexing
  final List<List<dynamic>> rows;

  const _CsvTable({
    required this.headers,
    required this.allHeaders,
    required this.rows,
  });

  @override
  Widget build(BuildContext context) {
    if (headers.isEmpty) {
      return const Center(child: Text('No columns selected.'));
    }

    // Map header -> index in the original CSV for fast access
    final idx = <int>[];
    for (final h in headers) {
      final i = allHeaders.indexOf(h);
      if (i >= 0) idx.add(i);
    }

    return Scrollbar(
      thumbVisibility: true,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 600),
          child: Scrollbar(
            thumbVisibility: true,
            child: SingleChildScrollView(
              child: DataTable(
                columns: headers.map((h) => DataColumn(label: Text(h))).toList(),
                rows: rows.map((r) {
                  final cells = idx.map((i) {
                    final v = (i < r.length) ? r[i] : '';
                    // Prevent very long strings from blowing up row height
                    final s = v?.toString() ?? '';
                    return DataCell(Text(s));
                  }).toList();
                  return DataRow(cells: cells);
                }).toList(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  final String message;
  const _ErrorCard({required this.message});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.errorContainer,
      margin: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Text(
          message,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onErrorContainer,
          ),
        ),
      ),
    );
  }
}
