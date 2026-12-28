# Quiz Rooms War — Unity Prototype

This is the first Unity 3D vertical slice for the Quiz Rooms War experiment.

## Current scope
- Runtime-generated semi-realistic greybox military training arena.
- Two opposing team areas with an open central engagement space.
- Three marked progression lanes per team; lanes are visual guides, not physical barriers.
- Four simple watchtower blockouts and cover props.
- First-person camera and a procedural placeholder assault-rifle view model.
- Hitscan firing, target dummy, muzzle flash, impact particles, and synthesized placeholder gunshot audio.
- Basic mobile-friendly on-screen fire control and a desktop mouse/keyboard fallback.

## Open in Unity
Open this folder with Unity 6 (6000.0.35f1 or a compatible Unity 6 release). Open the project and enter Play mode. The prototype scene is generated at runtime by `WarPrototypeBootstrap`.

## Important
This is a playable greybox/prototype foundation, not a finished art pass. The weapon and environment are procedural placeholder geometry; no third-party asset packs or licensed audio are bundled yet. Replace these with approved optimized assets in later iterations.

The existing Flutter app and room system are not modified by this Unity-only first step. Flutter/Unity Android embedding and live room synchronization are a later integration step after the Unity gameplay slice is validated.
