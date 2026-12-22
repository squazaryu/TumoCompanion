# TumoCompanion icon and Home artwork

The approved directions are **Dolphin** (a friendly, stepped LCD silhouette)
and **Tide** (a tail whose three stair steps finish a curved T). They are two
separate choices, never a single composite. The illustrations were produced
with ImageGen from the selected TumoCompanion design studies; the actual
launcher and shortcut PNGs live in the asset catalog, not on a remote host.

## Launcher registry

| Choice | iOS name | Source under Resources/Assets.xcassets | Settings preview |
| --- | --- | --- | --- |
| Dolphin | primary (nil) | AppIcon.appiconset | PocketDolphinPreview |
| Tide | AppIcon-Tide | AppIcon-Tide.appiconset | PocketTidePreview |
| Classic Light | AppIcon-Dolphin | AppIcon-Dolphin.appiconset | PocketClassicLightPreview |
| Classic Dark | AppIcon-Green | AppIcon-Green.appiconset | PocketClassicDarkPreview |
| Clear · Light | AppIcon-Purple | AppIcon-Purple.appiconset | PocketClearLightPreview |
| Clear · Dark | AppIcon-Mono | AppIcon-Mono.appiconset | PocketClearDarkPreview |

The last four names are historical API bindings, not color specifications.
Do not rename them or set an alternate on launch. Let iOS apply its own mask.
The two new app icon sets contain opaque 1024×1024 light and dark masters.
The unmodified light Dolphin master is also the Feather artwork at icon.png.

Keep SwiftUI previews separate from system icon sets. Export their matching
PNG art at 84, 168 and 252 px for the featured pair (light + dark) and 48,
96 and 144 px for existing alternatives, preserving Clear transparency.
Generate the Xcode project from project.yml, then run PocketIconOptionTests
and PocketIconUITests on an isolated simulator.

## Selection behavior (1.13.10)

An explicit tap always requests the named icon, or nil for the primary one.
The app owns the in-flight operation even if the picker disappears. Only
one request runs at a time. A successful UIKit completion is not a guarantee
that the next read has caught up: keep the accepted option across a stale
read, without polling or changing the icon on launch. When the values
disagree, the picker allows reapplying the desired icon. Only a matching
stale observation restores the saved choice after a restart.

The simulator-only stale-read test exercises the real UIKit setter and
compares the launcher artwork before and after switching back to Dolphin.
Physical acceptance requires the signed app on the target iPhone.

## Previous Pocket Home artwork (1.13.7)

1.13.8 restores the 1.13.6 Home controls and system symbols. The launcher
registry and the alternate app icon picker above remain independent of Home.

The ten Pocket tool image sets are flat pixel-art miniatures with true alpha.
Each contains 1×, 2× and 3× exports with tight transparent margins. Use the
original colors and nearest-neighbor display. Preserve HomeToolCatalog IDs and
keep each shortcut's accessible title separate from its decorative image.
The 128×51 laptop wallpaper is an existing bundled Dolphin image for a
deterministic preview fixture only; it never replaces incoming screen frames.
