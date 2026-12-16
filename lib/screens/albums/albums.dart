import 'package:flutter/material.dart';

import '../../db/stamp_db.dart';

class AlbumsScreen extends StatefulWidget {
  const AlbumsScreen({super.key});

  @override
  State<AlbumsScreen> createState() => _AlbumsScreenState();
}

class _AlbumsScreenState extends State<AlbumsScreen> {
  List<Map<String, dynamic>> _albums = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await StampDb.instance.getAlbumsWithCounts();
    if (mounted) setState(() => _albums = rows);
  }

  Future<void> _createAlbum() async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Album'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Album name'),
            ),
            TextField(
              controller: descCtrl,
              decoration: const InputDecoration(
                labelText: 'Theme / Country / Year',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      await StampDb.instance.createAlbum(
        nameCtrl.text.trim(),
        descCtrl.text.trim(),
      );
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0B0A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D0B0A),
        foregroundColor: const Color(0xFFF6EFE0),
        title: const Text('Albums & Sets'),
      ),
      body: _albums.isEmpty
          ? const Center(
              child: Text(
                'No albums yet. Tap + to create one.',
                style: TextStyle(color: Color(0xFFF6EFE0)),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _albums.length,
              itemBuilder: (context, i) {
                final a = _albums[i];
                return Card(
                  color: const Color(0xFF181411),
                  child: ListTile(
                    leading: const Icon(
                      Icons.photo_album_outlined,
                      color: Color(0xFFFFB347),
                    ),
                    title: Text(
                      '${a['name']}',
                      style: const TextStyle(
                        color: Color(0xFFF6EFE0),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    subtitle: Text(
                      '${a['description'] ?? ''} • ${a['stamp_count']} stamps',
                      style: TextStyle(
                        color: const Color(0xFFF6EFE0).withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: const Color(0xFFFFB347),
        foregroundColor: const Color(0xFF0D0B0A),
        onPressed: _createAlbum,
        child: const Icon(Icons.add),
      ),
    );
  }
}
