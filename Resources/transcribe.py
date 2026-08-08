#!/usr/bin/env python3
"""NoteAlong transcription sidecar.

Reads an audio file and emits timestamped segments as JSON.

Usage:
    transcribe.py <audio_path> <output_json_path> [--model base]

The sidecar speaks JSON to stdout:
    {"status": "ok", "segments": [{"start": 0.0, "end": 2.4, "text": "..."}]}
    {"status": "error", "message": "..."}
"""
import argparse
import json
import sys
import time


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("audio_path")
    parser.add_argument("output_json")
    parser.add_argument("--model", default="base")
    parser.add_argument("--language", default=None)
    args = parser.parse_args()

    try:
        from faster_whisper import WhisperModel
    except ImportError:
        print(json.dumps({
            "status": "error",
            "message": "faster-whisper is not installed. Run: make setup (or Scripts/setup_venv.sh)"
        }))
        return 1

    start = time.time()
    try:
        model = WhisperModel(
            args.model,
            device="cpu",
            compute_type="int8",
            cpu_threads=4,
        )
    except Exception as exc:  # noqa: BLE001
        print(json.dumps({"status": "error", "message": f"model load failed: {exc}"}))
        return 1

    try:
        segments_iter, info = model.transcribe(
            args.audio_path,
            language=args.language,
            vad_filter=True,
            word_timestamps=False,
            beam_size=5,
        )
        segments = list(segments_iter)
    except Exception as exc:  # noqa: BLE001
        print(json.dumps({"status": "error", "message": f"transcription failed: {exc}"}))
        return 1

    payload = {
        "status": "ok",
        "language": info.language if info else None,
        "duration": info.duration if info else None,
        "segments": [
            {
                "start": round(seg.start, 2),
                "end": round(seg.end, 2),
                "text": seg.text.strip(),
            }
            for seg in segments
        ],
        "wall_seconds": round(time.time() - start, 1),
    }

    try:
        with open(args.output_json, "w", encoding="utf-8") as fh:
            json.dump(payload, fh, ensure_ascii=False, indent=2)
        print(json.dumps({"status": "ok", "wall_seconds": payload["wall_seconds"]}))
        return 0
    except OSError as exc:
        print(json.dumps({"status": "error", "message": f"write failed: {exc}"}))
        return 1


if __name__ == "__main__":
    sys.exit(main())
