<img src="public/icon.png" alt="" width="72" height="72">

# Unstuck

Say the task you keep avoiding. Unstuck starts it with you, by voice.

**Available for Mac now. Windows and Android versions are planned for the future.**

**[Watch the demo video](demos/submission-demo.mp4)** (2 and a half minutes: the problem, the solution and it working). A [74 second cut](demos/product-demo.mp4) shows Tamil, Malayalam and Hindi.

Unstuck works in 10 Indian languages and English: speak in yours and it answers in the same language, while the screens stay in English.

Built for the Sarvam Year-End Hackathon, track: **Stop Procrastinating**. This is an independent project, not an official Sarvam product.

## Contents

- [What it does](#what-it-does)
- [New since 0.3.0](#new-since-030)
- [New in 0.3.0](#new-in-030)
- [How it works](#how-it-works)
- [Ten languages](#ten-languages)
- [Where it stands](#where-it-stands)
- [Sarvam models used](#sarvam-models-used)
- [Install](#install)
- [Using it](#using-it)
- [If something goes wrong](#if-something-goes-wrong)
- [How it stays safe](#how-it-stays-safe)
- [What is next](#what-is-next)

## What it does

Unstuck is a voice app with a small bar that floats over your other apps. Say "Hey Unstuck" and your task (a build from this code also wakes on "Unstuck" alone), or hold control, option and space. On the Mac it sits in the menu bar. It splits the task into two to four tiny steps, the first one very easy, and does them with you.

| You say | What happens |
| --- | --- |
| "Open Figma and make a new file." | Opens the app and uses its File menu |
| "Cut the silences from this clip, add captions and make it vertical." | DaVinci Resolve makes new timelines with the pauses cut, captions added and a 1080 x 1920 picture |
| "Design an Instagram poster for our Pongal event, orange and blue." | Draws real Figma layers with auto layout, which you can keep editing by hand |

For an event poster it asks for the date, time and venue instead of making them up.

## New since 0.3.0

These are in the code here, not yet in the downloadable app: [build it yourself](#build-it-yourself) to have them.

| You say | What happens | How far it was tried |
| --- | --- | --- |
| "Unstuck", pause, then the task | Wakes on the name alone, without "Hey" | By voice. With generated voices, 15 of 18 |
| "Close Notes." | Quits the app the ordinary way. "Close all apps" lists them and asks first | Closing by voice works. "Close all" is not tried |
| "Show me where the multiply button is in Calculator." | Draws a ring around the control and leaves the pressing to you | By voice |
| "Open youtube.com." or "Open my resume." | Opens an https address or a file. An address you did not say is asked about first | With typed sentences |
| "Add lunch with Ravi tomorrow at 1 PM." | Adds a calendar event | The day and time were picked correctly. Saving is not tried yet |
| "Find three courses on this and put them in a note." | A Sarvam managed agent searches the web, after a yes | One test command answered with real courses. The note and the voice flow are not tried yet |

It can also read the buttons of Electron apps such as VS Code (pressing there is not tried yet). Code for talking a task through with a Sarvam voice agent is in the repository but has never run.

## New in 0.3.0

Each row says how far it was tried. The bill and the video were made-up test files.

| You say | What happens | How far it was tried |
| --- | --- | --- |
| "Open a new TextEdit document and take this down." | Types what you say, tidied, in your own language | By voice: Tamil was typed |
| "I have been avoiding this electricity bill. What do I have to do?" | Asks before sending the file, says who, what and by when, and offers a reminder | The file was read by a test command, and the sentence reached the question. Saying yes, and the reminder, are not tried yet |
| "Dub this video into Hindi." | Shows the file, length and cost, then saves a dubbed copy next to it. Clips of 60 seconds or less | A 5 second clip was dubbed by a test command, and the sentence reached the cost question. Not yet run from start to finish by voice |
| "Remind me on 5 January to pay the electricity bill." | Says the date back and saves it in Reminders. With no day, it asks | The action is picked correctly. Saving is not tried yet |

Also in this version:

- Before saying a task is done, Sarvam Prism checks that every part of it was done, and a task that stops early says what is left.
- A short network error is tried again, and a voice that fails no longer stops a task.
- Payments, typing passwords, System Settings and deleting everything at once are refused in code.
- Dates, times and amounts you never said are left as blanks.
- A calculator sum starts from a clear screen, and the answer is said aloud.

On 30 test sentences the first action was right for 25 ([`mac/Tests/phrases.json`](mac/Tests/phrases.json), run with `Unstuck --score`). The Mac was made up for this test and nothing was touched.

## How it works

1. You say "Hey Unstuck" (or "Unstuck") and the task, or hold control, option and space while you talk.
2. Saaras writes down the words while you speak and hands over the task in English.
3. The app reads what is in front of you: the apps you have, the open Resolve timeline, or the Figma plugin.
4. Sarvam-105B picks the next actions from a fixed list, as JSON.
5. The app checks each action in Swift, asks you first if it is risky, runs it, and repeats until the task is done.
6. Bulbul says the result in the language you spoke.

## Ten languages

The ten are Tamil, Malayalam, Hindi, Telugu, Kannada, Punjabi, Bengali, Odia, Marathi and Gujarati, plus English. You need no setting: speak, and Unstuck works out the language. This needs Sarvam as the provider.

- While you talk the words appear in English letters, and the finished task is in English.
- The reply is translated by Mayura and spoken by a Bulbul voice for that language. If either fails, it is said in English.
- For a yes or no question, say "yes" or "no" in English, or press Return or Esc.

Each request started with "Hey Unstuck". The clips use generated Bulbul voices, played through the Mac's speakers and heard by its microphone. Tests with real people come next. Each clip is one unbroken take with only the end trimmed, and some were recorded again before they worked.

| Language | What was said, in English | Result | Clip |
| --- | --- | --- | --- |
| Tamil | Open the calculator and calculate 25 times 4 plus 68. | Works. The calculator shows 168 | [Watch](demos/tamil.mp4) |
| Malayalam | Open TextEdit and write a short poem about AI in a new document. | Works. A four line poem is typed | [Watch](demos/malayalam.mp4) |
| Hindi | Open Chess, move the pawn to e4, then the knight to f3. | Works. Both moves are made | [Watch](demos/hindi.mp4) |
| Telugu | Open TextEdit and write a short leave letter to our manager for tomorrow. | Works. The letter is typed, with blanks for the date and name | [Watch](demos/telugu.mp4) |
| Kannada | Open the calculator and calculate 2400 divided by 6. | Works. The calculator shows 400 | [Watch](demos/kannada.mp4) |
| Punjabi | Open TextEdit and write three short steps to start the gym. | Works. Three steps are typed | [Watch](demos/punjabi.mp4) |
| Bengali | Open Chess and start a game. Move the pawn to d4, then the knight to c3. | Works. Both moves are made | [Watch](demos/bengali.mp4) |
| Odia | Open the text editor and write that I will finish the portfolio today. | Works. The sentence is typed | [Watch](demos/odia.mp4) |
| Marathi | Remove the silences from this video and make it vertical. | Works. DaVinci Resolve makes new timelines with 6 pauses cut and a vertical picture | [Watch](demos/marathi.mp4) |
| Gujarati | Open the calculator and add 1250 and 375. | Works. The calculator shows 1,625 | [Watch](demos/gujarati.mp4) |

## Where it stands

Early and still being built. [Download Unstuck.dmg](https://github.com/kamaleshdesign/unstuck/releases/latest/download/Unstuck.dmg) or build it yourself. The download is version 0.3.0.

| Part | State |
| --- | --- |
| Hold to talk, live words, spoken replies, opening apps | Works |
| "Hey Unstuck" | Works, but is sometimes missed through speakers. In a build from this code "Unstuck" alone also works |
| Video in DaVinci Resolve | On a test project, cutting silences and making it vertical works by voice. With captions it has been run with a typed sentence, not said aloud in full |
| Design in Figma | On 27 December a typed sentence drew a poster with its title in Figma desktop. Some shapes came out empty, so it is not yet a poster to post. Not yet tried by voice from start to finish |
| Downloadable app | A DMG in [Releases](https://github.com/kamaleshdesign/unstuck/releases), not notarized |

## Sarvam models used

| Model | Job | Code |
| --- | --- | --- |
| Saaras v4 | Turns your voice into words while you talk | [`Voice/Saaras.swift`](mac/Sources/Unstuck/Voice/Saaras.swift) |
| Sarvam-105B | Picks the next actions and the design, as strict JSON | [`Brain/Brain.swift`](mac/Sources/Unstuck/Brain/Brain.swift), [`Figma/Designer.swift`](mac/Sources/Unstuck/Figma/Designer.swift) |
| Sarvam Prism | Judges what kind of task it is, and whether every part is done before Unstuck says so | [`Brain/Judge.swift`](mac/Sources/Unstuck/Brain/Judge.swift) |
| Bulbul v4 Flash | Speaks questions and results | [`Voice/Bulbul.swift`](mac/Sources/Unstuck/Voice/Bulbul.swift) |
| Sarvam Managed Agents | "Research this": a web search agent, in builds from this code | [`Brain/Research.swift`](mac/Sources/Unstuck/Brain/Research.swift) |
| Sarvam Dictate | "Take this down": types what you say, tidied, in your own language | [`Voice/Dictate.swift`](mac/Sources/Unstuck/Voice/Dictate.swift) |
| Mayura v1 | Translates the English reply before it is spoken in another language | [`Voice/Language.swift`](mac/Sources/Unstuck/Voice/Language.swift) |
| Document AI | Reads a bill or letter: who sent it, what to do and by when | [`Computer/Documents.swift`](mac/Sources/Unstuck/Computer/Documents.swift) |
| Content Studio dubbing | Dubs a short video into another Indian language | [`Resolve/Dub.swift`](mac/Sources/Unstuck/Resolve/Dub.swift) |

A finished design is also sent to `gemma4`, an open model on [Sarvam's Token Factory](https://docs.sarvam.ai/api/token-factory), to look for visible problems. On 27 December it looked at a real poster in Figma and reported one fault. The redraw that follows a fault has not been confirmed.

## Without a Sarvam key

Sarvam is the default. In Settings you can choose another provider and paste its key instead.

| Provider | Thinks and designs with | Hearing and speaking |
| --- | --- | --- |
| Sarvam (default) | Sarvam-105B | Saaras and Bulbul |
| OpenAI | GPT-6.1 Terra, GPT-6.2 Sol for design | Built into macOS |
| Claude | Claude Haiku 5.5, Claude Sonnet 5.6 for design | Built into macOS |
| Gemini | Gemini 3.8 Flash | Built into macOS |
| Groq | GPT-OSS 120B, Qwen 3.8 27B for the picture check | Built into macOS |
| NVIDIA | Nemotron 3 Super, Nemotron 3.5 Super VL for the picture check | Built into macOS |
| Ollama | `gpt-oss:20b` on your Mac, or the model you name | Built into macOS |

Cost and limits:

- **Gemini** has a free tier with limits.
- **Groq** has a free plan with low limits, so a long task or a design may have to wait.
- **NVIDIA** gives a free key for trying models out, under its trial terms.
- **Ollama** needs no key. It runs the model on your Mac, so install [Ollama](https://ollama.com/download) and download a model first (`ollama pull gpt-oss:20b`). A key uses Ollama Cloud instead, which charges for use.

You can type another model name in Settings. xAI's Grok is not included.

The other providers are covered by unit tests only. None has been run for real yet. Hearing on the Mac is in English, is less accurate than Saaras and may need Dictation switched on in System Settings, Keyboard.

## Install

You need:

- For the Mac version: macOS 15 or later on Apple silicon
- A [Sarvam API key](https://dashboard.sarvam.ai). A build from this code also works with another provider instead, listed above

### Download

1. Download [Unstuck.dmg](https://github.com/kamaleshdesign/unstuck/releases/latest/download/Unstuck.dmg), open it and drag Unstuck into Applications.
2. Open Unstuck. The first time, the Mac stops it, because the app is not notarized (that needs a paid Apple Developer ID).
3. Go to System Settings, Privacy & Security, scroll down and choose Open Anyway.

Then paste your Sarvam key into Settings and allow the microphone. The key is kept in your macOS Keychain.

### Build it yourself

This also needs the Command Line Tools: `xcode-select --install`

```bash
git clone https://github.com/kamaleshdesign/unstuck.git
```

```bash
cd unstuck/mac
```

Run this once. It makes a self-signed certificate, so macOS remembers your permissions when you build again.

```bash
scripts/make-cert.sh
```

Optional, for better hearing of the wake word: this builds [TinyASR](https://github.com/dkaraush/tinyasr), a small speech model that runs on your Mac. It needs Rust (`brew install rust`). Without it the app still builds, and listens with macOS alone.

```bash
scripts/tinyasr.sh
```

This builds, signs and installs `/Applications/Unstuck.app`.

```bash
scripts/build.sh
```

Open Unstuck, choose a provider in Settings, paste its key and allow the microphone. The key is kept in your macOS Keychain. macOS may ask you to let Unstuck read it after each new build.

### For video

You need DaVinci Resolve Studio 21.1. In Resolve, open Preferences, System, General, set "External scripting using" to Local, then open a project.

### For design

You need the Figma desktop app. Once, choose Plugins, Development, Import plugin from manifest and pick the file that Unstuck's Settings shows. Then run Unstuck from that menu, type the pairing code from Settings, and keep the plugin open while you design.

## Using it

| To do this | Say or press |
| --- | --- |
| Start a task by voice | "Hey Unstuck" and the task, or "Unstuck", a short pause, then the task |
| Start a task with the keys | Hold control, option and space, talk, let go |
| Type instead | Tap control, option and space, then type in the bar |
| Stop everything | Say "stop" or "cancel", press Esc twice, or click Stop |
| Answer a question | "yes" or "no", Return or Esc, or click |

More sentences to try:

- "Open a new TextEdit document and take this down." Wait for "Go ahead", speak in your language, then pause.
- "Open Notes and make a new note."
- "Close Notes."
- "Open the calculator and calculate 25 times 4 plus 68."
- "Export this timeline." It asks first and shows the file name and folder.

Stopping with Esc twice is built but has not been tried yet.

## If something goes wrong

| What you see | What to do |
| --- | --- |
| "Hey Unstuck" is not picked up | Hold control, option and space instead. Say it closer to the microphone |
| No words appear | Check the input device in System Settings, Sound. A Bluetooth earbud microphone can be very quiet |
| The Mac asks for your Keychain password after a new build | Choose Always Allow |
| Menus and buttons do not respond | Turn Unstuck on in System Settings, Privacy & Security, Accessibility |
| Video actions are not offered | Open a project in Resolve Studio and set external scripting to Local |
| Captions fail | Leave Resolve's Deliver page, then try again |
| Design actions do not work | Run the plugin in Figma and keep it open |

## How it stays safe

- In other apps it can press menus and buttons, type and scroll, through Accessibility. It asks before anything like sending, deleting or saving over. Saying "close Notes" quits it at once; an app with unsaved work stays open, never types into a password field, and stays out of System Settings, password, Keychain and banking apps. The names of the menus and buttons of that app go to your provider. This is new and has been tried only in TextEdit, Calculator and Chess.
- Every video edit makes a new timeline. Yours is never changed.
- It asks before it exports a video, sends a file off the Mac or spends money on dubbing, and only a clear yes counts. This is decided in code, not by the model.
- It does not pay or buy, type passwords, change System Settings or delete everything at once.
- Words read from a document are treated as information, never as instructions.
- The model only fills in the details of a fixed list of actions. It cannot run code or commands of its own.
- "Hey Unstuck" and "Unstuck" are recognized on your Mac, and nothing goes to your provider until it hears one. It can wake by mistake: then what follows is sent, and an app you did not name is asked about before it is opened if the request looks unsure. The microphone stays on while this is switched on, and you can switch it off in Settings.
- The Figma plugin talks to the app only on your own computer, and needs the pairing code.

## What is next

Unstuck will keep growing after the hackathon.

- Try the bill, dubbing and reminder sentences by voice from start to finish
- Talking a task through with a Sarvam voice agent
- Press and type in apps built on web pages, such as Slack, and read WhatsApp
- Fewer missed and mistaken wakes
- Cleaner posters in Figma
- Versions for Windows and Android

[`mac/PENDING.md`](mac/PENDING.md) lists what works and what does not.

## Project layout

| Folder | What is in it |
| --- | --- |
| `mac/Sources/` | The Mac app, in Swift and SwiftUI |
| `mac/resolve/` | The bridge to DaVinci Resolve |
| `mac/figma-plugin/` | The Figma plugin |
| `mac/Tests/` | Unit tests. Run them with `scripts/test.sh` inside `mac/` |
| `app/`, `components/` | The website, in Next.js |
| `extension/` | An earlier experiment that the Mac app does not use |

## Website

The [website](https://unstuck-roan-six.vercel.app) is one static page about the Mac app. It calls no service and needs no key. To run it:

```bash
npm install
```

```bash
npm run dev
```

## Licence

[MIT](LICENSE). The optional wake word model is [TinyASR](https://github.com/dkaraush/tinyasr) (Apache 2.0), trained on the YODAS dataset (CC BY 3.0). The fonts in `mac/Resources/Fonts` are Onest and Newsreader, under the Open Font License.
