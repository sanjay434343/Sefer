# Sefer

**Sefer** is a Flutter + Kotlin Android stamp-collecting and visual travel journal app. Turn everyday places, objects, and moments into collectible, textured postage stamps—captured with on-device AI, organized by collection and calendar, mapped in 3D, and shared with a community of collectors.

---

## Key Features

- **StampCam (`lib/screens/stamp_cam/stamp_cam.dart`)**
  - Custom camera viewfinder with live ink/paper style swapping (`_buildSwapStack`), perforation punch animation, and on-device image compression (`ImageCompressionService`).
  - Automatic on-device AI vision recognition (`com.example.sefer/embedding`) that generates descriptions, categories, country/location tags, and visual embeddings.
  - Direct transition to the **Review** screen (`lib/screens/review/review.dart`) to inspect similarity matches, pick textures/styles, and save to your collection.

- **Home Feed (`lib/screens/home/home.dart`)**
  - Switch between **Explore** (public community stamps from Supabase) and **Myself** (your personal stamp collection).
  - Pull-to-refresh, paginated loading, likes, and instant navigation to **Stamp Detail** (`lib/screens/stamp_detail/stamp_detail.dart`).

- **Collections & Albums (`lib/screens/collection/collection.dart`, `collection_detail.dart`)**
  - Editorial grid of category folders (`All`, `Electronics`, `Clothing`, `Food`, `Nature`, `Architecture`, `Transport`, `Culture`, `Items`, etc.) with live counts and detail views.

- **Calendar (`lib/screens/calendar/calendar.dart`)**
  - Monthly calendar view highlighting dates with collected stamps; tap any date (e.g., 15th, 19th) to view stamps from that day.

- **3D Map (`lib/screens/map/map.dart`)**
  - Powered by `maplibre_gl` (`tiles.openfreemap.org/styles/liberty`) with **Nearby** and **Myself** modes.
  - Stacked stamp markers on the map and a draggable bottom sheet—tapping any stamp card flies the camera to its coordinates and highlights it on the map.

- **Search & Visual Search (`lib/screens/search/search.dart`)**
  - Full-text search across public stamps (country, subject, category, description) plus gallery-based visual similarity search.

- **Collector Profiles (`lib/screens/profile/profile.dart`, `profile_collections.dart`)**
  - Public collector profiles showing unique/total stamp counts, collected stamps, and avatar support.
  - Settings tab with **AI Model & Word Bank** (`lib/screens/profile/ai_model_screen.dart`), **Sound**, **Haptics**, and **Log Out**.

- **Onboarding & Permissions (`splash.dart`, `onboarding.dart`, `login.dart`, `permission.dart`, `user_info.dart`, `all_set.dart`)**
  - Animated stamp splash screen, 5-slide editorial onboarding, Supabase authentication, tap-to-grant permission grid (Camera, Photos & Storage, Location), and profile setup.

---

## Tech Stack

- **Frontend:** Flutter (Dart), `go_router`, `hugeicons`, `maplibre_gl`, `camera`, `image_picker`, `shared_preferences`
- **Local Storage:** SQLite (`sqflite` via `lib/db/stamp_db.dart`)
- **Backend & Auth:** Supabase (`supabase_flutter`)
- **Native Android (`android/app/src/main/kotlin/com/example/sefer/`):**
  - `MainActivity.kt` — MethodChannel (`com.example.sefer/embedding`) & EventChannel (`com.example.sefer/download_progress`)
  - On-device AI model & word bank downloader, image embedding/description, and native image compression

---

## Project Structure

```text
sefer/
├── android/app/src/main/kotlin/com/example/sefer/
│   ├── MainActivity.kt          # Method & Event channels for AI/compression
│   └── Core.kt                  # Native helpers
├── lib/
│   ├── main.dart                # App entry, Supabase init, GoRouter routes
│   ├── db/stamp_db.dart         # Local SQLite database
│   ├── models/stamp_post.dart   # StampPost model & StampStore
│   ├── services/                # CloudStampService (Supabase sync & likes)
│   ├── widget/                  # FloatingNavBar, MainLayout, TexturedStamp, StampGrid
│   └── screens/
│       ├── splash/              # Animated stamp splash
│       ├── onboarding/          # 5-page editorial onboarding
│       ├── login/               # Email/password auth
│       ├── permission/          # Tap-to-grant permissions grid
│       ├── user_info/           # Profile & avatar setup
│       ├── all_set/             # Setup complete screen
│       ├── home/                # Explore & Myself feeds
│       ├── collection/          # Category folders & detail
│       ├── calendar/            # Date-based stamp browser
│       ├── map/                 # 3D MapLibre view + draggable sheet
│       ├── stamp_cam/           # Camera & perforation minting
│       ├── review/              # AI result & save screen
│       ├── stamp_detail/        # Full stamp metadata & collector card
│       ├── search/              # Text & visual search
│       ├── profile/             # Profile, Settings & AI Model downloader
│       └── profile_collections/ # Public & personal collector showcase
├── docs/
│   └── codebase_3d_map.html     # Three.js 3D interactive codebase map
├── record_all_pages.py          # Automated ADB screen-recording tour script
└── fix_video.py                 # H.264 video re-encoder for recorded tours
```

---

## Getting Started

1. **Install dependencies:**
   ```powershell
   flutter pub get
   ```

2. **Run on a connected Android device:**
   ```powershell
   flutter run
   ```

3. **Analyze code:**
   ```powershell
   flutter analyze
   ```

---

## Automated Demo Recording

Use `record_all_pages.py` to record a full app walkthrough on a connected Android device with a rendered mouse cursor and click ripples:

```powershell
pip install opencv-python imageio-ffmpeg
python record_all_pages.py
python fix_video.py
```

The output video is saved to `sefer_tour.mp4`.
