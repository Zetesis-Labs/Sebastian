import asyncio
import io
from types import SimpleNamespace

import aiohttp
import pytest
from aiohttp import web

from wake_verify import (
    CLIP_SAMPLE_RATE,
    WINDOW_S,
    _transcribe,
    fetch_wake_clip,
    is_clear_speech,
    matches_wake_word,
    verdict,
    verification_audio,
)


def test_matches_the_name_however_whisper_spells_it() -> None:
    assert matches_wake_word("Okay Nabu")
    assert matches_wake_word("ok nabú, enciende la luz")
    assert matches_wake_word("oki naboo")


def test_a_sentence_without_the_name_is_not_a_match() -> None:
    assert not matches_wake_word("pues no sé qué decirte de todo esto")


# The board fired on a genuine "Okay Nabu" and Whisper answered in Devanagari
# ('प्रस्तुत करते हैं नाभू', 2026-09-22): the name was heard (नाभू = nabhu) but
# matches_wake_word only reads Latin, so calling this clear speech guarantees a
# REJECT. The documented policy is that a transcription error passes.
def test_non_latin_transcript_fails_open() -> None:
    hindi = "प्रस्तुत करते हैं नाभू"
    assert not matches_wake_word(hindi)
    assert not is_clear_speech(hindi), "must fall through to PASS, not REJECT"


def test_a_clear_spanish_sentence_is_still_clear_speech() -> None:
    assert is_clear_speech("de todo esto")
    assert is_clear_speech("enciende la luz del salón")


def test_short_or_empty_transcripts_are_not_clear_speech() -> None:
    assert not is_clear_speech("")
    assert not is_clear_speech("eh")


def clip_against(handler, room: str = "sebastian-room"):
    async def run():
        app = web.Application()
        app.router.add_get("/v1/sessions/{room}/wake-clip", handler)
        runner = web.AppRunner(app)
        await runner.setup()
        site = web.TCPSite(runner, "127.0.0.1", 0)
        await site.start()
        port = site._server.sockets[0].getsockname()[1]  # type: ignore[union-attr]
        try:
            async with aiohttp.ClientSession() as http:
                return await fetch_wake_clip(http, f"http://127.0.0.1:{port}", "s3cret", room)
        finally:
            await runner.cleanup()

    return asyncio.run(run())


def test_fetch_wake_clip_returns_the_clip_of_the_room() -> None:
    async def handler(request: web.Request) -> web.Response:
        assert request.headers["X-Agent-Secret"] == "s3cret"
        assert request.match_info["room"] == "sebastian-room"
        return web.Response(body=b"\x01\x00\x02\x00", content_type="audio/L16")

    assert clip_against(handler) == b"\x01\x00\x02\x00"


# Firmware older than the clip sends none: the server answers 404 and the
# pre-roll stays the evidence. Any other failure must not break the session.
@pytest.mark.parametrize("status", [404, 401, 503])
def test_fetch_wake_clip_without_a_clip_is_none(status: int) -> None:
    async def handler(_: web.Request) -> web.Response:
        return web.json_response({"title": "x"}, status=status)

    assert clip_against(handler) is None


def test_fetch_wake_clip_when_the_server_is_down_is_none() -> None:
    async def run():
        async with aiohttp.ClientSession() as http:
            return await fetch_wake_clip(http, "http://127.0.0.1:9", "s3cret", "room")

    assert asyncio.run(run()) is None


def test_the_clip_is_verified_whole_at_its_own_rate() -> None:
    clip = b"\x01\x00" * 32000
    assert verification_audio(clip, b"\x02\x00" * 80000, 48000) == (clip, CLIP_SAMPLE_RATE, "clip")


def test_without_a_clip_the_pre_roll_tail_is_verified() -> None:
    preroll = b"\x02\x00" * int((WINDOW_S + 2) * 16000)
    pcm, rate, source = verification_audio(None, preroll, 16000)  # type: ignore[misc]
    assert (rate, source) == (16000, "preroll")
    assert pcm == preroll[-int(WINDOW_S * 16000) * 2 :]


def test_without_clip_or_pre_roll_there_is_nothing_to_verify() -> None:
    assert verification_audio(None, b"", 16000) is None


# The clip always carries the word on a genuine fire ("Ok, Naboo." in the field,
# 2026-12-01): there, hearing nothing clear means the word was not said. Field
# 2026-12-01 11:37: a 2-letter transcript passed and the agent answered a phantom.
def test_on_the_clip_an_unclear_transcript_is_a_phantom() -> None:
    assert verdict("", "clip") == ("reject", None)
    assert verdict("Sí.", "clip") == ("reject", None)


def test_on_the_pre_roll_an_unclear_transcript_still_passes() -> None:
    assert verdict("", "preroll") == ("pass", None)
    assert verdict("Sí.", "preroll") == ("pass", None)


def test_the_wake_word_passes_on_both_and_reports_only_that_word() -> None:
    assert verdict("Ok, Naboo. ¿Qué hora es?", "clip") == ("pass", "naboo")
    assert verdict("ok nabú, enciende la luz", "preroll") == ("pass", "nabu")


def test_clear_speech_without_the_name_is_a_phantom_on_both() -> None:
    assert verdict("pues no sé qué decirte de todo esto", "clip") == ("reject", None)
    assert verdict("pues no sé qué decirte de todo esto", "preroll") == ("reject", None)


class _FakeOpenAI:
    def __init__(self, sent: list[dict]) -> None:
        async def create(**kwargs):
            sent.append(kwargs)
            return SimpleNamespace(text="Ok, Nabu.")

        self.audio = SimpleNamespace(transcriptions=SimpleNamespace(create=create))

    async def close(self) -> None:
        pass


# Field 2026-12-04: without the hint, Whisper wrote "Muchas gracias, señora
# presidenta." over a genuine, loud "Okay Nabu" at the end of the clip and the
# session was cut; with it, 4 of 4 tries heard the name and 0 of 40 on the
# saved phantoms did.
def test_the_wake_word_goes_to_whisper_as_a_hint(monkeypatch) -> None:
    sent: list[dict] = []
    monkeypatch.setattr("wake_verify.AsyncOpenAI", lambda: _FakeOpenAI(sent))
    assert asyncio.run(_transcribe(io.BytesIO(b"wav"))) == "Ok, Nabu."
    assert sent[0]["prompt"] == "Okay Nabu"
