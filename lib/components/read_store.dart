// ============================================================================
// read_store.dart
// ============================================================================

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

class ReadStore {
  ReadStore._();

  static const int _maxIds = 400;

  static Future<File> _file(String userKey) async {
    final dir = await getApplicationDocumentsDirectory();
    final safe = userKey.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    return File('${dir.path}/read_notifs_$safe.json');
  }

  static Future<Set<String>> load(String userKey) async {
    try {
      final f = await _file(userKey);
      if (!await f.exists()) return <String>{};
      final decoded = jsonDecode(await f.readAsString());
      if (decoded is List) return decoded.map((e) => e.toString()).toSet();
    } catch (e) {
      if (kDebugMode) debugPrint('ReadStore.load failed: $e');
    }
    return <String>{};
  }

  static Future<void> save(String userKey, Set<String> ids) async {
    try {
      final list = ids.toList();
      final keep =
          list.length > _maxIds ? list.sublist(list.length - _maxIds) : list;
      final f = await _file(userKey);
      await f.writeAsString(jsonEncode(keep), flush: true);
    } catch (e) {
      if (kDebugMode) debugPrint('ReadStore.save failed: $e');
    }
  }
}