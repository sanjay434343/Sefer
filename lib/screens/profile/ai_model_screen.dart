import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AiModelScreen extends StatefulWidget {
  const AiModelScreen({super.key});

  @override
  State<AiModelScreen> createState() => _AiModelScreenState();
}

class _AiModelScreenState extends State<AiModelScreen> {
  static const _channel = MethodChannel('com.example.sefer/embedding');
  String _status = '';
  bool _busy = false;

  Future<void> _run(String method, String label) async {
    setState(() {
      _busy = true;
      _status = label;
    });
    try {
      final res = await _channel.invokeMethod<String>(method);
      if (mounted) setState(() => _status = res ?? 'Done');
    } catch (e) {
      if (mounted) setState(() => _status = 'Error: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F6F2),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF7F6F2),
        foregroundColor: const Color(0xFF1A1A1A),
        elevation: 0,
        title: const Text(
          'AI Model & Word Bank',
          style: TextStyle(fontFamily: 'serif', fontStyle: FontStyle.italic),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1A1A1A),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(50),
                ),
              ),
              onPressed: _busy
                  ? null
                  : () => _run('downloadModel', 'Downloading AI model...'),
              child: const Text('Download AI Model'),
            ),
            const SizedBox(height: 10),
            FilledButton.tonal(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(50),
                ),
              ),
              onPressed: _busy
                  ? null
                  : () => _run('downloadWordData', 'Downloading word data...'),
              child: const Text('Download Word Data'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(50),
                ),
              ),
              onPressed: _busy
                  ? null
                  : () => _run('deleteModel', 'Deleting AI model...'),
              child: const Text('Delete AI Model'),
            ),
            if (_status.isNotEmpty) ...[
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: const Color(0xFFE0DDD5)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _status,
                  style: const TextStyle(
                    color: Color(0xFF1A1A1A),
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
