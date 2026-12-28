#!/usr/bin/env python3
"""Qwen3-TTS voice worker for the ccctl speech daemon.

The daemon starts this worker for the Qwen3-TTS voice and talks to it over
standard input and output. Once the model is loaded, the worker writes one
line to standard output:

    {"type": "ready", "v": 1, "voices": [...]}

Then it reads one JSON line per job from standard input,

    {"type": "synthesize", "jobId": "...", "text": "...", "voice": "Aiden", "rate_wpm": 175}

and answers each with one line:

    {"jobId": "...", "ok": true, "out_path": "<tmp dir>/<jobId>.wav", "sr": 24000}
    {"jobId": "...", "ok": false, "error": "..."}

The WAV file goes to CCCTL_KOKORO_TMP_DIR, which the daemon sets. The worker
exits when standard input closes. Standard output carries protocol lines only:
the libraries' own output goes to standard error.

The Nix wrapper sets QWEN_TTS_MODEL_DIR to the model's folder in the store and
turns the Hugging Face libraries' network access off. Qwen3-TTS has no
speaking-rate control in mlx-audio, so rate_wpm is accepted and ignored.
"""

import json
import os
import re
import sys
import tempfile
import wave

WORKER_PROTOCOL_VERSION = 1
EXPECTED_SAMPLE_RATE = 24000
DEFAULT_VOICE = "Aiden"
# mlx-audio reads "en" as "detect the language"
LANGUAGE = "english"
JOB_ID_RE = re.compile(r"[A-Za-z0-9_-]{1,128}")

# Protocol lines go to the original standard output. Everything else that
# writes to file descriptor 1, Python or native code, lands on standard error.
_protocol = os.fdopen(os.dup(1), "w", encoding="utf-8")
os.dup2(2, 1)
sys.stdout = sys.stderr


def emit(payload):
    _protocol.write(json.dumps(payload) + "\n")
    _protocol.flush()


def eprint(message):
    print(message, file=sys.stderr, flush=True)


def write_wav(path, np, audio):
    pcm = (np.clip(audio, -1.0, 1.0) * 32767.0).astype("<i2")
    # The file gets the job's name only once it is complete, so a worker
    # stopped mid-write never leaves half a file under that name.
    fd, part = tempfile.mkstemp(dir=os.path.dirname(path), suffix=".part")
    try:
        with os.fdopen(fd, "wb") as raw, wave.open(raw, "wb") as out:
            out.setnchannels(1)
            out.setsampwidth(2)
            out.setframerate(EXPECTED_SAMPLE_RATE)
            out.writeframes(pcm.tobytes())
        os.replace(part, path)
    except BaseException:
        try:
            os.unlink(part)
        except OSError:
            pass
        raise


def synthesize(model, np, request, speakers, tmp_dir):
    job_id = request.get("jobId")
    if not isinstance(job_id, str) or not JOB_ID_RE.fullmatch(job_id):
        raise ValueError("Invalid jobId")

    text = request.get("text")
    if not isinstance(text, str) or not text.strip():
        raise ValueError("Empty text")

    voice = request.get("voice")
    if voice is None:
        voice = DEFAULT_VOICE
    if not isinstance(voice, str) or voice.lower() not in speakers:
        raise ValueError("Unknown voice")

    parts = [
        np.asarray(result.audio, dtype=np.float32)
        for result in model.generate(
            text=text,
            voice=speakers[voice.lower()],
            lang_code=LANGUAGE,
            stream=False,
            verbose=False,
        )
    ]
    audio = np.concatenate(parts) if parts else None
    if audio is None or audio.ndim != 1 or audio.size == 0:
        raise ValueError("No audio generated")

    out_path = os.path.join(tmp_dir, f"{job_id}.wav")
    write_wav(out_path, np, audio)
    return out_path


def main():
    if "--providers" in sys.argv[1:]:
        # `ccctl doctor` runs the worker this way to list its execution
        # providers. This worker has none, and answers without loading the model.
        emit({"providers": []})
        return 0

    tmp_dir = os.environ.get("CCCTL_KOKORO_TMP_DIR")
    if not tmp_dir or not os.path.isdir(tmp_dir):
        eprint("CCCTL_KOKORO_TMP_DIR is not a directory")
        return 1

    model_dir = os.environ.get("QWEN_TTS_MODEL_DIR")
    if not model_dir or not os.path.isfile(os.path.join(model_dir, "config.json")):
        # Checked here so that mlx-audio never reads the value as a Hugging
        # Face repository name to download.
        eprint("QWEN_TTS_MODEL_DIR is not a model folder")
        return 1

    import numpy as np
    import mlx.core as mx
    from mlx_audio.tts.utils import load_model

    model = load_model(model_dir)
    if model.sample_rate != EXPECTED_SAMPLE_RATE:
        eprint(f"Unexpected sample rate: {model.sample_rate}")
        return 1
    speakers = {name.lower(): name for name in model.get_supported_speakers()}
    if DEFAULT_VOICE.lower() not in speakers:
        eprint(f"The model has no voice {DEFAULT_VOICE}")
        return 1

    emit({"type": "ready", "v": WORKER_PROTOCOL_VERSION, "voices": sorted(speakers.values())})

    # A bad record is dropped whole, so a byte that isn't UTF-8 never reaches
    # the voice as a replacement character, and no record can end the worker.
    for raw_line in sys.stdin.buffer:
        try:
            line = raw_line.decode("utf-8").strip()
        except UnicodeDecodeError:
            eprint("Worker received a line that isn't UTF-8")
            continue
        if not line:
            continue
        try:
            request = json.loads(line)
        except (ValueError, RecursionError):
            eprint("Worker received invalid JSON")
            continue
        if not isinstance(request, dict) or request.get("type") != "synthesize":
            eprint("Worker received an unknown request")
            continue

        job_id = request.get("jobId")
        try:
            out_path = synthesize(model, np, request, speakers, tmp_dir)
        except Exception as exc:  # one failed line must not end the worker
            response = {"jobId": job_id if isinstance(job_id, str) else "unknown", "ok": False, "error": str(exc)}
        else:
            response = {"jobId": job_id, "ok": True, "out_path": out_path, "sr": EXPECTED_SAMPLE_RATE}
        # Hand back the buffers MLX keeps for reuse, after a failed line too.
        # Here the exception and the frames it held are gone, so their arrays
        # are back in the cache. Without this the process grew to 24 GB after
        # eight lines.
        mx.clear_cache()
        emit(response)

    return 0


if __name__ == "__main__":
    sys.exit(main())
