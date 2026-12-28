#!/usr/bin/env python3
"""Unit tests for asr-catalog.json, asr-transcribe, and manage-asr-servers."""

from __future__ import annotations

import importlib.machinery
import importlib.util
import io
import json
import os
import re
import subprocess
import tempfile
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
            "llama_audio_transcriptions",
            "whisper_cpp",
            "cloud_openai",
            "cloud_custom_openai",
            "cloud_cohere",
            "cloud_elevenlabs",
            "cloud_gemini",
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
        for expected in ("granite", "qwen-yue-hk", "qwen3-asr-1.7b", "qwen3-asr-0.6b", "voxtral-mini-4b-rt"):
            self.assertIn(expected, servers)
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

        # 7. Strict server argv matching
        self.assertFalse(mgr_mod._is_managed_server_args("/usr/bin/tail -f /tmp/llama-server.log"))
        self.assertTrue(mgr_mod._is_managed_server_args("/opt/app/llama-server --host 127.0.0.1 --port 8181", expected_port=8181))
        self.assertFalse(mgr_mod._is_managed_server_args("/opt/app/llama-server --host 127.0.0.1 --port 18181", expected_port=8181))
        spaced = "/Users/tony/Library/Application Support/Lecture Notes/tools/llama-b13418/llama-server --host 127.0.0.1 --port 8185"
        self.assertTrue(mgr_mod._is_managed_server_args(spaced, expected_port=8185))
        self.assertEqual(asr_mod._split_ps_command(spaced)[0].endswith("llama-server"), True)
        self.assertTrue(asr_mod._ps_command_port_matches(spaced, 8185))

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


if __name__ == "__main__":
    unittest.main()
