# Unstuck

Say the task you keep avoiding. Unstuck does it on a desk in front of you, and asks before anything leaves.

Built for the Sarvam Year-End Hackathon, track: **Stop Procrastinating**. This is an independent project, not an official Sarvam product.

## What it does

| Tool | You give | You get |
| --- | --- | --- |
| Reply | The message you got and what you want to say | A reply, ready as a Gmail draft |
| Plan | A task and your free time | Up to five small steps, the first one tiny, as a calendar file |
| Compare | Details of two or three options | A table and one pick with the reason, as a spreadsheet file |

You speak or type. A pointer moves across the desk while the work happens. Each step is a knot in the thread on top, and it pulls straight when the step is done.

## Sarvam products used

| Product | Job | Code |
| --- | --- | --- |
| Saaras v4 | Turns your voice into the task and your answers | `lib/sarvam.ts` `transcribe` |
| Sarvam-105B | Picks the tool, then writes the reply, plan or comparison as strict JSON that code checks | `lib/prompt.ts`, `lib/compose.ts`, `lib/sarvam.ts` `decide` |
| Bulbul v4 Flash | Speaks questions, permission requests and results | `lib/sarvam.ts` `speech` |

## Run it

Needs Node.js 20.9 or newer.

```bash
npm install
cp .env.example .env.local   # add your SARVAM_API_KEY
npm run dev
```

Open http://localhost:3000.

To work without credits, run `npm run mock` in a second terminal and set these two lines in `.env.local`. The stand-in only knows the three samples.

```
SARVAM_API_KEY=mock
SARVAM_BASE_URL=http://localhost:4020
```

## Let it use your computer (optional)

On your own Mac or Linux computer, Unstuck can also open apps, websites and files, search the web, check the weather, add calendar events and set reminders by voice.

1. Install [uv](https://docs.astral.sh/uv/getting-started/installation/)
2. Add `COMPUTER_URL=http://127.0.0.1:4321` to `.env.local`
3. Run `npm run computer` in one terminal and `npm run dev` in another
4. Say "Remind me in two minutes to call the bank"

The tools come from [Open Ultron](https://github.com/codeWithNitish01/OpenUltron) by Nitish, itself based on OpenJarvis, both under Apache 2.0. It is downloaded separately, at a fixed version, and not copied into this repo. `computer/helper.py` loads its brain without changing its files, runs it on Sarvam-105B, and keeps only 13 of its tools. Its screen control (Pilot) needs Windows or Android, so it is not used.

The helper listens on 127.0.0.1 only and refuses other websites. The public copy of Unstuck cannot reach it.

## Put it online

Import the repo in Vercel and add `SARVAM_API_KEY`. No database is needed. Visitors share that key up to `HOURLY_LIMIT` requests an hour each, or add their own key in Settings. The limit is counted in server memory, so watch your credits after sharing the link.

## How it stays safe

- `lib/safety.ts` decides in code which actions need a yes. The model cannot skip it.
- The prompt stays on the server, so the public route only works for desk tasks.
- The desk is saved in the visitor's browser. Its text goes to Sarvam only while a task runs.

## Chrome extension

`extension/` holds an early Chrome extension that works on other websites. After changing it, rebuild the download with `rm public/unstuck-extension.zip && zip -r public/unstuck-extension.zip extension`.
