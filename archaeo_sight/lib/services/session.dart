import '../pages/sync_page.dart';

class Session {
  static final Session _instance = Session._internal();
  factory Session() => _instance;
  Session._internal();

  String? sub;
  String? displayName;
  String? avatarUrl;
  String? githubToken;
  List<String>? cachedRepoFiles;
  List<String>? queuedLocalFilePaths;
  String? downloadFolderPath;
  Map<String, List<RepoItem>> cachedRepoStructure = {};
  List<Map<String, dynamic>>? queuedFiles;
}
