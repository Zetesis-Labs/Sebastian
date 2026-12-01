"""Two-stage wake word verification, server side (ROADMAP §7 #1).

The board threshold is a single knob pulled in opposite directions: raise it
and genuine wakes get missed, lower it and the TV opens sessions. The split:
the BOARD keeps recall (threshold in wakeword.zig), and THIS module supplies
precision — every board fire is re-verified against the pre-roll audio with
real compute, and a fire that was not "Okay Nabu" is aborted silently through
the same device-initiated close primitive the endpointing uses.

FAIL-OPEN on the pre-roll: there a session is killed only when the ASR heard
*clear speech that clearly is not the wake word*; empty, short or ambiguous
transcripts pass, since the word may lie outside the window, and the ASR prompt
biases toward hearing "Okay Nabu". On the wake clip the word is always there
on a genuine fire, so anything that does not carry it is a phantom, and the
ASR gets no hint toward the name (field 2026-12-01: with the hint and the
short-transcript pass, 2 of 3 phantoms got through). Any transcription error
passes, on either.

The evidence is the wake clip: the audio that ended at the fire, which the
board sends with its session request and the server keeps for this room. The
pre-roll is no substitute: capped at 2.5 s and ending at the handoff, it keeps
only ~0.6 s from before the fire (median connect 1.9 s, field 2026-11) and cuts
the wake word, so a genuine fire looks like a phantom. Firmware that sends no
clip falls back to the pre-roll tail.

Every rejected fire saves its audio clip: that is the §7 hard-negative dataset
for retraining microWakeWord, building itself during normal use.
"""

import asyncio
import difflib
import io
import logging
import os
import time
import unicodedata
import wave
from datetime import datetime

import aiohttp
from livekit.agents import AgentSession, JobContext
from openai import AsyncOpenAI

import telemetry
from endpointing import close_device_session
from meeting_mode import AGENT_SECRET, API_URL
from tasks import spawn as _spawn

log = logging.getLogger("sebastian.agent.wake_verify")

m_verify = telemetry.counter(
    "sebastian_agent_wake_verify_total",
    "Board wake fires by server-side verification verdict",
)

ENABLED = os.getenv("SEBASTIAN_WAKE_VERIFY", "1") != "0"
# What a REJECT does. kill: interrupt + device-initiated close (~3s back to
# idle — the phantom antidote). shadow: verdict + clip + metric only, no
# action — for measuring precision without risking real sessions. off: skip
# verification entirely. Runtime-degradable via env, no code change.
ACTION = os.getenv("SEBASTIAN_WAKE_VERIFY_ACTION", "kill")
# Tail of the pre-roll to transcribe. The board fires ON the wake word but the
# pre-roll keeps filling through token fetch + connect (~2s), so the fire sits
# ~2s BEFORE the tail end — 5s covers wake + lead-in (field: 3.5s left whisper
# only the post-fire fragment and a phantom slipped through as "unclear").
# 8s, not 5: a slow connect pushes the fire further from the tail end and the
# wake word falls OUT of the window — field 2026-07-13: a legitimate session
# transcribed with no trace of the wake word and was falsely REJECTed.
WINDOW_S = float(os.getenv("SEBASTIAN_WAKE_VERIFY_WINDOW_S", "8.0"))
ASR_MODEL = os.getenv("SEBASTIAN_WAKE_VERIFY_MODEL", "whisper-1")
ASR_LANGUAGE = os.getenv("SEBASTIAN_WAKE_VERIFY_LANGUAGE", "es")
ASR_TIMEOUT_S = 5.0
CLIP_SAMPLE_RATE = 16000  # the server's contract for wake clips
CLIP_TIMEOUT_S = 3.0
PREROLL_WAIT_S = 6.0  # no pre-roll by then = greeting path, nothing to verify
# Reject only when the transcript carries at least this much alphabetic
# content — the "clear speech" bar of the fail-open policy. 10, not 12: the
# field phantom "de todo esto" (10 chars) is clear speech and must not pass.
MIN_SPEECH_CHARS = 10
# Relative default suits dev (repo cwd, writable); prod mounts an emptyDir and
# points this at it via the chart (the rootfs is read-only there).
PHANTOM_DIR = os.getenv("SEBASTIAN_PHANTOM_DIR", "phantoms")
# Keep the newest N clips — the hard-negative dataset is valuable but bounded
# (prod backs it with a size-limited emptyDir; never grow without limit).
PHANTOM_KEEP = int(os.getenv("SEBASTIAN_PHANTOM_KEEP", "200"))


