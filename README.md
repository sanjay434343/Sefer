<div align="center">
  <div style="display:inline-block; background:#FFFFFF; padding:24px 32px; border:1px solid #E0DDD5; border-radius:16px;">
    <img src="assets/images/logo/logo.png" alt="Sefer Logo" width="140" />
  </div>

  <h1>Sefer</h1>
  <p><em>Your travel passport, reimagined.</em></p>
  <p>Turn everyday places and journeys into collectible, textured postage stamps.</p>
</div>

---

## Overview

**Sefer** is a Flutter-based travel passport and stamp-journal app with an editorial warm-paper (`#F7F6F2`) and charcoal-ink (`#1A1A1A`) aesthetic. Capture moments with your camera, mint them into custom perforated postage stamps, organize them by collection and calendar, pin them on an interactive world map, and optionally sync them to the cloud.

## Features

- **StampCam** — Capture moments with the in-app camera or pick from your gallery and mint them into perforated `TexturedStamp`s with country, year, denomination, and paper texture.
- **Editorial Stamp Grid** — Browse your collection in a 2-column warm-paper (`#F7F6F2`) editorial grid with smooth reveal animations and haptic feedback.
- **Collections, Calendar & Stats** — Organize stamps by collection, relive trips on your calendar, and track travel insights and totals.
- **Interactive World Map** — Pin where each stamp was collected using MapLibre GL and explore stamps shared by travelers worldwide.
- **On-Device AI + Cloud Sync** — Private on-device vision & embedding AI (`EmbeddingGemma`), with optional Supabase authentication, cloud backup, and explore feed.
- **Editorial Onboarding & Login** — 5-screen animated onboarding with haptic feedback and a grid-style passport login screen.

## Tech Stack

- **Framework:** Flutter (Dart)
- **Routing:** `go_router`
- **Backend & Auth:** `supabase_flutter`
- **Local Storage:** `sqflite` (`StampDb`), `shared_preferences`
- **Maps:** `maplibre_gl`
- **Shaders & Rendering:** Custom GLSL fragment shader (`shaders/stamp_paper.frag`) & `CustomPainter`

## Getting Started

1. **Clone the repository**
   ```powershell
   git clone https://github.com/sanjay434343/Sefer.git
   cd Sefer
   ```

2. **Install dependencies**
   ```powershell
   flutter pub get
   ```

3. **Run the app**
   ```powershell
   flutter run
   ```

4. **Run static analysis**
   ```powershell
   flutter analyze
   ```

## Project Structure

- `lib/screens/onboarding/` — 5-screen animated editorial onboarding
- `lib/screens/login/` — Grid-style passport login & sign-up
- `lib/screens/home/` — Main stamp feed & editorial grid
- `lib/screens/stamp_cam/` — Camera & stamp minting flow
- `lib/screens/map/` — Interactive world map
- `lib/screens/collection/` — Stamp collections & detail views
- `lib/screens/calendar/` — Calendar view of collected stamps
- `lib/screens/profile/` — Profile, stats, AI models & cloud sync
- `lib/widget/textured_stamp/` — Custom perforated postage stamp renderer
- `lib/db/` — Local SQLite database (`StampDb`)
- `lib/services/` — Cloud sync & Supabase services
- `shaders/` — Custom GLSL stamp paper shader
