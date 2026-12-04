# Prosperity Voice: Mac developer notes

Design notes, test results, and model choices for the Mac app. For installing, see `../INSTALL.md`.

Originally Mike Hobbs's personal Mac dictation app. Hold **Fn**, talk, let go: cleaned-up text is pasted into
whatever text box is focused. No subscription. Speech-to-text runs on the Mac (Apple's
on-device engine). Cleanup uses Apple's on-device AI by default, or Claude through the
`claude` command-line tool on Mike's subscription.

## Using it

| Do this | What happens |
|---|---|
| Hold **Fn**, talk, let go | Transcribes, cleans up, pastes |
| Hold **Fn**, tap **Space**, let go of both | Hands-free. Tap **Fn** (or click ✓) to finish |
| **Esc** while recording | Cancel (the audio is kept for Retry) |
| Sound playing (a video, music) | Muted while you record, back on when you let go or cancel. Mutes whatever speakers are in use at that moment (Studio Display, laptop, headphones). Turn off in Settings |
| No text box selected | Text goes to the clipboard, press ⌘V |
| Remote desktop in front (Jump Desktop, Windows App, Screen Sharing) | Always pastes: copies, waits half a second for the clipboard to sync, then presses ⌘V on the remote computer. It can't see the remote screen, so make sure a text box is selected over there |
| Highlight text → right-click → **Services → Polish with Prosperity Voice** | Replaces the selection with a polished version |
| Menu bar waveform icon | Start/stop, Retry last recording, switch cleanup AI, History, Settings |

No time limit. Long dictations get cleaned in pieces while you talk, so letting go is fast.

Settings (menu bar icon → Settings…): cleanup AI, polish AI, Claude model, words to spell
right, sounds, mute while recording, open at login, permission status.

### Cleanup AI choices

One choice per service; since 2026-12-04 every service tracks its latest fast/recommended model
dynamically instead of hardcoding point releases (so users get Sonnet 5.6, Sol 6.2, etc. just by
updating their CLI):

