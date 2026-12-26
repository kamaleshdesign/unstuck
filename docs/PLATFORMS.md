# Unstuck on Mac, iPhone, Android and Windows

Plan, 26 December 2026. Status: approved. Work on it starts after the hackathon. No app code has been changed for it.

## The short answer

- **The hackathon entry stays the Mac app.** Building ends at 12 AM IST on 30 December. No other platform can be built and tested well before then, so this plan starts after it. Until then nothing in `mac/` moves.
- **The four apps cannot be equal.** Mac and Windows can do everything. Android can talk, coach and open apps. iPhone can talk, coach and remind. Neither phone can edit in Resolve or design in Figma.
- **Recommended:** share the rules and prompts as data, share Swift code between Mac and iPhone, and write Android and Windows natively.

## What each platform can do

| | Mac (built) | Windows | Android | iPhone |
|---|---|---|---|---|
| "Hey Unstuck" from anywhere | Yes | Yes, needs a wake word engine | Partly | No |
| Hold to talk from anywhere | Yes | Yes | A floating button | No. Action button or Siri opens it |
| Open apps | Yes | Yes | Yes | Only apps with a link or shortcut |
| Control other apps | Yes, Accessibility | Yes, UI Automation | Not on Google Play | No |
| DaVinci Resolve | Yes | Expected, not proven | No | No |
| Figma | Yes | Expected, not proven | No | No |
| Floating bar | Yes | Yes | Yes, with permission | No. A Live Activity can show status |
| Steps, thread, reminders | Yes (reminders not built yet) | Yes | Yes | Yes |

### Windows

- **Hold to talk:** [`RegisterHotKey`](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-registerhotkey) reports the press. Its page says nothing about release, so a keyboard hook or key state check is needed.
- **Wake word:** Windows Speech Recognition is deprecated, and I found no good built-in wake word for apps. Expect to add a small on-device engine, which is a new dependency to approve.
- **Control other apps:** UI Automation works, but [not on apps running as administrator](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-securityoverview).
- **Resolve:** the scripting notes installed with Resolve include Windows paths. External scripting needs Studio. The Mac uses the Python inside Resolve; whether Windows has one is **not proven**, and is the first thing to test.
- **Figma:** the same plugin and local server should work with Figma desktop. Not tried.
- **Download warning:** Microsoft's own signing service takes [individuals only from the USA and Canada](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/code-signing-options). The Microsoft Store signs packages for free. Otherwise a certificate costs about $150 to $300 a year, and an unsigned installer shows a warning.

### Android

