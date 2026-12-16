import 'package:flutter/material.dart';

import '../../db/stamp_db.dart';

class WishlistScreen extends StatefulWidget {
  const WishlistScreen({super.key});

  @override
  State<WishlistScreen> createState() => _WishlistScreenState();
}

class _WishlistScreenState extends State<WishlistScreen> {
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await StampDb.instance.getWishlist();
    if (mounted) setState(() => _items = rows);
  }

  Future<void> _addItem() async {
    final countryCtrl = TextEditingController();
    final yearCtrl = TextEditingController();
    final subjectCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add to Wishlist'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: subjectCtrl, decoration: const InputDecoration(labelText: 'Stamp / Subject')),
              TextField(controller: countryCtrl, decoration: const InputDecoration(labelText: 'Country')),
              TextField(controller: yearCtrl, decoration: const InputDecoration(labelText: 'Year')),
              TextField(controller: notesCtrl, decoration: const InputDecoration(labelText: 'Notes')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add')),
        ],
      ),
    );
    if (ok == true && subjectCtrl.text.trim().isNotEmpty) {
      await StampDb.instance.addWishlistItem(
        country: countryCtrl.text.trim(),
        year: yearCtrl.text.trim(),
        denomination: '',
        subject: subjectCtrl.text.trim(),
        notes: notesCtrl.text.trim(),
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
        title: const Text('Wishlist'),
      ),
      body: _items.isEmpty
          ? const Center(
              child: Text('Your wishlist is empty.', style: TextStyle(color: Color(0xFFF6EFE0))),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _items.length,
              itemBuilder: (context, i) {
                final w = _items[i];
                return Card(
                  color: const Color(0xFF181411),
                  child: ListTile(
                    leading: const Icon(Icons.bookmark_border, color: Color(0xFFFFB347)),
                    title: Text('${w['subject']}', style: const TextStyle(color: Color(0xFFF6EFE0), fontWeight: FontWeight.bold)),
                    subtitle: Text(
                      '${w['country'] ?? ''} ${w['year'] ?? ''} • ${w['notes'] ?? ''}',
                      style: TextStyle(color: const Color(0xFFF6EFE0).withValues(alpha: 0.6)),
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: const Color(0xFFFFB347),
        foregroundColor: const Color(0xFF0D0B0A),
        onPressed: _addItem,
        child: const Icon(Icons.add),
      ),
    );
  }
}
