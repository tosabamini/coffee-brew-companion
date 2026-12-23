import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../models/cafe_visit.dart';
import '../services/cafe_storage.dart';
import 'cafe_detail_screen.dart';
import 'cafe_edit_screen.dart';

/// カフェタブ：カフェで飲んだコーヒーの一覧（タブのルートなので pop しない）
class CafeListScreen extends StatefulWidget {
  const CafeListScreen({super.key});

  @override
  State<CafeListScreen> createState() => _CafeListScreenState();
}

class _CafeListScreenState extends State<CafeListScreen> {
  List<CafeVisit> _visits = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final v = await CafeStorage.load();
    if (!mounted) return;
    setState(() {
      _visits = v;
      _loading = false;
    });
  }

  Future<void> _add() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const CafeEditScreen()));
    _load();
  }

  Future<void> _open(CafeVisit v) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => CafeDetailScreen(visit: v)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('カフェ', style: AppTheme.display(fontSize: 20, color: BrewColors.espresso)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        backgroundColor: BrewColors.caramel,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('記録する'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _visits.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('カフェで飲んだコーヒーを、写真と一緒に残せます。\n右下の「記録する」から始めてください。',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: BrewColors.mocha, height: 1.5)),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    itemCount: _visits.length,
                    itemBuilder: (_, i) => _card(_visits[i]),
                  ),
                ),
    );
  }

  Widget _card(CafeVisit v) {
    final d = v.visitedAt;
    final sub = [
      '${d.year}年${d.month}月${d.day}日',
      if (v.coffee != null) v.coffee!,
    ].join('・');
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(v),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 72,
                  height: 72,
                  child: v.photos.isEmpty
                      ? Container(
                          color: BrewColors.oat,
                          child: const Icon(Icons.local_cafe_outlined, color: BrewColors.mocha))
                      : Image.file(CafeStorage.photoFile(v.photos.first),
                          fit: BoxFit.cover,
                          cacheWidth: 216,
                          errorBuilder: (_, __, ___) => Container(color: BrewColors.oat)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(v.cafeName,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 3),
                    Text(sub,
                        style: const TextStyle(color: BrewColors.mocha, fontSize: 12),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                    if (v.taste != null) ...[
                      const SizedBox(height: 3),
                      Text(v.taste!,
                          style: const TextStyle(fontSize: 12),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
