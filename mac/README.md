# Unstuck for Mac

Say "Hey Unstuck" and the task you keep avoiding, or hold ⌃⌥Space and let go when done. Unstuck splits it into a few tiny steps and does them with you.

Today it opens apps and edits video in DaVinci Resolve: cut the silences and "um"s, add captions, make it vertical, import and export. Every edit is a new timeline, so yours is never changed.

It also designs in Figma: real layers with auto layout that you can keep editing.

It takes dictation in your own language, reads a bill or letter, dubs a short video and sets reminders. The [main README](../README.md#new-in-030) says how far each was tried.

## Ten Indian languages

With Sarvam as the provider you can speak Tamil, Malayalam, Hindi, Telugu, Kannada, Punjabi, Bengali, Odia, Marathi or Gujarati, or English. Unstuck thinks in English, keeps its screens in English, and answers aloud in the language you spoke. The words appear in English letters while you talk. A yes or no question is safest answered with "yes" or "no" in English, or with Return or Esc.

## Video editing

You need DaVinci Resolve Studio 21.1. Set Preferences, System, General, "External scripting using" to Local, then open a project.

Try: "Cut the silences from this clip, add captions and make it vertical."

## Design in Figma

You need the Figma desktop app. Once, choose Plugins, Development, Import plugin from manifest and pick the file that Unstuck's Settings shows. Then run Unstuck from that menu and type the pairing code from Settings. Keep the plugin open while you design.

Try: "Design an Instagram poster for our Pongal event, orange and blue."

After changing `figma-plugin/code.ts`, `scripts/build.sh` makes `code.js` again with Node 22.13 or later.

## Build it

Needs an Apple silicon Mac with macOS 15 or later and the Command Line Tools (`xcode-select --install`).

```bash
scripts/make-cert.sh   # once: a self-signed certificate, so permissions survive rebuilds
```

```bash
scripts/build.sh       # builds, signs and installs /Applications/Unstuck.app
```

```bash
scripts/test.sh        # unit tests
```

```bash
scripts/make-dmg.sh    # after build.sh: makes dist/Unstuck.dmg for GitHub Releases
```

### Opening a downloaded copy

The DMG is not notarized, because that needs a paid Apple Developer ID. Open Unstuck.dmg, drag Unstuck into Applications and open it. The first time, the Mac stops it. Go to System Settings, Privacy & Security, scroll down and choose Open Anyway.

"Hey Unstuck" is recognized on your Mac. The microphone stays on while it is enabled, and you can switch it off in Settings.

Paste your Sarvam API key into Settings. It is kept in the macOS Keychain.

The fonts in `Resources/Fonts` are Onest and Newsreader, under the Open Font License.
