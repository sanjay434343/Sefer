import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 2), () async {
      final prefs = await SharedPreferences.getInstance();
      final done = prefs.getBool('onboarding_done') ?? false;
      final camOk = await Permission.camera.isGranted;
      final photosOk = await Permission.photos.isGranted || await Permission.storage.isGranted;
      final locOk = await Permission.locationWhenInUse.isGranted;
      final allGranted = camOk && photosOk && locOk;

      final isLoggedIn = Supabase.instance.client.auth.currentSession != null;

      if (!mounted) return;
      if (!done) {
        context.go('/onboarding');
      } else if (!isLoggedIn) {
        context.go('/login');
      } else if (!allGranted) {
        context.go('/permission');
      } else {
        context.go('/home');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.auto_awesome,
              size: 72,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              'Sefer',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            const Text('On-device Vision & Embedding AI'),
          ],
        ),
      ),
    );
  }
}