def _normalize(text: str) -> str:
    decomposed = unicodedata.normalize("NFD", text.lower())
    return "".join(c for c in decomposed if not unicodedata.combining(c))


def wake_word_token(transcript: str) -> str | None:
    """The word of the transcript that plausibly is "Nabu" (generous), or None.

    Whisper transcribes an English brand phrase spoken with a Spanish accent
    unpredictably ("ok/okay/oki", "nabu/naboo/navu/nabú"), so match the
    distinctive "nabu" token loosely. Anchored on the second word since
    "ok/okay" alone is too common in ordinary speech to be a reliable signal.
    """
    words = [w.strip(".,;:!?¡¿\"'") for w in _normalize(transcript).split()]
    for w in words:
        if "nabu" in w or "naboo" in w:
            return w
    for w in words:
        if len(w) >= 3 and difflib.SequenceMatcher(None, w, "nabu").ratio() >= 0.72:
            return w
    return None


def matches_wake_word(transcript: str) -> bool:
    return wake_word_token(transcript) is not None


def is_clear_speech(transcript: str) -> bool:
    """Enough Latin letters to judge. Non-Latin output is a transcription
    anomaly, not clear speech: matches_wake_word() looks for "nabu" in Latin
    script, so a Devanagari or Cyrillic transcript could only ever REJECT.
    Counting only Latin here keeps those on the fail-open path — a real
    "Okay Nabu" came back as 'प्रस्तुत करते हैं नाभू' on 2026-09-22 and killed
    the session."""
    return sum("a" <= c <= "z" for c in _normalize(transcript)) >= MIN_SPEECH_CHARS


async def fetch_wake_clip(
    http: aiohttp.ClientSession, api_url: str, agent_secret: str, room: str
) -> bytes | None:
    """The wake clip the server kept for this room. None when the unit sent
    none (older firmware: 404) or the server cannot say — the pre-roll then
    stays the evidence, so no failure here reaches the session."""
    url = f"{api_url.rstrip('/')}/v1/sessions/{room}/wake-clip"
    try:
        async with http.get(
            url,
            headers={"X-Agent-Secret": agent_secret},
            timeout=aiohttp.ClientTimeout(total=CLIP_TIMEOUT_S),
        ) as res:
            if res.status == 404:
                return None
            if res.status != 200:
                log.warning("[wake-verify] GET wake clip → %d, verifying on the pre-roll", res.status)
                return None
            return await res.read() or None
    except (aiohttp.ClientError, TimeoutError) as e:
        log.warning("[wake-verify] GET wake clip failed, verifying on the pre-roll: %r", e)
        return None


def verification_audio(
    clip: bytes | None, preroll_pcm: bytes, preroll_rate: int
) -> tuple[bytes, int, str] | None:
    """What to transcribe: the whole wake clip, or else the pre-roll tail."""
    if clip:
        return clip, CLIP_SAMPLE_RATE, "clip"
    if preroll_pcm:
        return preroll_pcm[-int(WINDOW_S * preroll_rate) * 2 :], preroll_rate, "preroll"
    return None


