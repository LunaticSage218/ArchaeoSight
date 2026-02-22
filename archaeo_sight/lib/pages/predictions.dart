import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/services.dart' show rootBundle;
import 'package:file_picker/file_picker.dart';
import 'package:csv/csv.dart';

import 'package:archaeo_sight/services/asset_indexer.dart';

import 'package:archaeo_sight/heatmap/heatmap_config.dart';
import 'package:archaeo_sight/heatmap/heatmap_generator.dart';
import 'package:archaeo_sight/heatmap/heatmap_painter.dart';

// ============================================================================
// PREDICTION PAGE
// ============================================================================

class PredictionPage extends StatefulWidget {
  const PredictionPage({super.key});

  @override
  State<PredictionPage> createState() => _PredictionPageState();
}

class _PredictionPageState extends State<PredictionPage> {
  bool _isLoading = false;
  String _status = 'Select a CSV file to begin.';
  String? _errorMessage;
  final List<Map<String, dynamic>> _results = [];
  PXRFMaterialClassifier? _classifier;

  // Selected CSV file (choose before running predictions)
  List<ProjectAssets> _projects = [];
  ProjectAssets? _selectedProject;
  File? _selectedCsvFile;
  String? _selectedCsvName;

  // Toggle between binary (soil vs non-soil) and multiclass view (null until chosen)
  bool? _useBinary;

  // Show JSON details
  bool _showJsonDetails = false;

  // Coordinate transformation inputs
  final TextEditingController _nwLatController = TextEditingController();
  final TextEditingController _nwLngController = TextEditingController();
  final TextEditingController _spacingController = TextEditingController(text: '1.0');
  final TextEditingController _layerController = TextEditingController(text: '0');
  final TextEditingController _siteWidthController = TextEditingController(text: '10');
  final TextEditingController _siteHeightController = TextEditingController(text: '10');
  final TextEditingController _nBestPointsController = TextEditingController(text: '100');

  bool get _canPredict => !_isLoading && _selectedProject != null && _selectedCsvFile != null && _useBinary != null && (_classifier?.isLoaded ?? false);

  @override
  void initState() {
    super.initState();
    _loadModel(); // preload model
    _loadProjects();
  }

  Future<void> _loadProjects() async {
    try {
      final projects = await AssetIndexer.listProjectAssets();
      setState(() {
        _projects = projects;
        if (projects.isNotEmpty) {
          _selectedProject = projects.first;
          _status = 'Project selected: ${_selectedProject!.name} • Choose CSV file';
        }
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'Failed to load projects: $e';
      });
    }
  }

  @override
  void dispose() {
    _nwLatController.dispose();
    _nwLngController.dispose();
    _spacingController.dispose();
    _layerController.dispose();
    _siteWidthController.dispose();
    _siteHeightController.dispose();
    _nBestPointsController.dispose();
    super.dispose();
  }

  Future<void> _loadModel() async {
    try {
      final classifier = PXRFMaterialClassifier();
      await classifier.loadModel('assets/model/pxrf_model.json');
      setState(() {
        _classifier = classifier;
        _status = 'Model loaded. Ready to test.';
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'Failed to load model: $e';
      });
    }
  }

