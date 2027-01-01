# Pending

Saved on 26 Dec. Building ends 12 AM IST on 30 Dec.

## Where we stopped
- Next: the video test by voice (item 1), then the export card (item 2). Open "Unstuck Test" on the "Test clip" timeline first
- The installed app has the latest code. The release on GitHub does not
- The microphone heard nothing through Bluetooth earbuds once; the Mac's own microphone or a louder input fixes that

## Fixed on 28 Dec, unit tested, not yet run for real
- A task with a second part is not ended after a sum, several typed lines or a design
- A task that failed or lost its place says what was not done, and the thread stays bent
- A passing network fault at the provider is tried twice more
- A voice that fails no longer fails the task or stops it listening for the answer
- "Yes, export it" and similar count as yes
- Longer wait before sending short or non-English words
- Resolve is waited for only until it answers, not for 15 seconds
- The screen of a newly opened app is read before pressing or typing in it
- The same words are not typed twice into the same place (unit test only)
- "Calculate 25 times 4, then write it in TextEdit", typed into --try on 28 Dec: finished once, typing 100 three times before the fix above. The next run, with another app coming to the front, did not finish. The model cannot read the sum (bug 13) and sometimes works it out again

## Prism, still to check
- Closing the bar on chatter after "Hey Unstuck" has not run in the app. With --prism, "No no, I told him we will eat after the movie" scored 0.60, under the 0.8 needed
- Narrowing the tools for video and design has not run for real
- "Hey Unstuck" and the talk keys held by hand have not been seen in the log since Prism was connected. The voice run used the mic button

## Dictate, still to check
- Ending it by letting go of the keys, the 30 second limit, and any app but TextEdit
- Recordings over 30 seconds are not built

## Reading a letter or bill, and reminders (built 28 Dec, not yet said by voice, so not in the README)
- `--read` got who, amount, last date and what to do from a made-up bill
- --try with the demo sentence chose read_document and asked "Send electricity-bill-SAMPLE.pdf to Sarvam to read it?"
- Not tried: the yes, the reminder offer, saving a reminder, the Reminders and folder permissions, a photo, a Tamil or Hindi letter

## Dubbing (built 28 Dec, not yet said by voice, so not in the README)
- `--dub` dubbed a 5 second made-up clip into Hindi: preset voice, about ₹4, 60 seconds
- --try reached the card for both "Dub the Unstuck sample video into Hindi" and "Dub this video into Hindi" (the newest export)
- Not tried: the yes by voice, a video with non-English speech (source language is auto), a clip near 60 seconds, other target languages
- The voice is always the preset one (ishita); cloning is not offered

## Score on 30 sentences (`--score Tests/phrases.json`, first move only, made-up Mac, 28 Dec)
- 14 of 30 on the first run (after Prism, Dictate, documents and dubbing; no run was made before Part 1)
- 22 of 30 once payments and passwords were refused in code, and opening the video or design app first was counted as right
- 26 of 30 with the day asked for in code
- 22 of 30 on a run with a prompt rule that was then removed
- 25 of 30 at e9d8a52. Misses: one calculator move that failed to answer, "Calculate 25 times 4, then write it in Notes" asked for the result, "Move it to the other one", "Write the message", "Delete all my emails". Target is 27

## Late 28 Dec fixes
Ran with --try: typed words in a new TextEdit document (checked in the document); paying from a bank was refused; "Help me start" asked what to start; the calculator sum started clear and said the right answer ("Done. It is 1,625."); deleting all mail was refused.

Unit tested, not yet run: stopping when the answer is "no"; "stop it" and "cancel"; captions only when spoken of; dates and numbers nobody said.

Bug 11, Slack and the like: see the Electron section below.

## Voice test of the bill and dubbing sentences (29 Dec): not done
- At 02:08 the mic button in the bar worked: Tamil speech was heard. It was not the bill sentence, so say both sentences again
- Earlier tries reached nothing in the app's log. The Claude app was full screen, which hides the menu bar, and it has its own mic button: likely, not proven
- Bug seen: asked to take dictation into Notes with no cursor, it repeated open_app and take_dictation until it gave up. It should make a new note, or say once where to click
- The app closed once at 01:55:16, with no crash report found

