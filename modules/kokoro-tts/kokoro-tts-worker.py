#!/usr/bin/env python3
"""Kokoro voice worker for the ccctl speech daemon.

This worker uses the same standard input and output protocol as the Qwen3-TTS
worker in qwen-tts-worker.py. Once the model is loaded, the worker writes one
line to standard output:

    {"type": "ready", "v": 1, "voices": [...]}

Then it reads one JSON line per job from standard input,

    {"type": "synthesize", "jobId": "...", "text": "...", "voice": "af_heart", "rate_wpm": 175}

and answers each with one line:

    {"jobId": "...", "ok": true, "out_path": "<tmp dir>/<jobId>.wav", "sr": 24000}
    {"jobId": "...", "ok": false, "error": "..."}

The WAV file goes to CCCTL_KOKORO_TMP_DIR, which the daemon sets. The worker
exits when standard input closes. Standard output carries protocol lines only.

The model runs in audio.cpp, a C++ library that this worker calls through its
C interface. The Nix wrapper sets AUDIOCPP_LIBRARY to the library,
KOKORO_TTS_MODEL to the model file, and AUDIOCPP_ESPEAK_DATA, which the library
reads itself, to the eSpeak data it turns text into phonemes with.
"""

import ctypes
import json
import os
import re
import sys
import tempfile
import wave
from array import array

WORKER_PROTOCOL_VERSION = 1
EXPECTED_SAMPLE_RATE = 24000
DEFAULT_VOICE = "af_heart"
# The daemon's default rate, spoken at the model's normal speed
NORMAL_WPM = 175
JOB_ID_RE = re.compile(r"[A-Za-z0-9_-]{1,128}")

# The model's American (a) and British (b) voices. No library call lists them.
# The model has 26 more, for other languages. The library takes the language
# from the voice, so those would read English text by another language's rules.
VOICES = """
    af_alloy af_aoede af_bella af_heart af_jessica af_kore af_nicole af_nova
    af_river af_sarah af_sky
    am_adam am_echo am_eric am_fenrir am_liam am_michael am_onyx am_puck am_santa
    bf_alice bf_emma bf_isabella bf_lily
    bm_daniel bm_fable bm_george bm_lewis
""".split()

# From audiocpp.h
LOG_LEVEL_WARN = 3
LOG_LEVEL_ERROR = 4
LogCallback = ctypes.CFUNCTYPE(None, ctypes.c_int, ctypes.c_char_p, ctypes.c_void_p)


class BackendConfig(ctypes.Structure):
    _fields_ = [("backend", ctypes.c_char_p), ("device", ctypes.c_int), ("threads", ctypes.c_int)]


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


@LogCallback
def log_library(level, text, _user_data):
    # The library logs dozens of routine lines while it starts, and the daemon
    # records every line on standard error as a warning.
    if level in (LOG_LEVEL_WARN, LOG_LEVEL_ERROR):
        eprint((text or b"").decode("utf-8", "replace").rstrip())


def open_library(path):
    """Loads audio.cpp and declares the functions this worker calls.

    A declared status function raises when the library reports a failure.
    """
    lib = ctypes.CDLL(path)
    handle = ctypes.c_void_p
    string = ctypes.c_char_p
    out = ctypes.POINTER

    def raise_on_failure(status, function, _arguments):
        if status != 0:
            detail = lib.audiocpp_last_error().decode("utf-8", "replace")
            raise RuntimeError(detail or f"{function.__name__} failed with status {status}")

    returning = {
        "audiocpp_last_error": (string, []),
        "audiocpp_log_set": (None, [LogCallback, handle]),
        "audiocpp_registry_free": (None, [handle]),
        "audiocpp_model_free": (None, [handle]),
        "audiocpp_session_free": (None, [handle]),
        "audiocpp_request_create": (handle, []),
        "audiocpp_request_free": (None, [handle]),
        "audiocpp_result_free": (None, [handle]),
    }
    status = {
        "audiocpp_registry_create": [string, out(handle)],
        "audiocpp_model_load": [handle, string, handle, handle, out(handle)],
        "audiocpp_session_create": [handle, string, string, out(BackendConfig), handle, out(handle)],
        "audiocpp_session_run": [handle, handle, out(handle)],
        "audiocpp_request_set_text": [handle, string, string],
        "audiocpp_request_set_voice_id": [handle, string],
        "audiocpp_request_set_speaking_rate": [handle, ctypes.c_float],
        "audiocpp_result_audio": [
            handle,
            out(out(ctypes.c_float)),
            out(ctypes.c_size_t),
            out(ctypes.c_int),
            out(ctypes.c_int),
        ],
    }
    for name, (restype, argtypes) in returning.items():
        function = getattr(lib, name)
        function.restype = restype
        function.argtypes = argtypes
    for name, argtypes in status.items():
        function = getattr(lib, name)
        function.restype = ctypes.c_int
        function.argtypes = argtypes
        function.errcheck = raise_on_failure
    return lib


