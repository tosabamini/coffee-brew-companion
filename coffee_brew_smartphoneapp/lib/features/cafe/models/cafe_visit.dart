/// カフェで飲んだコーヒーの記録（自分で淹れた抽出の記録とは別）
class CafeVisit {
  final String id;
  final DateTime visitedAt;

  /// 写真のファイル名（アプリ内の cafe_photos フォルダに保存）
  final List<String> photos;

  final String cafeName;

  /// Google のお店の id（候補から選んだときだけ）
  final String? placeId;
  final String? address;
  final double? lat;
  final double? lng;

  /// 飲んだコーヒー・味・雰囲気（自由入力）
  final String? coffee;
  final String? taste;
  final String? atmosphere;

  const CafeVisit({
    required this.id,
    required this.visitedAt,
    this.photos = const [],
    required this.cafeName,
    this.placeId,
    this.address,
    this.lat,
    this.lng,
    this.coffee,
    this.taste,
    this.atmosphere,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'visitedAt': visitedAt.toIso8601String(),
        'photos': photos,
        'cafeName': cafeName,
        'placeId': placeId,
        'address': address,
        'lat': lat,
        'lng': lng,
        'coffee': coffee,
        'taste': taste,
        'atmosphere': atmosphere,
      };

  factory CafeVisit.fromJson(Map<String, dynamic> j) => CafeVisit(
        id: j['id']?.toString() ?? DateTime.now().millisecondsSinceEpoch.toString(),
        visitedAt: DateTime.tryParse(j['visitedAt']?.toString() ?? '') ?? DateTime.now(),
        photos: ((j['photos'] as List?) ?? const []).map((e) => e.toString()).toList(),
        cafeName: j['cafeName']?.toString() ?? '',
        placeId: j['placeId'] as String?,
        address: j['address'] as String?,
        lat: (j['lat'] as num?)?.toDouble(),
        lng: (j['lng'] as num?)?.toDouble(),
        coffee: j['coffee'] as String?,
        taste: j['taste'] as String?,
        atmosphere: j['atmosphere'] as String?,
      );
}