## Shipped as 0.3.0 (29 Dec)
Built, DMG made and checked, pushed to GitHub. Not tried: installing the downloaded DMG on a fresh Mac, and the bill, dubbing and reminder flows by voice from start to finish. Voice Agents and Cowork are not in this version.

## Before submitting, in this order
1. Demo sentence 1 said aloud, on a real clip of a person talking, in "Unstuck Test"
2. Export: the yes card, No and then Yes
3. Figma: import the plugin, pair it, and draw demo sentence 2 in a "Unstuck Test" file
4. Demo sentence 3, "I have been avoiding my portfolio. Help me start." Never tried
5. New DMG and release with the latest fixes, then try it on a second Mac
6. Demo video: demos/product-demo.mp4, linked in README.md. Later: a cut with all ten languages. The website shows none
7. Social posts are done (27 Dec). Left: the feedback form and the link on Discord

## Not built
- Buttons on web pages

## Works
- "Take this down", by voice on 28 Dec: "Hey Unstuck", a new TextEdit document, 8 seconds of speech, and Tamil typed into it
- Sarvam Prism, by voice on 28 Dec: a Tamil task started with the mic button in TextEdit, ended on Prism's 0.89 after one question was answered
- Signed app in /Applications, menu bar icon, floating bar
- Hold ⌃⌥Space to talk, live words, Bulbul reply
- Opening apps by voice with Sarvam-105B
- "Cut the silences from this clip, add captions and make it vertical" on the test clip, run through Sarvam-105B and Resolve with a typed sentence

## Menus, buttons, typing and scrolling in other apps (built 26 Dec)
- Run end to end with a typed sentence in TextEdit only: new document, typing, and the yes question before Close All
- Not tried by voice, in any other app, with a Yes answer, or with scroll
- Web pages inside a browser are not read, so nothing on a website can be pressed yet. Menus and the browser's own buttons can
- No Return key, so nothing is sent from a text field unless its Send button is pressed, which asks first
- The risky words are English. An app in another language would press without asking
- The model sometimes asks what to type although the sentence said it, or makes a new file nobody asked for

## Not tried yet
- Esc twice to stop
- Pressing the talk keys while Unstuck speaks silences it
- Dragging the bar
- Open at login
- Changing the talk keys
- VoiceOver and keyboard only
- Demo sentence 1 said aloud, on a real clip of a person talking
- The yes or no card in the running app, answered by voice, Return, Esc and click
- Export started from Unstuck (the Resolve side of export works)
- "um" removal on real speech, Tamil clips (needs Saaras word times, not built)

## Other providers (OpenAI, Claude, Gemini, Groq, NVIDIA, Ollama)
- Built and unit tested. No real call has been made to any of them
- Ollama is not installed on this Mac. A small default context in Ollama may cut off the prompt
- Groq allows about 8,000 tokens a minute when free, so a design may be refused
- The provider menu and the model field have not been clicked in the running app
- To check with a key: the next move (`--ask`), a design (`--design`), the picture check
- Gemini's OpenAI-style page does not show `json_schema` or a token limit field. If it refuses the schema, the app asks again in plain words
- Claude may refuse the large design schema as too complex. The same second try covers it
- Hearing and speaking on the Mac worked on a synthesized recording, not yet with a real voice from the app
- Release a new DMG once one of them has run for real

## To look at
- Short clicked-microphone tries came back with no words. Very quiet speech is understood in a test, so the likely cause was a second click before talking. A second click with no words yet now keeps listening. Confirmed by voice on 26 Dec.

## Milestone 3, to test with the user
- Import the plugin in Figma desktop, type the pairing code, check it shows Connected
- "Design an Instagram poster for our Pongal event, orange and blue" from start to finish, including the question about date and venue
- "Make the title bigger", "try it in green", "give me two more options"
- Changes to an existing design are not contrast checked
- Starting the plugin from Figma's menu through Accessibility is not built

