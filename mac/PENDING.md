# Pending

Saved on 26 Dec. Building ends 12 AM IST on 30 Dec.

## Where we stopped
- Next: the video test by voice (item 1), then the export card (item 2). Open "Unstuck Test" on the "Test clip" timeline first
- The installed app has the latest code. The release on GitHub does not
- The microphone heard nothing through Bluetooth earbuds once; the Mac's own microphone or a louder input fixes that

## Before submitting, in this order
1. Demo sentence 1 said aloud, on a real clip of a person talking, in "Unstuck Test"
2. Export: the yes card, No and then Yes
3. Figma: import the plugin, pair it, and draw demo sentence 2 in a "Unstuck Test" file
4. Demo sentence 3, "I have been avoiding my portfolio. Help me start." Never tried
5. New DMG and release with the latest fixes, then try it on a second Mac
6. Demo video
7. Two social posts, the feedback form, the link on Discord

## Not built
- Reminders and calendar events
- Opening files and websites
- Buttons on web pages

## Works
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
- The gemma4 picture check has not been run against the real service
- Changes to an existing design are not contrast checked
- Starting the plugin from Figma's menu through Accessibility is not built

## Tamil, Malayalam and Hindi (26 Dec)
- Tried with Bulbul voices played through the Mac's speakers. No real person has spoken to it
- Malayalam works and is recorded in `dist/ml.mov`. One of the two voices tried was taken for Telugu or English, so the reply came in English
- Tamil opened Notes once through the microphone and was detected as `ta-IN`. No clip: Notes showed private notes, and three tries asking for Chess failed (wake phrase missed twice, no words once)
- After "Hey Unstuck", a task of three words or fewer may be dropped when the phrase itself is not in what Saaras heard (`Model.heardAfterWaking`). Not proven
- Hindi is understood from a file but failed all tries through the microphone: the wake phrase was missed, or no words came back. The bar with the talk keys is not tried
- English through the microphone is not tried since these changes
