import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/supabase_config.dart';
import 'models/stamp_post.dart';
import 'db/stamp_db.dart';
import 'services/cloud_stamp_service.dart';
import 'services/progression_service.dart';
import 'services/security_service.dart';
import 'services/supabase_gateway.dart';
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
import 'screens/rankings/rankings.dart';
import 'screens/review/review.dart';
import 'screens/search/search.dart';
import 'screens/splash/splash.dart';
import 'screens/stamp_cam/stamp_cam.dart';
import 'screens/stamp_detail/stamp_detail.dart';
import 'screens/stats/stats.dart';
import 'screens/user_info/user_info.dart';
import 'widget/main_layout/main_layout.dart';

Future<void>? _syncInFlight;
String? _lastAuthEventUid;

Future<void> _coalescedBootstrap({
  bool forceRefresh = false,
  bool awaitNetwork = false,
}) {
  if (_syncInFlight != null) return _syncInFlight!;
  _syncInFlight = () async {
    try {
      await StampStore.loadFromDb();
      await ProgressionService.instance.refresh();
      final networkTask = Future.wait([
        CloudStampService.instance.fetchExplore(forceRefresh: forceRefresh),
        CloudStampService.instance.fetchLeaderboard(forceRefresh: forceRefresh),
        CloudStampService.instance.syncMyLikeCounts(forceRefresh: forceRefresh),
      ]);
      if (awaitNetwork) {
        await networkTask;
      } else {
        networkTask.ignore();
      }
    } catch (_) {
    } finally {
      _syncInFlight = null;
    }
  }();
  return _syncInFlight!;
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
  );
  SupabaseGateway.instance.registerEndpoints([
    SupabaseConfig.cachedFeedUrl,
    '${SupabaseConfig.url}/rest/v1',
  ]);
  SecurityService.instance.initialize().ignore();
  _lastAuthEventUid = Supabase.instance.client.auth.currentUser?.id;
  Supabase.instance.client.auth.onAuthStateChange.listen((data) async {
    if (data.event == AuthChangeEvent.signedIn ||
        data.event == AuthChangeEvent.signedOut) {
      final nextUid = data.session?.user.id;
      if (data.event == AuthChangeEvent.signedIn && nextUid == _lastAuthEventUid) {
        return; // avoid duplicate boot + auth listener read burst
      }
      _lastAuthEventUid = nextUid;
      try {
        SecurityService.instance.clearRateLimits();
        SupabaseGateway.instance.clearSessionState();
        await StampDb.instance.resetForUserSwitch();
        CloudStampService.instance.explorePosts.value = [];
        await _coalescedBootstrap(forceRefresh: true);
      } catch (_) {}
    }
  });
  await _coalescedBootstrap();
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
      path: '/rankings',
      pageBuilder: (context, state) => _slidePage(const RankingsScreen(), state),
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
