# Installing Prosperity Voice

Written for AI coding agents (Claude Code, OpenAI Codex, Google Antigravity, Gemini CLI, and others), and readable by people. Follow the steps
for the user's computer in order. The app is built on the user's own computer from this source
code, so there is no download to trust and no "unknown developer" warning.

Rules for agents:
- **You run every command yourself. Never ask the user to open Terminal or PowerShell and paste
  commands.** The user should only have to click (permission prompts, installers, settings).
- **If you can't run shell commands** (for example a chat app that can only see or click on the
  screen), don't hand the user commands to paste. Stop and tell them, in plain words: "I can't
  install this from here. Open **Claude Code** (Code tab in the Claude desktop app), **Codex**
  (in the ChatGPT desktop app), or **Antigravity** (antigravity.google), then paste the same
  message: Install this for me: https://github.com/itsmikehobbs/prosperity-voice". Those can run
  the install for them.
- Run each command and read its output before going to the next step. Stop on an error, explain it
  in plain words, and fix it or tell the user what they must do.
- Some steps need the user to click something (permission prompts, installers). Tell them exactly
  what to click, then wait for them to say it's done.
- Don't change system settings, and don't install anything not listed here, without asking.
- Updating is the same steps: they pull the latest code and rebuild. Settings and history are kept.

## Cleanup AI choices

Speech-to-text always runs on the computer. The cleanup step (removing "um"s, fixing punctuation
and self-corrections) uses one AI the user picks, on their own account:

| Choice | Needs | Check it's logged in |
|---|---|---|
| Claude (latest Sonnet) | Claude Code (`claude`), Claude subscription | `claude -p "say ok"` prints a short answer |
| ChatGPT (latest Codex) | OpenAI Codex CLI (`codex`, 0.162+), ChatGPT plan | `codex login status` says logged in |
| Gemini (Antigravity CLI) | Google Antigravity CLI (`agy`), Google login | `agy models` lists available models |
| Gemini API (free Google key) | Free API key from https://aistudio.google.com/apikey, pasted in Settings | Settings > Test cleanup AI |
| Grok (latest) | xAI's `grok` CLI, logged in with `grok login` | Settings > Test cleanup AI |
| Apple (newer Macs only: Apple Silicon, macOS 27+) | Nothing: free, Apple Intelligence | Settings > Test cleanup AI |
| Off | Nothing: pastes the raw transcript | |

**Agents: before installing, ask the user which one they want.** Say which of these tools are
already installed (check with `claude --version`, `codex --version`, `agy --version`, `grok --version`), and
recommend one they already have and use.
- **If you are running in `@google/gemini-cli` (`gemini`) and `agy` isn't installed:** Prosperity
  Voice's CLI Gemini option uses `agy` (Antigravity CLI), not `gemini`. Recommend **Gemini API**
  (free key from Google AI Studio, ~2 sec — fastest!) or **Apple** (on a newer Mac), or offer to
  install `agy` if they want CLI login instead.
- **If they don't want a paid subscription:** recommend **Apple** on a newer Mac (free) or
  **Gemini API** on Windows / older Macs (free Google AI Studio key, pasted in Settings).
- Pass their answer to the install script (`--cleanup <choice>` on Mac, `-Cleanup <choice>` on
  Windows; choices: `claude`, `chatgpt`, `gemini`, `geminiapi`, `grok`, `apple` (Mac only), `off`).
