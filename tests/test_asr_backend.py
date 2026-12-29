#!/usr/bin/env python3
"""Unit tests for asr-catalog.json, asr-transcribe, and manage-asr-servers."""

from __future__ import annotations

import importlib.machinery
import importlib.util
import io
import json
import os
import re
import socket
import ssl
import subprocess
import tempfile
import time
import unittest
import urllib.error
import wave
from pathlib import Path
from typing import Any
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
CATALOG_PATH = ROOT / "asr-catalog.json"
ASR_TRANSCRIBE_PATH = ROOT / "asr-transcribe"
MANAGE_SERVERS_PATH = ROOT / "manage-asr-servers"
MANAGE_LLAMA_PATH = ROOT / "manage-llama-servers"


def load_script_module(name: str, path: Path) -> Any:
    loader = importlib.machinery.SourceFileLoader(name, str(path))
    spec = importlib.util.spec_from_loader(name, loader)
    assert spec is not None
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    return mod


asr_mod = load_script_module("asr_transcribe_mod", ASR_TRANSCRIBE_PATH)
mgr_mod = load_script_module("manage_asr_servers_mod", MANAGE_SERVERS_PATH)


def make_wav(path: Path, duration_s: float = 0.2, rate: int = 16000) -> None:
    n_frames = int(duration_s * rate)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(b"\x00\x00" * n_frames)


class FakeHTTPResponse:
    def __init__(self, payload: dict[str, Any] | str, status: int = 200, headers: dict[str, str] | None = None) -> None:
        if isinstance(payload, dict):
            self._data = json.dumps(payload).encode("utf-8")
        else:
            self._data = payload.encode("utf-8")
        self.status = status
        self.headers = headers or {}

    def read(self) -> bytes:
        return self._data

    def __enter__(self) -> FakeHTTPResponse:
        return self

    def __exit__(self, *args: Any) -> bool:
        return False