def _wav(pcm: bytes, sample_rate: int) -> io.BytesIO:
    buf = io.BytesIO()
    with wave.open(buf, "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(sample_rate)
        wav.writeframes(pcm)
    buf.seek(0)
    buf.name = "wake.wav"  # the SDK infers the format from the name
    return buf


def _save_phantom_clip(buf: io.BytesIO, room_name: str) -> None:
    os.makedirs(PHANTOM_DIR, exist_ok=True)
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    path = os.path.join(PHANTOM_DIR, f"{stamp}_{room_name}.wav")
    with open(path, "wb") as f:
        f.write(buf.getbuffer())
    log.info("[wake-verify] hard negative saved: %s", path)
    # Prune oldest beyond the cap (names sort chronologically by stamp).
    clips = sorted(
        os.path.join(PHANTOM_DIR, n)
        for n in os.listdir(PHANTOM_DIR)
        if n.endswith(".wav")
    )
    for old in clips[:-PHANTOM_KEEP]:
        os.remove(old)


def verdict(transcript: str, source: str) -> tuple[str, str | None]:
    """pass or reject, and the word heard as the name (the only part logged)."""
    token = wake_word_token(transcript)
    if token is not None:
        return "pass", token
    if source != "clip" and not is_clear_speech(transcript):
        return "pass", None
    return "reject", None


def asr_prompt(source: str) -> str | None:
    return None if source == "clip" else "Okay Nabu"


async def _transcribe(buf: io.BytesIO, prompt: str | None) -> str:
    client = AsyncOpenAI()
    try:
        result = await asyncio.wait_for(
            client.audio.transcriptions.create(
                model=ASR_MODEL,
                file=buf,
                # Pinned, not auto-detected: "Okay Nabu" in a Spanish sentence
                # made Whisper pick Hindi and answer in Devanagari (2026-09-22).
                language=ASR_LANGUAGE,
                **({"prompt": prompt} if prompt else {}),
            ),
            timeout=ASR_TIMEOUT_S,
        )
        return result.text or ""
    finally:
        await client.close()


def setup_wake_verify(ctx: JobContext, session: AgentSession, mic_input) -> None:
    """Re-verify the board's wake fire on its clip (or the pre-roll); silent-abort phantoms.

    Runs in parallel with the model already processing the audio: a genuine
    wake pays zero latency. A phantom might get a syllable out before the
    verdict lands (~1-2s); interrupt() cuts it and the close tears down.
    """
    if not ENABLED or ACTION == "off":
        return

    async def _verify() -> None:
        # The pre-roll first, even with a clip: it means the board is in the
        # room, so the kill below reaches it, and by then the server has long
        # stored the clip (it does so right after creating the room).
        try:
            await asyncio.wait_for(mic_input.preroll_ready.wait(), PREROLL_WAIT_S)
        except asyncio.TimeoutError:
            m_verify.add(1, {"verdict": "skipped", "source": "none"})  # greeting path (no wake fire)
            return
        clip = None
        if AGENT_SECRET:
            async with aiohttp.ClientSession() as http:
                clip = await fetch_wake_clip(http, API_URL, AGENT_SECRET, ctx.room.name)
        audio = verification_audio(
            clip,
            getattr(mic_input, "preroll_pcm", b""),
            getattr(mic_input, "preroll_sample_rate", 16000),
        )
        if audio is None:
            m_verify.add(1, {"verdict": "skipped", "source": "none"})
            return
        pcm, rate, source = audio

        buf = _wav(pcm, rate)
        t0 = time.monotonic()
        try:
            transcript = await _transcribe(buf, asr_prompt(source))
        except Exception as e:
            m_verify.add(1, {"verdict": "error", "source": source})
            log.warning("[wake-verify] ASR failed (fail-open, session continues): %r", e)
            return
        elapsed = time.monotonic() - t0

        decision, token = verdict(transcript, source)
        if decision == "pass":
            m_verify.add(1, {"verdict": "pass", "source": source})
            # Only the word taken for the name reaches Loki; the rest of the
            # living-room speech stays at DEBUG.
            log.info(
                "[wake-verify] pass on the %s in %.1fs, name heard as %r (%d chars)",
                source,
                elapsed,
                token,
                len(transcript),
            )
            log.debug("[wake-verify] pass transcript: %r", transcript[:120])
            return

        m_verify.add(1, {"verdict": "reject", "source": source})
        log.info(
            "[wake-verify] REJECT on the %s in %.1fs — no wake word (%d chars)",
            source,
            elapsed,
            len(transcript),
        )
        log.debug("[wake-verify] reject transcript: %r", transcript[:120])
        # Act FIRST (the phantom dies here, ~3s after the false fire), save
        # after — and guarded, so persisting the clip can never break the kill
        # (field 2026-07-13: a read-only fs killed this task between the log
        # and the close, leaving phantoms streaming to the model for 12s).
        if ACTION == "kill":
            try:
                session.interrupt()  # cut any reply already in flight
            except Exception:
                pass
            await close_device_session(ctx, reason="phantom")
        try:
            _save_phantom_clip(buf, ctx.room.name)
        except OSError as e:
            log.warning("[wake-verify] phantom clip not saved: %r", e)

    _spawn(_verify())
