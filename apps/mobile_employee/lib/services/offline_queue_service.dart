import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_flutter/hive_flutter.dart';

const _kHiveKeyName = 'blaza_hive_aes_key_v1';
const _kBoxName = 'offline_attendance_v1';

/// Encrypted Hive queue for attendance events when offline.
class OfflineQueueService {
  OfflineQueueService._();

  static const FlutterSecureStorage _secure = FlutterSecureStorage();
  static HiveAesCipher? _cipher;
  static Box<String>? _box;

  static Future<void> initEncryption() async {
    if (_cipher != null) return;
    var secret = await _secure.read(key: _kHiveKeyName);
    secret ??= base64UrlEncode(List<int>.generate(48, (_) => Random.secure().nextInt(256)));
    await _secure.write(key: _kHiveKeyName, value: secret);
    final hash = sha256.convert(utf8.encode(secret));
    _cipher = HiveAesCipher(Uint8List.fromList(hash.bytes));
  }

  static Future<void> openBox() async {
    await initEncryption();
    _box ??= await Hive.openBox<String>(_kBoxName, encryptionCipher: _cipher);
  }

  static Future<void> enqueue(Map<String, dynamic> payload) async {
    await openBox();
    final id = payload['clientRecordId'] as String? ?? DateTime.now().microsecondsSinceEpoch.toString();
    await _box!.put(id, jsonEncode(payload));
  }

  static Future<List<Map<String, dynamic>>> pending() async {
    await openBox();
    final out = <Map<String, dynamic>>[];
    for (final raw in _box!.values) {
      try {
        out.add(Map<String, dynamic>.from(jsonDecode(raw) as Map));
      } catch (_) {}
    }
    return out;
  }

  static Future<void> remove(String clientRecordId) async {
    await openBox();
    await _box!.delete(clientRecordId);
  }

  static Future<int> pendingCount() async {
    await openBox();
    return _box!.length;
  }
}
