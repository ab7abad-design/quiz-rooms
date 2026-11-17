---
name: flutter-design
description: Visual design and UI rules for the quiz-rooms Flutter app (Arabic, RTL, Material 3, game feel). Use whenever building or changing any screen, widget, theme, animation, or the admin dashboard UI in this project.
---

# Flutter design rules — quiz-rooms

The app is an online multiplayer quiz game for Saudi/Gulf players. It must feel like a lively game, not a generic template or a bank app. Apply these rules to every screen. They guide design only; they never authorise starting a step the user has not ordered.

## 1. Arabic & RTL first
- App locale `ar` by default; set `localizationsDelegates` + `supportedLocales`; never hard-code `TextDirection.ltr`.
- Use directional APIs only: `EdgeInsetsDirectional`, `AlignmentDirectional`, `PositionedDirectional`, `BorderRadiusDirectional`, `start`/`end` — never `left`/`right`.
- Icons that imply direction (back, next, arrows, progress) must mirror in RTL; numbers, timers and scores stay LTR (wrap in `Directionality(ltr)` or use `‎` when mixed with Arabic).
- Arabic font: one family for the whole app (e.g. IBM Plex Sans Arabic, Tajawal or Cairo), bundled as an asset — not fetched at runtime. Line height ≥ 1.4 for Arabic body text. No letter-spacing on Arabic.
- All user-facing strings go through localization files (ARB), never inline literals.

## 2. Theme as the single source of truth
- Build one `ThemeData(useMaterial3: true)` from a `ColorScheme.fromSeed(...)` plus explicit overrides; light and dark themes both.
- No raw `Color(0x...)`, font sizes or paddings inside widgets. Read from `Theme.of(context)` / `textTheme` / a small `AppSpacing` (4, 8, 12, 16, 24, 32) and `AppRadius` constants.
- Text styles only from `textTheme` (displayLarge … labelSmall). Max 3 sizes per screen.
- Palette: one strong brand colour, one accent for "correct/win", a clear error colour for "wrong", neutrals. Avoid the default purple seed and purple/violet gradients (the generic AI look).

## 3. Layout
- Design for 360×640 first, then check 390, 430 width and tablets; nothing may overflow (test with large system font scale 1.3+).
- Touch targets ≥ 48×48. Primary action reachable by the thumb (bottom of the screen).
- One clear primary action per screen; secondary actions visually quieter.
- Use `SafeArea`; respect notches and the Android gesture bar.

## 4. Game feel & motion
- Use Flutter's own animation tools (implicit animations, `AnimatedSwitcher`, `Hero`, `TweenAnimationBuilder`; the `flutter_animate` package is acceptable). No web animation libraries.
- Motion must carry meaning: question enter, answer selected, correct/wrong reveal, score change, countdown, room join/leave. No decorative looping motion.
- Durations: 150–250 ms for UI feedback, 300–500 ms for reveals. Curves: `Curves.easeOutCubic` / `easeInOut`.
- Correct/wrong feedback uses colour **plus** icon **plus** haptic (`HapticFeedback`) — never colour alone.
- Countdown timer: visible, smooth, changes colour in the last seconds.
- Respect `MediaQuery.disableAnimations` (reduce motion).

## 5. States every screen must handle
Loading (skeletons, not lone spinners on full screens), empty, error with a retry action, offline/reconnecting (important for realtime rooms), and success.

## 6. Accessibility
- Contrast ≥ 4.5:1 for text. Add `Semantics` labels to icon-only buttons and game elements.
- Never rely on colour alone to convey answer state.

## 7. Never
- Hard-coded colours, sizes or strings in widgets.
- `left`/`right` instead of `start`/`end`.
- Stock "AI" look: purple gradients, glassmorphism everywhere, emoji as icons, generic hero cards.
- Fake data presented as real (fake player counts, fake reviews).
- Copying the look of an existing commercial game.

## 8. Admin dashboard
Same colour tokens and font as the app so the brand is consistent, but denser layout: tables, filters, clear destructive-action confirmations. Desktop width first, still usable on tablet.

## Before finishing any UI change
Check: RTL correct, light + dark, font scale 1.3, small screen 360 wide, all five states, no hard-coded values.
