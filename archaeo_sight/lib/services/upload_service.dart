import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:connectivity_plus/connectivity_plus.dart';
import '../services/session.dart';
import '../services/session_storage.dart';

class QueuedFile {
  final String path;
  final String folder;
  QueuedFile({required this.path, required this.folder});
  Map<String, dynamic> toJson() => {'path': path, 'folder': folder};
  factory QueuedFile.fromJson(Map<String, dynamic> j) =>
      QueuedFile(path: j['path'], folder: j['folder']);
}

Future<String> encodeBase64(List<int> bytes) async {
  return compute(base64Encode, bytes);
}

class UploadService {
  // Singleton
  static final UploadService _instance = UploadService._internal();
  factory UploadService() => _instance;
  UploadService._internal();

  final List<QueuedFile> queuedFiles = [];
  final Set<String> currentlyUploading = {};

  final ValueNotifier<bool> isActive = ValueNotifier(false);
  final ValueNotifier<String> statusString = ValueNotifier('');
  final ValueNotifier<int> queuedCount = ValueNotifier(0);
  final ValueNotifier<List<QueuedFile>> queuedFilesNotifier = ValueNotifier([]);

  Function? repoRefreshCallback;


  bool _isProcessing = false;
  bool _loaded = false;

  void initialize() {
    _loadQueue().then((_) => _processQueue());
  }

  void setRepoRefreshCallback(Function callback) {
    repoRefreshCallback = callback;
  }


  Future<void> _loadQueue() async {
    if (_loaded) {
      _updateNotifiers();
      return;
    }
    await SessionStorage.loadSession();
    queuedFiles.clear();
    final raw = Session().queuedLocalFilePaths ?? [];
    for (final p in raw) {
      final parts = p.split('|');
      queuedFiles.add(QueuedFile(path: parts[0], folder: parts.length > 1 ? parts[1] : ''));
    }
    _loaded = true;
    _updateNotifiers();
  }

  Future<void> addFiles(List<QueuedFile> files) async {
    for (final f in files) {
      final key = _keyFor(f);
      final exists = queuedFiles.any((q) => q.path == f.path && q.folder == f.folder);
      if (!exists && !currentlyUploading.contains(key)) queuedFiles.add(f);
    }
    queuedFilesNotifier.value = List.from(queuedFiles); // <- update notifier
    await _saveQueue();
    _updateNotifiers();
    _processQueue();
  }

  Future<void> removeFile(QueuedFile file) async {
    final key = _keyFor(file);
    queuedFiles.removeWhere((q) => q.path == file.path && q.folder == file.folder);
    currentlyUploading.remove(key);
    queuedFilesNotifier.value = List.from(queuedFiles); // <- update notifier
    await _saveQueue();
    _updateNotifiers();
  }


  Future<void> _saveQueue() async {
    Session().queuedLocalFilePaths =
        queuedFiles.map((q) => '${q.path}|${q.folder}').toList();
    await SessionStorage.saveSession();
  }

  String _keyFor(QueuedFile q) {
    final name = q.path.split('/').last;
    return q.folder.isEmpty ? name : '${q.folder}/$name';
  }

  void _updateNotifiers() {
    isActive.value = queuedFiles.isNotEmpty || currentlyUploading.isNotEmpty;
    if (currentlyUploading.isNotEmpty) {
      statusString.value = 'Uploading ${currentlyUploading.first.split('/').last}';
    } else if (queuedFiles.isNotEmpty) {
      statusString.value = 'Queued: ${queuedFiles.first.path.split('/').last}';
    } else {
      statusString.value = '';
    }

    queuedCount.value = queuedFiles.length;
    queuedFilesNotifier.value = List.from(queuedFiles);
  }

  Future<void> _processQueue() async {
    if (_isProcessing) return;
    _isProcessing = true;

    try {
      while (queuedFiles.isNotEmpty) {
        final result = await Connectivity().checkConnectivity();
        if (result == ConnectivityResult.none) {
          _updateNotifiers();
          await Future.delayed(const Duration(seconds: 5));
          continue;
        }
        
        final githubToken = Session().githubToken ?? '';
        final sub = Session().sub ?? '';
        if (githubToken.isEmpty || sub.isEmpty) {
          _updateNotifiers();
          break;
        }

        final q = queuedFiles.first;
        final file = File(q.path);
        final name = file.path.split('/').last;
        final pathInRepo = _keyFor(q);

        if (currentlyUploading.contains(pathInRepo)) {
          await Future.delayed(const Duration(milliseconds: 200));
          continue;
        }

        currentlyUploading.add(pathInRepo);
        _updateNotifiers();
        await Future.delayed(Duration.zero);

        try {
          final bytes = await file.readAsBytes();
          final contentBase64 = await encodeBase64(bytes);

          final url = 'https://api.github.com/repos/ArchaeoSight/repo-$sub/contents/$pathInRepo';
          final resp = await http.put(
            Uri.parse(url),
            headers: {
              'Authorization': 'Bearer $githubToken',
              'Accept': 'application/vnd.github+json',
            },
            body: jsonEncode({'message': 'Add $name', 'content': contentBase64}),
          );

          if (resp.statusCode == 201) {
            queuedFiles.removeWhere((e) => e.path == q.path && e.folder == q.folder);
            await _saveQueue();
            await repoRefreshCallback?.call();
          } else {
            debugPrint('Upload failed for $pathInRepo: ${resp.statusCode}');
          }
        } catch (e, st) {
          debugPrint('Upload exception $pathInRepo: $e\n$st');
        } finally {
          currentlyUploading.remove(pathInRepo);
          _updateNotifiers();
          await Future.delayed(const Duration(milliseconds: 50));
        }
      }
    } finally {
      _isProcessing = false;
      _updateNotifiers();
    }
  }

  void startProcessing() => _processQueue();
}
