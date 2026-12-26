# Encre Vinyl 0.1 — first device prototype

A standalone local Now Playing app for rootless palera1n iPadOS. No Spotify API account, no subscription, no networking or music streaming. It displays metadata/artwork provided by the local system media session, with spinning vinyl, a tonearm, and playback controls for a confirmed Spotify source. Demo mode is visual only and plays no sound.

**Experimental, not yet compiled or tested on the iPad.** MediaRemote is a private framework and availability/entitlement behavior varies. If media metadata is unavailable, report the status text; do not install random tweaks or disable system protections. Version 0.1 is an app, not a Home Screen WidgetKit widget. True live widget integration is deliberately a later stage after validating local playback.

## Build without installing Xcode

1. Create a GitHub repository called `encre-vinyl`. Private is fine if your account has enough included Actions minutes; a standard public runner is free, but public means anyone can read the code. No API keys or private data are included.
2. Extract the ZIP. Upload its contents (not the enclosing directory) to the repository. The root must contain `build.sh`, `Sources/`, and `.github/workflows/build.yml`. On a Mac press Cmd+Shift+. to reveal hidden files if needed. You can alternatively create the workflow separately in GitHub with the exact path above, copying the included YAML.
3. Commit to main. Open Actions → Build Encre Vinyl → select the latest run, or Run workflow.
4. When the workflow succeeds, download the artifact EncreVinyl-rootless-deb. Extract the artifact ZIP to obtain the .deb.
5. Transfer the DEB to the iPad, open in Filza, select Install. This package installs only its own application into /var/jb/Applications, with no injected tweaks or services. If it doesn't show, run UI Cache in the palera1n loader.
6. Start a track in Spotify, return to Encre Vinyl, and wait a few seconds. If the app cannot receive metadata, use Demo mode to confirm the visual player works. Report the exact status shown in the app. Playback controls are disabled unless a source identifier containing spotify is confirmed.
7. To uninstall, remove Encre Vinyl from Sileo. Do not restore the jailbreak.

The build uses a macOS GitHub-hosted runner, its already-installed iOS SDK, and ldid/dpkg from Homebrew. No Xcode needs to be installed locally. Signing is for a jailbreak device only. No Apple developer account is needed for this package, but jailbreak app registration and the MediaRemote entitlement are device-dependent. We do not claim an App Store-installable IPA.

## Limitations

- The record animation and metadata polling run only while the app is onscreen. Background or WidgetKit refresh has not been implemented.
- Playback changes are requested using system Now Playing commands, and Spotify's normal restrictions still apply.
- On pause the tonearm stays on the disc; it returns when there is no track. Some media sessions retain metadata after stopping; the arm may stay on the disc until that session clears.
- Artwork is supplied by the active local media application; the monogram is used if artwork is unavailable.
- The source uses private API functions looked up dynamically; none are required for demo mode.