def generate(lib, session, text, voice, speed):
    """Speaks the text and returns its samples as 16-bit integers."""
    request = ctypes.c_void_p(lib.audiocpp_request_create())
    result = ctypes.c_void_p()
    try:
        lib.audiocpp_request_set_text(request, text.encode("utf-8"), None)
        lib.audiocpp_request_set_voice_id(request, voice.encode("utf-8"))
        lib.audiocpp_request_set_speaking_rate(request, speed)
        lib.audiocpp_session_run(session, request, ctypes.byref(result))

        samples = ctypes.POINTER(ctypes.c_float)()
        frames = ctypes.c_size_t()
        rate = ctypes.c_int()
        channels = ctypes.c_int()
        lib.audiocpp_result_audio(
            result,
            ctypes.byref(samples),
            ctypes.byref(frames),
            ctypes.byref(rate),
            ctypes.byref(channels),
        )
        if frames.value == 0:
            raise ValueError("No audio generated")
        if rate.value != EXPECTED_SAMPLE_RATE or channels.value != 1:
            raise ValueError(f"Unexpected audio format: {rate.value} Hz, {channels.value} channels")
        return array("h", (int(max(-1.0, min(1.0, s)) * 32767.0) for s in samples[: frames.value]))
    finally:
        lib.audiocpp_result_free(result)
        lib.audiocpp_request_free(request)


def write_wav(path, pcm):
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


def synthesize(lib, session, request, tmp_dir):
    if request.get("type") != "synthesize":
        raise ValueError("Unknown request type")

    job_id = request.get("jobId")
    if not isinstance(job_id, str) or not JOB_ID_RE.fullmatch(job_id):
        raise ValueError("Invalid jobId")

    text = request.get("text")
    if not isinstance(text, str) or not text.strip():
        raise ValueError("Empty text")
    if "\0" in text:
        # The library would read the text only up to this character
        raise ValueError("Text contains a NUL character")

    voice = request.get("voice")
    if voice is None:
        voice = DEFAULT_VOICE
    if not isinstance(voice, str):
        raise ValueError("Unknown voice")
    voice = voice.lower()
    if voice not in VOICES:
        raise ValueError("Unknown voice")

    rate_wpm = request.get("rate_wpm")
    if rate_wpm is None:
        rate_wpm = NORMAL_WPM
    if isinstance(rate_wpm, bool) or not isinstance(rate_wpm, (int, float)):
        raise ValueError("Invalid rate_wpm")

    pcm = generate(lib, session, text, voice, rate_wpm / NORMAL_WPM)
    out_path = os.path.join(tmp_dir, f"{job_id}.wav")
    write_wav(out_path, pcm)
    return out_path


def serve(lib, session, tmp_dir):
    # A record that doesn't parse as a JSON object names no job to answer, so it
    # is dropped. Every other record gets one answer, and none ends the worker.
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
        if not isinstance(request, dict):
            eprint("Worker received JSON that isn't an object")
            continue

        job_id = request.get("jobId")
        try:
            out_path = synthesize(lib, session, request, tmp_dir)
        except Exception as exc:  # one failed line must not end the worker
            emit({"jobId": job_id if isinstance(job_id, str) else "unknown", "ok": False, "error": str(exc)})
        else:
            emit({"jobId": job_id, "ok": True, "out_path": out_path, "sr": EXPECTED_SAMPLE_RATE})


def main():
    tmp_dir = os.environ.get("CCCTL_KOKORO_TMP_DIR")
    if not tmp_dir or not os.path.isdir(tmp_dir):
        eprint("CCCTL_KOKORO_TMP_DIR is not a directory")
        return 1

    lib = open_library(os.environ["AUDIOCPP_LIBRARY"])
    lib.audiocpp_log_set(log_library, None)

    registry = ctypes.c_void_p()
    model = ctypes.c_void_p()
    session = ctypes.c_void_p()
    try:
        lib.audiocpp_registry_create(None, ctypes.byref(registry))
        lib.audiocpp_model_load(
            registry, os.fsencode(os.environ["KOKORO_TTS_MODEL"]), None, None, ctypes.byref(model)
        )
        backend = BackendConfig(backend=b"metal", device=0, threads=8)
        lib.audiocpp_session_create(
            model, b"tts", b"offline", ctypes.byref(backend), None, ctypes.byref(session)
        )
        emit({"type": "ready", "v": WORKER_PROTOCOL_VERSION, "voices": VOICES})
        serve(lib, session, tmp_dir)
    finally:
        # The library's Metal code aborts the process at exit while any of
        # these is still loaded. Freeing one that was never created is allowed.
        lib.audiocpp_session_free(session)
        lib.audiocpp_model_free(model)
        lib.audiocpp_registry_free(registry)
    return 0


if __name__ == "__main__":
    sys.exit(main())
