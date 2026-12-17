import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models/stamp_post.dart';
import 'db/stamp_db.dart';
import 'services/cloud_stamp_service.dart';
import 'screens/all_set/all_set.dart';
import 'screens/calendar/calendar.dart';
import 'screens/collection/collection.dart';
import 'screens/collection/collection_detail.dart';
import 'screens/home/home.dart';
import 'screens/login/login.dart';
import 'screens/map/map.dart';
import 'screens/onboarding/onboarding.dart';
import 'screens/permission/permission.dart';
import 'screens/profile/ai_model_screen.dart';
import 'screens/profile/profile.dart';
import 'screens/profile_collections/profile_collections.dart';
import 'screens/review/review.dart';
import 'screens/search/search.dart';
import 'screens/splash/splash.dart';
import 'screens/stamp_cam/stamp_cam.dart';
import 'screens/stamp_detail/stamp_detail.dart';
import 'screens/stats/stats.dart';
import 'screens/user_info/user_info.dart';
import 'widget/main_layout/main_layout.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'https://zfcywffisecdzzszjoxu.supabase.co',
    anonKey: 'sb_publishable_KqzoLn9s3npzNai8oaJ99Q_lpwX3zda',
  );
  Supabase.instance.client.auth.onAuthStateChange.listen((data) async {
    if (data.event == AuthChangeEvent.signedIn ||
        data.event == AuthChangeEvent.signedOut ||
        data.event == AuthChangeEvent.userUpdated) {
      try {
        await StampDb.instance.resetForUserSwitch();
        await StampStore.loadFromDb();
        CloudStampService.instance.explorePosts.value = [];
        await CloudStampService.instance.fetchExplore(forceRefresh: true);
      } catch (_) {}
    }
  });
  await StampStore.loadFromDb();
  CloudStampService.instance.syncMyLikeCounts();
  runApp(const MyApp());
}

int _lastTabIndex = 0;

Page<void> _tabSlidePage(Widget child, GoRouterState state, int tabIndex) {
  final forward = tabIndex >= _lastTabIndex;
  _lastTabIndex = tabIndex;
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 220),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final inSlide = Tween<Offset>(
        begin: Offset(forward ? 1.0 : -1.0, 0.0),
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic));
      final outSlide =
          Tween<Offset>(
            begin: Offset.zero,
            end: Offset(forward ? -1.0 : 1.0, 0.0),
          ).animate(
            CurvedAnimation(
              parent: secondaryAnimation,
              curve: Curves.easeOutCubic,
            ),
          );
      return SlideTransition(
        position: outSlide,
        child: SlideTransition(position: inSlide, child: child),
      );
    },
  );
}

Page<void> _slidePage(Widget child, GoRouterState state) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 220),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final tween = Tween(
        begin: const Offset(1.0, 0.0),
        end: Offset.zero,
      ).chain(CurveTween(curve: Curves.easeOutCubic));
      return SlideTransition(position: animation.drive(tween), child: child);
    },
  );
}

final _router = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      pageBuilder: (context, state) => _slidePage(
        const SplashScreen(),
        state,
      ),
    ),
    GoRoute(
      path: '/onboarding',
      pageBuilder: (context, state) =>
          _slidePage(const OnboardingScreen(), state),
    ),
    GoRoute(
      path: '/login',
      pageBuilder: (context, state) => _slidePage(const LoginScreen(), state),
    ),
    GoRoute(
      path: '/permission',
      pageBuilder: (context, state) =>
          _slidePage(const PermissionScreen(), state),
    ),
    GoRoute(
      path: '/user-info',
      pageBuilder: (context, state) =>
          _slidePage(const UserInfoScreen(), state),
    ),
    GoRoute(
      path: '/all-set',
      pageBuilder: (context, state) => _slidePage(const AllSetScreen(), state),
    ),
    ShellRoute(
      builder: (context, state, child) => MainLayout(child: child),
      routes: [
        GoRoute(
          path: '/home',
          pageBuilder: (context, state) =>
              _tabSlidePage(const HomeScreen(), state, 0),
        ),
        GoRoute(
          path: '/collection',
          pageBuilder: (context, state) =>
              _tabSlidePage(const CollectionScreen(), state, 1),
        ),
        GoRoute(
          path: '/calendar',
          pageBuilder: (context, state) =>
              _tabSlidePage(const CalendarScreen(), state, 2),
        ),
        GoRoute(
          path: '/map',
          pageBuilder: (context, state) =>
              _tabSlidePage(const MapScreen(), state, 3),
        ),
      ],
    ),
    GoRoute(
      path: '/profile',
      pageBuilder: (context, state) => _slidePage(const ProfileScreen(), state),
    ),
    GoRoute(
      path: '/collection/:filter',
      pageBuilder: (context, state) {
        final filter = state.pathParameters['filter'] ?? 'All';
        final title = (state.extra as String?) ?? filter;
        return _slidePage(
          CollectionDetailScreen(filter: filter, title: title),
          state,
        );
      },
    ),
    GoRoute(
      path: '/profile-collections',
      pageBuilder: (context, state) => _slidePage(
        ProfileCollectionsScreen(
          args: state.extra as ProfileCollectionsArgs?,
        ),
        state,
      ),
    ),
    GoRoute(
      path: '/search',
      pageBuilder: (context, state) => _slidePage(const SearchScreen(), state),
    ),
    GoRoute(
      path: '/stats',
      pageBuilder: (context, state) => _slidePage(const StatsScreen(), state),
    ),
    GoRoute(
      path: '/ai-models',
      pageBuilder: (context, state) => _slidePage(const AiModelScreen(), state),
    ),
    GoRoute(
      path: '/stamp-cam',
      pageBuilder: (context, state) =>
          _slidePage(const StampCamScreen(), state),
    ),
    GoRoute(
      path: '/review',
      pageBuilder: (context, state) {
        final args = state.extra as ReviewArgs?;
        return _slidePage(
          args != null ? ReviewScreen(args: args) : const HomeScreen(),
          state,
        );
      },
    ),
    GoRoute(
      path: '/stamp/:id',
      pageBuilder: (context, state) => _slidePage(
        StampDetailScreen(
          stampId: int.tryParse(state.pathParameters['id'] ?? '0') ?? 0,
          data: state.extra as Map<String, dynamic>?,
        ),
        state,
      ),
    ),
  ],
);

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Sefer',
      themeMode: ThemeMode.light,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.deepPurple,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF7F6F2),
        useMaterial3: true,
      ),
      routerConfig: _router,
    );
  }
}
