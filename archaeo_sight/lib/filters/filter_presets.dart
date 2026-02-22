import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Normalizes column names to improve matching across typos/abbreviations.
String normalizeElement(String s) {
  final x = s.toLowerCase().trim();
  final onlyLetters = x.replaceAll(RegExp(r'[^a-z]'), '');

  // Common abbrev → element
  if (onlyLetters == 'cu') return 'copper';
  if (onlyLetters == 'k') return 'potassium';
  if (onlyLetters == 'ca') return 'calcium';
  if (onlyLetters == 'p') return 'phosphorus';

  return onlyLetters;
}

class FilterPreset {
  final String name;
  final Set<String> includeColumnsNormalized;

  FilterPreset({
    required this.name,
    required Set<String> includeColumns,
  }) : includeColumnsNormalized = includeColumns.map(normalizeElement).toSet();

  Map<String, dynamic> toJson() => {
        'name': name,
        'include': includeColumnsNormalized.toList(),
      };

  static FilterPreset fromJson(Map<String, dynamic> j) => FilterPreset(
        name: j['name'] as String,
        includeColumns:
            (j['include'] as List).map((e) => e as String).toSet(),
      );
}

/// Stores presets in SharedPreferences as a JSON array under one key.
/// Also stores the selected preset name separately for quick recall.
class FilterPresetStore {
  static const _kPresets = 'csv_filter_presets_v1';
  static const _kSelected = 'csv_filter_selected_v1';

  static Future<List<FilterPreset>> loadPresets() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kPresets);
    if (raw == null || raw.isEmpty) {
      final defaults = _defaultPresets();
      await _saveAll(defaults);
      return defaults;
    }
    final list = jsonDecode(raw) as List;
    return list
        .map((e) => FilterPreset.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  static Future<void> _saveAll(List<FilterPreset> presets) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kPresets,
      jsonEncode(presets.map((p) => p.toJson()).toList()),
    );
  }

  static Future<void> savePreset(FilterPreset preset) async {
    final all = await loadPresets();
    final i = all.indexWhere((p) => p.name == preset.name);
    if (i >= 0) {
      all[i] = preset;
    } else {
      all.add(preset);
    }
    await _saveAll(all);
  }

  static Future<void> deletePreset(String name) async {
    final all = await loadPresets();
    all.removeWhere((p) => p.name == name);
    await _saveAll(all);
    final prefs = await SharedPreferences.getInstance();
    final sel = prefs.getString(_kSelected);
    if (sel == name) {
      await prefs.remove(_kSelected);
    }
  }

  static Future<String?> getSelectedName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kSelected);
  }

  static Future<void> setSelectedName(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSelected, name);
  }

  static List<FilterPreset> _defaultPresets() {
    return [
      FilterPreset(
        name: 'Default (Core Elements)',
        includeColumns: {
          'copper',
          'potassium',
          'calcium',
          'phosphorus',
        },
      ),
    ];
  }
}
