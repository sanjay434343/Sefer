# Sefer Codebase Map (Human & AI Reference)

Interactive 3D view: open [codebase_3d_map.html](file:///d:/sefer/docs/codebase_3d_map.html) in any browser.  
Machine-readable index: [codebase_map.json](file:///d:/sefer/docs/codebase_map.json).

---

## Architecture Overview

- **Core (`lib/main.dart`, `models/`, `db/`, `services/`)**:
  - `main.dart`: Initializes Supabase, listens to `onAuthStateChange`, configures `GoRouter` routes.
  - `StampPost` / `StampStore`: Canonical model, `toDetailExtra()`, `extractSettingLocation()`, and reactive local list.
  - `StampDb`: Per-user SQLite (`stamps`, `user_stamps`, `embeddings`, `user_profile`, FTS5) + Supabase `profiles` & avatar upload.
  - `CloudStampService`: Explore pagination + per-user 30-min cache, `fetchPublicProfile()`, and unified `toggleLikeForPost()`.
  - `RarityService`: Weighted philatelic rarity scoring.
- **Shared Widgets (`lib/widget/`)**:
  - `SeferShimmer`, `SeferAvatar`, `StampStatsBar` (`sefer_ui.dart`)
  - `TexturedStamp` + `_NetworkStampGate` (`textured_stamp.dart`)
  - `StampGridCard` + `StampGridShimmerCard` (`stamp_grid.dart`)
  - `AvatarCropDialog` + `pickCropAndCompressAvatar` (`avatar_crop_dialog.dart`)
  - `FloatingNavBar`, `MainLayout`, `StampReveal`
- **Screens (`lib/screens/`)**:
  - Onboarding & Auth: `SplashScreen` → `OnboardingScreen` → `LoginScreen` → `PermissionScreen` → `UserInfoScreen` → `AllSetScreen` → `HomeScreen`
  - Main Tabs: `HomeScreen` (`Explore` | `Myself`), `CollectionScreen`, `CalendarScreen`, `MapScreen`
  - Capture & Detail: `StampCamScreen` → `ReviewScreen` → `StampDetailScreen` → `ProfileCollectionsScreen`
  - Profile & Search: `ProfileScreen` (`Posts` | `Settings`), `SearchScreen`, `StatsScreen`, `AiModelScreen`
- **Android Native (`android/app/src/main/kotlin/com/example/sefer/`)**:
  - `MainActivity.kt` (`com.example.sefer/embedding` & `download_progress`)
  - `ImageCompressionService.kt` (OOM-safe `inSampleSize` downsampling + JPEG compression)
  - `StampSynth.kt` (procedural PCM `AudioTrack` SFX + `Vibrator`)
- **Assets & Shaders**:
  - `shaders/stamp_paper.frag` (GLSL cotton-paper lighting)
  - `assets/images/logo/logo.png` & `assets/images/mock/*.jpg` (20 mock city photos)
