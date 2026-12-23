import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../theme/app_theme.dart';
import '../models/cafe_visit.dart';
import '../services/cafe_storage.dart';
import '../services/places_service.dart';

String _msg(Object e) => e.toString().replaceFirst('Exception: ', '');

String _dist(double m) => m < 1000 ? '${m.round()}m' : '${(m / 1000).toStringAsFixed(1)}km';

/// カフェの記録を作る・直す画面（push で開き、保存したら記録を返して閉じる）
class CafeEditScreen extends StatefulWidget {
  final CafeVisit? existing;

  const CafeEditScreen({super.key, this.existing});

  @override
  State<CafeEditScreen> createState() => _CafeEditScreenState();
}

class _CafeEditScreenState extends State<CafeEditScreen> {
  final _name = TextEditingController();
  final _query = TextEditingController();
  final _coffee = TextEditingController();
  final _taste = TextEditingController();
  final _atmosphere = TextEditingController();

  late DateTime _visitedAt;
  List<String> _photos = [];

  /// この画面で足した写真（保存せずに閉じたら消す）
  final List<String> _added = [];

  /// この画面で外した元の写真（保存したら消す）
  final List<String> _removed = [];
  bool _saved = false;
  bool _photoReady = false;

  // 選んだお店
  String? _placeId;
  String? _address;
  double? _lat;
  double? _lng;

