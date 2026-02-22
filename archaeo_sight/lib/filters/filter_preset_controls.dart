import 'package:flutter/material.dart';
import 'filter_presets.dart';

/// A small control row: dropdown for presets + "Save as..." + (optional) delete.
/// - availableColumns: actual CSV columns (raw labels)
/// - selectedColumns: currently included columns (raw labels)
/// - onChange: called when a preset is picked or saved
class FilterPresetControls extends StatefulWidget {
  final Set<String> availableColumns;
  final Set<String> selectedColumns;
  final ValueChanged<Set<String>> onChange;
  final bool showDeleteButton;

  const FilterPresetControls({
    super.key,
    required this.availableColumns,
    required this.selectedColumns,
    required this.onChange,
    this.showDeleteButton = true,
  });

  @override
  State<FilterPresetControls> createState() => _FilterPresetControlsState();
}

class _FilterPresetControlsState extends State<FilterPresetControls> {
  List<FilterPreset> _presets = [];
  String? _selectedName;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final ps = await FilterPresetStore.loadPresets();
    String? sel = await FilterPresetStore.getSelectedName();

    // If nothing selected yet, auto-apply the default once
    sel ??= ps.isNotEmpty ? ps.first.name : null;

    setState(() {
      _presets = ps;
      _selectedName = sel;
      _loading = false;
    });

    // If we have a selected preset, apply it to the page
    final chosen = ps.where((p) => p.name == sel).cast<FilterPreset?>().firstOrNull;
    if (chosen != null) {
      _applyPreset(chosen);
    }
  }

  void _applyPreset(FilterPreset preset) {
    // Map normalized names back against available columns
    final includeSet = <String>{};
    final normalizedAvail = {
      for (final c in widget.availableColumns) normalizeElement(c): c
    };
    for (final n in preset.includeColumnsNormalized) {
      final raw = normalizedAvail[n];
      if (raw != null) includeSet.add(raw);
    }
    // If nothing matched (labels differ), try contains-based fallback
    if (includeSet.isEmpty) {
      for (final c in widget.availableColumns) {
        final nc = normalizeElement(c);
        if (preset.includeColumnsNormalized.contains(nc)) includeSet.add(c);
      }
    }
    widget.onChange(includeSet);
  }

  Future<void> _saveAsDialog() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save current filters as…'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Preset name',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;

    final preset = FilterPreset(
      name: name,
      includeColumns: widget.selectedColumns,
    );
    await FilterPresetStore.savePreset(preset);
    await FilterPresetStore.setSelectedName(name);

    final ps = await FilterPresetStore.loadPresets();
    setState(() {
      _presets = ps;
      _selectedName = name;
    });
  }

  Future<void> _deleteSelected() async {
    final sel = _selectedName;
    if (sel == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete preset?'),
        content: Text('Delete "$sel"? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton.tonal(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;

    await FilterPresetStore.deletePreset(sel);
    final ps = await FilterPresetStore.loadPresets();
    await FilterPresetStore.setSelectedName(ps.isNotEmpty ? ps.first.name : '');
    setState(() {
      _presets = ps;
      _selectedName = ps.isNotEmpty ? ps.first.name : null;
    });
    if (_selectedName != null) {
      _applyPreset(ps.first);
    } else {
      widget.onChange(widget.availableColumns); // show all if nothing selected
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const SizedBox(height: 48, child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
    }

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        DropdownButton<String>(
          value: _selectedName,
          hint: const Text('Choose filter preset'),
          items: _presets
              .map((p) => DropdownMenuItem(value: p.name, child: Text(p.name)))
              .toList(),
          onChanged: (v) async {
            setState(() => _selectedName = v);
            if (v == null) return;
            await FilterPresetStore.setSelectedName(v);
            final chosen = _presets.firstWhere((p) => p.name == v);
            _applyPreset(chosen);
          },
        ),
        FilledButton.icon(
          onPressed: _saveAsDialog,
          icon: const Icon(Icons.save),
          label: const Text('Save current as…'),
        ),
        if (widget.showDeleteButton && _selectedName != null)
          IconButton(
            tooltip: 'Delete selected preset',
            onPressed: _deleteSelected,
            icon: const Icon(Icons.delete),
          ),
      ],
    );
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
