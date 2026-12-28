# Quiz Rooms War — Flutter integration

The War prototype is part of the existing Quiz Rooms repository and is entered
from the app's Modes tab. It is not a separate application.

## Current integration state

- Flutter navigation entry: `app/lib/screens/modes/modes_tab.dart`.
- In-app destination: `app/lib/screens/war/war_game_screen.dart`.
- Unity project: `unity/WarPrototype/`.
- The existing Quiz Rooms startup, home shell, room system, and picture puzzle
  remain unchanged.
- The in-app page currently reports the remaining native integration work. It
  does not claim to render the Unity scene yet.

## Next technical boundary: Unity as a Library (Android)

1. Open `unity/WarPrototype` with the documented Unity 6 editor and install Android Build Support from Unity Hub.
2. From the Unity menu, choose **Quiz Rooms War → Export Android Gradle Project** and select an output folder. The new editor command exports the Android Gradle project with a `unityLibrary` module.
3. Add the generated `unityLibrary` module to the Flutter Android Gradle build.
4. Add the native Android activity/view bridge and lifecycle forwarding required
   by the selected Unity embedding approach.
5. Replace the in-app integration status page with the embedded Unity view.
6. Verify pause/resume, back navigation, orientation, memory release, and
   returning to the existing Flutter app.
7. Only after local Unity embedding is stable, connect room identity, teams,
   match lifecycle, and synchronization to the existing backend.

## Important constraints

- Do not replace the existing Flutter application or its launcher activity.
- Do not create a second launcher APK for War.
- Keep all work on `prototype/war-game`; do not modify `main`.
- Do not claim the game is playable inside Flutter until an Android build has
  successfully loaded the Unity scene on a device.
- Unity gameplay and room synchronization are separate integration milestones.
