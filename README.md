# NoteAlong

Watch any video on your Mac, get notes automatically. NoteAlong sits in your menu bar, listens to whatever is playing (YouTube, a course portal, a webinar — anything), transcribes it locally, and writes timestamped notes to your vault.

Built for people who learn by watching but never want to write notes by hand.

![macOS](https://img.shields.io/badge/macOS-13.0+-black) ![GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue)

## How it works

1. Press **⌘⇧R** (or click **Start Listening**) — NoteAlong captures system audio with ScreenCaptureKit.
2. Press **⌘⇧R** again to stop — audio is transcribed locally with Whisper (faster-whisper), producing a timestamped transcript.
3. A markdown note lands in your vault with the full transcript.
4. If an LLM endpoint is configured, NoteAlong summarizes it into **Key Points**, a **Glossary**, and **Code Snippets** — each tagged with timestamps so you can jump back.

**Resilient by design:** notes are always saved with the full transcript first. If the LLM is unreachable or not configured, you still have your notes — hit **Summarize** on the session any time to generate key points later.

## Features

- **Listen to any video** — system audio capture, no drivers, no per-site hacks
- **Local transcription** — Whisper runs on your Mac; audio never leaves your device
- **Timestamped notes** — every line linked to the moment it was said
- **AI key points + glossary** — via any OpenAI-compatible endpoint (DeepSeek, Groq, OpenAI, Ollama, Hermes Agent, …)
- **API keys in the Keychain** — never stored in plaintext
- **Obsidian-ready** — plain markdown notes in any folder you choose
- **Privacy first** — recordings and transcripts stay in `~/Library/Application Support/NoteAlong/`; nothing is uploaded except the transcript you send to your chosen LLM endpoint

## Install

### Option 1: Build and install with make

```bash
git clone https://github.com/JigarDPrajapati/notealong.git
cd notealong
make setup          # installs the local transcription engine (one-time)
make install        # builds and copies to /Applications
```

### Option 2: Build from source

```bash
./build.sh release
open build/NoteAlong.app
```

Requires macOS 13+ and the Xcode Command Line Tools (`xcode-select --install`).

### Uninstall

```bash
make uninstall
# or delete NoteAlong.app from /Applications
```

## First-run setup

1. Launch NoteAlong — it appears as a waveform icon in the menu bar.
2. **Grant Screen Recording** (Settings → Privacy & Security → Screen Recording). This is required to capture system audio. Note: rebuilding the app changes its code signature, so re-grant after reinstalling.
3. **Install the transcription engine** — `make setup`, or Settings → Transcription → *Install Transcription Engine* (downloads faster-whisper once).
4. **Configure your LLM** (optional, for key points) in Settings:
   - **Base URL** — e.g. `https://api.deepseek.com` or `https://api.groq.com/openai/v1`
   - **API Key** — stored in the macOS Keychain
   - **Model** — e.g. `deepseek-v4-flash` or `llama-3.3-70b-versatile`

## Usage

1. Play any video on your Mac.
2. Press **⌘⇧R** to start listening.
3. Press **⌘⇧R** to stop — transcription runs, then the note appears in your vault.
4. Click **Summarize** on any transcript-only note to add key points later.

Notes are written to `~/Documents/NoteAlong Notes/` by default; point the vault at an Obsidian folder in Settings if you use one.

## Data & privacy

- Recordings and transcripts: `~/Library/Application Support/NoteAlong/Recordings/`
- Sessions list: `~/Library/Application Support/NoteAlong/sessions.json`
- API keys: macOS Keychain only
- The only data that leaves your Mac is the transcript you send to your configured LLM endpoint (local endpoints like Ollama keep everything on-device).

## Building

```bash
./build.sh release     # builds build/NoteAlong.app
make setup             # sets up the Python venv for transcription
make run               # build and launch
```

## License

[GPL-3.0](LICENSE) © 2026 Jigar D. Prajapati
