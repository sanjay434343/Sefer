import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _paper = Color(0xFFF7F6F2);
const _cell = Color(0xFFFFFFFF);
const _ink = Color(0xFF1A1A1A);
const _line = Color(0xFFE0DDD5);

class PermissionScreen extends StatefulWidget {
  const PermissionScreen({super.key});

  @override
  State<PermissionScreen> createState() => _PermissionScreenState();
}

class _PermissionScreenState extends State<PermissionScreen> {
  bool _cameraGranted = false;
  bool _photosGranted = false;
  bool _locationGranted = false;
  String? _requestingKey;

  @override
  void initState() {
    super.initState();
    _checkStatus();
  }

  Future<void> _checkStatus() async {
    final cam = await Permission.camera.isGranted;
    final photos =
        await Permission.photos.isGranted || await Permission.storage.isGranted;
    final loc = await Permission.locationWhenInUse.isGranted;
    if (!mounted) return;
    setState(() {
      _cameraGranted = cam;
      _photosGranted = photos;
      _locationGranted = loc;
    });
  }

  Future<void> _requestOne(String key, Future<void> Function() action) async {
    if (_requestingKey != null) return;
    setState(() => _requestingKey = key);
    try {
      await action();
      await _checkStatus();
    } finally {
      if (mounted) setState(() => _requestingKey = null);
    }
  }

  Future<void> _continue() async {
    final prefs = await SharedPreferences.getInstance();
    final done = prefs.getBool('onboarding_done') ?? false;
    if (!mounted) return;
    context.go(done ? '/home' : '/user-info');
  }

  @override
  Widget build(BuildContext context) {
    final allGranted = _cameraGranted && _photosGranted && _locationGranted;
    final grantedCount =
        (_cameraGranted ? 1 : 0) +
        (_photosGranted ? 1 : 0) +
        (_locationGranted ? 1 : 0);

    return Scaffold(
      backgroundColor: _paper,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'PERMISSIONS',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.8,
                      color: Color(0xFF888888),
                    ),
                  ),
                  Text(
                    '$grantedCount / 3',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: allGranted
                          ? const Color(0xFF2E7D32)
                          : const Color(0xFF888888),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                'App access',
                style: TextStyle(
                  fontFamily: 'Georgia',
                  fontStyle: FontStyle.italic,
                  fontSize: 32,
                  fontWeight: FontWeight.w400,
                  color: _ink,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Tap each item to allow access.',
                style: TextStyle(
                  fontSize: 14,
                  color: Color(0xFF666666),
                ),
              ),
              const SizedBox(height: 28),

              // Unified clean white grid card
              Container(
                decoration: BoxDecoration(
                  color: _cell,
                  border: Border.all(color: _line),
                ),
                child: Column(
                  children: [
                    _PermissionRow(
                      icon: Icons.camera_alt_outlined,
                      title: 'Camera',
                      subtitle: 'Capture stamps in real time',
                      granted: _cameraGranted,
                      loading: _requestingKey == 'camera',
                      onTap: () => _requestOne(
                        'camera',
                        () => Permission.camera.request(),
                      ),
                    ),
                    const Divider(height: 1, thickness: 1, color: _line),
                    _PermissionRow(
                      icon: Icons.photo_library_outlined,
                      title: 'Photos & Storage',
                      subtitle: 'Import stamp images and save backups',
                      granted: _photosGranted,
                      loading: _requestingKey == 'photos',
                      onTap: () => _requestOne(
                        'photos',
                        () => [
                          Permission.photos,
                          Permission.storage,
                        ].request(),
                      ),
                    ),
                    const Divider(height: 1, thickness: 1, color: _line),
                    _PermissionRow(
                      icon: Icons.location_on_outlined,
                      title: 'Location',
                      subtitle: 'Tag where each stamp was discovered',
                      granted: _locationGranted,
                      loading: _requestingKey == 'location',
                      onTap: () => _requestOne(
                        'location',
                        () => Permission.locationWhenInUse.request(),
                      ),
                    ),
                  ],
                ),
              ),

              const Spacer(),

              SizedBox(
                height: 50,
                child: allGranted
                    ? ElevatedButton(
                        onPressed: _continue,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _ink,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.zero,
                          ),
                        ),
                        child: const Text(
                          'CONTINUE',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.6,
                          ),
                        ),
                      )
                    : OutlinedButton(
                        onPressed: _continue,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _ink,
                          side: const BorderSide(color: _line),
                          backgroundColor: _cell,
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.zero,
                          ),
                        ),
                        child: const Text(
                          'SKIP FOR NOW',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.6,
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

class _PermissionRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool granted;
  final bool loading;
  final VoidCallback onTap;

  const _PermissionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.granted,
    required this.loading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: (granted || loading) ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: granted ? const Color(0xFFE8F5E9) : _paper,
                border: Border.all(
                  color: granted ? const Color(0xFFA5D6A7) : _line,
                ),
              ),
              child: loading
                  ? const Padding(
                      padding: EdgeInsets.all(11),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _ink,
                      ),
                    )
                  : Icon(
                      granted ? Icons.check : icon,
                      size: 20,
                      color: granted ? const Color(0xFF2E7D32) : _ink,
                    ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF777777),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              granted ? 'Granted' : 'Allow',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: granted ? const Color(0xFF2E7D32) : _ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
