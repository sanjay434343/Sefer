import 'dart:io';

import 'package:flutter/material.dart';

import '../../db/stamp_db.dart';

class DuplicatesScreen extends StatefulWidget {
  const DuplicatesScreen({super.key});

  @override
  State<DuplicatesScreen> createState() => _DuplicatesScreenState();
}

class _DuplicatesScreenState extends State<DuplicatesScreen> {
  List<Map<String, dynamic>> _dups = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await StampDb.instance.getUserStampsWithCatalog();
    if (mounted) {
      setState(() {
        _dups = rows.where((r) => (r['copies_count'] as int? ?? 1) > 1 || r['duplicate_of'] != null).toList();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0B0A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D0B0A),
        foregroundColor: const Color(0xFFF6EFE0),
        title: const Text('Duplicates'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _dups.isEmpty
              ? const Center(
                  child: Text('No duplicate stamps yet.', style: TextStyle(color: Color(0xFFF6EFE0))),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _dups.length,
                  itemBuilder: (context, i) {
                    final r = _dups[i];
                    final path = r['image_path'] as String?;
                    return Card(
                      color: const Color(0xFF181411),
                      child: ListTile(
                        leading: path != null
                            ? Image.file(File(path), width: 48, height: 48, fit: BoxFit.cover)
                            : const Icon(Icons.copy, color: Color(0xFFFFB347)),
                        title: Text(
                          '${r['subject'] ?? 'Stamp #${r['stamp_id']}'}',
                          style: const TextStyle(color: Color(0xFFF6EFE0)),
                        ),
                        subtitle: Text(
                          'Copies: ${r['copies_count']} • ${r['condition'] ?? 'Fine'}',
                          style: TextStyle(color: const Color(0xFFF6EFE0).withValues(alpha: 0.6)),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
