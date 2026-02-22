import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'session.dart';
import '../pages/sync_page.dart'; // for RepoItem

class SessionStorage {
  static const _keysub = 'sub';
  static const _keyDisplayName = 'displayName';
  static const _keyAvatarUrl = 'avatarUrl';
  static const _keyGithubToken = 'githubToken';
  static const _keyCachedRepoFiles = 'cachedRepoFiles';
  static const _keyQueuedLocalFiles = 'queuedLocalFiles';
  static const _keyDownloadFolderPath = 'downloadFolderPath';
  static const _keyCachedRepoStructure = 'cachedRepoStructure';

  static Future<void> saveSession() async {
    final prefs = await SharedPreferences.getInstance();
    final session = Session();

    await prefs.setString(_keysub, session.sub ?? '');
    await prefs.setString(_keyDisplayName, session.displayName ?? '');
    await prefs.setString(_keyAvatarUrl, session.avatarUrl ?? '');
    await prefs.setString(_keyGithubToken, session.githubToken ?? '');

    if (session.cachedRepoFiles != null) {
      await prefs.setStringList(_keyCachedRepoFiles, session.cachedRepoFiles!);
    }

    if (session.queuedLocalFilePaths != null) {
      await prefs.setStringList(_keyQueuedLocalFiles, session.queuedLocalFilePaths!);
    }

    if (session.downloadFolderPath != null) {
      await prefs.setString(_keyDownloadFolderPath, session.downloadFolderPath!);
    }

    final cacheMap = session.cachedRepoStructure.map((key, value) => MapEntry(
        key,
        value
            .map((item) => {'name': item.name, 'isFolder': item.isFolder})
            .toList()));
    await prefs.setString(_keyCachedRepoStructure, jsonEncode(cacheMap));
  }

  static Future<void> loadSession() async {
    final prefs = await SharedPreferences.getInstance();
    final session = Session();

    session.sub = prefs.getString(_keysub)?.isNotEmpty == true ? prefs.getString(_keysub) : null;
    session.displayName =
        prefs.getString(_keyDisplayName)?.isNotEmpty == true ? prefs.getString(_keyDisplayName) : null;
    session.avatarUrl =
        prefs.getString(_keyAvatarUrl)?.isNotEmpty == true ? prefs.getString(_keyAvatarUrl) : null;
    session.githubToken =
        prefs.getString(_keyGithubToken)?.isNotEmpty == true ? prefs.getString(_keyGithubToken) : null;

    session.cachedRepoFiles = prefs.getStringList(_keyCachedRepoFiles) ?? [];
    session.queuedLocalFilePaths = prefs.getStringList(_keyQueuedLocalFiles) ?? [];
    session.downloadFolderPath = prefs.getString(_keyDownloadFolderPath);
    
    // Load cachedRepoStructure
    final cacheJson = prefs.getString(_keyCachedRepoStructure);
    if (cacheJson != null) {
      final decoded = jsonDecode(cacheJson) as Map<String, dynamic>;
      session.cachedRepoStructure = decoded.map((key, value) => MapEntry(
          key,
          (value as List)
              .map((item) => RepoItem(name: item['name'], isFolder: item['isFolder']))
              .toList()));
    }
  }

  static Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keysub);
    await prefs.remove(_keyDisplayName);
    await prefs.remove(_keyAvatarUrl);
    await prefs.remove(_keyGithubToken);
    await prefs.remove(_keyCachedRepoFiles);
    await prefs.remove(_keyQueuedLocalFiles);
    await prefs.remove(_keyDownloadFolderPath);
    await prefs.remove(_keyCachedRepoStructure);

    final session = Session();
    session.sub = null;
    session.displayName = null;
    session.avatarUrl = null;
    session.githubToken = null;
    session.cachedRepoFiles = [];
    session.queuedLocalFilePaths = [];
    session.downloadFolderPath = null;
    session.cachedRepoStructure = {};
  }
}
