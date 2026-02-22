import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:connectivity_plus/connectivity_plus.dart';
import '../services/session.dart';
import '../services/session_storage.dart';
import '../services/upload_service.dart';

class RepoItem {
  final String name;
  final bool isFolder;
  RepoItem({required this.name, required this.isFolder});
}

class SyncPage extends StatefulWidget {
  const SyncPage({Key? key}) : super(key: key);
  @override
  State<SyncPage> createState() => _SyncPageState();
}

class _SyncPageState extends State<SyncPage> {
  bool _isLoading = false;
  String currentPath = '';
  List<RepoItem> repoItems = [];
  Set<String> selectedItems = {};
  final uploadService = UploadService();

  String get sub => Session().sub ?? '';
  String get githubToken => Session().githubToken ?? '';
  String? get downloadFolderPath => Session().downloadFolderPath;

  @override
  void initState() {
    super.initState();
    uploadService.initialize();
    uploadService.setRepoRefreshCallback(() async {
      if (!mounted) return;
      await _listRepoFiles();
    });

    uploadService.isActive.addListener(() {
      if (!uploadService.isActive.value) {
        _listRepoFiles();
      }
    });

    _initSync();
  }



  Future<void> _initSync() async {
    await SessionStorage.loadSession();
    await _listRepoFiles();
  }

  /// -------------------------
  /// File Actions
  /// -------------------------
  Future<void> _pickFiles() async {
    final result = await FilePicker.platform.pickFiles(allowMultiple: true);
    if (result == null) return;
    final files = result.files
        .map((f) => QueuedFile(path: f.path!, folder: currentPath))
        .toList();
    await uploadService.addFiles(files);
  }

