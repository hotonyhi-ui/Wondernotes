# Wondernotes

Website: [https://wondernotes-app.vercel.app](https://wondernotes-app.vercel.app)

Wondernotes (formerly Lecture Notes) is a native macOS Swift/AppKit app (`com.tony.lecturenotes`) that records your Mac's system playback audio with ScreenCaptureKit, transcribes English, Mandarin, and Cantonese locally, generates on-device summaries with Apple Foundation Models, and saves Markdown notes into a folder or Obsidian vault.

<!-- Add a screenshot or short demo GIF here later. Do not commit a broken image URL. -->

## Features

- Captures Mac playback audio only. The microphone stays off.
- Shows a live transcript while recording.
- Transcribes locally with Apple Speech, IBM Granite Speech, Qwen3-ASR, and other optional local models.
- Summarizes on-device with Apple Foundation Models.
- Saves Markdown notes to `~/Documents/Lecture Notes` by default, or to a folder you choose, including an Obsidian vault.

## System requirements

- Apple Silicon Mac (`arm64`)
- macOS 26.0 or later
- Apple Intelligence capable Mac, with Apple Intelligence turned on, for on-device Foundation Models summaries
- Screen & System Audio Recording permission for Wondernotes
- Xcode 27 or the matching Swift 6.4 toolchain to build from source
- Python 3 for the bundled helper scripts

This project is built with `build.sh` and `swiftc`. There is no `.xcodeproj` or Xcode scheme.

## Install from GitHub Releases

1. Download `Wondernotes-<version>-macos-arm64.dmg` from the latest GitHub Release (a `.zip` archive is also attached).
2. Verify the published SHA-256 checksum:

```bash
shasum -a 256 Wondernotes-<version>-macos-arm64.dmg
```

3. Open the `.dmg` and drag `Wondernotes.app` into **Applications**.
4. Public builds are ad-hoc signed and not notarized, so macOS Gatekeeper will block the first launch. On macOS 15 Sequoia and macOS 26 Tahoe, Control-click → Open is no longer available. Use one of these methods:
   1. Open `Wondernotes.app` once, click **Done** (not **Move to Trash**), then go to **System Settings → Privacy & Security** and click **Open Anyway**.
   2. Or, after verifying `SHA256SUMS`, remove the quarantine flag:

```bash
xattr -dr com.apple.quarantine "/Applications/Wondernotes.app"
```

Do not disable Gatekeeper globally.

## External tools and model weights

`models/` and `tools/` are intentionally excluded from Git. Users download them separately. Those files stay under their upstream licenses.

1. Install a current macOS Apple Silicon `llama-server` from [llama.cpp](https://github.com/ggml-org/llama.cpp) and place it at:

```text
tools/llama-b13418/llama-server
```

2. Optional: install the local Whisper runtime at `tools/whisper/whisper-transcribe` if you want Whisper Large v3 Turbo.
3. Download the model weights you want into `models/`. Defaults used by the app:
   - English: `models/granite-speech-5.0-2b/` with `granite-speech-5.0-2b-Q8_0.gguf` and `mmproj-model-f16.gguf`
   - Cantonese: `models/qwen3-asr-cantonese-hk/` with `Qwen3-ASR-1.7B-Cantonese-HK.Q6_K_H.gguf` and `Qwen3-ASR-1.7B-Cantonese-HK.mmproj-Q8_0.gguf`
   - Mandarin: Apple SpeechTranscriber `zh_TW` is built into macOS 26 and does not need a downloaded GGUF
4. Other catalog models can be downloaded later from **Settings → Engines**.

For a source checkout, keep `tools/` and `models/` next to `build.sh`. If you run `Wondernotes.app` from `/Applications`, put those folders in `~/Library/Application Support/Lecture Notes/`.

## Build from source

```bash
git clone https://github.com/hotonyhi-ui/lecture-notes.git
cd lecture-notes
./build.sh
open "Wondernotes.app"
```

`build.sh` compiles the Swift helpers with `swiftc -O`, copies them into `Wondernotes.app`, and signs the bundle. The current script signs with the local identity `Lecture Notes Local Signing`. A public source build should use ad-hoc signing unless you have your own Developer ID certificate.

Grant **Screen & System Audio Recording** to `Wondernotes.app` in **System Settings → Privacy & Security**.

## License

Wondernotes source is released under the MIT License. See [LICENSE](LICENSE).

External tools and model weights remain under their own upstream licenses, including:

- llama.cpp and whisper.cpp: MIT
- IBM Granite Speech 5.0 2B: Apache-2.0
- Qwen3-ASR and Qwen3-ASR Cantonese-HK: Apache-2.0
- Cohere Transcribe 2.0: Apache-2.0
- Mistral Voxtral Mini 4B Realtime: Apache-2.0
- OpenAI Whisper weights: MIT
- Apple ScreenCaptureKit, SpeechTranscriber, and Foundation Models: Apple SDK terms

Cloud transcription APIs, when you add your own keys, remain under each provider's terms.
