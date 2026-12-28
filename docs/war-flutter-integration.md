# Quiz Rooms War — embedded Unity integration

Quiz Rooms remains the single Android application. The Flutter app hosts the
Unity War scene through `flutter_embed_unity`; no second launcher app is built.

## Implemented in the repository

- War entry point in the existing Modes tab:
  `app/lib/screens/modes/modes_tab.dart`.
- Embedded Unity screen:
  `app/lib/screens/war/war_game_screen.dart`.
- Unity 6 project with a generated FPS arena:
  `unity/WarPrototype/`.
- Runtime arena detail pass: perimeter barriers, team service roads, sandbag
  positions, team pennants, service plates, drainage channels, and optimized
  perimeter floodlights. The central engagement space remains open.
- Unity 6 Flutter Embed package and URP are declared in the Unity Package
  Manager manifest.
- Android Gradle includes the generated `unityLibrary` module and the Flutter
  Unity embedding plugin.
- The Unity editor setup method creates a mobile URP asset and prepares the
  Android export.

## Build APK

The manual GitHub Actions workflow is:

`.github/workflows/android-test-build.yml`

Before running it, add these repository Actions secrets:

- `SUPABASE_URL`
- `SUPABASE_PUBLISHABLE_KEY`
- `UNITY_LICENSE` — the contents of the Unity license file accepted by
  GameCI. Do not put this license in source control or chat.
- `GOOGLE_WEB_CLIENT_ID` is optional.

Then open the repository's Actions tab, select **Quiz Rooms Android APK with
embedded War and admin web**, and choose **Run workflow** on branch
`prototype/war-game`.

The workflow:
1. Exports Unity as the Flutter-compatible Android `unityLibrary` module.
2. Resolves Flutter dependencies and runs Flutter tests.
3. Builds the existing Quiz Rooms Android APK with Unity embedded.
4. Uploads `quiz-rooms-android-test-apk` and the admin web artifact.

The APK uses debug signing for sideload testing. It is not a Play Store release
signature. The APK artifact is retained for 14 days.

## Android integration details

- Unity editor baseline: `6000.3.17f1` (needed for the current Gradle 9
  Android toolchain and current Unity Embed package requirements).
- Unity exports both ARMv7 and ARM64; the Flutter APK build should target those
  same ABIs.
- Android minimum SDK is 23.
- MainActivity already declares the configuration changes required to avoid
  destroying the Flutter activity during orientation/configuration changes.
- `unityStreamingAssets=` is declared in `app/android/gradle.properties`.

## Important verification boundary

The source changes and CI workflow are committed, but the Unity Editor export,
Flutter/Gradle build, APK installation, and on-device scene rendering have not
yet been run in this environment. A successful GitHub Actions run is required
before claiming that the APK is ready. After downloading the APK, test on a
physical ARM64 Android device first; embedded Unity has significant memory and
GPU requirements and does not work reliably on every low-end device.

## Next gameplay integration milestone

The current Unity slice is local training gameplay. Connecting room identity,
team selection, match lifecycle, authoritative scoring, and synchronization
to the existing Quiz Rooms backend remains a separate milestone after the
embedded scene has been verified on device.
