# Unstuck for Mac

Hold ⌃⌥Space, say the task you keep avoiding, and let go. Work in progress: today it shows your words as you speak and says them back.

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

Paste your Sarvam API key into Settings. It is kept in the macOS Keychain.

The fonts in `Resources/Fonts` are Onest and Newsreader, under the Open Font License.
