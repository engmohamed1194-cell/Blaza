import 'dart:convert';

import 'package:blaza_core/blaza_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import 'attendance_api.dart';

class UpdateCheckResult {
  UpdateCheckResult({
    required this.hasUpdate,
    this.tagName,
    this.body,
    this.apkUrl,
    this.releaseUrl,
  });

  final bool hasUpdate;
  final String? tagName;
  final String? body;
  final String? apkUrl;
  final String? releaseUrl;
}

class UpdateCheckService {
  UpdateCheckService._();

  static Future<UpdateCheckResult> checkForUpdate() async {
    final info = await PackageInfo.fromPlatform();
    final local = info.version;

    String? repo;
    try {
      final t = await FirebaseFirestore.instance.doc('tenants/default').get();
      repo = (t.data()?['githubRepo'] as String?)?.trim();
    } catch (_) {}

    if (repo == null || !repo.contains('/')) {
      return UpdateCheckResult(hasUpdate: false);
    }

    Map<String, dynamic>? remote;
    try {
      final callable = FirebaseFunctions.instanceFor(region: kFunctionsRegion).httpsCallable('getLatestGitHubRelease');
      final res = await callable.call(<String, dynamic>{'repo': repo});
      final d = res.data;
      if (d is Map) remote = Map<String, dynamic>.from(d);
    } catch (_) {
      remote = await _fetchGitHubDirect(repo);
    }

    if (remote == null) {
      return UpdateCheckResult(hasUpdate: false);
    }

    final rawTag = remote['tagName'] as String? ?? '';
    final tag = rawTag.replaceFirst(RegExp(r'^[vV]'), '');
    if (tag.isEmpty) return UpdateCheckResult(hasUpdate: false);

    final newer = isRemoteNewer(tag, local);
    return UpdateCheckResult(
      hasUpdate: newer,
      tagName: tag,
      body: remote['body'] as String?,
      apkUrl: remote['apkDownloadUrl'] as String?,
      releaseUrl: remote['releaseUrl'] as String?,
    );
  }

  static Future<Map<String, dynamic>?> _fetchGitHubDirect(String repo) async {
    final uri = Uri.parse('https://api.github.com/repos/$repo/releases/latest');
    final res = await http.get(
      uri,
      headers: const {'Accept': 'application/vnd.github+json', 'User-Agent': 'BlazaStaffApp'},
    );
    if (res.statusCode != 200) return null;
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final assets = body['assets'] as List<dynamic>?;
    String? apk;
    if (assets != null) {
      for (final a in assets) {
        final m = a as Map<String, dynamic>;
        final name = m['name'] as String? ?? '';
        if (name.toLowerCase().endsWith('.apk')) {
          apk = m['browser_download_url'] as String?;
          break;
        }
      }
    }
    return {
      'tagName': body['tag_name'],
      'body': body['body'],
      'releaseUrl': body['html_url'],
      'apkDownloadUrl': apk,
    };
  }
}