  Future<void> _createFolder() async {
    final folderController = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("New Folder"),
        content: TextField(
            controller: folderController,
            decoration: const InputDecoration(hintText: "Folder name")),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")),
          TextButton(
              onPressed: () => Navigator.pop(ctx, folderController.text),
              child: const Text("Create")),
        ],
      ),
    );
    if (result == null || result.isEmpty) return;

    final pathInRepo =
        currentPath.isEmpty ? '$result/.gitkeep' : '$currentPath/$result/.gitkeep';
    final url =
        'https://api.github.com/repos/ArchaeoSight/repo-$sub/contents/$pathInRepo';
    final contentBase64 = base64Encode(utf8.encode(''));
    await http.put(Uri.parse(url), headers: {
      'Authorization': 'Bearer $githubToken',
      'Accept': 'application/vnd.github+json',
    }, body: jsonEncode({'message': 'Create folder $result', 'content': contentBase64}));

    await _listRepoFiles();
  }

  Future<void> _selectDownloadFolder() async {
    final path = await FilePicker.platform.getDirectoryPath(dialogTitle: "Choose download folder");
    if (path == null) return;
    Session().downloadFolderPath = path;
    await SessionStorage.saveSession();
    if (!mounted) return;
    setState(() {});
  }

  void _toggleSelectAll() {
    final allPaths = repoItems
        .map((i) => currentPath.isEmpty ? i.name : '$currentPath/${i.name}')
        .toSet();
    final allSelected = allPaths.every((p) => selectedItems.contains(p));
    setState(() {
      if (allSelected) selectedItems.removeAll(allPaths);
      else selectedItems.addAll(allPaths);
    });
  }

  /// -------------------------
  /// Upload queue dialog
  /// -------------------------
  Future<void> _showQueueDialog() async {
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => ValueListenableBuilder<List<QueuedFile>>(
        valueListenable: uploadService.queuedFilesNotifier,
        builder: (context, queuedList, _) {
          return AlertDialog(
            title: const Text('Upload Queue'),
            content: SizedBox(
              width: double.maxFinite,
              child: ListView(
                shrinkWrap: true,
                children: queuedList.map((q) {
                  final fileName = q.path.split('/').last;
                  final key = q.folder.isEmpty ? fileName : '${q.folder}/$fileName';
                  final isUploading = uploadService.currentlyUploading.contains(key);
                  return ListTile(
                    title: Text(fileName, overflow: TextOverflow.ellipsis),
                    subtitle: isUploading
                        ? const LinearProgressIndicator()
                        : null,
                    trailing: IconButton(
                      icon: const Icon(Icons.delete, color: Colors.red),
                      onPressed: () async {
                        await uploadService.removeFile(q);
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Close')),
            ],
          );
        },
      ),
    );

  }

  /// -------------------------
  /// Repo listing
  /// -------------------------
  Future<void> _listRepoFiles() async {
    if (githubToken.isEmpty) return;
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final url =
          'https://api.github.com/repos/ArchaeoSight/repo-$sub/contents${currentPath.isEmpty ? '' : '/$currentPath'}';
      final resp = await http.get(Uri.parse(url), headers: {
        'Authorization': 'Bearer $githubToken',
        'Accept': 'application/vnd.github+json',
      });

      if (resp.statusCode == 200) {
        final filesJson = jsonDecode(resp.body) as List;
        repoItems = filesJson
            .map((f) => RepoItem(name: f['name'], isFolder: f['type'] == 'dir'))
            .where((i) => i.name != '.gitkeep')
            .toList();
        Session().cachedRepoStructure[currentPath] = repoItems;
        await SessionStorage.saveSession();
      } else {
        repoItems = Session().cachedRepoStructure[currentPath] ?? [];
      }
    } catch (_) {
      repoItems = Session().cachedRepoStructure[currentPath] ?? [];
    } finally {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  /// -------------------------
  /// Download & Delete
  /// -------------------------
  Future<void> _downloadSelectedItems() async {
    if (selectedItems.isEmpty) return;
    String? folder = downloadFolderPath;
    if (folder == null) {
      await _selectDownloadFolder();
      folder = downloadFolderPath;
      if (folder == null) return;
    }

    setState(() => _isLoading = true);

    for (final path in selectedItems.toList()) {
      final fileName = path.split('/').last;
      try {
        final url =
            'https://api.github.com/repos/ArchaeoSight/repo-$sub/contents/$path';
        final resp = await http.get(Uri.parse(url), headers: {
          'Authorization': 'Bearer $githubToken',
          'Accept': 'application/vnd.github+json',
        });

        if (resp.statusCode != 200) continue;

        final json = jsonDecode(resp.body);
        List<int> bytes;
        if (json['download_url'] != null) {
          final raw = await http.get(Uri.parse(json['download_url']));
          bytes = raw.bodyBytes;
        } else {
          var content = (json['content'] ?? '').replaceAll('\n', '');
          while (content.length % 4 != 0) content += '=';
          bytes = base64Decode(content);
        }

        final file = File('$folder/$fileName');
        await file.writeAsBytes(bytes);
      } catch (_) {}
    }

    selectedItems.clear();
    if (!mounted) return;
    setState(() => _isLoading = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text("Downloaded selected files")));
    await _listRepoFiles();
  }

  Future<void> _deleteSelectedItems() async {
    if (selectedItems.isEmpty) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete selected items?'),
        content: Text('Are you sure you want to delete ${selectedItems.length} item(s)?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _isLoading = true);

    for (final path in selectedItems.toList()) {
      await _deletePathRecursively(path);
    }

    selectedItems.clear();
    await _listRepoFiles();
    if (!mounted) return;
    setState(() => _isLoading = false);
  }

  Future<void> _deletePathRecursively(String path) async {
    final githubToken = Session().githubToken ?? '';
    final sub = Session().sub ?? '';
    final url =
        'https://api.github.com/repos/ArchaeoSight/repo-$sub/contents/$path';
    final resp = await http.get(Uri.parse(url), headers: {
      'Authorization': 'Bearer $githubToken',
      'Accept': 'application/vnd.github+json',
    });

    if (resp.statusCode != 200) return;

    final jsonData = jsonDecode(resp.body);
    
    // If it’s a file
    if (jsonData is Map && jsonData['type'] == 'file') {
      final sha = jsonData['sha'];
      await http.delete(Uri.parse(url),
          headers: {
            'Authorization': 'Bearer $githubToken',
            'Accept': 'application/vnd.github+json',
          },
          body: jsonEncode({'message': 'Delete $path', 'sha': sha}));
    } 
    // If it’s a folder
    else if (jsonData is List) {
      for (final item in jsonData) {
        final itemPath = item['path'];
        await _deletePathRecursively(itemPath);
      }
    }
  }


  Widget _buildIcon(String name, bool isFolder) {
    if (isFolder) return const Icon(Icons.folder, color: Colors.grey);
    final ext = name.split('.').last.toLowerCase();
    if (['png', 'jpg', 'jpeg', 'gif'].contains(ext)) return const Icon(Icons.image, color: Colors.orange);
    if (['pdf'].contains(ext)) return const Icon(Icons.picture_as_pdf, color: Colors.red);
    if (['csv'].contains(ext)) return const Icon(Icons.table_chart, color: Colors.green);
    if (['mp4', 'mov', 'mkv'].contains(ext)) return const Icon(Icons.movie, color: Colors.purple);
    if (['mp3', 'opus'].contains(ext)) return const Icon(Icons.music_note, color: Colors.blue);
    if (['zip'].contains(ext)) return const Icon(Icons.archive, color: Colors.brown);
    return const Icon(Icons.insert_drive_file, color: Colors.grey);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Upload/download progress bar
                ValueListenableBuilder<bool>(
                  valueListenable: uploadService.isActive,
                  builder: (context, active, _) {
                    if (!active) return const SizedBox.shrink();

                    // Only show the bar if currently uploading OR queued
                    final hasUploading = uploadService.currentlyUploading.isNotEmpty;
                    final hasQueued = uploadService.queuedFiles.isNotEmpty && !hasUploading;

                    if (hasUploading) {
                      // indeterminate bar
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const LinearProgressIndicator(), // moving
                          const SizedBox(height: 6),
                          ValueListenableBuilder<String>(
                            valueListenable: uploadService.statusString,
                            builder: (context, status, _) => Text(
                              status,
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                      );
                    } else if (hasQueued) {
                      // empty bar (0%)
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const LinearProgressIndicator(value: 0), // empty
                          const SizedBox(height: 6),
                          ValueListenableBuilder<String>(
                            valueListenable: uploadService.statusString,
                            builder: (context, status, _) => Text(
                              status,
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                      );
                    } else {
                      return const SizedBox.shrink();
                    }
                  },
                ),

                // Breadcrumb
                Wrap(
                  children: [
                    TextButton(
                        onPressed: () {
                          currentPath = '';
                          _listRepoFiles();
                        },
                        child: const Text("Root")),
                    if (currentPath.isNotEmpty)
                      ...currentPath.split('/').map((folder) {
                        final idx = currentPath.split('/').indexOf(folder);
                        final pathToHere =
                            currentPath.split('/').take(idx + 1).join('/');
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(" / "),
                            TextButton(
                                onPressed: () {
                                  currentPath = pathToHere;
                                  _listRepoFiles();
                                },
                                child: Text(folder)),
                          ],
                        );
                      }),
                  ],
                ),

                const SizedBox(height: 8),

                // Action buttons
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ElevatedButton.icon(
                        onPressed: githubToken.isEmpty ? null : _pickFiles,
                        icon: const Icon(Icons.upload_file),
                        label: const Text("Upload Files"),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        onPressed: _createFolder,
                        icon: const Icon(Icons.create_new_folder),
                        label: const Text("New Folder"),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        onPressed: _toggleSelectAll,
                        icon: const Icon(Icons.select_all),
                        label: const Text("Select All"),
                      ),
                      const SizedBox(width: 8),
                      ValueListenableBuilder<int>(
                        valueListenable: uploadService.queuedCount,
                        builder: (context, active, _) {
                          return ElevatedButton.icon(
                            onPressed: _showQueueDialog,
                            icon: const Icon(Icons.queue),
                            label: Text('Queue (${uploadService.queuedFiles.length})'),
                          );
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 8),

                // File actions
                if (selectedItems.isNotEmpty)
                  Container(
                    color: Colors.grey.shade200,
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      children: [
                        Text('${selectedItems.length} selected'),
                        const Spacer(),
                        IconButton(
                            onPressed: _downloadSelectedItems,
                            icon: const Icon(Icons.download)),
                        IconButton(
                            onPressed: _deleteSelectedItems,
                            icon: const Icon(Icons.delete, color: Colors.red)),
                      ],
                    ),
                  ),

                const SizedBox(height: 8),

                // Repo items list
                Expanded(
                  child: ListView.builder(
                    itemCount: repoItems.length,
                    itemBuilder: (ctx, idx) {
                      final item = repoItems[idx];
                      final pathInRepo = currentPath.isEmpty
                          ? item.name
                          : '$currentPath/${item.name}';
                      final isSelected = selectedItems.contains(pathInRepo);

                      return ListTile(
                        leading: Checkbox(
                          value: isSelected,
                          onChanged: (v) {
                            setState(() {
                              if (v == true) selectedItems.add(pathInRepo);
                              else selectedItems.remove(pathInRepo);
                            });
                          },
                        ),
                        title: Row(
                          children: [
                            _buildIcon(item.name, item.isFolder),
                            const SizedBox(width: 8),
                            Expanded(child: Text(item.name, overflow: TextOverflow.ellipsis)),
                          ],
                        ),
                        onTap: () {
                          if (item.isFolder) {
                            setState(() {
                              currentPath = pathInRepo;
                              selectedItems.clear();
                              _listRepoFiles();
                            });
                          }
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

          // Download location selector
          Positioned(
            left: 16,
            bottom: 16,
            child: ElevatedButton.icon(
              onPressed: _selectDownloadFolder,
              icon: const Icon(Icons.folder_open),
              label: Text(downloadFolderPath != null
                  ? downloadFolderPath!.split(Platform.pathSeparator).last
                  : "Select Folder"),
            ),
          ),
        ],
      ),
    );
  }
}