| Choice | Model | Speed | Runs on |
|---|---|---|---|
| Apple (default) | Apple Private Cloud Compute, on-device as backup | ~1–2 sec | Apple, free, private |
| Claude | Rolling `sonnet` alias, low effort | ~1.5–2 sec | Claude subscription (`claude` CLI) |
| ChatGPT | Codex CLI default (no `-m`), low effort, fast tier | ~4 sec | ChatGPT/Codex plan (`codex` CLI) |
| Gemini (CLI) | Newest fast `gemini-*-hydrogen` (or `flash`) from `agy models`, low effort | ~5.5 sec | Google / Antigravity account (`agy` CLI) |
| Gemini API | Rolling `gemini-flash-latest` alias (same as Android) | ~1–2 sec | Free Google AI Studio API key (direct HTTPS) |
| Grok | Grok CLI default (no `--model`), low effort | ~7 sec | Grok subscription (xAI's `grok` CLI, `grok login`) |

2026-12-04 Gemini 4 benchmark (20 tests: dictation cleanup, polish, shorter, friendlier,
professional, talk-to-edit, prompt mode, 60-sentence long dictation):
- `gemini-4-hydrogen-low` via `agy`: 19/20 (100% of SelfTest; kept "$1,250" spelled out in words),
  median 5.5 s (max 7.7 s, 8.8 s on 60 sentences). ~2 s is `agy` CLI startup/teardown overhead.
- `gemini-4-carbon-low` via `agy`: 20/20, median 6.9 s (one 49.8 s stall, 16.5 s on 60 sentences).
- `gemini-4-neon-low` via `agy`: 20/20, median 8.1 s (max 16.0 s, 12.8 s on 60 sentences).
- Baseline `claude --model sonnet --effort low` (Sonnet 5.5): 20/20, median 1.5 s (7.1 s on 60 sentences).
Hydrogen was picked as the `agy` fast tier; `Cleaner.pickGeminiModel` reads `agy models` once per
run so future `gemini-5-hydrogen` (or `flash`) versions are picked automatically.

Earlier history: 2026-10-09 retest confirmed Codex low effort (18/18 tests; medium/high no better,
"none" unsupported) and rejected Haiku 5.5 (kept "me and him" and unresolved self-corrections).
2026-09-28 tests rejected Opus (slower, no better) and older GPT-5.6 Sol / GPT-6 Luna (made up
words on garbled audio).

The cloud tools run in an empty folder with tools disabled or denied: `--tools ""` (Claude),
read-only sandbox with user config skipped (Codex, needs 0.162+), `--settings` denying all tools,
`--disable-slash-commands`, and immediate `agy conversations clean --yes <id>` cleanup after each
turn so no dictation is left on disk under `~/.gemini/antigravity-cli/` (Antigravity `agy`), or
`--tools ""` (Grok). If the chosen AI fails, cleanup falls back to Apple; if Apple is busy, it
falls back to the first available cloud AI.

2026-12-04 name-guard fix: `addedNames` previously rejected any mid-sentence capitalized word not
in the raw transcript or custom word list (rejecting 14 real dictations in 6 days whenever Claude
repaired a misheard brand/acronym like `"JTPT"` → `"ChatGPT"` or `"a i"` → `"AI"`). It now allows
common tech/brand acronyms, joined adjacent input words (`"you tube"` → `"YouTube"`), capitalized
words starting quotes, and up to `max(2, words / 25)` repaired proper nouns on longer cloud
dictations (15+ words), while staying strict (0 allowed) on short text and Apple's on-device model.

**Words to spell right** takes names and brands (comma or line separated). If it keeps
mishearing something, add a fix line like `My Cobbs => Mike Hobbs`. Fix lines are applied
word-for-word before cleanup, every time. Claude also uses the list to repair misheard names on
its own. Apple's AI only uses it for spelling (in testing it swapped ordinary words for names).

## iPhone version (Shortcut)

`ios/Prosperity Voice.shortcut` is a no-install iPhone version: press the Action Button, talk, tap to
stop, and Apple Intelligence cleans it up and copies it to the clipboard (no auto-paste on iPhone).
It records first (Record Audio, stop on tap) and then runs Transcribe Audio, because Dictate Text
cut off long dictations. Tested 2026-11-04 on the Mac: Transcribe Audio turned a 4-minute recording
into text in 4 s, and the full chain cleaned a 2-minute, 414-word dictation in 5 s with every item
kept. (Before this date the shortcut was built without its cleanup instructions; fixed.)
`scripts/iphone-shortcut.sh` builds a personal copy on a Mac (the installed app's
`--print-instructions apple`, so it has the user's word list), signs it, and opens it in Shortcuts;
iCloud syncs it to the iPhone. On import over an existing one, Shortcuts asks Replace or Keep Both.
Built by `ios/build_shortcut.py` from `ios/cleanup-instructions.txt`, which is the Mac app's own
Apple cleanup instructions (refresh it with `ProsperityVoice --print-instructions apple`), so both
stay in sync. Cleanup is Apple's "Use Model" action (defaults to Private Cloud
Compute; switch to On-Device in the shortcut for offline use). Tested on the Mac with text input:
~1 sec, passes the self-correction, question, request, garbled-words, and pronoun checks.

### Comparing the cleanup AIs

`ProsperityVoice --bench in.json out.json [words]` runs each dictation through Claude, Apple's cloud
model (the helper shortcut), and Apple's on-device model, with the real instructions, tidy and
guards, and records the output and time. Run 2026-11-04 (macOS 27.2) on 15 dictations (fillers,
self-correction, questions, requests, pronouns, names, "new paragraph", numbers, garbled words,
run-ons, a list, a text reply, 270 words, a prompt injection, casual speech):

| | Claude Sonnet 5.5 | Apple cloud | Apple on-device |
|---|---|---|---|
| Clean, correct | 14 of 15 (1 small miss) | 12 of 15 (2 small misses, 1 empty reply) | 6 of 15 |
| Typical time | 2.2 to 2.6 s (3.7 s long) | 1.1 to 1.4 s (2.5 s long) | 0.5 to 1.2 s (4 s long) |

Claude was the only one to format numbers ($1,250), split the long dictation into paragraphs, and
leave garbled words alone. Apple cloud matched it on everything else and was about twice as fast;
it returned nothing for the prompt-injection test (the app then falls back, and the guard keeps the
raw text). On-device invented words, missed self-corrections and "new paragraph", and answered the
injection; the guard caught 3 of those.

### Apple cleanup on the Mac

Apps can't call Apple's Private Cloud Compute model without a paid developer entitlement
(ModelManager error 1046), but the Shortcuts app can. So the Mac app sends its full prompt to the
`Prosperity Voice Helper` shortcut (`ios/Prosperity Voice Helper.shortcut`, a plain pass-through to
"Use Model: Cloud") with `shortcuts run`. If the helper is missing, offline, or returns nothing, it
uses the on-device model instead. Tested 2026-10-09: the cloud model passed the tricky cases the
on-device model failed (it answered a dictated question and kept "me and him"), and a 1,080-word
dictation took 7 s instead of 19 s. It still edits lightly compared with Sonnet (few paragraphs).

## Where things live

- App: `/Applications/Prosperity Voice.app`
- History: `~/Library/Application Support/Prosperity Voice/history.json`
- Last recording (for Retry): `~/Library/Application Support/Prosperity Voice/Recordings/last.wav`
- Diagnostic log (no transcript text): `~/Library/Application Support/Prosperity Voice/log.txt`

## Rebuilding

Needs the Command Line Tools (full Xcode not required). Two builds come from the same code
(`scripts/build.sh` picks): Apple Silicon with macOS 27+ gets Apple's speech engine; Intel or
macOS 13.3 to 26 gets the older-Mac build (`-D LEGACY`: `Sources/WhisperTranscriber.swift` replaces
`LiveTranscriber.swift`, whisper.cpp's prebuilt framework is downloaded and checked, no Apple
cleanup, the transcript arrives at stop). `PV_ENGINE=whisper` forces that build on a newer Mac and
`PV_ARCH=x86_64` builds it for Intel (runs under Rosetta), both for testing. Added 2026-12-03 and
tested only on macOS 27.2 that way: not yet run on a real older Mac or with an older Xcode.

```bash
scripts/build.sh            # compile + quick self-test
scripts/build.sh --install  # compile + full self-test + install to /Applications + relaunch
```

Full self-test by hand, including Claude:
`"build/Prosperity Voice.app/Contents/MacOS/ProsperityVoice" --selftest --claude`

Signing uses a local self-signed identity in `.signing/` (gitignored, created on first build)
so macOS keeps the Microphone and Accessibility permissions across rebuilds. If Fn stops
working after an update, remove Prosperity Voice from the Accessibility list in System Settings
and add it back.

Test hooks (simulated keys, window, status) are off by default. Turn on only for testing:
`defaults write tv.mikehobbs.prosperityvoice debugHooks -bool true`, and relaunch.

## Known limits

- US English only.
- Apple's on-device AI has a short burst limit. If it's busy, the app uses Claude instead,
  or pastes the raw transcript if Claude isn't available.
- Apple's AI is lighter on grammar than Claude (it left "Me and him" alone in a test).
  Switch Polish or cleanup to Claude in Settings when you want the stronger edit.
- Some apps don't show the Services menu on right-click (a few Electron apps).
- Chromium-based apps (Chrome, the ChatGPT app) don't report their selected text box until asked
  with AXEnhancedUserInterface, then need ~2 s. The app asks only apps that report nothing, at
  recording start, waits up to 1.5 s more for very short dictations, and switches it off after pasting.
- Speech engine: Apple's general `SpeechTranscriber`. The dictation model (`DictationTranscriber`)
  spelled custom names better but dropped whole phrases on quieter audio, so it was not used.
- If the microphone doesn't start within 6 seconds, the app restarts itself and says so. This
  happened on 2026-11-04: after the displays/dock reconnected, the app's audio connection went
  stale, the next Fn press froze the app, and macOS switched off its Fn listener. A fresh app
  gets a clean audio connection.
- Mute while recording can't mute speakers that macOS itself can't control, like the LG monitor's
  speakers over DisplayPort. It only unmutes what it muted: sound you had muted stays muted. If the
  app quits mid-recording, it unmutes at next launch.
- A recording that never gets louder than -50 dBFS counts as silence (the log shows each
  recording's peak, useful if a quiet mic gets cut off).

## Android version (`android/`)

A keyboard app (Android `InputMethodService`), Kotlin, no UI libraries. Package
`tv.mikehobbs.prosperityvoice`, Android 10+ (minSdk 29), arm64 only.

- Speech: whisper.cpp v1.9.5 (fetched by CMake at build time) through a small JNI bridge
  (`app/src/main/cpp`), model `ggml-base.en` downloaded by the app on first run. Recording is
  chunked like Windows (cut at a pause after 20 s, or at 30 s, transcribed while you talk), so
  there is no time limit. The screen stays on while recording.
- Cleanup: Gemini Nano on the phone (ML Kit GenAI Prompt API, pieces of 250 words), Gemini
  (`gemini-flash-latest`, user's free AI Studio key, with the same "ask again when slow" racing as
  the desktop apps), or Off. Same instructions (`shared/`, packed as assets) and guards.
  Claude and ChatGPT are not offered: a phone app can't use those subscriptions, only paid API keys.
- Build: JDK 17, Android SDK 36, NDK 28.2, CMake 3.31.6. From `android/`:
  `./gradlew testDebugUnitTest assembleDebug` (unit tests: text rules, racing, WAV) and
  `./gradlew connectedDebugAndroidTest` with an emulator running (model download, 2- and 3-minute
  transcription, keyboard typing into a text box, recording start and stop).
- Release: `./gradlew assembleRelease`, signed with `.signing/android-release.keystore` (not in
  git; its passwords are in `android/keystore.properties`, also not in git). Keep that key: an
  update signed with a different key can't install over the old app. Publish the APK as
  `ProsperityVoice.apk` on a GitHub release, so
  https://github.com/itsmikehobbs/prosperity-voice/releases/latest/download/ProsperityVoice.apk
  always points at the newest one. Raise `versionCode` and `versionName` in
  `android/app/build.gradle.kts` for each release.
- Tested 2026-11-04 on an Android 16 emulator (Pixel 9a): 3 min 9 s of speech transcribed in
  13 s (658 of 677 words); the keyboard typed a dictation into a text box. Not tested: a real
  phone, Gemini Nano (needs a supported phone), Gemini cloud cleanup (needs a key).


## Rewrites, talk to edit, prompt mode (Mac, added 2026-12-03)

- Three more Services beside Polish: Make Shorter, Make Friendlier, Make More Professional (`Mode.shorter`, `.friendlier`, `.professional`).
- Talk to edit: Fn + Control. What is said is the instruction (`Mode.edit`), the selection is read with Accessibility (or a ⌘C, clipboard put back), and the result is pasted over it.
- Prompt mode: Fn + Option. The transcript becomes a clear prompt for an AI assistant (`Mode.prompt`).
- All of these use the Polish AI choice. `Hotkey.intent` holds which kind of recording it is.
- The name guard is off for talk to edit and prompt mode (an edit can ask for new names; a prompt's lists look like names).
- `--rewrite claude shorter "text"` shows the AI's raw reply and the checked result.
- Self-test with `--claude` covers all of them. Not yet tested by hand: the real Fn + Control and Fn + Option keys, reading the selection in real apps, and pasting over it.
- Windows and Android don't have these yet.