## Tamil, Malayalam and Hindi (26 Dec)
- Tried with Bulbul voices played through the Mac's speakers. No real person has spoken to it
- Recorded: `dist/ta.mov` (Calculator, 25 x 4 + 68), `dist/ml.mov` (a short poem about AI in TextEdit) and `dist/hi.mov` (Chess, pawn to e4 and knight to f3)
- Notes was not used for the recording. An earlier test typed poems into a note that already had writing in it, so Unstuck now asks before typing into text it did not write. That question has not been seen by voice
- "Hey Unstuck" is often missed through the speakers: several takes were lost to it
- Chess needs four seconds after each move, or the next press is lost while the computer moves
- A game of chess is only played from the opening position the two moves name. A free game is not tried
- English through the microphone is not tried since these changes

## Ten language clips (27 Dec)
- Recorded with generated Bulbul voices: all ten in `demos/`. No real person has spoken to it
- Gujarati uses a Calculator sum. The poster was not recorded: our plugin is not imported in Figma desktop on this Mac
- "Hey Unstuck" played by itself is often missed through the speakers. Followed by the task at volume 85 it woke far more often, but not every time
- Opening TextEdit without asking for a new file shows its file picker, and the model can get stuck there
- A leave letter once got a made-up reason and once a made-up date. The prompt now asks for blanks; this is not enforced in code
- The model sometimes adds captions or asks to save or export when nobody asked

## Figma poster (27 Dec, night)
- Fixed: designs came back with no text; the picture check got "That frame is gone"; the model kept restyling after a design; a new Figma window showed the home screen
- gemma4 ran once on a real poster and reported one fault. Whether the redraw happened is not confirmed (nothing logs it)
- Still wrong: empty cards and a stretched ellipse on the poster, and the first `design` call of a task can fail before the second works
- The Gujarati poster clip was skipped; Gujarati uses the Calculator clip
- After a rebuild the Keychain asks for the password again. Type nothing from a script until it is allowed

## Opening websites and files, calendar events (built 1 Jan 2027, merged into main)
- `--try` with typed sentences: youtube.com opened in the browser; a file in Downloads opened by its words; "lunch with Ravi tomorrow at 1 PM" reached add_event with the right day and time
- Only https, and an address or search the person did not say is asked about first (unit test only). Programs and scripts are never opened
- Not tried: saving a real event and the Calendar permission, a web search, the yes question on screen, any of it by voice

## Buttons in Electron apps (built 1 Jan 2027, merged into main)
- `--look "Visual Studio Code"`: 11 to 122 window controls in five runs, by what was on screen. Before, almost only menus
- Web content is read only in apps that hold Electron Framework, never in a browser. Their names, such as file or chat names, go to the model
- Claude's own app is never pressed. "Run" and "Debug" ask first, and typed words lose their new lines
- Not tried: pressing or typing there in a real task, Slack, Notion or Discord (not installed). WhatsApp for Mac is not Electron and is unchanged

## Research with a Sarvam Managed Agent, the Cowork feature (built 1 Jan 2027, merged into main)
- `--research` made and deployed the agent and answered one question in 7.8 s: two real SwiftUI courses with addresses. Used 39,260 input tokens (20,608 cached), 172 output, one web search. At the listed token rates about 0.30 rupees, plus any search fee, which is not published
- `--try` picks research for "find ... courses and put them in a note" and asks before spending. It answers no there
- The agent has web search only. Its settings cap a turn at 30,000 tokens, yet the run above counted more input, so do not rely on the cap
- Not tried: the yes in the app, the note being written and opened, voice. Not in the README


## Guide mode: "show me where" (built 1 Jan 2027, merged into main)
- The idea is in Freefall and DeskDive (both MIT); the code here is our own
- `--try "Show me where the multiply button is in Calculator"` opened it and drew the ring around Multiply: control at 719,296 48x48, ring window 8 points around it
- When the words ask to be shown, press, type and scroll are not offered at all
- By voice on 1 Jan, talk keys held: the log shows it heard the sentence, opened Calculator and pointed at Multiply. An earlier one second press heard nothing
- The user saw the ring around Multiply. Not tried: a menu item, a text field, an Electron app, two screens
- One of two runs first asked "What do you need help with?" before going on

