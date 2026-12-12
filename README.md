# Svn20

An original low-poly arena shooter for Android, built with Godot 4.4.1. You against 7 bots; first to 25 kills or 5 minutes.

## Controls
Left side: move. Right side: drag to aim. Buttons: fire (drag while holding to aim), ADS and crouch (toggles), jump, reload, weapon switch.

## Build
Push to `main` and download the `Svn20-apk` artifact from the Actions tab. Push a `v*` tag to publish a Release. Locally: open in Godot 4.4.1 and run, or export the Android preset.

### Release signing (optional)
Create a keystore with `keytool`, then add repository secrets `RELEASE_KEYSTORE_BASE64`, `RELEASE_KEYSTORE_ALIAS` and `RELEASE_KEYSTORE_PASSWORD` (same store and key password). Without them, debug APKs are signed with a new key on each run, so uninstall before updating.

## Screenshots
None yet.

## Current gaps
No music or footstep sounds, minimap, damage direction indicator, live scoreboard or LOD. Not yet profiled on a phone.

## Roadmap
1. Close the gaps above.
2. Online 2-8 players (ENet): send `Actor.cmd` to an authoritative host.
3. Battle royale: shrinking zone, vehicles, loot.