  // ==========================================================================
  // Step 1: Select CSV
  // ==========================================================================
  Future<void> _selectCsv() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );

      if (result == null) {
        return;
      }

      final filePath = result.files.single.path!;
      final file = File(filePath);
      setState(() {
        _selectedCsvFile = file;
        _selectedCsvName = file.uri.pathSegments.isNotEmpty ? file.uri.pathSegments.last : 'dataset.csv';
        _status = 'File selected: ${_selectedCsvName ?? 'dataset.csv'}${_useBinary == null ? ' • choose mode' : ''}';
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
      });
    }
  }

  // Validate GPS coordinates
  bool _validateGPSCoordinates() {
    final lat = double.tryParse(_nwLatController.text);
    final lng = double.tryParse(_nwLngController.text);

    // Allow empty (optional) or valid range
    if (_nwLatController.text.isNotEmpty) {
      if (lat == null || lat < -90 || lat > 90) {
        setState(() {
          _errorMessage = 'Invalid latitude. Must be between -90 and 90.';
        });
        return false;
      }
    }

    if (_nwLngController.text.isNotEmpty) {
      if (lng == null || lng < -180 || lng > 180) {
        setState(() {
          _errorMessage = 'Invalid longitude. Must be between -180 and 180.';
        });
        return false;
      }
    }

    return true;
  }

  // Calculate real coordinates from grid coordinates
  Map<String, double> _calculateRealCoordinates(double xCoord, double yCoord) {
    final nwLat = double.tryParse(_nwLatController.text) ?? 0.0;
    final nwLng = double.tryParse(_nwLngController.text) ?? 0.0;
    final spacing = double.tryParse(_spacingController.text) ?? 1.0;

    if (nwLat == 0.0 || nwLng == 0.0) {
      // Return the grid coordinates if no valid NW corner provided
      return {
        'lat': xCoord,
        'lng': yCoord,
      };
    }

    // Simple coordinate transformation:
    // Moving east increases longitude, moving south decreases latitude
    // Approximate conversion: 1 degree latitude ≈ 111 km, 1 degree longitude ≈ 111 km * cos(latitude)
    final latDistance = spacing / 111000.0; // Convert meters to degrees
    final lngDistance = spacing / (111000.0 * math.cos(nwLat * math.pi / 180.0));

    final realLat = nwLat - (yCoord * latDistance);
    final realLng = nwLng + (xCoord * lngDistance);

    return {
      'lat': realLat,
      'lng': realLng,
    };
  }

  // Safe conversion helper methods
  double _safeToDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString()) ?? 0.0;
  }

  String _safeToString(dynamic value) {
    if (value == null) return 'N/A';
    return value.toString();
  }

  // ==========================================================================
  // Step 2: Run model on CSV file
  // ==========================================================================
  // Modified _runBatchTest to separate coordinate handling from prediction
  Future<void> _runBatchTest(File csvFile) async {
    if (_classifier == null || !_classifier!.isLoaded) {
      setState(() {
        _errorMessage = 'Model not loaded.';
      });
      return;
    }

    // Validate GPS coordinates before processing
    if (!_validateGPSCoordinates()) {
      return;
    }

    setState(() {
      _isLoading = true;
      _status = 'Processing CSV...';
      _errorMessage = null;
      _results.clear();
    });

    try {
      final content = await csvFile.readAsString();
      List<List<dynamic>> rows = const CsvToListConverter(eol: '\n').convert(content);

      if (rows.isEmpty) throw Exception('CSV is empty');

      final headers = rows.first.map((h) => h.toString().trim()).toList();
      print('CSV Headers: $headers');

      // Only check for model features - coordinates and depth are optional
      List<String> requiredCols = List<String>.from(_classifier!.features);
      print('Required columns for prediction: $requiredCols');
      print('Model features: ${_classifier!.features}');

      for (var col in requiredCols) {
        if (!headers.contains(col)) {
          throw Exception('Missing required feature column: $col');
        }
      }

      // Check if optional columns exist
      final hasXCoord = headers.contains('x_coord');
      final hasYCoord = headers.contains('y_coord');
      final hasDepth = headers.contains('depth');

      if (!hasXCoord || !hasYCoord) {
        print('Warning: Coordinate columns not found. Will generate grid coordinates.');
      }
      if (!hasDepth) {
        print('Warning: Depth column not found. Depth will be set to N/A.');
      }

      // Get site dimensions and spacing for grid generation
      final siteWidth = double.tryParse(_siteWidthController.text) ?? 10.0;
      final siteHeight = double.tryParse(_siteHeightController.text) ?? 10.0;
      final spacing = double.tryParse(_spacingController.text) ?? 1.0;

      // Calculate grid dimensions based on site size and spacing
      final gridCols = (siteWidth / spacing).ceil();
      final gridRows = (siteHeight / spacing).ceil();
      print('Site: ${siteWidth}m x ${siteHeight}m, Spacing: ${spacing}m');
      print('Grid: $gridCols columns x $gridRows rows = ${gridCols * gridRows} points');

      final dataRows = rows.skip(1);
      print('Processing ${dataRows.length} data rows...');

      int processedCount = 0;
      for (var row in dataRows) {
        processedCount++;
        Map<String, dynamic> entry = {};
        for (int i = 0; i < headers.length && i < row.length; i++) {
          entry[headers[i]] = row[i];
        }

        // Build features for prediction (coordinates and depth NOT included)
        Map<String, double> features = {};
        for (var f in _classifier!.features) {
          features[f] = _safeToDouble(entry[f]);
        }

        print('Sample $processedCount features: $features');

        // Run prediction
        PredictionResult result;
        try {
          result = _classifier!.predict(features);
          print('Sample $processedCount prediction: ${result.predictedClass}');
        } catch (e) {
          print('Prediction failed for sample $processedCount: $e');
          result = PredictionResult(
            predictedClass: 'unknown',
            multiclassProbabilities: {'unknown': 1.0},
            multiclassConfidence: 0.0,
            binaryProbabilities: {'soil': 0.5, 'non-soil': 0.5},
            binaryPrediction: 'unknown',
            binaryConfidence: 0.5,
          );
        }

        // Extract or generate coordinates AFTER prediction
        double xCoord, yCoord;
        if (hasXCoord && hasYCoord) {
          xCoord = _safeToDouble(entry['x_coord']);
          yCoord = _safeToDouble(entry['y_coord']);
        } else {
          // Generate grid coordinates based on site dimensions and spacing
          final index = processedCount - 1;
          xCoord = (index % gridCols).toDouble();
          yCoord = (index ~/ gridCols).toDouble();
        }

        // Extract depth if available
        final depth = hasDepth ? entry['depth'] : 'N/A';

        // Calculate real coordinates from grid coordinates
        final realCoords = _calculateRealCoordinates(xCoord, yCoord);

        // Build result entry with coordinates and depth added
        // Layer is at the top of the object
        Map<String, dynamic> jsonEntry = {
          'layer': int.tryParse(_layerController.text) ?? 0,
          'x_coord': xCoord,
          'y_coord': yCoord,
          'depth': depth,
          'latitude': realCoords['lat'],
          'longitude': realCoords['lng'],
          'predicted_class': result.predictedClass,
          'predicted_class_prob': result.multiclassConfidence,
          'binary_prediction': result.binaryPrediction,
          'binary_confidence': result.binaryConfidence,
        };

        // Add all elemental values
        for (var f in _classifier!.features) {
          jsonEntry[f] = features[f];
        }

        // Add binary classification probabilities
        jsonEntry['binary_classification_prob'] = {
          'soil': result.binaryProbabilities['soil'] ?? 0.0,
          'non_soil': result.binaryProbabilities['non-soil'] ?? 0.0,
        };

        // Add multiclass classification probabilities
        jsonEntry['multi_classification_prob'] = result.multiclassProbabilities;

        _results.add(jsonEntry);
      }

      // Create filtered results based on current mode and N best points
      List<Map<String, dynamic>> filteredResults = _createFilteredResults();

      // Filter to N best points (highest non-soil probability)
      final nBestPoints = int.tryParse(_nBestPointsController.text) ?? 100;
      filteredResults = _filterNBestPoints(filteredResults, nBestPoints);

      // Print formatted results to console
      _printResultsToConsole(filteredResults);

      setState(() {
        _isLoading = false;
        _status = 'Batch complete! ${filteredResults.length} samples processed.';
      });
    } catch (e, stack) {
      print('ERROR: $e');
      print('Stack: $stack');
      setState(() {
        _isLoading = false;
        _errorMessage = 'Failed to process CSV: $e';
        _status = 'Batch failed';
      });
    }
  }

  // Filter to N best points based on non-soil probability
  List<Map<String, dynamic>> _filterNBestPoints(List<Map<String, dynamic>> results, int n) {
    if (n <= 0 || n >= results.length) {
      return results;
    }

    // Sort by highest non-soil probability
    final sorted = List<Map<String, dynamic>>.from(results);
    sorted.sort((a, b) {
      double aScore = 0.0;
      double bScore = 0.0;

      if (_useBinary == true) {
        // Binary mode: use non-soil probability
        final aProbs = a['binary_classification_prob'] as Map<String, dynamic>?;
        final bProbs = b['binary_classification_prob'] as Map<String, dynamic>?;
        aScore = _safeToDouble(aProbs?['non_soil']);
        bScore = _safeToDouble(bProbs?['non_soil']);
      } else {
        // Multiclass mode: use highest non-soil class probability
        final aProbs = a['multi_classification_prob'] as Map<String, dynamic>?;
        final bProbs = b['multi_classification_prob'] as Map<String, dynamic>?;

        if (aProbs != null) {
          aProbs.forEach((key, value) {
            if (key != 'soil') {
              final prob = _safeToDouble(value);
              if (prob > aScore) aScore = prob;
            }
          });
        }

        if (bProbs != null) {
          bProbs.forEach((key, value) {
            if (key != 'soil') {
              final prob = _safeToDouble(value);
              if (prob > bScore) bScore = prob;
            }
          });
        }
      }

      return bScore.compareTo(aScore); // Descending order
    });

    return sorted.take(n).toList();
  }

  List<Map<String, dynamic>> _createFilteredResults() {
    if (_useBinary == true) {
      // Binary mode: show only binary predictions
      return _results.map((entry) {
        final binaryProbs = entry['binary_classification_prob'] as Map<String, dynamic>?;
        final soilProb = _safeToDouble(binaryProbs?['soil']);
        final prediction = soilProb > 0.5 ? 'soil' : 'non-soil';

      return {
        'layer': entry['layer'],
        'x_coord': entry['x_coord'],
        'y_coord': entry['y_coord'],
        'latitude': entry['latitude'],
        'longitude': entry['longitude'],
        'prediction': prediction,
        'binary_classification_prob': entry['binary_classification_prob'],
        ...{for (var f in _classifier!.features) f: entry[f]}
      };
      }).toList();
    } else {
      // Multiclass mode: show multiclass predictions
      return _results.map((entry) {
        final multiProbs = entry['multi_classification_prob'] as Map<String, dynamic>?;
        String prediction = 'unknown';

        if (multiProbs != null) {
          multiProbs.forEach((k, v) {
            final p = _safeToDouble(v);
            if (p > 0.5) { // Simple threshold for prediction
              prediction = k;
            }
          });
        }

        // If no class has probability > 0.5, find the highest one
        if (prediction == 'unknown' && multiProbs != null) {
          double maxProb = 0.0;
          multiProbs.forEach((k, v) {
            final p = _safeToDouble(v);
            if (p > maxProb) {
              prediction = k;
              maxProb = p;
            }
          });
        }

      return {
        'layer': entry['layer'],
        'x_coord': entry['x_coord'],
        'y_coord': entry['y_coord'],
        'latitude': entry['latitude'],
        'longitude': entry['longitude'],
        'prediction': prediction,
        'multi_classification_prob': entry['multi_classification_prob'],
        ...{for (var f in _classifier!.features) f: entry[f]}
      };
      }).toList();
    }
  }

  void _printResultsToConsole(List<Map<String, dynamic>> filteredResults) {
    final mode = _useBinary == true ? 'Binary' : 'Multiclass';
    print('=== PREDICTION RESULTS ($mode mode) ===');
    print('Total samples: ${filteredResults.length}');
    print('');

    for (int i = 0; i < filteredResults.length; i++) {
      final result = filteredResults[i];
      final lat = _safeToDouble(result['latitude']);
      final lng = _safeToDouble(result['longitude']);

      print('Sample ${i + 1}:');
      print('  Grid: (${_safeToString(result['x_coord'])}, ${_safeToString(result['y_coord'])})');
      print('  Coordinates: (${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)})');
      print('  Prediction: ${_safeToString(result['prediction'])}');

      if (_useBinary == false) {
        final multiProbs = result['multi_classification_prob'] as Map<String, dynamic>?;
        if (multiProbs != null) {
          final sortedProbs = multiProbs.entries.toList()
            ..sort((a, b) {
              final aVal = _safeToDouble(a.value);
              final bVal = _safeToDouble(b.value);
              return bVal.compareTo(aVal);
            });

          print('  Probabilities:');
          for (int j = 0; j < sortedProbs.length; j++) {
            final prob = _safeToDouble(sortedProbs[j].value);
            print('    - ${sortedProbs[j].key}: ${prob.toStringAsFixed(3)}');
          }
        }
      } else {
        final binaryProbs = result['binary_classification_prob'] as Map<String, dynamic>?;
        if (binaryProbs != null) {
          print('  Probabilities:');
          binaryProbs.forEach((key, value) {
            final prob = _safeToDouble(value);
            print('    - $key: ${prob.toStringAsFixed(3)}');
          });
        }
      }
      print('');
    }
  }

  // Format sample data for display
  String _formatSampleData(Map<String, dynamic> sample) {
    final buffer = StringBuffer();

    buffer.writeln('Grid Position: (${_safeToString(sample['x_coord'])}, ${_safeToString(sample['y_coord'])})');
    buffer.writeln('Depth: ${_safeToString(sample['depth'])}');

    final lat = _safeToDouble(sample['latitude']);
    final lng = _safeToDouble(sample['longitude']);
    buffer.writeln('Coordinates: (${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)})');

    // ... rest of the function remains the same
    final prediction = _safeToString(sample['prediction'] ?? sample['predicted_class'] ?? sample['binary_prediction'] ?? 'N/A');
    buffer.writeln('Prediction: $prediction');

    if (_useBinary == true) {
      final binaryProbs = sample['binary_classification_prob'] as Map<String, dynamic>?;
      if (binaryProbs != null) {
        buffer.writeln('Probabilities:');
        binaryProbs.forEach((key, value) {
          final prob = _safeToDouble(value);
          buffer.writeln('  • $key: ${prob.toStringAsFixed(3)}');
        });
      }
    } else {
      final multiProbs = sample['multi_classification_prob'] as Map<String, dynamic>?;
      if (multiProbs != null) {
        buffer.writeln('Probabilities:');
        final sortedProbs = multiProbs.entries.toList()
          ..sort((a, b) {
            final aVal = _safeToDouble(a.value);
            final bVal = _safeToDouble(b.value);
            return bVal.compareTo(aVal);
          });

        for (int i = 0; i < sortedProbs.length; i++) {
          final prob = _safeToDouble(sortedProbs[i].value);
          buffer.writeln('  • ${sortedProbs[i].key}: ${prob.toStringAsFixed(3)}');
        }
      }
    }

    if (_classifier != null) {
      buffer.writeln('Elemental Features:');
      for (var feature in _classifier!.features) {
        if (sample.containsKey(feature)) {
          final value = _safeToDouble(sample[feature]);
          buffer.writeln('  • $feature: ${value.toStringAsFixed(2)}');
        }
      }
    }

    return buffer.toString();
  }

  // Convert filtered results into structured ClassifiedSample objects
  List<ClassifiedSample> _toClassifiedSamples() {
    // Use filtered results instead of all results
    final filteredResults = _createFilteredResults();
    final nBestPoints = int.tryParse(_nBestPointsController.text) ?? 100;
    final resultsToUse = _filterNBestPoints(filteredResults, nBestPoints);

    if (resultsToUse.isEmpty) return [];

    // Get site dimensions to determine grid extent
    final siteWidth = double.tryParse(_siteWidthController.text) ?? 10.0;
    final siteHeight = double.tryParse(_siteHeightController.text) ?? 10.0;
    final spacing = double.tryParse(_spacingController.text) ?? 1.0;

    final gridCols = (siteWidth / spacing).ceil();
    final gridRows = (siteHeight / spacing).ceil();

    // Use the actual grid dimensions for normalization
    final maxX = (gridCols - 1).toDouble();
    final maxY = (gridRows - 1).toDouble();

    return resultsToUse.map((result) {
      final x = _safeToDouble(result['x_coord']);
      final y = _safeToDouble(result['y_coord']);

      // Normalize to [0, 99] based on actual grid dimensions
      int gridX = maxX > 0 ? ((x / maxX) * 99).round().clamp(0, 99) : 0;
      int gridY = maxY > 0 ? ((y / maxY) * 99).round().clamp(0, 99) : 0;

      Map<String, double> classProb = {};

      if (_useBinary == true) {
        // binary mode: use binary_classification_prob { soil, non_soil }
        final bin = result['binary_classification_prob'] as Map<String, dynamic>?;
        if (bin != null) {
          classProb = {
            'soil': _safeToDouble(bin['soil']),
            'non_soil': _safeToDouble(bin['non_soil']),
          };
        }
      } else {
        // multiclass mode: use multi_classification_prob { pottery, metal, slag, soil, ... }
        final multi = result['multi_classification_prob'] as Map<String, dynamic>?;
        if (multi != null) {
          classProb = {
            for (final entry in multi.entries)
              entry.key.toString(): _safeToDouble(entry.value),
          };
        }
      }

      print('Sample at grid ($x, $y) -> normalized ($gridX, $gridY)');

      return ClassifiedSample(
        gx: gridX,
        gy: gridY,
        classProb: classProb,
      );
    }).toList();
  }

  Future<void> _showImageSelectionDialog() async {
    final classifiedSamples = _toClassifiedSamples();
    if (classifiedSamples.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No prediction data available for heatmap')),
      );
      return;
    }

    // Get site map files from selected project
    final siteMapFiles = _selectedProject?.siteMapFiles ?? [];

    showDialog(
      context: context,
      builder: (context) => ImageSelectionDialog(
        classifiedSamples: classifiedSamples,
        isBinaryMode: _useBinary == true,
        siteMapFiles: siteMapFiles, // Pass project images
      ),
    );
  }

  Future<void> _saveResultsToJson() async {
    if (_results.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No results to save')),
      );
      return;
    }

    try {
      // Get the downloads directory
      String? downloadsPath;

      if (Platform.isWindows) {
        downloadsPath = '${Platform.environment['USERPROFILE']}\\Downloads';
      } else if (Platform.isLinux || Platform.isMacOS) {
        downloadsPath = '${Platform.environment['HOME']}/Downloads';
      } else if (Platform.isAndroid) {
        downloadsPath = '/storage/emulated/0/Download';
      } else {
        throw Exception('Unsupported platform');
      }

      // Create filename with timestamp
      final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-').split('.')[0];
      final mode = _useBinary == true ? 'binary' : 'multiclass';
      final filename = 'pxrf_predictions_${mode}_$timestamp.json';
      final filePath = '$downloadsPath/$filename';

      // Create filtered results based on current mode
      final filteredResults = _createFilteredResults();

      // Create JSON structure with metadata
      final jsonOutput = {
        'metadata': {
          'timestamp': DateTime.now().toIso8601String(),
          'mode': mode,
          'total_samples': filteredResults.length,
          'layer': int.tryParse(_layerController.text) ?? 0,
          'site_width_meters': double.tryParse(_siteWidthController.text) ?? 10.0,
          'site_height_meters': double.tryParse(_siteHeightController.text) ?? 10.0,
          'spacing_meters': double.tryParse(_spacingController.text) ?? 1.0,
          'n_best_points': int.tryParse(_nBestPointsController.text) ?? 100,
          'nw_latitude': double.tryParse(_nwLatController.text),
          'nw_longitude': double.tryParse(_nwLngController.text),
          'source_file': _selectedCsvName,
        },
        'results': filteredResults,
      };

      // Convert to pretty JSON string
      final jsonString = const JsonEncoder.withIndent('  ').convert(jsonOutput);

      // Write to file
      final file = File(filePath);
      await file.writeAsString(jsonString);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Results saved to: $filename'),
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: 'Open Folder',
            onPressed: () async {
              // This would require shell_execute or similar package to open file explorer
              // For now, just show the path
              print('File saved at: $filePath');
            },
          ),
        ),
      );

      print('JSON saved successfully to: $filePath');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save JSON: $e')),
      );
      print('Error saving JSON: $e');
    }
  }

  // ==========================================================================
  // UI
  // ==========================================================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    if (_isLoading)
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else if (_errorMessage != null)
                      const Icon(Icons.error, color: Colors.red)
                    else
                      const Icon(Icons.check_circle, color: Colors.green),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _status,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            if (_errorMessage != null) ...[
              Card(
                elevation: 2,
                color: Colors.red[50],
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      const Icon(Icons.error, color: Colors.red),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Coordinate Transformation Card
            Card(
              elevation: 1,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Site Configuration',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    const SizedBox(height: 12),

                    // Layer Field
                    const Text(
                      'Layer',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _layerController,
                      decoration: const InputDecoration(
                        labelText: 'Layer Number',
                        hintText: 'e.g., 0, 1, 2',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      keyboardType: TextInputType.number,
                    ),

                    const SizedBox(height: 16),
                    const Divider(),
                    const SizedBox(height: 12),

                    // Site Dimensions
                    const Text(
                      'Site Dimensions (meters)',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _siteWidthController,
                            decoration: const InputDecoration(
                              labelText: 'Width (m)',
                              hintText: 'e.g., 10',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _siteHeightController,
                            decoration: const InputDecoration(
                              labelText: 'Height (m)',
                              hintText: 'e.g., 10',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),
                    const Divider(),
                    const SizedBox(height: 12),

                    // N Best Points Filter
                    const Text(
                      'Point Filtering',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _nBestPointsController,
                      decoration: const InputDecoration(
                        labelText: 'Show N Best Points',
                        hintText: 'e.g., 100 (highest non-soil probability)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      keyboardType: TextInputType.number,
                    ),

                    const SizedBox(height: 16),
                    const Divider(),
                    const SizedBox(height: 12),

                    // Coordinate Transformation Section
                    const Text(
                      'GPS Coordinates (Optional)',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _nwLatController,
                            decoration: const InputDecoration(
                              labelText: 'NW Latitude (-90 to 90)',
                              hintText: 'e.g., 40.7128',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _nwLngController,
                            decoration: const InputDecoration(
                              labelText: 'NW Longitude (-180 to 180)',
                              hintText: 'e.g., -74.0060',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _spacingController,
                            decoration: const InputDecoration(
                              labelText: 'Spacing (meters)',
                              hintText: 'e.g., 1.0',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Project & Data Selection Card - FIXED VERSION
            Card(
              elevation: 1,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Project & Data Selection'),
                    const SizedBox(height: 12),

                    // Project Selection Dropdown
                    DropdownButtonFormField<ProjectAssets>(
                      value: _selectedProject,
                      decoration: const InputDecoration(
                        labelText: 'Select Project',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: _projects.map((project) {
                        return DropdownMenuItem<ProjectAssets>(
                          value: project,
                          child: Text(project.name.replaceAll('_', ' ')),
                        );
                      }).toList(),
                      onChanged: (ProjectAssets? project) {
                        setState(() {
                          _selectedProject = project;
                          _selectedCsvFile = null;
                          _selectedCsvName = null;
                          _status = project != null
                              ? 'Project selected: ${project.name} • Choose CSV file'
                              : 'Select a project to begin.';
                        });
                      },
                    ),

                    const SizedBox(height: 12),

                    // CSV File Selection from Project
                    if (_selectedProject != null && _selectedProject!.csvFiles.isNotEmpty) ...[
                      DropdownButtonFormField<File>(
                        value: _selectedCsvFile,
                        decoration: const InputDecoration(
                          labelText: 'Select CSV File',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        isExpanded: true,
                        items: _selectedProject!.csvFiles.map((file) {
                          final fileName = file.uri.pathSegments.isNotEmpty
                              ? file.uri.pathSegments.last
                              : 'dataset.csv';
                          return DropdownMenuItem<File>(
                            value: file,
                            child: Text(
                              fileName,
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                          );
                        }).toList(),
                        onChanged: (File? file) {
                          setState(() {
                            _selectedCsvFile = file;
                            _selectedCsvName = file != null
                                ? file.uri.pathSegments.isNotEmpty
                                ? file.uri.pathSegments.last
                                : 'dataset.csv'
                                : null;
                            _status = file != null
                                ? 'File selected: $_selectedCsvName${_useBinary == null ? ' • choose mode' : ''}'
                                : 'Project selected: ${_selectedProject!.name} • Choose CSV file';
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                    ] else if (_selectedProject != null) ...[
                      const Text(
                        'No CSV files found in this project',
                        style: TextStyle(color: Colors.orange),
                      ),
                      const SizedBox(height: 12),
                    ],

                    const Text('Classification Mode'),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        // REMOVED: Old file select button since we're using project dropdowns

                        // Chips (Binary/Multiclass) and filename expand to take available space
                        Expanded(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              ChoiceChip(
                                label: const Text('Binary'),
                                selected: _useBinary == true,
                                onSelected: (sel) {
                                  setState(() {
                                    _useBinary = sel ? true : null;
                                    _status = 'Mode: Binary' + (_selectedCsvName != null ? ' • File: $_selectedCsvName' : '');
                                  });
                                },
                              ),
                              ChoiceChip(
                                label: const Text('Multiclass'),
                                selected: _useBinary == false,
                                onSelected: (sel) {
                                  setState(() {
                                    _useBinary = sel ? false : null;
                                    _status = 'Mode: Multiclass' + (_selectedCsvName != null ? ' • File: $_selectedCsvName' : '');
                                  });
                                },
                              ),
                              if (_useBinary == null)
                                const Padding(
                                  padding: EdgeInsets.only(left: 8),
                                  child: Text('(choose one)', style: TextStyle(color: Colors.redAccent)),
                                ),
                              if (_selectedCsvName != null)
                                Chip(
                                  label: ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 200),
                                    child: Text(
                                      _selectedCsvName!,
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Predict button (enabled only when mode and file are chosen)
                        ElevatedButton.icon(
                          onPressed: _canPredict
                              ? () {
                            _runBatchTest(_selectedCsvFile!);
                          }
                              : null,
                          icon: const Icon(Icons.play_arrow, size: 18),
                          label: const Text('Predict'),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_results.isNotEmpty) ...[
              Card(
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Processed ${_results.length} entries.'),
                      if (_useBinary == true) ...[
                        const SizedBox(height: 4),
                        const Text('Mode: Binary (soil vs non-soil)', style: TextStyle(fontSize: 12, color: Colors.grey)),
                        const SizedBox(height: 8),
                        Text(
                              () {
                            final soilCount = _results.where((r) {
                              final prediction = _safeToString(r['binary_prediction']);
                              return prediction == 'soil';
                            }).length;
                            final nonSoilCount = _results.length - soilCount;
                            return '$soilCount soil | $nonSoilCount non-soil';
                          }(),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ] else if (_useBinary == false) ...[
                        const SizedBox(height: 4),
                        const Text('Mode: Multiclass', style: TextStyle(fontSize: 12, color: Colors.grey)),
                        const SizedBox(height: 8),
                        Text(
                          'Classes found: ${_results.map((r) {
                            final prediction = _safeToString(r['predicted_class']);
                            return prediction;
                          }).toSet().where((p) => p != 'unknown').join(", ")}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () {
                                setState(() {
                                  _showJsonDetails = !_showJsonDetails;
                                });
                              },
                              icon: Icon(_showJsonDetails ? Icons.visibility_off : Icons.visibility),
                              label: Text(_showJsonDetails ? 'Hide Sample Details' : 'Show Sample Details'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _showJsonDetails ? Colors.blueGrey : Colors.blue,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(  // ← Replace Expanded with SizedBox
                width: double.infinity,  // Make it full width
                child: ElevatedButton.icon(
                  onPressed: _saveResultsToJson,
                  icon: const Icon(Icons.save),
                  label: const Text('Save Results as JSON'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (_showJsonDetails)
                Card(
                  elevation: 2,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Sample Details',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () {
                                setState(() {
                                  _showJsonDetails = false;
                                });
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Formatted sample data with real coordinates:',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          height: 400,
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.grey.shade300),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Scrollbar(
                            child: ListView.builder(
                              itemCount: _results.length,
                              itemBuilder: (context, index) {
                                final sample = _results[index];
                                final formattedData = _formatSampleData(sample);
                                // Get the correct prediction value for the badge
                                final prediction = _safeToString(sample['prediction'] ?? sample['predicted_class'] ?? sample['binary_prediction'] ?? 'N/A');

                                return Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    border: Border.all(color: Colors.grey.shade200),
                                    borderRadius: BorderRadius.circular(6),
                                    color: Colors.grey.shade50,
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            'Sample ${index + 1}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 14,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Chip(
                                            label: Text(
                                              'X: ${_safeToString(sample['x_coord'])}, Y: ${_safeToString(sample['y_coord'])}',
                                              style: const TextStyle(fontSize: 10),
                                            ),
                                            padding: const EdgeInsets.symmetric(horizontal: 4),
                                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                          ),
                                          const Spacer(),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: _getPredictionColor(prediction),
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                            child: Text(
                                              prediction.toUpperCase(),
                                              style: const TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      SelectableText(
                                        formattedData,
                                        style: const TextStyle(
                                          fontFamily: 'Monospace',
                                          fontSize: 11,
                                          height: 1.4,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              // Heat Map Button
              const SizedBox(height: 16),
              Card(
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Visualization',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'View your prediction results on an interactive heat map',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _showImageSelectionDialog,
                          icon: const Icon(Icons.map),
                          label: const Text('View Heat Map'),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            backgroundColor: Colors.orange,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Color _getPredictionColor(String prediction) {
    switch (prediction.toLowerCase()) {
      case 'soil':
        return Colors.green;
      case 'non-soil':
        return Colors.orange;
      default:
        return Colors.blue;
    }
  }
}

class ClassifiedSample {
  final int gx; // grid x 0..99
  final int gy; // grid y 0..99

  // map like { "non_soil": 0.998, "soil": 0.002 } OR { "pottery": 0.996, ... }
  final Map<String, double> classProb;

  ClassifiedSample({
    required this.gx,
    required this.gy,
    required this.classProb,
  });
}


// ============================================================================
// IMAGE SELECTION DIALOG
// ============================================================================
class ImageSelectionDialog extends StatefulWidget {
  final List<ClassifiedSample> classifiedSamples;
  final bool isBinaryMode;
  final List<File> siteMapFiles; // Add this parameter

  const ImageSelectionDialog({
    super.key,
    required this.classifiedSamples,
    required this.isBinaryMode,
    required this.siteMapFiles, // Add this
  });

  @override
  State<ImageSelectionDialog> createState() => _ImageSelectionDialogState();
}

class _ImageSelectionDialogState extends State<ImageSelectionDialog> {
  File? _selectedImage;
  String? _selectedImageName;

  @override
  void initState() {
    super.initState();
    // Auto-select first image if available
    if (widget.siteMapFiles.isNotEmpty) {
      _selectedImage = widget.siteMapFiles.first;
      _selectedImageName = _selectedImage!.uri.pathSegments.isNotEmpty
          ? _selectedImage!.uri.pathSegments.last
          : 'image';
    }
  }

  // Remove the old _selectImage method and replace with:
  void _selectImage(File image) {
    setState(() {
      _selectedImage = image;
      _selectedImageName = image.uri.pathSegments.isNotEmpty
          ? image.uri.pathSegments.last
          : 'image';
    });
  }

  Future<void> _browseForImage() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp', 'bmp', 'gif'],
        allowMultiple: false,
      );

      if (result != null && result.files.isNotEmpty) {
        _selectImage(File(result.files.single.path!));
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to select image: $e')),
      );
    }
  }

  void _openHeatMap() {
    if (_selectedImage == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select an image first')),
      );
      return;
    }

    Navigator.of(context).pop(); // Close dialog
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => HeatMapPage(
          classifiedSamples: widget.classifiedSamples,
          isBinaryMode: widget.isBinaryMode,
          backgroundImage: _selectedImage!,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Select Background Image'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Choose a site map / background image for the heatmap',
              style: TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 16),

            Container(
              width: double.infinity,
              height: 200,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade300),
                borderRadius: BorderRadius.circular(8),
                color: Colors.grey.shade50,
              ),
              child: _selectedImage == null
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.folder_open, size: 48, color: Colors.grey),
                        const SizedBox(height: 8),
                        const Text('No image selected'),
                        const SizedBox(height: 8),
                        const Text(
                          'Click below to browse files',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: _browseForImage,
                          icon: const Icon(Icons.folder),
                          label: const Text('Browse Files'),
                        ),
                      ],
                    )
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Image.file(
                              _selectedImage!,
                              fit: BoxFit.contain,
                              errorBuilder: (context, error, stackTrace) {
                                return Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.broken_image, size: 48, color: Colors.grey),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Preview not available',
                                      style: TextStyle(
                                        color: Colors.grey.shade600,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.7),
                                borderRadius: const BorderRadius.only(
                                  bottomLeft: Radius.circular(8),
                                  bottomRight: Radius.circular(8),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _selectedImageName ?? 'Unknown',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.close, color: Colors.white, size: 16),
                                    onPressed: () {
                                      setState(() {
                                        _selectedImage = null;
                                        _selectedImageName = null;
                                      });
                                    },
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                      minWidth: 36,
                                      minHeight: 36,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Supported formats: JPG, PNG, WebP, BMP, GIF',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _openHeatMap,
          child: const Text('Generate Heatmap'),
        ),
      ],
    );
  }
}

// ============================================================================
// HEAT MAP PAGE (UPDATED)
// ============================================================================
class HeatMapPage extends StatefulWidget {
  final List<ClassifiedSample> classifiedSamples;
  final bool isBinaryMode;
  final File? backgroundImage;

  const HeatMapPage({
    super.key,
    required this.classifiedSamples,
    required this.isBinaryMode,
    this.backgroundImage,
  });

  @override
  State<HeatMapPage> createState() => _HeatMapPageState();
}

class _HeatMapPageState extends State<HeatMapPage> {
  Size _imageSize = Size.zero;
  bool _loadingImageSize = true;

  final TransformationController _tc = TransformationController();
  double _rotationTurns = 0.0;

  late List<String> _allLabels;   // e.g. ['non_soil','soil'] or ['pottery','metal','slag','soil']
  late String _activeLabel;       // currently displayed layer

  @override
  void initState() {
    super.initState();

    // Build the label set from classifiedSamples
    _allLabels = _collectAllLabels(widget.classifiedSamples);

    // If binary mode, force 'non_soil' if present. (that's what you said you want visualized)
    // Otherwise pick pottery/metal/slag priority, then fallback.
    _activeLabel = widget.isBinaryMode
        ? _pickBinaryDefaultLabel(_allLabels)
        : _pickMulticlassDefaultLabel(_allLabels);

    _resolveImageSize();
  }

  // gather all class keys from all samples
  List<String> _collectAllLabels(List<ClassifiedSample> samples) {
    final out = <String>{};
    for (final s in samples) {
      out.addAll(s.classProb.keys);
    }
    final list = out.toList();
    list.sort();
    return list;
  }

  String _pickBinaryDefaultLabel(List<String> labels) {
    // we want non_soil specifically if it's there
    if (labels.contains('non_soil')) return 'non_soil';
    if (labels.contains('non-soil')) return 'non-soil'; // just in case spelling differs
    // fallback: pick first
    return labels.isNotEmpty ? labels.first : 'non_soil';
  }

  String _pickMulticlassDefaultLabel(List<String> labels) {
    if (labels.contains('pottery')) return 'pottery';
    if (labels.contains('metal')) return 'metal';
    if (labels.contains('slag')) return 'slag';
    return labels.isNotEmpty ? labels.first : 'pottery';
  }

  Future<void> _resolveImageSize() async {
    try {
      if (widget.backgroundImage != null) {
        final provider = FileImage(widget.backgroundImage!);
        final size = await _imageSizeFromProvider(provider);
        setState(() {
          _imageSize = size;
          _loadingImageSize = false;
        });
      } else {
        setState(() {
          _imageSize = const Size(800, 600);
          _loadingImageSize = false;
        });
      }
    } catch (_) {
      setState(() {
        _imageSize = const Size(800, 600);
        _loadingImageSize = false;
      });
    }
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

  @override
  Widget build(BuildContext context) {
    // 1. Convert classified data + active label -> SamplePoint list
    final samplePointsForLayer = widget.classifiedSamples.map((c) {
      final p = c.classProb[_activeLabel] ?? 0.0; // 0..1
      final intensity = (p * 100.0).clamp(0.0, 100.0);
      return SamplePoint(c.gx, c.gy, intensity);
    }).toList();

    // 2. Generate heat grid
    final cfg = HeatmapConfig(
      gridSize: 100,
      maxValue: 100.0,
      stampRadius: 1.0,            // Reduced for smaller, more precise points
      neighborFalloff: 0.75,       // Slightly reduced for smoother spread
      minPropagationCutoff: 0.05,  // Reduced from 0.10 for wider spread
      includeDiagonals: true,
    );

    final heatResult = generateHeatmap(
      samples: samplePointsForLayer,
      config: cfg,
    );

    // 3. Background image widget
    final imgWidget = widget.backgroundImage != null
        ? Image.file(
            widget.backgroundImage!,
            filterQuality: FilterQuality.medium,
            width: _imageSize.width,
            height: _imageSize.height,
            fit: BoxFit.fill,
          )
        : Container(
            width: _imageSize.width,
            height: _imageSize.height,
            color: Colors.grey.shade200,
            child: const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.map, size: 64, color: Colors.grey),
                  SizedBox(height: 16),
                  Text('No background image selected'),
                ],
              ),
            ),
          );

    // 4. Heat overlay
    final heatOverlay = CustomPaint(
      painter: HeatmapPainter(
        heat: heatResult.heat,
        maxVal: cfg.maxValue,
        debugGridLines: false,
      ),
      size: _imageSize,
    );

    // 5. Stack the map + overlay + apply rotation
    final content = RotatedBox(
      quarterTurns: (_rotationTurns * 4).round() % 4,
      child: Center(
        child: SizedBox(
          width: _imageSize.width,
          height: _imageSize.height,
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

    return Scaffold(
      appBar: AppBar(
        title: Text('Heatmap: $_activeLabel'),
        backgroundColor: Colors.orange,
        actions: [
          IconButton(
            icon: const Icon(Icons.rotate_90_degrees_ccw),
            tooltip: 'Rotate 90°',
            onPressed: () {
              setState(() {
                _rotationTurns = (_rotationTurns + 0.25) % 1.0;
              });
            },
          ),
          IconButton(
            icon: const Icon(Icons.restore),
            tooltip: 'Reset view',
            onPressed: () {
              setState(() {
                _tc.value = Matrix4.identity();
                _rotationTurns = 0.0;
              });
            },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: _ClassSelectorBar(
            labels: _allLabels,
            activeLabel: _activeLabel,
            onLabelSelected: (label) {
              setState(() {
                _activeLabel = label;
              });
            },
          ),
        ),
      ),
      body: _loadingImageSize
          ? const Center(child: CircularProgressIndicator())
          : Stack(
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
  }
}

class _ClassSelectorBar extends StatelessWidget implements PreferredSizeWidget {
  final List<String> labels;
  final String activeLabel;
  final ValueChanged<String> onLabelSelected;

  const _ClassSelectorBar({
    required this.labels,
    required this.activeLabel,
    required this.onLabelSelected,
  });

  // AppBar bottom wants a PreferredSizeWidget, so we tell it our height.
  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.orange.withOpacity(0.7),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      alignment: Alignment.centerLeft,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: labels.map((label) {
            final bool isActive = (label == activeLabel);
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(
                  label,
                  style: TextStyle(
                    fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
                selected: isActive,
                onSelected: (sel) {
                  if (sel) onLabelSelected(label);
                },
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}


// ============================================================================
// PXRF MATERIAL CLASSIFIER - Gradient Boosted Decision Tree Implementation
// ============================================================================

class PXRFMaterialClassifier {
  Map<String, dynamic>? _model;
  List<String> features = [];
  List<String> classes = [];
  List<double> scalerMean = [];
  List<double> scalerScale = [];
  int? soilClassIndex;
  bool _isLoaded = false;

  bool get isLoaded => _isLoaded;

  Future<void> loadModel(String modelPath) async {
    try {
      print('Loading PXRF model from: $modelPath');
      String jsonString = await rootBundle.loadString(modelPath);
      if (jsonString.isEmpty) throw Exception('JSON file is empty');
      _model = json.decode(jsonString);

      // Validate model structure
      if (!_model!.containsKey('metadata') || !_model!.containsKey('trees')) {
        throw Exception('Invalid model format: missing metadata or trees');
      }

      final metadata = _model!['metadata'];
      if (metadata['model_type'] != 'GradientBoostingClassifier') {
        throw Exception('Unsupported model type: ${metadata['model_type']}');
      }

      // Extract model parameters
      features = List<String>.from(metadata['feature_names']);
      classes = List<String>.from(metadata['classes']);
      scalerMean = List<double>.from(metadata['scaler_mean']);
      scalerScale = List<double>.from(metadata['scaler_scale']);
      soilClassIndex = metadata['soil_class_index'];

      _isLoaded = true;
      print('Model loaded successfully: ${features.length} features, ${classes.length} classes');
      print('Features: $features');
      print('Classes: $classes');
      print('Soil class index: $soilClassIndex');
    } catch (e) {
      _isLoaded = false;
      print('Failed to load model: $e');
      rethrow;
    }
  }

  List<double> _scaleFeatures(Map<String, double> input) {
    final scaledFeatures = <double>[];
    for (int i = 0; i < features.length; i++) {
      final value = input[features[i]] ?? 0.0;
      final scaled = (value - scalerMean[i]) / scalerScale[i];
      scaledFeatures.add(scaled);
    }
    return scaledFeatures;
  }

  double _traverseTree(Map<String, dynamic> tree, List<double> scaledFeatures) {
    final nodes = List<Map<String, dynamic>>.from(tree['n']);
    int currentNode = 0;

    while (currentNode < nodes.length) {
      final node = nodes[currentNode];

      // Check if this is a leaf node
      if (node.containsKey('v')) {
        // Leaf node - return the value for the appropriate class
        final values = List<double>.from(node['v']);
        // For binary, return the positive class probability
        // For multiclass, we'll handle this in the ensemble aggregation
        return values.isNotEmpty ? values[0] : 0.0;
      }

      // Decision node - traverse based on feature value
      final featureIndex = node['f'] as int;
      final threshold = node['t'] as double;
      final featureValue = scaledFeatures[featureIndex];

      if (featureValue <= threshold) {
        currentNode = node['l'] as int;
      } else {
        currentNode = node['r'] as int;
      }
    }

    return 0.0; // Shouldn't reach here
  }

  PredictionResult predict(Map<String, double> input) {
    if (!_isLoaded) {
      throw Exception('Model not loaded');
    }

    try {
      // Scale input features
      final scaledFeatures = _scaleFeatures(input);

      // Initialize class scores
      final classScores = List<double>.filled(classes.length, 0.0);

      // Process all estimators (boosting stages)
      final trees = _model!['trees'] as List<dynamic>;
      final learningRate = _model!['metadata']['learning_rate'] as double;

      for (final estimator in trees) {
        final estimatorTrees = estimator['t'] as List<dynamic>;

        // Each estimator has one tree per class for multiclass
        for (final tree in estimatorTrees) {
          final classIndex = tree['c'] as int;
          final treeScore = _traverseTree(tree, scaledFeatures);
          classScores[classIndex] += learningRate * treeScore;
        }
      }

      // Convert scores to probabilities using softmax
      final probabilities = _softmax(classScores);

      // Find predicted class
      int predictedClassIndex = 0;
      double maxProb = probabilities[0];
      for (int i = 1; i < probabilities.length; i++) {
        if (probabilities[i] > maxProb) {
          maxProb = probabilities[i];
          predictedClassIndex = i;
        }
      }

      // Create probability map
      final multiclassProbabilities = <String, double>{};
      for (int i = 0; i < classes.length; i++) {
        multiclassProbabilities[classes[i]] = probabilities[i];
      }

      // Calculate binary soil/non-soil probabilities
      final soilProb = soilClassIndex != null ? probabilities[soilClassIndex!] : 0.0;
      final nonSoilProb = 1.0 - soilProb;

      final binaryProbabilities = {
        'soil': soilProb,
        'non-soil': nonSoilProb,
      };

      return PredictionResult(
        predictedClass: classes[predictedClassIndex],
        multiclassProbabilities: multiclassProbabilities,
        multiclassConfidence: maxProb,
        binaryProbabilities: binaryProbabilities,
        binaryPrediction: soilProb > 0.5 ? 'soil' : 'non-soil',
        binaryConfidence: soilProb > 0.5 ? soilProb : nonSoilProb,
      );
    } catch (e) {
      print('Prediction error: $e');
      // Return a fallback result
      return PredictionResult(
        predictedClass: 'error',
        multiclassProbabilities: {'error': 1.0},
        multiclassConfidence: 0.0,
        binaryProbabilities: {'soil': 0.5, 'non-soil': 0.5},
        binaryPrediction: 'error',
        binaryConfidence: 0.5,
      );
    }
  }

  List<double> _softmax(List<double> scores) {
    // Find max to prevent overflow
    final maxScore = scores.reduce(math.max);

    // Compute exp(score - max_score) for numerical stability
    final expScores = scores.map((score) => math.exp(score - maxScore)).toList();
    final sumExp = expScores.reduce((a, b) => a + b);

    // Normalize to get probabilities
    return expScores.map((exp) => exp / sumExp).toList();
  }
}


// ============================================================================
// SUPPORT WIDGETS FOR HEATMAP PAGE
// ============================================================================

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
  bool shouldRepaint(
          covariant _GridPainter oldDelegate) =>
      oldDelegate.major != major ||
      oldDelegate.minor != minor ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.thickColor != thickColor;
}

class _ScaleChip extends StatefulWidget {
  final TransformationController controller;
  const _ScaleChip({required this.controller});

  @override
  State<_ScaleChip> createState() =>
      _ScaleChipState();
}

class _ScaleChipState extends State<_ScaleChip> {
  late final VoidCallback _listener;
  double _scale = 1.0;

  @override
  void initState() {
    super.initState();
    _listener = () {
      final m = widget.controller.value;
      setState(() =>
          _scale = m.getMaxScaleOnAxis());
    };
    widget.controller.addListener(_listener);
  }

  @override
  void dispose() {
    widget.controller
        .removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Chip(
      label: Text(
          '${_scale.toStringAsFixed(2)}x'),
      avatar:
          const Icon(Icons.zoom_in_map),
    );
  }
}


class PredictionResult {
  final String predictedClass;
  final Map<String, double> multiclassProbabilities;
  final double multiclassConfidence;
  final Map<String, double> binaryProbabilities;
  final String binaryPrediction;
  final double binaryConfidence;

  PredictionResult({
    required this.predictedClass,
    required this.multiclassProbabilities,
    required this.multiclassConfidence,
    required this.binaryProbabilities,
    required this.binaryPrediction,
    required this.binaryConfidence,
  });
}