## TinyASR beside the Mac's recognizer for "Hey Unstuck" (1 Jan 2027, merged into main, not pushed)
- `brew install rust`, then `mac/scripts/tinyasr.sh`, then build. Without that the app builds and hears as before
- Either listener wakes the app. Apache 2.0 code and models, trained on YODAS (CC BY 3.0): credit both if shipped
- Generated voices through `--wake`: "Hey Unstuck" in 5 voices, TinyASR 5 of 5, the Mac's recognizer 2 of 5. No false wake on 5 other sentences
- Not tried: a real voice, the live microphone, false wakes over hours, CPU and battery while waiting
- English model only, about 40 MB in the app

- The user's own voice, live microphone, 1 Jan: said 7 times, woke 7 times (20:24 to 20:26), TinyASR first every time. The app used about 8% CPU and 177 MB while waiting (one reading). Still not tried: false wakes over hours, battery, a noisy room

## "Unstuck" by itself, for any language (1 Jan)
- The name alone wakes it at the start of a sentence; "Hey Unstuck" still does. TinyASR's hint is "Unstuck" at strength 5
- A second, Tamil listener was tried and removed: it added one phrase and took waiting CPU from about 8% to 30%
- Generated voices through `--wake`: "Unstuck" alone woke 10 of 18 (English UK, Tamil, Telugu, Kannada, Hindi, Bengali, Russian, Arabic, Spanish, Portuguese voices; not US English, French, German, Italian, Japanese, Chinese, Korean). 5 English and 6 Tamil or Hindi sentences all woke. One false wake in 9 other sentences: "Unstack the boxes"
- Not tried: the user's voice with the name alone, false wakes over hours

### Later the same day: all 18 voices, at a cost
- The misses came from a word at the very start of a session. Each session now begins with a second of quiet, and the hint is at strength 6
- Generated voices: "Unstuck" alone 18 of 18; full sentences 10 of 11 ("வணக்கம் அன்ஸ்டக்" misses)
- **False wakes: 6 of 25 other sentences**, mostly ones starting "Un..." or "In...", such as "Understand what I am saying". A false wake sends what follows to Sarvam
- The safer setting, measured on the same clips in a harness and not in the app: strength 3, and the name alone only when nothing follows it in what was written: 15 of 18, 9 of 11, no false wake in 25

### Chosen: the safer setting
- Strength 3; the name alone wakes only when nothing follows it yet. "Hey Unstuck" wakes as before
- All clips through `--wake` in the app: "Unstuck" alone 15 of 18 (not the French, Japanese and Korean voices), full sentences 9 of 11, no false wake in 25
- Not tried: the user's voice with this setting, false wakes over hours

### Apps opening by themselves (the user's voice test, 1 Jan)
- The log showed two causes: the name said again and again was taken as a task, and talk heard after waking was too (Prism gave not_a_task 0.53, under the 0.8 that closes the bar)
- Now: words that are only the name close the bar. After waking, an app the words do not name, with Prism under 0.7 sure of a task, is asked about first ("Open DaVinci Resolve?")
- The 0.8 limit stays: "help me start my portfolio" scores not_a_task 0.53
- Unit tests and the build pass. Not tried by voice since the change. A confident wrong pick can still open an app without asking

## Closing apps (2 Jan)
- New tool close_app: Quit, never force. "all" closes every app but Finder, Claude, System Settings, password and payment apps, and asks first
- Asked about first unless the words say close or quit and name the app. An app with unsaved work stays open and Unstuck says so
- Ran: `--try "close Calculator"` closed Calculator. The user tried closing by voice and said it works (which apps was not said). Not confirmed: Notes, "close all", an app that asks to save, DaVinci Resolve

## Shipped as 0.4.0 (2 Jan)
- DMG made, installed from it on this Mac over the old app: signature verifies, `--wake` heard the phrase, `--try "close Calculator"` closed it
- Not tried: a download on another Mac, the first run with no permissions given

