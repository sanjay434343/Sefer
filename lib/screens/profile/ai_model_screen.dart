import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _paper = Color(0xFFF7F6F2);
const _cell = Color(0xFFFFFFFF);
const _ink = Color(0xFF1A1A1A);
const _line = Color(0xFFE0DDD5);

class AiModelScreen extends StatefulWidget {
  const AiModelScreen({super.key});

  @override
  State<AiModelScreen> createState() => _AiModelScreenState();
}

class _AiModelScreenState extends State<AiModelScreen> {
  static const _channel = MethodChannel('com.example.sefer/embedding');
  static const _progressChannel = EventChannel('com.example.sefer/download_progress');
  static const _prefsKey = 'ai_package_step';

  // 0 = idle, 1 = downloading model, 2 = downloading word data, 3 = complete
  int _step = 0;
  int _nativePct = 0;
  bool _downloading = false;
  bool _paused = false;
  String _status = 'Ready to download offline AI model & word data.';
  StreamSubscription? _progressSub;

  @override
  void initState() {
    super.initState();
    _progressSub = _progressChannel.receiveBroadcastStream().listen((event) {
      if (!mounted) return;
      final pct = (event is num) ? event.toInt().clamp(0, 100) : 0;
      setState(() => _nativePct = pct);
    });
    _loadSavedStep();
  }

  @override
  void dispose() {
    _progressSub?.cancel();
    super.dispose();
  }

  Future<void> _loadSavedStep() async {
    int detected = 0;
    try {
      final res = await _channel.invokeMethod<Map<Object?, Object?>>(
        'checkPackageStatus',
      );
      final hasModel = res?['model'] == true;
      final hasWords = res?['words'] == true;
      if (hasModel && hasWords) {
        detected = 3;
      } else if (hasModel) {
        detected = 2;
      }
    } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getInt(_prefsKey) ?? 0;
    final finalStep = detected > saved ? detected : saved;
    if (finalStep != saved) {
      await prefs.setInt(_prefsKey, finalStep);
    }
    if (!mounted) return;
    setState(() {
      _step = finalStep;
      if (_step == 3) {
        _status = 'AI model & word data are already downloaded.';
      } else if (_step == 2) {
        _paused = true;
        _status = 'AI model downloaded. Tap Continue for word data.';
      }
    });
  }

  Future<void> _saveStep(int step) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefsKey, step);
  }

  double get _progress {
    if (_step == 3) return 1.0;
    if (_step == 2) {
      return _downloading ? 0.5 + (_nativePct / 200.0) : 0.5;
    }
    if (_step == 1) return _nativePct / 200.0;
    return 0.0;
  }

  Future<void> _startOrContinue() async {
    if (_downloading) return;
    setState(() {
      _downloading = true;
      _paused = false;
    });

    try {
      if (_step < 2) {
        setState(() {
          _step = 1;
          _status = 'Downloading AI vision model...';
        });
        await _channel.invokeMethod<String>('downloadModel');
        if (!mounted) return;
        if (_paused) {
          await _saveStep(2);
          setState(() {
            _step = 2;
            _downloading = false;
            _status = 'Paused after AI model. Tap Continue for word data.';
          });
          return;
        }
        await _saveStep(2);
        setState(() => _step = 2);
      }

      if (_step == 2) {
        setState(() => _status = 'Downloading word bank data...');
        await _channel.invokeMethod<String>('downloadWordData');
        if (!mounted) return;
        if (_paused) {
          setState(() {
            _downloading = false;
            _status = 'Paused. Tap Continue to finish.';
          });
          return;
        }
        await _saveStep(3);
        setState(() {
          _step = 3;
          _downloading = false;
          _status = 'AI model & word data are ready offline.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _downloading = false;
          _paused = true;
          _status = 'Paused due to error: $e';
        });
      }
    }
  }

  void _pause() {
    if (!_downloading) return;
    setState(() {
      _paused = true;
      _status = 'Pausing after current step...';
    });
  }

  @override
  Widget build(BuildContext context) {
    final pct = (_progress * 100).round();
    final isComplete = _step == 3;

    return Scaffold(
      backgroundColor: _paper,
      appBar: AppBar(
        backgroundColor: _paper,
        foregroundColor: _ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text(
          'AI Model & Word Bank',
          style: TextStyle(
            fontFamily: 'Georgia',
            fontStyle: FontStyle.italic,
            fontSize: 22,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _line),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Single unified progress card
              Container(
                decoration: BoxDecoration(
                  color: _cell,
                  border: Border.all(color: _line),
                ),
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'OFFLINE PACKAGE',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.6,
                            color: Color(0xFF888888),
                          ),
                        ),
                        Text(
                          '$pct%',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isComplete ? const Color(0xFF2E7D32) : _ink,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.zero,
                      child: LinearProgressIndicator(
                        value: _downloading && _step == 1 ? null : _progress,
                        minHeight: 6,
                        backgroundColor: _paper,
                        color: isComplete ? const Color(0xFF2E7D32) : _ink,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _status,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF555555),
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Checklist of the two bundled items
              Container(
                decoration: BoxDecoration(
                  color: _cell,
                  border: Border.all(color: _line),
                ),
                child: Column(
                  children: [
                    _PackageRow(
                      index: '01',
                      title: 'AI Vision Model',
                      done: _step >= 2,
                      active: _downloading && _step == 1,
                    ),
                    const Divider(height: 1, thickness: 1, color: _line),
                    _PackageRow(
                      index: '02',
                      title: 'Word Bank Data',
                      done: _step >= 3,
                      active: _downloading && _step == 2,
                    ),
                  ],
                ),
              ),

              const Spacer(),

              // Primary Download / Pause / Continue button
              SizedBox(
                height: 50,
                child: _downloading
                    ? OutlinedButton.icon(
                        onPressed: _paused ? null : _pause,
                        icon: const Icon(Icons.pause, size: 18),
                        label: Text(
                          _paused ? 'PAUSING...' : 'PAUSE DOWNLOAD',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.5,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _ink,
                          side: const BorderSide(color: _ink),
                          backgroundColor: _cell,
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.zero,
                          ),
                        ),
                      )
                    : ElevatedButton.icon(
                        onPressed: isComplete ? null : _startOrContinue,
                        icon: Icon(
                          isComplete
                              ? Icons.check
                              : (_paused
                                  ? Icons.play_arrow
                                  : Icons.download_outlined),
                          size: 18,
                        ),
                        label: Text(
                          isComplete
                              ? 'ALL DOWNLOADED'
                              : (_paused
                                  ? 'CONTINUE DOWNLOAD'
                                  : 'DOWNLOAD ALL'),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.5,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _ink,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: _ink.withValues(alpha: 0.35),
                          disabledForegroundColor: Colors.white,
                          elevation: 0,
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.zero,
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PackageRow extends StatelessWidget {
  final String index;
  final String title;
  final bool done;
  final bool active;

  const _PackageRow({
    required this.index,
    required this.title,
    required this.done,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      child: Row(
        children: [
          Text(
            index,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              color: Color(0xFF888888),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: _ink,
              ),
            ),
          ),
          if (active)
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: _ink),
            )
          else
            Text(
              done ? 'Ready' : 'Pending',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: done ? const Color(0xFF2E7D32) : const Color(0xFF888888),
              ),
            ),
        ],
      ),
    );
  }
}
