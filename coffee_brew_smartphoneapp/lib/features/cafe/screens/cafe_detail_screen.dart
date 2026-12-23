import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../models/cafe_visit.dart';
import '../services/cafe_storage.dart';
import 'cafe_edit_screen.dart';

/// カフェの記録の詳細（push で開く）。右上から直す・消す
class CafeDetailScreen extends StatefulWidget {
  final CafeVisit visit;

  const CafeDetailScreen({super.key, required this.visit});

  @override
  State<CafeDetailScreen> createState() => _CafeDetailScreenState();
}

class _CafeDetailScreenState extends State<CafeDetailScreen> {
  late CafeVisit _v = widget.visit;
  int _page = 0;

  Future<void> _edit() async {
    final r = await Navigator.push<CafeVisit>(
        context, MaterialPageRoute(builder: (_) => CafeEditScreen(existing: _v)));
    if (r != null && mounted) {
      setState(() {
        _v = r;
        _page = 0;
      });
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('この記録を消しますか？'),
        content: const Text('写真も一緒に消えます。元に戻せません。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('消す', style: TextStyle(color: BrewColors.terracotta))),
        ],
      ),
    );
    if (ok != true) return;
    await CafeStorage.delete(_v);
    if (mounted) Navigator.pop(context);
  }

  void _openPhoto(String name) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
          body: Center(
            child: InteractiveViewer(
              maxScale: 5,
              child: Image.file(CafeStorage.photoFile(name)),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _v.visitedAt;
    final date = '${d.year}年${d.month}月${d.day}日 ${d.hour}:${d.minute.toString().padLeft(2, '0')}';
    return Scaffold(
      appBar: AppBar(
        title: Text(_v.cafeName,
            style: AppTheme.display(fontSize: 20, color: BrewColors.espresso),
            overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(onPressed: _edit, icon: const Icon(Icons.edit_outlined), tooltip: '直す'),
          IconButton(onPressed: _delete, icon: const Icon(Icons.delete_outline), tooltip: '消す'),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          if (_v.photos.isNotEmpty) ...[
            SizedBox(
              height: 280,
              child: PageView.builder(
                itemCount: _v.photos.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (_, i) => GestureDetector(
                  onTap: () => _openPhoto(_v.photos[i]),
                  child: Image.file(CafeStorage.photoFile(_v.photos[i]),
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                          color: BrewColors.oat,
                          child: const Icon(Icons.broken_image, color: BrewColors.mocha))),
                ),
              ),
            ),
            if (_v.photos.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < _v.photos.length; i++)
                      Container(
                        width: 7,
                        height: 7,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i == _page ? BrewColors.caramel : BrewColors.oat,
                        ),
                      ),
                  ],
                ),
              ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_v.cafeName, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text([date, if (_v.address != null) _v.address!].join('・'),
                    style: const TextStyle(color: BrewColors.mocha, fontSize: 12)),
                const SizedBox(height: 16),
                _row('コーヒー', _v.coffee),
                _row('味', _v.taste),
                _row('雰囲気', _v.atmosphere),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String? value) {
    if (value == null || value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(label,
                style: const TextStyle(color: BrewColors.mocha, fontWeight: FontWeight.w700)),
          ),
          Expanded(child: Text(value, style: const TextStyle(height: 1.5))),
        ],
      ),
    );
  }
}