  // 今いる場所と候補
  double? _hereLat;
  double? _hereLng;
  List<PlaceCandidate> _candidates = [];
  bool _searching = false;
  String? _searchNote;
  int _used = 0;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _visitedAt = e?.visitedAt ?? DateTime.now();
    if (e != null) {
      _photos = [...e.photos];
      _name.text = e.cafeName;
      _placeId = e.placeId;
      _address = e.address;
      _lat = e.lat;
      _lng = e.lng;
      _coffee.text = e.coffee ?? '';
      _taste.text = e.taste ?? '';
      _atmosphere.text = e.atmosphere ?? '';
    }
    CafeStorage.photoDir().then((_) {
      if (mounted) setState(() => _photoReady = true);
    });
    PlacesService.usedThisMonth().then((u) {
      if (mounted) setState(() => _used = u);
    });
    if (e == null) {
      if (PlacesService.hasKey) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _findNearby();
        });
      } else {
        _searchNote = 'Google のキーが未設定のため、お店の提案は使えません。店名を入力してください。';
      }
    }
  }

  @override
  void dispose() {
    if (!_saved) {
      for (final p in _added) {
        CafeStorage.deletePhoto(p);
      }
    }
    for (final c in [_name, _query, _coffee, _taste, _atmosphere]) {
      c.dispose();
    }
    super.dispose();
  }

  void _snack(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  // ---------- 写真 ----------
  Future<void> _addPhotos() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('カメラで撮影'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('ライブラリから選択（複数可）'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    final picker = ImagePicker();
    final List<XFile> picked;
    try {
      if (source == ImageSource.camera) {
        final one = await picker.pickImage(
            source: ImageSource.camera, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
        picked = one == null ? [] : [one];
      } else {
        picked = await picker.pickMultiImage(maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
      }
    } catch (e) {
      _snack('写真を読み込めませんでした: ${_msg(e)}');
      return;
    }
    for (final x in picked) {
      try {
        final name = await CafeStorage.importPhoto(x.path);
        _added.add(name);
        if (mounted) setState(() => _photos.add(name));
      } catch (e) {
        _snack('写真を保存できませんでした: ${_msg(e)}');
      }
    }
  }

  void _removePhoto(String name) {
    setState(() => _photos.remove(name));
    if (_added.remove(name)) {
      CafeStorage.deletePhoto(name);
    } else {
      _removed.add(name);
    }
  }

  // ---------- お店 ----------
  Future<void> _findNearby() async {
    setState(() {
      _searching = true;
      _searchNote = '近くのお店を探しています…';
      _candidates = [];
    });
    try {
      final pos = await PlacesService.currentPosition();
      _hereLat = pos.latitude;
      _hereLng = pos.longitude;
      final r = await PlacesService.nearby(pos.latitude, pos.longitude);
      if (!mounted) return;
      setState(() {
        _candidates = r;
        _searchNote = r.isEmpty
            ? '近く（1km 以内）にカフェが見つかりませんでした。店名で探すか、名前を入力してください。'
            : 'このお店ですか？（今いる場所の近く）';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _searchNote = '${_msg(e)}。店名で探すか、名前を入力してください。');
    } finally {
      if (mounted) setState(() => _searching = false);
      _refreshUsed();
    }
  }

  Future<void> _searchByName() async {
    final q = _query.text.trim();
    if (q.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _searching = true;
      _searchNote = '「$q」を探しています…';
      _candidates = [];
    });
    try {
      final r = await PlacesService.searchText(q, lat: _hereLat, lng: _hereLng);
      if (!mounted) return;
      setState(() {
        _candidates = r;
        _searchNote = r.isEmpty ? '見つかりませんでした。下の店名の欄に入力してください。' : 'このお店ですか？';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _searchNote = _msg(e));
    } finally {
      if (mounted) setState(() => _searching = false);
      _refreshUsed();
    }
  }

  void _refreshUsed() {
    PlacesService.usedThisMonth().then((u) {
      if (mounted) setState(() => _used = u);
    });
  }

  void _choose(PlaceCandidate c) {
    setState(() {
      _placeId = c.id;
      _address = c.address;
      _lat = c.lat;
      _lng = c.lng;
      _name.text = c.name;
    });
  }

  // ---------- 日時 ----------
  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _visitedAt,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_visitedAt));
    setState(() {
      _visitedAt = DateTime(d.year, d.month, d.day, t?.hour ?? _visitedAt.hour, t?.minute ?? _visitedAt.minute);
    });
  }

  // ---------- 保存 ----------
  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      _snack('店名を入れてください');
      return;
    }
    String? opt(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final e = widget.existing;
    // 名前を手で書き換えて候補と違う店になった場合も、選んだ店の情報はそのまま残す
    final visit = CafeVisit(
      id: e?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      visitedAt: _visitedAt,
      photos: [..._photos],
      cafeName: name,
      placeId: _placeId,
      address: _address,
      lat: _lat,
      lng: _lng,
      coffee: opt(_coffee),
      taste: opt(_taste),
      atmosphere: opt(_atmosphere),
    );
    try {
      await CafeStorage.upsert(visit);
    } catch (err) {
      _snack('保存できませんでした: ${_msg(err)}');
      return;
    }
    _saved = true;
    for (final p in _removed) {
      await CafeStorage.deletePhoto(p);
    }
    if (mounted) Navigator.pop(context, visit);
  }

  // ---------- 画面 ----------
  @override
  Widget build(BuildContext context) {
    final d = _visitedAt;
    final dateText =
        '${d.year}年${d.month}月${d.day}日 ${d.hour}:${d.minute.toString().padLeft(2, '0')}';
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'カフェの記録' : '記録を直す',
            style: AppTheme.display(fontSize: 20, color: BrewColors.espresso)),
        actions: [TextButton(onPressed: _save, child: const Text('保存'))],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _photoStrip(),
          const SizedBox(height: 16),
          _placeCard(),
          const SizedBox(height: 12),
          _field(_name, '店名'),
          if (_address != null)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 4),
              child: Text(_address!, style: const TextStyle(color: BrewColors.mocha, fontSize: 12)),
            ),
          const SizedBox(height: 12),
          InkWell(
            onTap: _pickDate,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: Row(children: [
                const Icon(Icons.event, size: 18, color: BrewColors.mocha),
                const SizedBox(width: 8),
                Text(dateText),
                const Spacer(),
                const Text('変える', style: TextStyle(color: BrewColors.caramel)),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          _field(_coffee, '飲んだコーヒー', hint: '例：エチオピア ゲイシャ／ハンドドリップ'),
          const SizedBox(height: 12),
          _field(_taste, '味', lines: 3),
          const SizedBox(height: 12),
          _field(_atmosphere, '雰囲気', lines: 3),
          const SizedBox(height: 24),
          FilledButton(onPressed: _save, child: const Text('保存')),
        ],
      ),
    );
  }

  Widget _field(TextEditingController c, String label, {String? hint, int lines = 1}) {
    return TextField(
      controller: c,
      minLines: lines,
      maxLines: lines == 1 ? 1 : 8,
      decoration: InputDecoration(labelText: label, hintText: hint),
    );
  }

  Widget _photoStrip() {
    return SizedBox(
      height: 120,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          if (_photoReady)
            for (final p in _photos)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.file(CafeStorage.photoFile(p),
                          width: 120, height: 120, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                              width: 120, height: 120, color: BrewColors.oat,
                              child: const Icon(Icons.broken_image, color: BrewColors.mocha))),
                    ),
                    Positioned(
                      right: 2,
                      top: 2,
                      child: InkWell(
                        onTap: () => _removePhoto(p),
                        child: const CircleAvatar(
                          radius: 13,
                          backgroundColor: Colors.black54,
                          child: Icon(Icons.close, size: 16, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          InkWell(
            onTap: _addPhotos,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: BrewColors.foam,
                border: Border.all(color: BrewColors.oat),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_a_photo_outlined, color: BrewColors.caramel),
                  SizedBox(height: 6),
                  Text('写真を追加', style: TextStyle(color: BrewColors.mocha, fontSize: 12)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _placeCard() {
    final canSearch = PlacesService.hasKey && !_searching;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text(_searchNote ?? 'お店を探す',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              if (_searching)
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            ]),
            for (final c in _candidates)
              ListTile(
                onTap: () => _choose(c),
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: Icon(
                  c.id == _placeId ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  color: c.id == _placeId ? BrewColors.caramel : BrewColors.mocha,
                ),
                title: Text(c.name),
                subtitle: c.address == null ? null : Text(c.address!, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: c.distanceM == null
                    ? null
                    : Text(_dist(c.distanceM!), style: const TextStyle(color: BrewColors.mocha, fontSize: 12)),
              ),
            if (PlacesService.hasKey) ...[
              const SizedBox(height: 6),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _query,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => canSearch ? _searchByName() : null,
                    decoration: const InputDecoration(hintText: '店名で探す', isDense: true),
                  ),
                ),
                IconButton(
                    onPressed: canSearch ? _searchByName : null,
                    icon: const Icon(Icons.search),
                    tooltip: '店名で探す'),
                IconButton(
                    onPressed: canSearch ? _findNearby : null,
                    icon: const Icon(Icons.my_location),
                    tooltip: '近くのお店を探す'),
              ]),
              Text('今月の検索 $_used / ${PlacesService.monthlyLimit} 回',
                  style: const TextStyle(color: BrewColors.mocha, fontSize: 11)),
            ],
          ],
        ),
      ),
    );
  }
}