class TestCatalogSchema(unittest.TestCase):
    def setUp(self) -> None:
        self.catalog = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))

    def test_languages_count_and_fields(self) -> None:
        langs = self.catalog["languages"]
        self.assertEqual(len(langs), 16)
        ids = {l["id"] for l in langs}
        model_ids = {m["id"] for m in self.catalog["models"]}
        self.assertEqual(len(ids), 16)
        for lang in langs:
            for key in ("id", "title", "isoCode", "qwenName", "appleLocale", "defaultModelId", "pinnedByDefault", "legacyAliases"):
                self.assertIn(key, lang)
            self.assertIn(lang["defaultModelId"], model_ids)

    def test_qwen_yue_en_alias(self) -> None:
        resolved = asr_mod.normalize_locale(self.catalog, "qwen_yue_en")
        self.assertEqual(resolved["id"], "yue_HK")
        self.assertEqual(resolved["qwenName"], "Cantonese")
        self.assertEqual(resolved["defaultModelId"], "qwen3-asr-1.7b-yue-hk")

    def test_custom_models_merged_in_asr_transcribe_and_server_manager(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            base_catalog = tmp_path / "asr-catalog.json"
            custom_catalog = tmp_path / "custom-asr-models.json"
            base_catalog.write_text(CATALOG_PATH.read_text(encoding="utf-8"), encoding="utf-8")
            custom_model = {
                "id": "hf-test-owner-custom-asr",
                "name": "Custom HF ASR",
                "shortName": "Custom HF",
                "kind": "local",
                "runtime": "llama_audio_transcriptions",
                "provider": None,
                "apiModel": None,
                "serverKey": "hf-test-owner-custom-asr",
                "port": 8190,
                "modelDir": "hf-test-owner-custom-asr",
                "promptStyle": None,
                "chunkSeconds": 30,
                "files": [
                    {
                        "filename": "custom-q8_0.gguf",
                        "role": "model",
                        "url": "https://huggingface.co/test-owner/custom-asr/resolve/main/custom-q8_0.gguf",
                        "sizeBytes": 123456,
                        "sha256": None,
                    }
                ],
                "supportedLanguages": ["*"],
                "fastLiveEligible": True,
                "diskSizeBytes": 123456,
                "downloadable": True,
                "summary": "Custom Hugging Face test model.",
            }
            custom_catalog.write_text(json.dumps({"version": 1, "models": [custom_model]}), encoding="utf-8")

            loaded = asr_mod.load_catalog(base_catalog)
            found = asr_mod.find_model(loaded, "hf-test-owner-custom-asr")
            self.assertEqual(found["port"], 8190)

            servers = mgr_mod.build_servers(catalog_path=base_catalog, models_dir=tmp_path / "models")
            self.assertIn("hf-test-owner-custom-asr", servers)
            self.assertEqual(servers["hf-test-owner-custom-asr"]["port"], 8190)
            self.assertEqual(mgr_mod.resolve_server_key("hf-test-owner-custom-asr", servers), "hf-test-owner-custom-asr")

    def test_custom_models_loaded_from_project_root_when_catalog_is_in_app_bundle(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            fake_resources = tmp_path / "Lecture Notes.app" / "Contents" / "Resources"
            fake_resources.mkdir(parents=True)
            fake_catalog = fake_resources / "asr-catalog.json"
            fake_catalog.write_text(CATALOG_PATH.read_text(encoding="utf-8"), encoding="utf-8")

            support_root = tmp_path / "support"
            (support_root / "models").mkdir(parents=True)
            custom_model = {
                "id": "hf-installed-app-custom-asr",
                "name": "Installed App Custom HF ASR",
                "shortName": "Installed Custom",
                "kind": "local",
                "runtime": "llama_audio_transcriptions",
                "provider": None,
                "apiModel": None,
                "serverKey": "hf-installed-app-custom-asr",
                "port": 8191,
                "modelDir": "hf-installed-app-custom-asr",
                "promptStyle": None,
                "chunkSeconds": 30,
                "files": [
                    {
                        "filename": "custom-q8_0.gguf",
                        "role": "model",
                        "url": "https://huggingface.co/test-owner/custom-asr/resolve/main/custom-q8_0.gguf",
                        "sizeBytes": 123456,
                        "sha256": None,
                    }
                ],
                "supportedLanguages": ["*"],
                "fastLiveEligible": True,
                "diskSizeBytes": 123456,
                "downloadable": True,
                "summary": "Custom Hugging Face model loaded from Application Support.",
            }
            (support_root / "custom-asr-models.json").write_text(
                json.dumps({"version": 1, "models": [custom_model]}),
                encoding="utf-8",
            )

            with (
                mock.patch.object(asr_mod, "CATALOG_PATH", fake_catalog),
                mock.patch.object(asr_mod, "ROOT", support_root),
            ):
                loaded_asr = asr_mod.load_catalog()
                found = asr_mod.find_model(loaded_asr, "hf-installed-app-custom-asr")
                self.assertEqual(found["port"], 8191)

            with (
                mock.patch.object(mgr_mod, "CATALOG_PATH", fake_catalog),
                mock.patch.object(mgr_mod, "ROOT", support_root),
            ):
                loaded_mgr = mgr_mod.load_catalog()
                self.assertTrue(any(m.get("id") == "hf-installed-app-custom-asr" for m in loaded_mgr.get("models", [])))

            servers = mgr_mod.build_servers(catalog_path=fake_catalog, models_dir=support_root / "models")
            self.assertIn("hf-installed-app-custom-asr", servers)
            self.assertEqual(servers["hf-installed-app-custom-asr"]["port"], 8191)

    def test_models_schema_urls_and_sha256(self) -> None:
        models = self.catalog["models"]
        self.assertGreaterEqual(len(models), 12)
        seen_ids: set[str] = set()
        seen_ports: set[int] = set()
        seen_server_keys: set[str] = set()
        sha_re = re.compile(r"^[0-9a-f]{64}$")

        valid_runtimes = {
            "apple_speech",
            "llama_chat",
            "llama_realtime",
            "nemo_speech",
            "llama_audio_transcriptions",
            "whisper_cpp",
            "cloud_openai",
            "cloud_custom_openai",
            "cloud_cohere",
            "cloud_elevenlabs",
            "cloud_gemini",
            "cloud_gemini_live",
        }

        for model in models:
            mid = model["id"]
            self.assertNotIn(mid, seen_ids)
            seen_ids.add(mid)
            self.assertIn(model["runtime"], valid_runtimes)
            self.assertIn(model["kind"], ("local", "cloud"))

            if model.get("port") is not None:
                self.assertNotIn(model["port"], seen_ports)
                seen_ports.add(model["port"])
            if model.get("serverKey") is not None:
                self.assertNotIn(model["serverKey"], seen_server_keys)
                seen_server_keys.add(model["serverKey"])

            for f in model.get("files") or []:
                self.assertIn("filename", f)
                self.assertIn("role", f)
                if f.get("url") is not None:
                    self.assertTrue(f["url"].startswith("https://"), f"Bad URL: {f['url']}")
                if f.get("sha256") is not None:
                    self.assertRegex(f["sha256"], sha_re, f"Bad sha256 on {mid}/{f['filename']}")

    def test_executables_present(self) -> None:
        for p in (ASR_TRANSCRIBE_PATH, MANAGE_SERVERS_PATH, MANAGE_LLAMA_PATH):
            self.assertTrue(p.is_file(), f"Missing {p}")
            self.assertTrue(os.access(p, os.X_OK), f"Not executable: {p}")


class TestASRTranscribeCloud(unittest.TestCase):
    def setUp(self) -> None:
        self.catalog = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
        self.tmp = tempfile.TemporaryDirectory()
        self.tmp_path = Path(self.tmp.name)
        self.small_wav = self.tmp_path / "small.wav"
        make_wav(self.small_wav)

    def tearDown(self) -> None:
        self.tmp.cleanup()

    def _model(self, model_id: str) -> dict[str, Any]:
        return asr_mod.find_model(self.catalog, model_id)

    def _locale(self, locale_id: str) -> dict[str, Any]:
        return asr_mod.normalize_locale(self.catalog, locale_id)

    def test_openai_omits_language_for_auto_and_yue_hk(self) -> None:
        secret = "sk-test-SECRET-openai-123456"
        captured: list[urllib.request.Request] = []

        def fake_urlopen(req: Any, timeout: float = 0) -> FakeHTTPResponse:
            captured.append(req)
            return FakeHTTPResponse({"text": "hello world"})

        with mock.patch.dict(os.environ, {"LECTURE_NOTES_ASR_API_KEY": secret}, clear=False):
            with mock.patch.object(asr_mod.urllib.request, "urlopen", side_effect=fake_urlopen):
                out_auto = asr_mod.run_cloud_openai(self.small_wav, self._model("openai-gpt-4o-transcribe"), self._locale("auto"), custom=False)
                out_yue = asr_mod.run_cloud_openai(self.small_wav, self._model("openai-gpt-4o-transcribe"), self._locale("yue_HK"), custom=False)
                out_en = asr_mod.run_cloud_openai(self.small_wav, self._model("openai-gpt-4o-transcribe"), self._locale("en_US"), custom=False)

        self.assertEqual(out_auto, "hello world")
        self.assertEqual(out_yue, "hello world")
        self.assertEqual(out_en, "hello world")
        self.assertEqual(len(captured), 3)

        for req in captured:
            self.assertEqual(req.full_url, "https://api.openai.com/v1/audio/transcriptions")
            self.assertEqual(req.get_header("Authorization"), f"Bearer {secret}")
            self.assertNotIn(secret, req.full_url)

        self.assertNotIn(b'name="language"', captured[0].data)
        self.assertNotIn(b"auto", captured[0].data.split(b'name="file"')[0])
        self.assertNotIn(b'name="language"', captured[1].data)
        self.assertIn(b'name="language"\r\n\r\nen\r\n', captured[2].data)

    def test_openai_chunks_over_20mb(self) -> None:
        secret = "sk-test-SECRET-chunk-987654"
        big_wav = self.tmp_path / "big.wav"
        # Create a 21 MB valid PCM WAV file (16 kHz mono 16-bit => 32 KB/s).
        n_bytes = 21 * 1024 * 1024
        n_frames = n_bytes // 2
        with wave.open(str(big_wav), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(16000)
            w.writeframes(b"\x00" * (n_frames * 2))

        calls: list[urllib.request.Request] = []

        def fake_urlopen(req: Any, timeout: float = 0) -> FakeHTTPResponse:
            calls.append(req)
            return FakeHTTPResponse({"text": f"part{len(calls)}"})

        with mock.patch.dict(os.environ, {"LECTURE_NOTES_ASR_API_KEY": secret}, clear=False):
            with mock.patch.object(asr_mod.urllib.request, "urlopen", side_effect=fake_urlopen):
                with mock.patch.object(asr_mod, "to_wav16k_file", side_effect=lambda src, dst: dst.write_bytes(src.read_bytes()) or dst):
                    text = asr_mod.run_cloud_openai(big_wav, self._model("openai-whisper-1"), self._locale("en_US"), custom=False)

        self.assertEqual(len(calls), 2)
        self.assertEqual(text, "part1 part2")
        for req in calls:
            self.assertLess(len(req.data), 20 * 1024 * 1024)

    def test_custom_openai_endpoint_and_model(self) -> None:
        secret = "gsk-SECRET-custom-555555"
        captured: list[urllib.request.Request] = []

        def fake_urlopen(req: Any, timeout: float = 0) -> FakeHTTPResponse:
            captured.append(req)
            return FakeHTTPResponse({"text": "custom transcript"})

        env = {
            "LECTURE_NOTES_ASR_API_KEY": secret,
            "LECTURE_NOTES_CUSTOM_BASE_URL": "https://api.groq.com/openai/v1/",
            "LECTURE_NOTES_CUSTOM_MODEL": "whisper-large-v3-turbo",
        }
        with mock.patch.dict(os.environ, env, clear=False):
            with mock.patch.object(asr_mod.urllib.request, "urlopen", side_effect=fake_urlopen):
                out = asr_mod.run_cloud_openai(self.small_wav, self._model("custom-openai-asr"), self._locale("fr_FR"), custom=True)

        self.assertEqual(out, "custom transcript")
        self.assertEqual(len(captured), 1)
        req = captured[0]
        self.assertEqual(req.full_url, "https://api.groq.com/openai/v1/audio/transcriptions")
        self.assertEqual(req.get_header("Authorization"), f"Bearer {secret}")
        self.assertIn(b'name="model"\r\n\r\nwhisper-large-v3-turbo\r\n', req.data)
        self.assertIn(b'name="language"\r\n\r\nfr\r\n', req.data)

    def test_llama_audio_transcriptions_cohere(self) -> None:
        captured: list[urllib.request.Request] = []

        def fake_urlopen(req: Any, timeout: float = 0) -> FakeHTTPResponse:
            captured.append(req)
            return FakeHTTPResponse({"text": "cohere local ok"})

        with mock.patch.object(asr_mod, "ensure_llama_server", return_value=(self.tmp_path, 8185)):
            with mock.patch.object(asr_mod.urllib.request, "urlopen", side_effect=fake_urlopen):
                out_ja = asr_mod.run_llama_audio_transcriptions(
                    self.small_wav, self._model("cohere-transcribe-2.0"), self._locale("ja_JP")
                )
                out_auto = asr_mod.run_llama_audio_transcriptions(
                    self.small_wav, self._model("cohere-transcribe-2.0"), self._locale("auto")
                )

        self.assertEqual(out_ja, "cohere local ok")
        self.assertEqual(out_auto, "cohere local ok")
        self.assertEqual(captured[0].full_url, "http://127.0.0.1:8185/v1/audio/transcriptions")
        self.assertIn(b'name="language"\r\n\r\nja\r\n', captured[0].data)
        self.assertNotIn(b'name="language"', captured[1].data)

    def test_cohere_cloud_api_and_chunking(self) -> None:
        secret = "cohere-SECRET-token-9999"
        big_wav = self.tmp_path / "cohere_big.wav"
        make_wav(big_wav, duration_s=0.1)
        captured: list[urllib.request.Request] = []
        chunk1 = self.tmp_path / "c1.wav"
        chunk2 = self.tmp_path / "c2.wav"
        make_wav(chunk1, duration_s=0.1)
        make_wav(chunk2, duration_s=0.1)

        def fake_urlopen(req: Any, timeout: float = 0) -> FakeHTTPResponse:
            captured.append(req)
            return FakeHTTPResponse({"text": f"part-{len(captured)}"})

        with mock.patch.dict(os.environ, {"LECTURE_NOTES_ASR_API_KEY": secret}, clear=False):
            with mock.patch.object(asr_mod.urllib.request, "urlopen", side_effect=fake_urlopen):
                out_auto = asr_mod.run_cloud_cohere(
                    self.small_wav, self._model("cohere-api-transcribe-2.0"), self._locale("auto")
                )
                out_fr = asr_mod.run_cloud_cohere(
                    self.small_wav, self._model("cohere-api-transcribe-2.0-nano"), self._locale("fr_FR")
                )
                orig_stat = Path.stat

                def fake_stat(p: Path, *args: Any, **kwargs: Any) -> Any:
                    if p == big_wav:
                        return mock.Mock(st_size=21 * 1024 * 1024)
                    return orig_stat(p, *args, **kwargs)

                with mock.patch.object(Path, "stat", fake_stat):
                    with mock.patch.object(asr_mod, "to_wav16k_file", side_effect=lambda src, dst: make_wav(dst)):
                        with mock.patch.object(asr_mod, "split_wav_by_bytes", return_value=[chunk1, chunk2]):
                            out_big = asr_mod.run_cloud_cohere(
                                big_wav, self._model("cohere-api-transcribe-2.0"), self._locale("en_US")
                            )

        self.assertEqual(out_auto, "part-1")
        self.assertEqual(out_fr, "part-2")
        self.assertEqual(out_big, "part-3 part-4")
        self.assertEqual(captured[0].full_url, "https://api.cohere.com/v2/audio/transcriptions")
        self.assertEqual(captured[0].get_header("Authorization"), f"Bearer {secret}")
        self.assertNotIn(secret, captured[0].full_url)
        self.assertIn(b'name="model"\r\n\r\ncohere-transcribe-2.0\r\n', captured[0].data)
        self.assertIn(b'name="language"\r\n\r\nauto\r\n', captured[0].data)
        self.assertIn(b'name="model"\r\n\r\ncohere-transcribe-2.0-nano\r\n', captured[1].data)
        self.assertIn(b'name="language"\r\n\r\nfr\r\n', captured[1].data)
        self.assertIn(b'name="language"\r\n\r\nen\r\n', captured[2].data)

    def test_elevenlabs_xi_api_key_and_scribe_v3(self) -> None:
        secret = "el-SECRET-eleven-999999"
        captured: list[urllib.request.Request] = []

        def fake_urlopen(req: Any, timeout: float = 0) -> FakeHTTPResponse:
            captured.append(req)
            return FakeHTTPResponse({"text": "廣東話測試"})

        with mock.patch.dict(os.environ, {"LECTURE_NOTES_ASR_API_KEY": secret}, clear=False):
            with mock.patch.object(asr_mod.urllib.request, "urlopen", side_effect=fake_urlopen):
                out_yue = asr_mod.run_cloud_elevenlabs(self.small_wav, self._model("elevenlabs-scribe-v3"), self._locale("yue_HK"))
                out_auto = asr_mod.run_cloud_elevenlabs(self.small_wav, self._model("elevenlabs-scribe-v3"), self._locale("auto"))

        self.assertEqual(out_yue, "廣東話測試")
        self.assertEqual(out_auto, "廣東話測試")
        self.assertEqual(captured[0].full_url, "https://api.elevenlabs.io/v1/speech-to-text")
        self.assertEqual(captured[0].get_header("Xi-api-key"), secret)
        self.assertNotIn(secret, captured[0].full_url)
        self.assertIn(b'name="model_id"\r\n\r\nscribe_v3\r\n', captured[0].data)
        self.assertIn(b'name="language_code"\r\n\r\nyue\r\n', captured[0].data)
        self.assertNotIn(b'name="language_code"', captured[1].data)

    def test_gemini_inline_header_no_url_key(self) -> None:
        secret = "AIzaSECRET-gemini-inline-4444"
        captured: list[urllib.request.Request] = []

        def fake_urlopen(req: Any, timeout: float = 0) -> FakeHTTPResponse:
            captured.append(req)
            return FakeHTTPResponse({"candidates": [{"content": {"parts": [{"text": "gemini inline"}]}}]})

        with mock.patch.dict(os.environ, {"LECTURE_NOTES_ASR_API_KEY": secret}, clear=False):
            with mock.patch.object(asr_mod.urllib.request, "urlopen", side_effect=fake_urlopen):
                out = asr_mod.run_cloud_gemini(self.small_wav, self._model("gemini-2.5-flash"), self._locale("en_US"))

        self.assertEqual(out, "gemini inline")
        self.assertEqual(len(captured), 1)
        req = captured[0]
        self.assertNotIn(secret, req.full_url)
        self.assertNotIn("key=", req.full_url)
        self.assertEqual(req.get_header("X-goog-api-key"), secret)
        payload = json.loads(req.data.decode("utf-8"))
        parts = payload["contents"][0]["parts"]
        self.assertIn("inline_data", parts[1])

    def test_gemini_files_api_upload_and_delete(self) -> None:
        secret = "AIzaSECRET-gemini-files-8888"
        big_wav = self.tmp_path / "gemini_big.wav"
        big_wav.write_bytes(b"\x00" * (16 * 1024 * 1024))
        requests_seen: list[tuple[str, str, dict[str, str]]] = []

        def fake_urlopen(req: Any, timeout: float = 0) -> FakeHTTPResponse:
            method = req.get_method()
            hdrs = {k.lower(): v for k, v in req.header_items()}
            requests_seen.append((method, req.full_url, hdrs))
            if req.full_url.endswith("/upload/v1beta/files"):
                return FakeHTTPResponse("", status=200, headers={"X-Goog-Upload-URL": "https://generativelanguage.googleapis.com/upload/v1beta/files?upload_id=session-1"})
            if req.full_url == "https://generativelanguage.googleapis.com/upload/v1beta/files?upload_id=session-1":
                return FakeHTTPResponse({"file": {"name": "files/abc123", "uri": "https://generativelanguage.googleapis.com/v1beta/files/abc123", "state": "ACTIVE"}})
            if req.full_url.endswith(":generateContent"):
                return FakeHTTPResponse({"candidates": [{"content": {"parts": [{"text": "gemini large"}]}}]})
            if method == "DELETE" and req.full_url.endswith("/v1beta/files/abc123"):
                return FakeHTTPResponse({})
            raise AssertionError(f"Unexpected request: {method} {req.full_url}")

        with mock.patch.dict(os.environ, {"LECTURE_NOTES_ASR_API_KEY": secret}, clear=False):
            with mock.patch.object(asr_mod.urllib.request, "urlopen", side_effect=fake_urlopen):
                out = asr_mod.run_cloud_gemini(big_wav, self._model("gemini-2.5-pro"), self._locale("ja_JP"))

        self.assertEqual(out, "gemini large")
        methods_urls = [(m, u) for m, u, _ in requests_seen]
        self.assertEqual(methods_urls[0], ("POST", "https://generativelanguage.googleapis.com/upload/v1beta/files"))
        self.assertEqual(methods_urls[1], ("POST", "https://generativelanguage.googleapis.com/upload/v1beta/files?upload_id=session-1"))
        self.assertEqual(methods_urls[2], ("POST", "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-pro:generateContent"))
        self.assertEqual(methods_urls[3], ("DELETE", "https://generativelanguage.googleapis.com/v1beta/files/abc123"))
        for _, url, hdrs in requests_seen:
            self.assertNotIn(secret, url)
            self.assertNotIn("key=", url)
            self.assertEqual(hdrs.get("x-goog-api-key"), secret)

    def test_gemini_deletes_remote_file_even_on_generate_error(self) -> None:
        secret = "AIzaSECRET-gemini-err-7777"
        big_wav = self.tmp_path / "gemini_err.wav"
        big_wav.write_bytes(b"\x00" * (16 * 1024 * 1024))
        deleted = False

        def fake_urlopen(req: Any, timeout: float = 0) -> FakeHTTPResponse:
            nonlocal deleted
            method = req.get_method()
            if req.full_url.endswith("/upload/v1beta/files"):
                return FakeHTTPResponse("", headers={"X-Goog-Upload-URL": "https://generativelanguage.googleapis.com/upload/v1beta/files?upload_id=session-err"})
            if req.full_url == "https://generativelanguage.googleapis.com/upload/v1beta/files?upload_id=session-err":
                return FakeHTTPResponse({"file": {"name": "files/err99", "uri": "https://generativelanguage.googleapis.com/v1beta/files/err99", "state": "ACTIVE"}})
            if req.full_url.endswith(":generateContent"):
                err_body = io.BytesIO(f"bad key {secret}".encode("utf-8"))
                raise urllib.error.HTTPError(req.full_url, 403, "Forbidden", {}, err_body)
            if method == "DELETE" and req.full_url.endswith("/v1beta/files/err99"):
                deleted = True
                return FakeHTTPResponse({})
            raise AssertionError(f"Unexpected request: {method} {req.full_url}")

        with mock.patch.dict(os.environ, {"LECTURE_NOTES_ASR_API_KEY": secret}, clear=False):
            with mock.patch.object(asr_mod.urllib.request, "urlopen", side_effect=fake_urlopen):
                with self.assertRaises(asr_mod.ASRError) as ctx:
                    asr_mod.run_cloud_gemini(big_wav, self._model("gemini-2.5-flash"), self._locale("en_US"))

        self.assertTrue(deleted)
        self.assertNotIn(secret, str(ctx.exception))
        self.assertIn("[REDACTED]", str(ctx.exception))

    def test_gemini_live_catalog_keeps_batch_models(self) -> None:
        live = self._model("gemini-transcribe-live-1")
        flash = self._model("gemini-2.5-flash")
        pro = self._model("gemini-2.5-pro")
        self.assertEqual(live["runtime"], "cloud_gemini_live")
        self.assertEqual(live["apiModel"], "gemini-transcribe-live-1")
        self.assertEqual(live["provider"], "gemini")
        self.assertEqual(flash["runtime"], "cloud_gemini")
        self.assertEqual(pro["runtime"], "cloud_gemini")
        self.assertEqual(asr_mod.GEMINI_LIVE_MODEL, "gemini-transcribe-live-1")
        self.assertNotIn("key=", asr_mod.GEMINI_LIVE_PATH)
        setup = asr_mod._gemini_live_setup_message("gemini-transcribe-live-1", self._locale("yue_HK"))
        self.assertEqual(setup["setup"]["model"], "models/gemini-transcribe-live-1")
        self.assertEqual(setup["setup"]["generationConfig"]["responseModalities"], ["TEXT"])
        self.assertEqual(setup["setup"]["inputAudioTranscription"]["languageCodes"], ["yue-Hant-HK"])
        self.assertNotIn("wordTimestamp", setup["setup"]["inputAudioTranscription"])

    def test_gemini_live_streams_pcm_and_rolls_over_sessions(self) -> None:
        secret = "AIzaSECRET-gemini-live-5555"
        live_wav = self.tmp_path / "live.wav"
        make_wav(live_wav, duration_s=0.4)
        opened: list[Any] = []

        class FakeLiveSocket:
            def __init__(self, api_key: str) -> None:
                self.api_key = api_key
                self.sent: list[dict[str, Any]] = []
                self.inbox: list[dict[str, Any]] = [{"setupComplete": {}}]
                self.closed = False
                opened.append(self)

            def send_json(self, obj: dict[str, Any]) -> None:
                self.sent.append(obj)
                realtime = obj.get("realtimeInput") or {}
                if realtime.get("audio") and not any(
                    (item.get("serverContent") or {}).get("inputTranscription") for item in self.inbox
                ):
                    self.inbox.append({"serverContent": {"inputTranscription": {"text": "hello live"}}})

            def recv_text(self) -> str | None:
                if self.closed:
                    return None
                if self.inbox:
                    return json.dumps(self.inbox.pop(0))
                time.sleep(0.02)
                raise socket.timeout()

            def settimeout(self, _timeout: float | None) -> None:
                return None

            def close(self) -> None:
                self.closed = True

        def fake_wav(src: Path, dest: Path) -> Path:
            dest.write_bytes(src.read_bytes())
            return dest

        with mock.patch.dict(os.environ, {"LECTURE_NOTES_ASR_API_KEY": secret}, clear=False):
            with mock.patch.object(asr_mod, "to_wav16k_file", side_effect=fake_wav):
                with mock.patch.object(asr_mod, "_open_gemini_live_socket", side_effect=lambda api_key: FakeLiveSocket(api_key)):
                    with mock.patch.object(asr_mod, "GEMINI_LIVE_SESSION_SECONDS", 0.15):
                        out = asr_mod.run_cloud_gemini_live(
                            live_wav,
                            self._model("gemini-transcribe-live-1"),
                            self._locale("en_US"),
                        )
                        dispatched = asr_mod.dispatch(
                            live_wav,
                            self._model("gemini-transcribe-live-1"),
                            self._locale("en_US"),
                        )

        self.assertIn("hello live", out)
        self.assertIn("hello live", dispatched)
        self.assertGreaterEqual(len(opened), 2)
        for sock in opened:
            self.assertEqual(sock.api_key, secret)
            setup = sock.sent[0]["setup"]
            self.assertEqual(setup["model"], "models/gemini-transcribe-live-1")
            audio_msgs = [msg for msg in sock.sent if (msg.get("realtimeInput") or {}).get("audio")]
            self.assertTrue(audio_msgs)
            mime = audio_msgs[0]["realtimeInput"]["audio"]["mimeType"]
            self.assertEqual(mime, "audio/pcm;rate=16000")
            self.assertTrue(any((msg.get("realtimeInput") or {}).get("audioStreamEnd") for msg in sock.sent))

    def test_gemini_batch_path_unchanged_for_flash(self) -> None:
        secret = "AIzaSECRET-gemini-batch-1212"
        captured: list[urllib.request.Request] = []

        def fake_urlopen(req: Any, timeout: float = 0) -> FakeHTTPResponse:
            captured.append(req)
            return FakeHTTPResponse({"candidates": [{"content": {"parts": [{"text": "batch flash"}]}}]})

        with mock.patch.dict(os.environ, {"LECTURE_NOTES_ASR_API_KEY": secret}, clear=False):
            with mock.patch.object(asr_mod.urllib.request, "urlopen", side_effect=fake_urlopen):
                out = asr_mod.dispatch(self.small_wav, self._model("gemini-2.5-flash"), self._locale("en_US"))

        self.assertEqual(out, "batch flash")
        self.assertEqual(len(captured), 1)
        self.assertTrue(captured[0].full_url.endswith("/models/gemini-2.5-flash:generateContent"))

    def test_gemini_live_missing_key_matches_batch_gemini(self) -> None:
        live_wav = self.tmp_path / "live_missing_key.wav"
        make_wav(live_wav)
        env = {k: v for k, v in os.environ.items() if k != "LECTURE_NOTES_ASR_API_KEY"}
        with mock.patch.dict(os.environ, env, clear=True):
            with self.assertRaises(asr_mod.ASRError) as live_ctx:
                asr_mod.run_cloud_gemini_live(
                    live_wav,
                    self._model("gemini-transcribe-live-1"),
                    self._locale("en_US"),
                )
            with self.assertRaises(asr_mod.ASRError) as batch_ctx:
                asr_mod.run_cloud_gemini(
                    self.small_wav,
                    self._model("gemini-2.5-flash"),
                    self._locale("en_US"),
                )
        self.assertEqual(str(live_ctx.exception), str(batch_ctx.exception))
        self.assertEqual(
            str(live_ctx.exception),
            "Missing API key for Google Gemini. Set LECTURE_NOTES_ASR_API_KEY in Settings.",
        )

    def test_secret_never_leaks_on_cli_error(self) -> None:
        secret = "sk-SUPER-SECRET-NEVER-LEAK-0001"
        out_txt = self.tmp_path / "out.txt"
        err_buf = io.StringIO()
        out_buf = io.StringIO()

        def fake_urlopen(req: Any, timeout: float = 0) -> Any:
            raise urllib.error.HTTPError(
                req.full_url,
                401,
                "Unauthorized",
                {},
                io.BytesIO(f"Incorrect API key provided: {secret}".encode("utf-8")),
            )

        with mock.patch.dict(os.environ, {"LECTURE_NOTES_ASR_API_KEY": secret}, clear=False):
            with mock.patch.object(asr_mod.urllib.request, "urlopen", side_effect=fake_urlopen):
                with mock.patch("sys.stdout", out_buf), mock.patch("sys.stderr", err_buf):
                    with self.assertRaises(SystemExit) as cm:
                        asr_mod.main([str(self.small_wav), str(out_txt), "--model", "openai-gpt-4o-transcribe", "--locale", "en_US"])

        self.assertEqual(cm.exception.code, 1)
        self.assertNotIn(secret, out_buf.getvalue())
        self.assertNotIn(secret, err_buf.getvalue())
        self.assertIn("[REDACTED]", err_buf.getvalue())


class TestManageASRServers(unittest.TestCase):
    def test_build_servers_and_alias_resolution(self) -> None:
        servers = mgr_mod.build_servers(CATALOG_PATH, ROOT / "models")
        for expected in (
            "granite",
            "qwen-yue-hk",
            "qwen3-asr-1.7b",
            "qwen3-asr-0.6b",
            "voxtral-mini-4b-rt",
            "nemotron-speech-streaming-en-0.6b",
            "nemotron-3.5-asr-streaming-0.6b",
        ):
            self.assertIn(expected, servers)
        self.assertEqual(servers["nemotron-speech-streaming-en-0.6b"]["pidfile"], "nemo-speech.pid")
        self.assertEqual(servers["nemotron-3.5-asr-streaming-0.6b"]["port"], 8188)
        self.assertEqual(mgr_mod.resolve_server_key("qwen", servers), "qwen-yue-hk")
        self.assertEqual(mgr_mod.resolve_server_key("qwen3-asr-1.7b-yue-hk", servers), "qwen-yue-hk")
        self.assertEqual(mgr_mod.resolve_server_key("granite-5.0-2b", servers), "granite")
        self.assertIsNone(mgr_mod.resolve_server_key("whisper-large-v3-turbo", servers))

    def test_status_json_shape(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            models_dir = Path(tmp)
            gdir = models_dir / "granite-speech-5.0-2b"
            gdir.mkdir(parents=True)
            (gdir / "granite-speech-5.0-2b-Q8_0.gguf").write_bytes(b"abc")
            (gdir / "mmproj-model-f16.gguf").write_bytes(b"def")
            (gdir / ".last-used").write_text("1700000000.5\n", encoding="utf-8")

            servers = mgr_mod.build_servers(CATALOG_PATH, models_dir)
            with mock.patch.object(mgr_mod, "find_server_pid", side_effect=lambda cfg: 4242 if cfg["server_key"] == "granite" else None):
                with mock.patch.object(mgr_mod, "health_ok", return_value=False):
                    with mock.patch.object(mgr_mod, "rss_mb", return_value=1234.56):
                        report = mgr_mod.status_report(servers)

        self.assertIn("granite", report)
        g = report["granite"]
        self.assertEqual(g["model_id"], "granite-5.0-2b")
        self.assertEqual(g["port"], 8181)
        self.assertTrue(g["running"])
        self.assertEqual(g["pid"], 4242)
        self.assertEqual(g["rss_mb"], 1234.6)
        self.assertEqual(g["last_used"], 1700000000.5)
        self.assertTrue(g["installed"])

        self.assertFalse(report["qwen3-asr-1.7b"]["running"])
        self.assertFalse(report["qwen3-asr-1.7b"]["installed"])

    def test_stop_others_stops_only_other_managed_servers(self) -> None:
        servers = mgr_mod.build_servers(CATALOG_PATH, ROOT / "models")
        stopped_keys: list[str] = []

        def fake_stop_cfg(cfg: dict[str, Any]) -> str:
            stopped_keys.append(cfg["server_key"])
            return cfg["server_key"]

        with mock.patch.object(mgr_mod, "build_servers", return_value=servers):
            with mock.patch.object(mgr_mod, "_stop_server_cfg", side_effect=fake_stop_cfg):
                buf = io.StringIO()
                with mock.patch("sys.stdout", buf):
                    rc = mgr_mod.cmd_stop_others("granite-5.0-2b")

        self.assertEqual(rc, 0)
        self.assertNotIn("granite", stopped_keys)
        self.assertIn("qwen-yue-hk", stopped_keys)
        self.assertIn("qwen3-asr-1.7b", stopped_keys)
        self.assertIn("voxtral-mini-4b-rt", stopped_keys)
        self.assertIn("nemotron-speech-streaming-en-0.6b", stopped_keys)
        self.assertIn("nemotron-3.5-asr-streaming-0.6b", stopped_keys)

    def test_stop_server_refuses_non_server_pid(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            mdir = Path(tmp)
            pid_path = mdir / "llama-server.pid"
            pid_path.write_text("99999\n", encoding="utf-8")
            cfg = {
                "server_key": "granite",
                "name": "Granite",
                "port": 8181,
                "dir": mdir,
                "pidfile": "llama-server.pid",
            }
            with mock.patch.object(mgr_mod, "find_server_pid", return_value=99999):
                with mock.patch.object(mgr_mod, "_ps_args", return_value="/usr/bin/vim important.txt"):
                    with mock.patch.object(os, "kill") as kill_mock:
                        label = mgr_mod._stop_server_cfg(cfg)

            self.assertIsNone(label)
            kill_mock.assert_not_called()
            self.assertFalse(pid_path.exists())

    def test_manage_llama_servers_wrapper_delegates(self) -> None:
        p1 = subprocess.run([str(MANAGE_SERVERS_PATH), "status", "--json"], capture_output=True, text=True, check=True)
        p2 = subprocess.run([str(MANAGE_LLAMA_PATH), "status", "--json"], capture_output=True, text=True, check=True)
        self.assertEqual(json.loads(p1.stdout), json.loads(p2.stdout))

    def test_security_hardening_guards(self) -> None:
        # 1. Path traversal & port validation in _resolve_model_files and build_servers
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            models_dir = tmp_path / "models"
            models_dir.mkdir()
            with mock.patch.object(asr_mod, "MODELS_DIR", models_dir):
                for bad_dir in ("../escape", "/abs/path", ".", "..", "a/b"):
                    with self.assertRaises(asr_mod.ASRError):
                        asr_mod._resolve_model_files({"id": "m1", "modelDir": bad_dir, "files": [{"role": "model", "filename": "x.gguf"}]})
                for bad_file in ("../escape.gguf", "/abs.gguf", "sub/x.gguf", "."):
                    with self.assertRaises(asr_mod.ASRError):
                        asr_mod._resolve_model_files({"id": "m1", "modelDir": "safe", "files": [{"role": "model", "filename": bad_file}]})

            bad_catalog = tmp_path / "asr-catalog.json"
            bad_catalog.write_text(json.dumps({
                "version": 1,
                "languages": [],
                "models": [
                    {"id": "bad1", "serverKey": "bad1", "port": 8199, "modelDir": "../escape", "files": []},
                    {"id": "bad2", "serverKey": "bad2", "port": 80, "modelDir": "ok", "files": []},
                    {"id": "ok1", "serverKey": "ok1", "port": 8198, "modelDir": "ok-dir", "files": []},
                ],
            }), encoding="utf-8")
            servers = mgr_mod.build_servers(catalog_path=bad_catalog, models_dir=models_dir)
            self.assertNotIn("bad1", servers)
            self.assertNotIn("bad2", servers)
            self.assertIn("ok1", servers)

        # 2. Custom OpenAI endpoint validation
        self.assertEqual(
            asr_mod._normalize_openai_endpoint("https://api.example.com/v1"),
            "https://api.example.com/v1/audio/transcriptions",
        )
        self.assertEqual(
            asr_mod._normalize_openai_endpoint("http://127.0.0.1:8080/v1"),
            "http://127.0.0.1:8080/v1/audio/transcriptions",
        )
        for bad_url in (
            "http://api.example.com/v1",
            "file:///etc/passwd",
            "https://user:pass@api.example.com/v1",
            "https://api.example.com/v1?api_key=abc",
            "http://169.254.169.254/latest/meta-data",
        ):
            with self.assertRaises(asr_mod.ASRError, msg=f"Should reject {bad_url}"):
                asr_mod._normalize_openai_endpoint(bad_url)

        # 3. Gemini rejects untrusted upload host and invalid file_name
        with mock.patch.dict(os.environ, {"LECTURE_NOTES_ASR_API_KEY": "k"}, clear=False):
            with tempfile.TemporaryDirectory() as tmp:
                wav = Path(tmp) / "a.wav"
                wav.write_bytes(b"0")
                def fake_bad_upload(req: Any, timeout: float = 0) -> FakeHTTPResponse:
                    return FakeHTTPResponse("", headers={"X-Goog-Upload-URL": "https://upload.example/evil"})
                with mock.patch.object(asr_mod.urllib.request, "urlopen", side_effect=fake_bad_upload):
                    with self.assertRaises(asr_mod.ASRError):
                        asr_mod._gemini_upload_file("k", wav, "audio/wav")

                def fake_bad_name(req: Any, timeout: float = 0) -> FakeHTTPResponse:
                    if req.full_url.endswith("/upload/v1beta/files"):
                        return FakeHTTPResponse("", headers={"X-Goog-Upload-URL": "https://generativelanguage.googleapis.com/upload/v1beta/files?upload_id=1"})
                    return FakeHTTPResponse({"file": {"name": "../other/secret", "uri": "https://generativelanguage.googleapis.com/v1beta/files/x", "state": "ACTIVE"}})
                with mock.patch.object(asr_mod.urllib.request, "urlopen", side_effect=fake_bad_name):
                    with self.assertRaises(asr_mod.ASRError):
                        asr_mod._gemini_upload_file("k", wav, "audio/wav")

        # 4. Redirect handler blocks authenticated redirects
        handler = asr_mod._NoAuthRedirectHandler()
        auth_req = asr_mod.urllib.request.Request("https://api.openai.com/v1/x", headers={"Authorization": "Bearer secret"})
        with self.assertRaises(urllib.error.HTTPError):
            handler.redirect_request(auth_req, None, 302, "Found", {}, "https://evil.example/steal")

        # 5. Multipart CRLF sanitization
        body, _ = asr_mod._encode_multipart([("k", "v")], "file", 'bad\r\nX-Injected: 1".wav', b"data", "audio/wav")
        self.assertNotIn(b"\r\nX-Injected:", body)

        # 6. Child env strips sensitive keys
        with mock.patch.dict(os.environ, {"LECTURE_NOTES_ASR_API_KEY": "secret", "LECTURE_NOTES_CUSTOM_BASE_URL": "https://x"}, clear=False):
            child = asr_mod._child_env()
            self.assertNotIn("LECTURE_NOTES_ASR_API_KEY", child)
            self.assertNotIn("LECTURE_NOTES_CUSTOM_BASE_URL", child)

        tls_context = asr_mod._tls_client_context()
        self.assertGreaterEqual(tls_context.minimum_version, ssl.TLSVersion.TLSv1_2)
        self.assertTrue(tls_context.check_hostname)
        self.assertEqual(tls_context.verify_mode, ssl.CERT_REQUIRED)

        # 7. Strict server argv matching
        self.assertFalse(mgr_mod._is_managed_server_args("/usr/bin/tail -f /tmp/llama-server.log"))
        self.assertTrue(mgr_mod._is_managed_server_args("/opt/app/llama-server --host 127.0.0.1 --port 8181", expected_port=8181))
        self.assertFalse(mgr_mod._is_managed_server_args("/opt/app/llama-server --host 127.0.0.1 --port 18181", expected_port=8181))
        self.assertTrue(mgr_mod._is_managed_server_args("/opt/app/nemo-speech serve --host 127.0.0.1 --port 8187", expected_port=8187))
        self.assertFalse(mgr_mod._is_managed_server_args("/usr/bin/tail -f /tmp/nemo-speech.log"))
        spaced = (
            "/Users/tony/Library/Application Support/Lecture Notes/tools/"
            "nemo-speech/nemo-speech serve --host 127.0.0.1 --port 8188"
        )
        self.assertTrue(mgr_mod._is_managed_server_args(spaced, expected_port=8188))
        self.assertFalse(mgr_mod._is_managed_server_args(spaced, expected_port=8187))
        self.assertEqual(asr_mod._executable_name_from_ps_args(spaced), "nemo-speech")
        self.assertTrue(asr_mod._ps_args_have_port(spaced, 8188))
        llama_spaced = (
            "/Users/tony/Library/Application Support/Lecture Notes/tools/"
            "llama-b13418/llama-server --host 127.0.0.1 --port 8181"
        )
        self.assertTrue(mgr_mod._is_managed_server_args(llama_spaced, expected_port=8181))
        self.assertEqual(asr_mod._executable_name_from_ps_args(llama_spaced), "llama-server")
        self.assertTrue(asr_mod._ps_args_have_port(llama_spaced, 8181))
        llama_spaced_main = "/Users/tony/Library/Application Support/Lecture Notes/tools/llama-b13418/llama-server --host 127.0.0.1 --port 8185"
        self.assertTrue(mgr_mod._is_managed_server_args(llama_spaced_main, expected_port=8185))
        self.assertEqual(asr_mod._executable_name_from_ps_args(llama_spaced_main), "llama-server")
        self.assertTrue(asr_mod._ps_args_have_port(llama_spaced_main, 8185))
        self.assertTrue(asr_mod._is_temporary_socket_error(socket.timeout()))
        self.assertTrue(asr_mod._is_temporary_socket_error(BlockingIOError(35, "Resource temporarily unavailable")))
        self.assertTrue(asr_mod._is_temporary_socket_error(OSError(35, "Resource temporarily unavailable")))
        self.assertFalse(asr_mod._is_temporary_socket_error(OSError(54, "Connection reset by peer")))

        # 8. save-lecture-note handles --title --vault safely
        save_script = ROOT / "save-lecture-note"
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            vault = tmp_path / "vault"
            summary = tmp_path / "s.md"
            transcript = tmp_path / "t.txt"
            summary.write_text("# Summary\nOK\n", encoding="utf-8")
            transcript.write_text("hello", encoding="utf-8")
            proc = subprocess.run(
                [sys.executable if "sys" in globals() else "python3", str(save_script), "--vault", str(vault), "--title", "--vault", "--", str(summary), str(transcript)],
                capture_output=True,
                text=True,
                check=True,
            )
            saved_path = Path(proc.stdout.strip()).resolve()
            self.assertEqual(saved_path.parent, vault.resolve())
            mode = saved_path.stat().st_mode & 0o777
            self.assertEqual(mode, 0o600)


class TestRealtimeStreamProtocol(unittest.TestCase):
    def test_pcm_frames_stay_even(self) -> None:
        pending = bytearray(b"\x01\x02\x03\x04\x05")
        frame = asr_mod.pop_even_pcm_frame(pending, 4)
        self.assertEqual(frame, b"\x01\x02\x03\x04")
        self.assertEqual(bytes(pending), b"\x05")
        self.assertIsNone(asr_mod.pop_even_pcm_frame(pending, 4))
        self.assertIsNone(asr_mod.pop_even_pcm_frame(pending, 4, allow_short=True))
        pending.append(0)
        tail = asr_mod.pop_even_pcm_frame(pending, 4, allow_short=True)
        self.assertEqual(tail, b"\x05\x00")
        self.assertEqual(len(pending), 0)

    def test_commit_payload_is_final_only(self) -> None:
        payload = asr_mod.realtime_commit_payload()
        self.assertEqual(payload["type"], "input_audio_buffer.commit")
        self.assertIs(payload["final"], True)
        self.assertNotIn("partial", payload)

    def test_short_audio_commits_once_at_the_end(self) -> None:
        actions = self._plan(total_samples=16000, frame_samples=1600, budget_seconds=10.0)
        self.assertEqual(actions.count("commit"), 1)
        self.assertEqual(actions[-1], "commit")
        self.assertTrue(all(action == "append" for action in actions[:-1]))

    def test_rollover_happens_before_the_context_budget(self) -> None:
        actions = self._plan(total_samples=16000 * 3, frame_samples=1600, budget_seconds=1.0)
        commits = [index for index, action in enumerate(actions) if action == "commit"]
        self.assertGreaterEqual(len(commits), 3)
        self.assertNotEqual(actions[0], "commit")
        self.assertEqual(actions[-1], "commit")
        for action in actions:
            self.assertIn(action, ("append", "commit"))
        # A commit is the rollover or the final commit, never a periodic one between short frames.
        for index, action in enumerate(actions[:-1]):
            if action != "commit":
                continue
            self.assertEqual(actions[index + 1], "append")

    def test_stream_events_and_server_messages(self) -> None:
        line = asr_mod.realtime_stream_line({"type": "final", "start": 0.0, "end": 1.5, "text": "hello"})
        parsed = json.loads(line)
        self.assertEqual(parsed["type"], "final")
        self.assertEqual(parsed["text"], "hello")
        self.assertNotIn("\n", line)

        partial = asr_mod.interpret_realtime_server_event({"type": "transcript.text.delta", "delta": "hel"})
        self.assertEqual(partial, {"type": "partial", "text": "hel"})
        final = asr_mod.interpret_realtime_server_event({
            "type": "conversation.item.input_audio_transcription.completed",
            "transcript": "hello",
        })
        self.assertEqual(final, {"type": "final", "text": "hello"})
        self.assertIsNone(asr_mod.interpret_realtime_server_event({"type": "session.created"}))
        error = asr_mod.interpret_realtime_server_event({"type": "error", "error": {"message": "boom"}})
        self.assertEqual(error, {"type": "error", "message": "boom"})

    def test_realtime_server_launch_uses_zero_temperature(self) -> None:
        self.assertEqual(asr_mod.llama_server_extra_args({"runtime": "llama_realtime"}), ["--temp", "0"])
        self.assertEqual(asr_mod.llama_server_extra_args({"runtime": "llama_chat"}), [])
        self.assertAlmostEqual(asr_mod.realtime_session_budget_seconds(), 4096 * 0.08 * 0.75)

    def _plan(self, total_samples: int, frame_samples: int, budget_seconds: float) -> list[str]:
        """Mirror RealtimePCMSession.append_frame: roll over only before the next frame."""
        actions: list[str] = []
        pending = bytearray(b"\x00\x00" * total_samples)
        samples = 0
        frame_bytes = frame_samples * 2

        def take(allow_short: bool) -> bytes | None:
            return asr_mod.pop_even_pcm_frame(pending, frame_bytes, allow_short=allow_short)

        while True:
            frame = take(False)
            if frame is None:
                break
            if asr_mod.should_rollover_realtime_session(samples, budget_seconds=budget_seconds):
                actions.append("commit")
                samples = 0
            actions.append("append")
            samples += len(frame) // 2
        tail = take(True)
        if tail:
            if asr_mod.should_rollover_realtime_session(samples, budget_seconds=budget_seconds):
                actions.append("commit")
                samples = 0
            actions.append("append")
            samples += len(tail) // 2
        if samples > 0:
            actions.append("commit")
        return actions


class TestNemotronCatalogAndEngine(unittest.TestCase):
    def setUp(self) -> None:
        self.catalog = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))

    def _model(self, model_id: str) -> dict[str, Any]:
        return next(model for model in self.catalog["models"] if model["id"] == model_id)

    def test_catalog_entries(self) -> None:
        english = self._model("nemotron-speech-streaming-en-0.6b")
        self.assertEqual(english["runtime"], "nemo_speech")
        self.assertEqual(english["port"], 8187)
        self.assertEqual(english["serverKey"], "nemotron-speech-streaming-en-0.6b")
        self.assertTrue(english["fastLiveEligible"])
        self.assertEqual(english["supportedLanguages"], ["en_US"])
        self.assertEqual(len(english["files"]), 1)
        self.assertEqual(english["files"][0]["filename"], "nemotron-speech-streaming-en-0.6b.q8_0.gguf")
        self.assertEqual(english["files"][0]["sizeBytes"], 699872960)
        self.assertEqual(english["files"][0]["sha256"], "d9a01898d2a611c8764e23a1c2f45e70bbd5a425dc4de93692ac951dd603812d")
        self.assertEqual(english["diskSizeBytes"], 699872960)

        multi = self._model("nemotron-3.5-asr-streaming-0.6b")
        self.assertEqual(multi["runtime"], "nemo_speech")
        self.assertEqual(multi["port"], 8188)
        self.assertTrue(multi["fastLiveEligible"])
        self.assertNotIn("yue_HK", multi["supportedLanguages"])
        self.assertIn("auto", multi["supportedLanguages"])
        self.assertIn("zh_TW", multi["supportedLanguages"])
        self.assertIn("zh_CN", multi["supportedLanguages"])
        self.assertIn("ar_SA", multi["supportedLanguages"])
        self.assertEqual(multi["files"][0]["filename"], "nemotron-3.5-asr-streaming-0.6b.q8_0.gguf")
        self.assertEqual(multi["files"][0]["sizeBytes"], 742090464)
        self.assertEqual(multi["files"][0]["sha256"], "3fc991d3badad7277c11030a7519832cddaf2057aafed6d4b25147e953a070b1")

        languages = {item["id"]: item["defaultModelId"] for item in self.catalog["languages"]}
        self.assertEqual(languages["en_US"], "granite-5.0-2b")
        self.assertEqual(languages["yue_HK"], "qwen3-asr-1.7b-yue-hk")

    def test_language_mapping(self) -> None:
        self.assertEqual(asr_mod.nemo_language_code({"id": "en_US"}), "en-US")
        self.assertEqual(asr_mod.nemo_language_code({"id": "zh_TW"}), "zh-CN")
        self.assertEqual(asr_mod.nemo_language_code({"id": "zh_CN"}), "zh-CN")
        self.assertEqual(asr_mod.nemo_language_code({"id": "ar_SA"}), "ar-AR")
        self.assertEqual(asr_mod.nemo_language_code({"id": "auto"}), "auto")
        self.assertIsNone(asr_mod.nemo_language_code({"id": "yue_HK"}))

    def test_nemo_stream_events(self) -> None:
        partial = asr_mod.interpret_nemo_server_event({
            "type": "conversation.item.input_audio_transcription.delta",
            "delta": "hel",
        })
        self.assertEqual(partial, {"type": "partial", "text": "hel"})
        final = asr_mod.interpret_nemo_server_event({
            "type": "conversation.item.input_audio_transcription.completed",
            "transcript": "hello",
        })
        self.assertEqual(final, {"type": "final", "text": "hello"})
        self.assertIsNone(asr_mod.interpret_nemo_server_event({"type": "session.created"}))
        committed = asr_mod.interpret_nemo_server_event({"type": "input_audio_buffer.committed"})
        self.assertEqual(committed, {"type": "committed"})
        error = asr_mod.interpret_nemo_server_event({"type": "error", "message": "boom"})
        self.assertEqual(error, {"type": "error", "message": "boom"})
        nested = asr_mod.interpret_nemo_server_event({"type": "error", "error": {"message": "nested"}})
        self.assertEqual(nested, {"type": "error", "message": "nested"})
        update = asr_mod.nemo_session_update("zh-CN")
        self.assertEqual(update["type"], "session.update")
        self.assertEqual(update["session"]["sample_rate"], 16000)
        self.assertEqual(update["session"]["language"], "zh-CN")
        self.assertEqual(asr_mod.nemo_commit_payload(), {"type": "input_audio_buffer.commit"})
        self.assertFalse(asr_mod.should_rollover_nemo_session(0))
        self.assertTrue(asr_mod.should_rollover_nemo_session(100, budget_bytes=100))
        self.assertEqual(asr_mod.nemo_session_budget_bytes(), int(512 * 1024 * 1024 * 0.75))

    def test_starting_one_engine_stops_the_other(self) -> None:
        lock = mock.Mock()
        model_dir = Path("/tmp/nemo-model")
        model_path = Path("/tmp/nemo-model/model.gguf")
        nemo = {"id": "nemotron-speech-streaming-en-0.6b", "name": "Nemotron", "port": 8187}
        llama = {"id": "qwen3-asr-0.6b", "name": "Qwen", "port": 8183}

        with mock.patch.object(asr_mod, "_acquire_server_lock", return_value=lock):
            with mock.patch.object(asr_mod, "_release_server_lock"):
                with mock.patch.object(asr_mod, "_resolve_model_files", return_value=(model_dir, model_path, None)):
                    with mock.patch.object(asr_mod, "_server_ready", return_value=True):
                        with mock.patch.object(asr_mod, "_managed_pid_matches", return_value=True):
                            with mock.patch.object(asr_mod, "_touch_last_used"):
                                with mock.patch.object(asr_mod, "_stop_other_servers") as stop_for_nemo:
                                    asr_mod.ensure_nemo_server(nemo)
                                stop_for_nemo.assert_called_once_with("nemotron-speech-streaming-en-0.6b")
                                with mock.patch.object(asr_mod, "_stop_other_servers") as stop_for_llama:
                                    asr_mod.ensure_llama_server(llama)
                                stop_for_llama.assert_called_once_with("qwen3-asr-0.6b")

    def test_missing_nemo_binary_and_weight(self) -> None:
        lock = mock.Mock()
        model = {"id": "nemotron-speech-streaming-en-0.6b", "name": "Nemotron", "port": 8187}
        missing_bin = Path("/tmp/wondernotes-missing-nemo-speech")
        present_bin = Path(__file__)
        missing_weight = Path("/tmp/wondernotes-missing-nemotron.gguf")

        with mock.patch.object(asr_mod, "_acquire_server_lock", return_value=lock):
            with mock.patch.object(asr_mod, "_release_server_lock"):
                with mock.patch.object(asr_mod, "_stop_other_servers"):
                    with mock.patch.object(asr_mod, "_server_ready", return_value=False):
                        with mock.patch.object(asr_mod, "_resolve_model_files", return_value=(missing_weight.parent, missing_weight, None)):
                            with mock.patch.object(asr_mod, "NEMO_BIN", missing_bin):
                                with self.assertRaises(asr_mod.ASRError) as missing_binary:
                                    asr_mod.ensure_nemo_server(model)
                            self.assertIn("Missing nemo-speech binary", str(missing_binary.exception))
                            with mock.patch.object(asr_mod, "NEMO_BIN", present_bin):
                                with self.assertRaises(asr_mod.ASRError) as missing_model:
                                    asr_mod.ensure_nemo_server(model)
                            self.assertIn("Missing model file", str(missing_model.exception))

    def test_stop_others_keeps_selected_nemotron(self) -> None:
        servers = mgr_mod.build_servers(CATALOG_PATH, ROOT / "models")
        stopped_keys: list[str] = []

        def fake_stop_cfg(cfg: dict[str, Any]) -> str:
            stopped_keys.append(cfg["server_key"])
            return cfg["server_key"]

        with mock.patch.object(mgr_mod, "build_servers", return_value=servers):
            with mock.patch.object(mgr_mod, "_stop_server_cfg", side_effect=fake_stop_cfg):
                with mock.patch("sys.stdout", io.StringIO()):
                    rc = mgr_mod.cmd_stop_others("nemotron-3.5-asr-streaming-0.6b")

        self.assertEqual(rc, 0)
        self.assertNotIn("nemotron-3.5-asr-streaming-0.6b", stopped_keys)
        self.assertIn("nemotron-speech-streaming-en-0.6b", stopped_keys)
        self.assertIn("qwen3-asr-0.6b", stopped_keys)
        self.assertIn("granite", stopped_keys)

    def test_finished_transcription_posts_mapped_language(self) -> None:
        captured: list[urllib.request.Request] = []

        def fake_urlopen(req: Any, timeout: float = 0) -> FakeHTTPResponse:
            captured.append(req)
            return FakeHTTPResponse({"text": "hello"})

        model = self._model("nemotron-3.5-asr-streaming-0.6b")
        locale = {"id": "zh_TW"}
        with tempfile.TemporaryDirectory() as tmp:
            wav = Path(tmp) / "clip.wav"
            make_wav(wav)
            with mock.patch.object(asr_mod, "ensure_nemo_server", return_value=(Path(tmp), 8188)):
                with mock.patch.object(asr_mod, "to_wav16k_file", side_effect=lambda src, dest: dest.write_bytes(src.read_bytes()) or dest):
                    with mock.patch.object(asr_mod.urllib.request, "urlopen", side_effect=fake_urlopen):
                        text = asr_mod.run_nemo_speech(wav, model, locale)

        self.assertEqual(text, "hello")
        self.assertEqual(len(captured), 1)
        self.assertTrue(captured[0].full_url.endswith("/v1/audio/transcriptions"))
        body = captured[0].data or b""
        self.assertIn(b"zh-CN", body)
        self.assertIn(b"full.wav", body)


if __name__ == "__main__":
    unittest.main()