- **Background listening:** a microphone service [cannot be started from the background](https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start). It can be started while the app is on screen, and then shows a notification and the microphone indicator. Whether a wake word can run reliably for hours that way must be tested on a real phone.
- **The exception:** an app that provides a `VoiceInteractionService` (a digital assistant the person chooses) is exempt from that rule. It is the best route for "Hey Unstuck", and more work.
- **Android 17** adds [tighter rules for background audio](https://developer.android.com/about/versions/17/changes/bg-audio), so spoken replies need a proper foreground service.
- **Control other apps:** Google Play [strictly prohibits using Accessibility to "autonomously initiate, plan, and execute actions"](https://support.google.com/googleplay/android-developer/answer/10964491). That is what an agent loop does. So the Play version does not control other apps.
- **Installing outside Play:** [developer verification](https://developer.android.com/developer-verification) started on 30 September 2026 in four countries and goes global in 2027. A free account allows sharing with up to 50 devices.
- **Floating button:** allowed with the "display over other apps" permission.

### iPhone

- **No wake word from other apps or the lock screen.** There is no public API to add one. Keeping the microphone open in the background is a poor bet: [review rule 2.5.4](https://developer.apple.com/app-store/review/guidelines/) limits background services to their intended uses, and 2.5.14 requires consent and a visible indication.
- **What works:** "Hey Unstuck" while the app is open. From outside, a Siri phrase, the Action button, Control Center or a Lock Screen widget. Recording started that way appears to need a Live Activity (developers report this; Apple's page did not load for me, so it is not confirmed).
- **Other apps:** there is no public API to read or press them. Unstuck can open links and run the person's own Shortcuts.
- **Figma** on phones and iPad does not run plugins. I found no scripting for Resolve on iPad.

### What a phone is still good for

Unstuck is about starting. On a phone: say the avoided task, get tiny steps, do the first one with a five minute timer, set a reminder, open the right link. A later, separate feature could send a sentence to the person's own Mac or PC, so the phone becomes a remote for Resolve and Figma. It needs its own pairing and security design and is not in the estimates below.

## What is shared and what is native

About 1,100 of the 3,700 lines of Swift are logic that does not depend on the Mac.

| Shared | Native on each platform |
|---|---|
| System prompts and design prompt | Microphone, hotkey, wake word |
| Tool names, help and JSON schemas | Floating bar, screens, the thread drawing |
| Safety rules: ask first, never, what counts as yes | Opening and controlling apps |
| Agent loop rules: 12 turns, 3 repeats | Key storage (Keychain, Keystore, Credential Manager) |
| Providers: addresses, models, request shapes | On-device hearing and speaking |
| Design tree checks and cut arithmetic | File access and reminders |
| `resolve/bridge.py` and the Figma plugin (Mac and Windows) | |

Each platform offers only the tools it can run, so one prompt serves all four. The words "on their Mac" in the prompt become the platform's name.

Model providers: another session is planning more of them. A model running on the person's own computer (Ollama) cannot run on a phone this way; a phone would have to reach that computer.

## Ways to share the code

| Option | Good | Bad |
|---|---|---|
| **A. Shared data and tests, native code** (recommended) | Keeps the working Mac code. Each app uses its platform's normal tools. Simple to build and debug | The loop is written three times (Swift, Kotlin, C#) |
| B. The Swift core everywhere | Reuses today's code. [Swift 6.3 has an official Android SDK](https://swift.org/blog/swift-6.3-released/) | The Android SDK is new. Calling Swift from Kotlin and C# adds a bridge to maintain |
| C. Kotlin Multiplatform core | Fits Android well | Rewrites the working Mac brain. Windows system APIs from Java are awkward |
| D. Rust core | One core for all four | Rewrites everything and adds a new language and bindings |
| E. One UI kit (Flutter, Tauri, React Native, .NET MAUI) | One set of screens | Hotkey, microphone, overlay and app control stay native anyway, and the Mac app would be redone |

**Recommendation: A, with Swift shared between Mac and iPhone.** The shared logic is small. The hard parts are native under every option. The one real risk is that safety rules drift apart, so they live in `shared/` as data with test cases that every platform must pass. Look at this again if the logic grows a lot.

## Repo layout

```
shared/          prompts, tool schemas, safety words, providers, test cases (JSON and text)
apple/Core/      Swift package UnstuckCore, used by mac/ and ios/
mac/             as today
ios/             Xcode project
android/         Kotlin, Jetpack Compose
windows/         C#, .NET
resolve/         bridge.py, moved from mac/ when Windows starts
figma-plugin/    moved from mac/ when Windows starts
app/ ...         website, unchanged
```

## Build order and effort

"My work" is Claude writing and building. "Your time" is testing on real devices and setting up accounts, which is what really sets the date. These are rough guesses, and store review time is extra.

| Step | What | My work | Your time | Done when |
|---|---|---|---|---|
| 0. Until 29 Dec | Finish and submit the Mac app | As planned | As planned | Submitted |
| 1 | `shared/` and `UnstuckCore`, no new features | 1 to 3 hours | 30 minutes | Mac tests pass and the three demo sentences still work |
| 2. Windows | First prove Resolve's Python, key release and a bar that never takes focus. Then voice, brain, Resolve, Figma, installer | 6 to 12 hours | 3 to 5 days | The three demo sentences work on a PC |
| 3. Android | Talk, steps, reminders, open apps, floating button, then the wake word test | 5 to 10 hours | 2 to 3 days | Demo sentence 3 works on a phone |
| 4. iPhone | Talk, steps, reminders, links, Siri phrase and Action button | 3 to 6 hours | 1 to 2 days | Demo sentence 3 works, as far as an iPhone allows |

Windows comes first because it is the only other platform that gets the whole product. Without a Windows PC, do iPhone first: it reuses the most code.

## What you need

| For | Tools | Hardware | Accounts and cost |
|---|---|---|---|
| Mac (today) | Command Line Tools, installed | This Mac | None |
| Windows | Visual Studio Community or the .NET SDK (free), Figma desktop | A Windows PC. A virtual machine is not enough to test Resolve | Resolve Studio licence for that PC. Microsoft Store developer account (free) |
| Android | Android Studio (free, not installed) | An Android phone | Free limited distribution account, or Google Play Console (about $25 once, not re-checked) |
| iPhone | Xcode (free, not installed, large) | An iPhone | Free Apple account to try on your own phone. [Apple Developer Program, $99 a year](https://developer.apple.com/programs/), for TestFlight and the App Store |

Dependencies to approve when their step starts: a wake word engine for Windows and Android.

## Decisions

- Approach A, in this order: shared core, Windows, Android, iPhone.
- Android stays Google Play safe: no control of other apps.
- Still open: whether there is a Windows PC that can run Resolve Studio. Without one, iPhone comes before Windows.
