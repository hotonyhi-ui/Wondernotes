#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

APP_BUNDLE="${APP_BUNDLE:-/Applications/Wondernotes.app}"
SIGN_IDENTITY="${SIGN_IDENTITY:-Lecture Notes Local Signing}"
DEFAULT_SIGN_IDENTITY="Lecture Notes Local Signing"
EXPECTED_REQ='designated => identifier "com.tony.lecturenotes" and certificate root = H"789e8dfb82fb11707ab7196cb41d2a86f00184bb"'

echo "Compiling LectureNotesApp.swift (with helpers) -> lecture-notes-app..."
swiftc -O -DWONDERNOTES_RELEASE -parse-as-library -target arm64-apple-macos26.0 \
  "$ROOT/LectureNotesApp.swift" \
  "$ROOT/AppLanguage.swift" \
  "$ROOT/L10n.swift" \
  "$ROOT/AppSettings.swift" \
  "$ROOT/NotesDestination.swift" \
  "$ROOT/KeychainHelper.swift" \
  "$ROOT/ASRModelCatalog.swift" \
  "$ROOT/ASRModelDownloader.swift" \
  "$ROOT/HuggingFaceModelInspector.swift" \
  "$ROOT/GlobalHotKeyManager.swift" \
  "$ROOT/MenuBarController.swift" \
  "$ROOT/BackgroundAlerts.swift" \
  "$ROOT/TemplateStore.swift" \
  "$ROOT/FloatingPillWindow.swift" \
  "$ROOT/MarkdownSummaryRenderer.swift" \
  "$ROOT/LectureDocumentExporter.swift" \
  "$ROOT/LectureExportSheetController.swift" \
  "$ROOT/MarkdownSyntaxEngine.swift" \
  "$ROOT/MarkdownEditorPopovers.swift" \
  "$ROOT/MarkdownEditingToolbar.swift" \
  "$ROOT/MarkdownNotesEditor.swift" \
  "$ROOT/TranscriptPlaybackSync.swift" \
  "$ROOT/TranscriptWordAligner.swift" \
  "$ROOT/LiveCaptionAssembler.swift" \
  "$ROOT/LiveSpeechStreamer.swift" \
  "$ROOT/MainWindowLayout.swift" \
  "$ROOT/MainWindowComponents.swift" \
  "$ROOT/SummaryInspectorView.swift" \
  "$ROOT/LectureLibraryStore.swift" \
  "$ROOT/LectureSearchMatch.swift" \
  "$ROOT/LectureAudioPlayerBar.swift" \
  "$ROOT/SpacesSidebarView.swift" \
  "$ROOT/SettingsWindowController.swift" \
  "$ROOT/SetupGuideSheetController.swift" \
  "$ROOT/LectureNotesPaths.swift" \
  -o "$ROOT/lecture-notes-app"

echo "Compiling LectureRecorder.swift -> lecture-recorder..."
swiftc -O -DWONDERNOTES_RELEASE -parse-as-library -target arm64-apple-macos13.0 "$ROOT/LectureRecorder.swift" "$ROOT/LivePCMWriter.swift" "$ROOT/LectureNotesPaths.swift" -o "$ROOT/lecture-recorder"

echo "Compiling TranscribeRecording.swift -> transcribe-recording..."
swiftc -O -DWONDERNOTES_RELEASE -parse-as-library -target arm64-apple-macos26.0 "$ROOT/TranscribeRecording.swift" "$ROOT/LectureNotesPaths.swift" -o "$ROOT/transcribe-recording"

echo "Compiling SummarizeTranscript.swift -> summarize-transcript..."
swiftc -O -DWONDERNOTES_RELEASE -parse-as-library -target arm64-apple-macos26.0 "$ROOT/SummarizeTranscript.swift" -o "$ROOT/summarize-transcript"

echo "Updating $APP_BUNDLE bundle..."
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$ROOT/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$ROOT/lecture-notes-app" "$APP_BUNDLE/Contents/MacOS/lecture-notes-app"
cp "$ROOT/save-lecture-note" "$APP_BUNDLE/Contents/Resources/save-lecture-note"
cp "$ROOT/manage-llama-servers" "$APP_BUNDLE/Contents/Resources/manage-llama-servers"
cp "$ROOT/manage-asr-servers" "$APP_BUNDLE/Contents/Resources/manage-asr-servers"
cp "$ROOT/asr-transcribe" "$APP_BUNDLE/Contents/Resources/asr-transcribe"
cp "$ROOT/asr-catalog.json" "$APP_BUNDLE/Contents/Resources/asr-catalog.json"
cp "$ROOT/lecture-recorder" "$APP_BUNDLE/Contents/Resources/lecture-recorder"
cp "$ROOT/transcribe-recording" "$APP_BUNDLE/Contents/Resources/transcribe-recording"
cp "$ROOT/summarize-transcript" "$APP_BUNDLE/Contents/Resources/summarize-transcript"
rm -rf "$APP_BUNDLE/Contents/Resources/"*.lproj
cp -R "$ROOT/Resources/"*.lproj "$APP_BUNDLE/Contents/Resources/"
if [[ -f "$ROOT/AppIcon.icns" ]]; then
  cp "$ROOT/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
fi
chmod +x \
  "$APP_BUNDLE/Contents/MacOS/lecture-notes-app" \
  "$APP_BUNDLE/Contents/Resources/save-lecture-note" \
  "$APP_BUNDLE/Contents/Resources/manage-llama-servers" \
  "$APP_BUNDLE/Contents/Resources/manage-asr-servers" \
  "$APP_BUNDLE/Contents/Resources/asr-transcribe" \
  "$APP_BUNDLE/Contents/Resources/lecture-recorder" \
  "$APP_BUNDLE/Contents/Resources/transcribe-recording" \
  "$APP_BUNDLE/Contents/Resources/summarize-transcript"

echo "Signing $APP_BUNDLE inside-out with Hardened Runtime using \"$SIGN_IDENTITY\"..."
# Note: add --timestamp when signing with an Apple Developer ID certificate.
for helper in \
  "$APP_BUNDLE/Contents/Resources/lecture-recorder" \
  "$APP_BUNDLE/Contents/Resources/transcribe-recording" \
  "$APP_BUNDLE/Contents/Resources/summarize-transcript"; do
  codesign --force --options runtime --sign "$SIGN_IDENTITY" "$helper"
done
codesign --force --options runtime --sign "$SIGN_IDENTITY" "$APP_BUNDLE"

echo "Verifying code signature and designated requirement..."
codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"
VERIFY_OUTPUT="$(codesign -dv --requirements - "$APP_BUNDLE" 2>&1)"
printf '%s\n' "$VERIFY_OUTPUT"

if [[ "$SIGN_IDENTITY" == "$DEFAULT_SIGN_IDENTITY" ]]; then
  if ! printf '%s\n' "$VERIFY_OUTPUT" | grep -Fq "$EXPECTED_REQ"; then
    echo "ERROR: Designated requirement did not match expected value:" >&2
    echo "  $EXPECTED_REQ" >&2
    exit 1
  fi
fi

echo "Build and signing verification succeeded."
