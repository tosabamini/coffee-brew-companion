import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/cafe_visit.dart';

/// カフェ記録の保存。記録は cafe_visits.json（バックアップの対象）、
/// 写真は cafe_photos フォルダ（バックアップには入らない）。
class CafeStorage {
  CafeStorage._();

  static const String _fileName = 'cafe_visits.json';
  static const String _photoDirName = 'cafe_photos';

  static Directory? _photoDir;

  static Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_fileName');
  }

  /// 写真フォルダ（なければ作る）
  static Future<Directory> photoDir() async {
    if (_photoDir != null) return _photoDir!;
    final dir = await getApplicationDocumentsDirectory();
    final d = Directory('${dir.path}/$_photoDirName');
    if (!await d.exists()) await d.create(recursive: true);
    _photoDir = d;
    return d;
  }

  /// 写真ファイル名 → ファイル（photoDir() を一度呼んだあとに使う）
  static File photoFile(String name) => File('${_photoDir!.path}/$name');

  /// 新しい順
  static Future<List<CafeVisit>> load() async {
    await photoDir();
    final f = await _file();
    if (!await f.exists()) return [];
    try {
      final list = jsonDecode(await f.readAsString()) as List;
      final visits = list
          .whereType<Map>()
          .map((e) => CafeVisit.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      visits.sort((a, b) => b.visitedAt.compareTo(a.visitedAt));
      return visits;
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(List<CafeVisit> visits) async {
    final f = await _file();
    await f.writeAsString(jsonEncode(visits.map((v) => v.toJson()).toList()));
  }

  /// 1件を追加または上書き
  static Future<void> upsert(CafeVisit visit) async {
    final all = await load();
    final i = all.indexWhere((v) => v.id == visit.id);
    if (i >= 0) {
      all[i] = visit;
    } else {
      all.add(visit);
    }
    await save(all);
  }

  /// 1件と、その写真を消す
  static Future<void> delete(CafeVisit visit) async {
    final all = await load();
    all.removeWhere((v) => v.id == visit.id);
    await save(all);
    for (final p in visit.photos) {
      await deletePhoto(p);
    }
  }

  static int _seq = 0;

  /// 撮った・選んだ写真をアプリ内にコピーして、そのファイル名を返す
  static Future<String> importPhoto(String sourcePath) async {
    final d = await photoDir();
    final dot = sourcePath.lastIndexOf('.');
    final ext = dot >= 0 ? sourcePath.substring(dot).toLowerCase() : '.jpg';
    final name = '${DateTime.now().millisecondsSinceEpoch}_${_seq++}$ext';
    await File(sourcePath).copy('${d.path}/$name');
    return name;
  }

  static Future<void> deletePhoto(String name) async {
    try {
      final f = File('${(await photoDir()).path}/$name');
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }
}
