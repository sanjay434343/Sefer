import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PermissionScreen extends StatefulWidget {
  const PermissionScreen({super.key});

  @override
  State<PermissionScreen> createState() => _PermissionScreenState();
}

class _PermissionScreenState extends State<PermissionScreen> {
  bool _cameraGranted = false;
  bool _photosGranted = false;
  bool _locationGranted = false;
  bool _requesting = false;

  @override
  void initState() {
    super.initState();
    _checkStatus();
  }

  Future<void> _checkStatus() async {
    final cam = await Permission.camera.isGranted;
    final photos = await Permission.photos.isGranted || await Permission.storage.isGranted;
    final loc = await Permission.locationWhenInUse.isGranted;
    if (mounted) {
      setState(() {
        _cameraGranted = cam;
        _photosGranted = photos;
        _locationGranted = loc;
      });
    }
  }

  Future<void> _requestAll() async {
    setState(() => _requesting = true);
    await [
      Permission.camera,
      Permission.photos,
      Permission.storage,
      Permission.locationWhenInUse,
    ].request();
    await _checkStatus();
    if (mounted) setState(() => _requesting = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Icon(
                Icons.security,
                size: 72,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                'Permissions needed',
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const Text(
                'We need access to your camera and photos to analyze images on your device.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              ListTile(
                leading: const Icon(Icons.camera_alt),
                title: const Text('Camera'),
                trailing: Icon(
                  _cameraGranted ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: _cameraGranted ? Colors.green : null,
                ),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library),
                title: const Text('Photos & Storage'),
                trailing: Icon(
                  _photosGranted ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: _photosGranted ? Colors.green : null,
                ),
              ),
              ListTile(
                leading: const Icon(Icons.location_on),
                title: const Text('Location'),
                trailing: Icon(
                  _locationGranted ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: _locationGranted ? Colors.green : null,
                ),
              ),
              const Spacer(),
              FilledButton(
                onPressed: _requesting ? null : _requestAll,
                child: Text(_requesting ? 'Requesting...' : 'Grant Permissions'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () async {
                  final prefs = await SharedPreferences.getInstance();
                  final done = prefs.getBool('onboarding_done') ?? false;
                  if (context.mounted) context.go(done ? '/home' : '/user-info');
                },
                child: const Text('Continue'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
