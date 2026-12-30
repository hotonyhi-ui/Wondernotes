<img src="assets/wondernotes-icon.png" alt="Wondernotes app icon" width="96" height="96" />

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

## Install Wondernotes

1. **Download & install:** Grab `Wondernotes-<version>-macos-arm64.dmg` from the [Latest Release](https://github.com/hotonyhi-ui/Wondernotes/releases/latest), double-click it, and drag **Wondernotes** into **Applications**.
2. **Open it the first time:** Double-click **Wondernotes** in **Applications**. When macOS says it couldn't verify the app, click **Done** (do **not** click **Move to Trash**). Then open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**.
3. **Allow Mac audio recording:** Follow the Welcome window to open **Screen & System Audio Recording**, switch **Wondernotes** **ON**, and click **Quit & Reopen**. *(Wondernotes only captures playback audio — never your screen or microphone.)*
4. **Pick your notes folder:** When Wondernotes reopens, choose **Documents/Lecture Notes**, a cloud folder (like iCloud Drive or Google Drive), or any folder you prefer.

**Need step-by-step help or troubleshooting?** Read the full [Install & Permission Guide](INSTALL.md).

## System requirements

- Apple Silicon Mac (M1, M2, M3, M4, or newer)
- macOS 26.0 or later
- **Screen & System Audio Recording** permission for Wondernotes
- Optional: Apple Intelligence turned on (in **System Settings → Apple Intelligence & Siri**) for on-device summaries

*Xcode 27 (Swift 6.4+) and Python 3 are only needed if you build Wondernotes from source.*

## Advanced & Developer Setup

### Verify download or use Terminal (optional)

Public release builds are ad-hoc signed and not notarized. If you prefer verifying checksums or clearing quarantine in Terminal instead of using **Open Anyway**, verify `SHA256SUMS` from the release page and run:

```bash
shasum -a 256 Wondernotes-<version>-macos-arm64.dmg
xattr -dr com.apple.quarantine "/Applications/Wondernotes.app"
```

Do not disable Gatekeeper globally.

### External tools and model weights

`models/` and `tools/` are intentionally excluded from Git. Users download them separately. Those files stay under their upstream licenses.

1. Install a current macOS Apple Silicon `llama-server` from [llama.cpp](https://github.com/ggml-org/llama.cpp) and place it at:

```text
tools/llama-b13418/llama-server
```

2. Optional: install NeMo-Speech.cpp and place the `nemo-speech` binary at:

```text
tools/nemo-speech/nemo-speech
```

Nemotron catalog models use this engine. Choosing a Nemotron model starts NeMo-Speech.cpp and stops `llama-server`. Choosing a llama.cpp model stops NeMo.
3. Optional: install the local Whisper runtime at `tools/whisper/whisper-transcribe` if you want Whisper Large v3 Turbo.
4. Download the model weights you want into `models/`. Defaults used by the app:
   - English: `models/granite-speech-5.0-2b/` with `granite-speech-5.0-2b-Q8_0.gguf` and `mmproj-model-f16.gguf`
   - Cantonese: `models/qwen3-asr-cantonese-hk/` with `Qwen3-ASR-1.7B-Cantonese-HK.Q6_K_H.gguf` and `Qwen3-ASR-1.7B-Cantonese-HK.mmproj-Q8_0.gguf`
   - Mandarin: Apple SpeechTranscriber `zh_TW` is built into macOS 26 and does not need a downloaded GGUF
5. Other catalog models can be downloaded later from **Settings → Engines**.

For a source checkout, keep `tools/` and `models/` next to `build.sh`. If you run `Wondernotes.app` from `/Applications`, put those folders in `~/Library/Application Support/Lecture Notes/`.

### Build from source

This project is built with `build.sh` and `swiftc`. There is no `.xcodeproj` or Xcode scheme.

```bash
git clone https://github.com/hotonyhi-ui/Wondernotes.git
cd Wondernotes
SIGN_IDENTITY=- ./build.sh
open "Wondernotes.app"
```

`build.sh` compiles the Swift helpers with `swiftc -O`, copies them into `Wondernotes.app`, and signs the bundle. By default it signs with the local identity `Lecture Notes Local Signing`; pass `SIGN_IDENTITY=-` for ad-hoc signing when building from a public checkout unless you have your own Developer ID certificate.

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
