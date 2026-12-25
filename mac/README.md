# Unstuck for Mac

Say "Hey Unstuck" and the task you keep avoiding, or hold ⌃⌥Space and let go when done. Unstuck splits it into a few tiny steps and does them with you.

Today it opens apps and edits video in DaVinci Resolve: cut the silences and "um"s, add captions, make it vertical, import and export. Every edit is a new timeline, so yours is never changed. Design in Figma is next.

## Video editing

You need DaVinci Resolve Studio 21.1. Set Preferences, System, General, "External scripting using" to Local, then open a project.

Try: "Cut the silences from this clip, add captions and make it vertical."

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

"Hey Unstuck" is recognized on your Mac. The microphone stays on while it is enabled, and you can switch it off in Settings.

Paste your Sarvam API key into Settings. It is kept in the macOS Keychain.

The fonts in `Resources/Fonts` are Onest and Newsreader, under the Open Font License.
