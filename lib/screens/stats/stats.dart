import 'package:flutter/material.dart';

import '../../db/stamp_db.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  Map<String, dynamic>? _stats;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await StampDb.instance.getStats();
    if (mounted) setState(() => _stats = s);
  }

  @override
  Widget build(BuildContext context) {
    final s = _stats;
    return Scaffold(
      backgroundColor: const Color(0xFF0D0B0A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D0B0A),
        foregroundColor: const Color(0xFFF6EFE0),
        title: const Text('Collection Stats'),
      ),
      body: s == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Expanded(child: _statCard('Total Stamps', '${s['total']}')),
                    const SizedBox(width: 12),
                    Expanded(child: _statCard('Duplicates', '${s['duplicates']}')),
                  ],
                ),
                const SizedBox(height: 20),
                const Text('Rarity Distribution', style: TextStyle(color: Color(0xFFFFB347), fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 8),
                ...(s['tiers'] as List).map((t) {
                  return ListTile(
                    title: Text('${t['tier']}', style: const TextStyle(color: Color(0xFFF6EFE0))),
                    trailing: Text('${t['cnt']}', style: const TextStyle(color: Color(0xFFFFB347), fontWeight: FontWeight.bold)),
                  );
                }),
                const SizedBox(height: 16),
                const Text('Top Countries', style: TextStyle(color: Color(0xFFFFB347), fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 8),
                ...(s['countries'] as List).map((c) {
                  return ListTile(
                    title: Text('${c['country']}', style: const TextStyle(color: Color(0xFFF6EFE0))),
                    trailing: Text('${c['cnt']}', style: const TextStyle(color: Color(0xFFFFB347), fontWeight: FontWeight.bold)),
                  );
                }),
              ],
            ),
    );
  }

  Widget _statCard(String label, String value) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF181411),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: const Color(0xFFF6EFE0).withValues(alpha: 0.6), fontSize: 12)),
          const SizedBox(height: 6),
          Text(value, style: const TextStyle(color: Color(0xFFFFB347), fontSize: 24, fontWeight: FontWeight.bold, fontFamily: 'monospace')),
        ],
      ),
    );
  }
}
