import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../floating_nav_bar/floating_nav_bar.dart';

class MainLayout extends StatelessWidget {
  final Widget child;

  const MainLayout({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;
    return Scaffold(
      backgroundColor: const Color(0xFFF7F6F2),
      body: Stack(
        fit: StackFit.expand,
        children: [
          child,
          FloatingNavBar(currentRoute: location),
        ],
      ),
    );
  }
}
