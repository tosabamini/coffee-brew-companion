import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// お店の候補
class PlaceCandidate {
  final String id;
  final String name;
  final String? address;
  final double? lat;
  final double? lng;

  /// 今いる場所からの距離（m）。分からないときは null
  final double? distanceM;

  const PlaceCandidate({
    required this.id,
    required this.name,
    this.address,
    this.lat,
    this.lng,
    this.distanceM,
  });
}

/// Google Places API (New) でお店を探す。
///
/// 勝手に課金されないように:
/// - 取るのは名前・住所・位置だけ（Pro の項目。月 5,000 回まで無料。評価や営業時間などの高い項目は取らない）
/// - アプリで今月の回数を数え、[monthlyLimit] 回で止める（places_usage.json）
/// - Google Cloud 側でも 1 日の上限を設定してもらう（手順は別ページ）
///
/// キーはビルド時に lib/config/places_key.json（Git に入らない）から渡す。
class PlacesService {
  PlacesService._();

  static const String _key = String.fromEnvironment('GOOGLE_PLACES_KEY');
  static const int monthlyLimit = 1000;
  static const String _fieldMask =
      'places.id,places.displayName,places.formattedAddress,places.shortFormattedAddress,places.location';

  static bool get hasKey => _key.isNotEmpty;

  // ---------- 回数 ----------
  static String _month() {
    final n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}';
  }

  static Future<File> _usageFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/places_usage.json');
  }

  /// 今月使った回数
  static Future<int> usedThisMonth() async {
    try {
      final f = await _usageFile();
      if (!await f.exists()) return 0;
      final j = jsonDecode(await f.readAsString());
      if (j is Map && j['month'] == _month()) return (j['count'] as num?)?.toInt() ?? 0;
    } catch (_) {}
    return 0;
  }

  /// 1 回分を数える。上限に達していたら投げる（通信する前に呼ぶ）
  static Future<void> _countOne() async {
    final used = await usedThisMonth();
    if (used >= monthlyLimit) {
      throw Exception('今月の検索の上限（$monthlyLimit 回）に達しました。店名を入力してください');
    }
    final f = await _usageFile();
    await f.writeAsString(jsonEncode({'month': _month(), 'count': used + 1}));
  }

  // ---------- 今いる場所 ----------
  /// 位置情報を取る。使えないときは理由を投げる
  static Future<Position> currentPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw Exception('スマホの位置情報がオフになっています');
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      throw Exception('位置情報の使用が許可されていません');
    }
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
    } catch (_) {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) return last;
      throw Exception('今いる場所が分かりませんでした');
    }
  }

  // ---------- 検索 ----------
  /// 近くのカフェ（近い順、最大 10 件）
  static Future<List<PlaceCandidate>> nearby(double lat, double lng) async {
    var types = ['cafe', 'coffee_shop'];
    for (final radius in [300.0, 1000.0]) {
      List<PlaceCandidate> r;
      try {
        r = await _nearby(lat, lng, radius, types);
      } on _TypeError {
        // 種類の名前が通らなかったときは cafe だけでやり直す
        types = ['cafe'];
        r = await _nearby(lat, lng, radius, types);
      }
      if (r.isNotEmpty) return r;
    }
    return [];
  }

  static Future<List<PlaceCandidate>> _nearby(
      double lat, double lng, double radius, List<String> types) async {
    final body = {
      'includedTypes': types,
      'maxResultCount': 10,
      'rankPreference': 'DISTANCE',
      'languageCode': 'ja',
      'locationRestriction': {
        'circle': {
          'center': {'latitude': lat, 'longitude': lng},
          'radius': radius,
        },
      },
    };
    final j = await _post('https://places.googleapis.com/v1/places:searchNearby', body);
    return _parse(j, lat, lng);
  }

  /// 店名で探す（場所が分かっていれば、その近くを優先）
  static Future<List<PlaceCandidate>> searchText(String query, {double? lat, double? lng}) async {
    final body = <String, dynamic>{
      'textQuery': query,
      'pageSize': 10,
      'languageCode': 'ja',
    };
    if (lat != null && lng != null) {
      body['locationBias'] = {
        'circle': {
          'center': {'latitude': lat, 'longitude': lng},
          'radius': 5000.0,
        },
      };
    }
    final j = await _post('https://places.googleapis.com/v1/places:searchText', body);
    return _parse(j, lat, lng);
  }

  static Future<Map<String, dynamic>> _post(String url, Map<String, dynamic> body) async {
    if (!hasKey) throw Exception('Google のキーが設定されていません');
    await _countOne();
    final res = await http
        .post(
          Uri.parse(url),
          headers: {
            'Content-Type': 'application/json',
            'X-Goog-Api-Key': _key,
            'X-Goog-FieldMask': _fieldMask,
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));
    final decoded = jsonDecode(utf8.decode(res.bodyBytes));
    if (res.statusCode != 200) {
      Object? message;
      if (decoded is Map) {
        final err = decoded['error'];
        if (err is Map) message = err['message'];
      }
      final text = message?.toString() ?? '';
      if (res.statusCode == 400 && text.contains('type')) throw _TypeError();
      if (res.statusCode == 429) {
        throw Exception('Google 側の 1 日の上限に達しました。店名を入力してください');
      }
      throw Exception('お店を探せませんでした（${res.statusCode}）: $text');
    }
    return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
  }

  static List<PlaceCandidate> _parse(Map<String, dynamic> j, double? lat, double? lng) {
    final places = (j['places'] as List?) ?? const [];
    final out = <PlaceCandidate>[];
    for (final p in places) {
      if (p is! Map) continue;
      final dn = p['displayName'];
      final name = dn is Map ? dn['text']?.toString() : null;
      if (name == null || name.isEmpty) continue;
      final loc = p['location'];
      final plat = loc is Map ? (loc['latitude'] as num?)?.toDouble() : null;
      final plng = loc is Map ? (loc['longitude'] as num?)?.toDouble() : null;
      double? dist;
      if (lat != null && lng != null && plat != null && plng != null) {
        dist = _distance(lat, lng, plat, plng);
      }
      out.add(PlaceCandidate(
        id: p['id']?.toString() ?? '',
        name: name,
        address: (p['shortFormattedAddress'] ?? p['formattedAddress'])?.toString(),
        lat: plat,
        lng: plng,
        distanceM: dist,
      ));
    }
    return out;
  }

  static double _distance(double lat1, double lng1, double lat2, double lng2) {
    const r = 6371000.0;
    double rad(double d) => d * math.pi / 180;
    final dLat = rad(lat2 - lat1);
    final dLng = rad(lng2 - lng1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.sin(dLng / 2) * math.sin(dLng / 2);
    return 2 * r * math.asin(math.sqrt(a));
  }
}

class _TypeError implements Exception {
  @override
  String toString() => 'お店の種類の指定が Google に受け付けられませんでした';
}