- If they pick a CLI tool that isn't installed, offer to install it and help them log in, or pick
  another (don't install a tool they didn't ask for):
  - Claude Code (no Node.js needed): Mac `curl -fsSL https://claude.ai/install.sh | bash`, Windows `irm https://claude.ai/install.ps1 | iex`, then `claude auth login`
  - Codex: `npm install -g @openai/codex` then `codex login` (if `npm` isn't installed: Mac `brew install --cask codex` or install Node.js; Windows `winget install --id OpenJS.NodeJS.LTS -e --accept-package-agreements --accept-source-agreements`, refresh PATH, then `npm install -g @openai/codex`)
  - Antigravity CLI (`agy`, no Node.js needed): Mac `curl -fsSL https://antigravity.google/cli/install.sh | sh`, Windows `irm https://antigravity.google/cli/install.ps1 | iex`, then run `agy` once to sign in
  - Grok: install from x.ai, then `grok login`
- On an older Mac (Intel, or macOS before 27) Apple isn't a choice: offer `claude`, `chatgpt`,
  `gemini`, `geminiapi`, `grok`, or `off`.

Without a choice, a new install picks the first of Claude, ChatGPT, Gemini, Grok that is installed;
with none, a newer Mac uses Apple, and Windows / older Macs default to Gemini API (Settings opens
automatically so they can paste a free Google key or switch to Off). Updates keep the current
choice. The user can switch any time in Settings (menu bar or tray icon > Settings), which also
has a **Test cleanup AI** button.

## Mac

Needs: macOS 13.3 or newer, on Apple Silicon or Intel. The install script builds the right version
by itself:
- **Newer Mac** (Apple Silicon and macOS 27 or newer): Apple's speech engine, and Apple's free
  cleanup is available.
- **Older Mac** (Intel, or macOS 13.3 to 26): the Whisper speech engine (the same one the Windows
  app uses). The first install downloads about 215 MB (the engine and its speech model). Apple
  cleanup isn't available, and the words appear after the user lets go, not while they talk, so a
  long dictation takes a little longer.

1. **Check the Mac.** Run `sw_vers -productVersion` (must be 13.3 or higher). If not, stop: this
   Mac can't run Prosperity Voice. Run `uname -m` and tell the user which version they get
   (`arm64` with macOS 27 or higher is the newer Mac; anything else is the older Mac).
2. **Build tools.** Run `xcode-select -p`. If it fails, run `xcode-select --install`, tell the user
   to click **Install** in the window that opens and wait until it finishes (several minutes), then
   run `xcode-select -p` again.
3. **Get the code.**
   - New install: `git clone https://github.com/itsmikehobbs/prosperity-voice.git ~/prosperity-voice`
   - Update: `cd ~/prosperity-voice && git pull`
4. **Build and install.** `cd ~/prosperity-voice && scripts/install.sh --cleanup <choice>`
   (the user's choice from "Cleanup AI choices"; leave `--cleanup` off for an update).
   It checks the Mac, builds the app, runs its self-test, installs it to `/Applications`, and
   starts it. The first build takes a minute or two. It ends with "Done".
5. **Permissions (the user does these once).** Open each settings page for them, one at a time,
   and tell them what to click:
   - When macOS asks, click **Allow** for the Microphone.
   - Run `open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"`
     and tell them to turn on **Prosperity Voice**. It needs this to notice the Fn key and to paste.
   - Run `open "x-apple.systempreferences:com.apple.Keyboard-Settings.extension"` and tell them to
     set **Press Globe (fn) key to** to **Do Nothing**, so macOS doesn't open emoji or its own
     dictation when they hold Fn.
6. **Cleanup AI.** Check the chosen AI works:
   - Run `"/Applications/Prosperity Voice.app/Contents/MacOS/ProsperityVoice" --status` to confirm
     the active cleanup engine and tool/key status (never print or ask for the user's API key in chat).
   - If they chose **Gemini API** (`geminiapi`) and `geminiApiKey=not_set`: Prosperity Voice opens
     Settings automatically. Tell the user to click **Get a free Gemini API key at Google AI Studio**,
     sign in with Google, click **Create API key**, paste it into the box in Settings (they'll see
     **✓ Key saved**), and click **Test cleanup AI**.
   - For any CLI choice (`claude`, `chatgpt`, `gemini`, `grok`, `apple`): you can verify it live with
     `"/Applications/Prosperity Voice.app/Contents/MacOS/ProsperityVoice" --clean <choice> "um this is a test"`.
   - Tell the user which AI cleans up their text and that they can change it any time in Settings.
7. **Better Apple cleanup (only if they chose Apple, newer Macs only).** Run
   `open ~/prosperity-voice/ios/"Prosperity Voice Helper.shortcut"` yourself and tell them to click
   **Add Shortcut**. This lets the app use Apple's stronger Private Cloud model.
8. **Test (the user does this; an agent can't).** Tell the user: click in any text box, hold **Fn**, say a sentence, let go. The
   cleaned-up text appears. A waveform icon in the menu bar has Settings and History.
9. **iPhone (ask first).** Ask the user if they have an iPhone 15 Pro or newer. If yes, run
   `cd ~/prosperity-voice && scripts/iphone-shortcut.sh`. It builds the iPhone shortcut with their
   "Words to spell right" and opens it in Shortcuts. Tell them to click **Add Shortcut** (or
   **Replace**, if asked). It syncs to their iPhone through iCloud. Then, on the iPhone:
   **Settings > Action Button > Shortcut > Prosperity Voice**. On an update, run it again so their
   iPhone gets the new version too (if Shortcuts says **Keep Both**, choose **Replace**).

If Fn does nothing: check Accessibility (step 5). If it's already on, remove Prosperity Voice from
that list with the minus button, add it back from `/Applications`, and quit and reopen the app.
The diagnostic log is `~/Library/Application Support/Prosperity Voice/log.txt` (it never holds
what was said).

Uninstall: quit it (`osascript -e 'tell application id "tv.mikehobbs.prosperityvoice" to quit'`), then
`rm -rf "/Applications/Prosperity Voice.app" ~/Library/Application\ Support/Prosperity\ Voice ~/prosperity-voice`
and `defaults delete tv.mikehobbs.prosperityvoice`. Remove it from Accessibility in System Settings.

## Windows

Needs: 64-bit Windows 10 or 11 and a microphone. Use PowerShell for every command.

Refresh PATH at the start of each PowerShell session and after any `winget install`, so tools
installed earlier are found:
`$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')`

1. **Git.** Run `git --version`. If it's missing:
   `winget install --id Git.Git -e --accept-package-agreements --accept-source-agreements`, then refresh PATH.
2. **Build tools.** Run `dotnet --list-sdks`. If there's no line starting with `9.` (or higher):
   `winget install --id Microsoft.DotNet.SDK.9 -e --accept-package-agreements --accept-source-agreements`,
   then refresh PATH.
3. **Visual C++ runtime** (the speech engine needs it; fresh Windows installs often lack it).
   `winget install --id Microsoft.VCRedist.2015+.x64 -e --accept-package-agreements --accept-source-agreements`
   (if it says it's already installed, that's fine).
4. **Get the code.**
   - New install: `git clone https://github.com/itsmikehobbs/prosperity-voice.git "$HOME\prosperity-voice"`
   - Update: `cd "$HOME\prosperity-voice"; git pull`
5. **Build and install.**
   `cd "$HOME\prosperity-voice"; powershell -ExecutionPolicy Bypass -File windows\install.ps1 -Cleanup <choice>`
   (the user's choice from "Cleanup AI choices"; leave `-Cleanup` off for an update).
   It builds the app (the first build downloads packages and takes a few minutes), downloads the
   speech model (about 150 MB) and runs its self-test, including a speech test. It installs the app
   to `%LOCALAPPDATA%\Programs\Prosperity Voice`, adds a Start menu shortcut, and starts it. It
   starts by itself at login from then on. It ends with "Done". If it stops with an error, the
   message says what to install or fix; do that and run it again.
6. **Cleanup AI.** Run `& "$env:LOCALAPPDATA\Programs\Prosperity Voice\ProsperityVoice.exe" --status`
   to confirm the active engine and tool/key status (never read `gemini-key.txt` or ask the user to
   paste their API key in chat).
   - If they chose **Gemini API** (`geminiapi`) and `geminiApiKey=not_set`: Prosperity Voice opens
     Settings automatically. Tell the user to click **Get a free Gemini API key at Google AI Studio**,
     sign in with Google, click **Create API key**, paste it into the box in Settings (they'll see
     **✓ Key saved**), and click **Test cleanup AI**.
   - Otherwise confirm their chosen CLI is logged in (see "Cleanup AI choices") and tell them they
     can change it any time in Settings.
7. **Check it's running.** `Get-Process ProsperityVoice` should list it. The last `launch` line in
   `$env:APPDATA\Prosperity Voice\log.txt` should say `hotkey=True mic=True`. If it says `mic=False`, Windows
   sees no microphone: tell the user to plug one in or check Settings > Privacy > Microphone.
   For a deeper check, `& "$env:LOCALAPPDATA\Programs\Prosperity Voice\ProsperityVoice.exe" --selftest --claude`
   tests speech and Claude cleanup (use `--chatgpt`, `--gemini`, `--geminiapi`, or `--grok` for those) (quit the app from the tray first, then start it again after).
8. **Test (the user does this; an agent can't).** Tell the user: click in any text box, hold
   **Right Ctrl**, say a sentence, let go. If Windows asks to let Prosperity Voice use the
   microphone, click **Allow**. The tray icon (bottom right, maybe under the ^ arrow) has Settings
   and History.

Uninstall: quit it (`Stop-Process -Name ProsperityVoice`), then delete
`%LOCALAPPDATA%\Programs\Prosperity Voice`, `%APPDATA%\Prosperity Voice`, `%LOCALAPPDATA%\Prosperity Voice`,
the Start menu shortcut (`Prosperity Voice.lnk` in `[Environment]::GetFolderPath('Programs')`), and the
`Prosperity Voice` value under `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` if it exists.

## iPhone and Android

Nothing to build: phones install from a link. If the user wants it on a phone, send them to the
steps in SETUP.md (https://github.com/itsmikehobbs/prosperity-voice/blob/main/SETUP.md#iphone or
#android). The Android app's source is in `android/` (see docs/notes.md to build it).

## When you're done

Tell the user, in plain words: it's installed, which key to hold, where the icon is, which AI
cleans up their text, and anything they still need to click.
