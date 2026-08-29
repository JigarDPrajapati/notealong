#!/bin/zsh
# Creates a dedicated Python venv for the transcription engine and
# installs faster-whisper inside it. The app never touches the system Python.
set -euo pipefail

APP_NAME="NoteAlong"
SUPPORT_DIR="$HOME/Library/Application Support/$APP_NAME"
VENV_DIR="$SUPPORT_DIR/venv"
PYTHON_BIN="$VENV_DIR/bin/python"

echo "==> Preparing venv at $VENV_DIR"
mkdir -p "$SUPPORT_DIR"

if [ ! -x "$PYTHON_BIN" ]; then
    echo "==> Creating venv…"
    /usr/bin/python3 -m venv "$VENV_DIR"
fi

echo "==> Installing faster-whisper (first run downloads the model on demand)…"
"$PYTHON_BIN" -m pip install --quiet --upgrade pip
"$PYTHON_BIN" -m pip install --quiet faster-whisper

echo "==> Done. Transcription engine ready."
