#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

APP_BUNDLE="$ROOT/Wondernotes.app"
SIGN_IDENTITY="Lecture Notes Local Signing"
EXPECTED_REQ='designated => identifier "com.tony.lecturenotes" and certificate root = H"789e8dfb82fb11707ab7196cb41d2a86f00184bb"'

echo "Compiling LectureNotesApp.swift (with helpers) -> lecture-notes-app..."
swiftc -O -parse-as-library -target arm64-apple-macos26.0 \
  "$ROOT/LectureNotesApp.swift" \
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
  "$ROOT/MainWindowLayout.swift" \
  "$ROOT/MainWindowComponents.swift" \
  "$ROOT/SummaryInspectorView.swift" \
  "$ROOT/LectureLibraryStore.swift" \
  "$ROOT/LectureSearchMatch.swift" \
  "$ROOT/LectureAudioPlayerBar.swift" \
  "$ROOT/SpacesSidebarView.swift" \
  "$ROOT/SettingsWindowController.swift" \
  "$ROOT/LectureNotesPaths.swift" \
  -o "$ROOT/lecture-notes-app"

echo "Compiling LectureRecorder.swift -> lecture-recorder..."
swiftc -O -parse-as-library -target arm64-apple-macos13.0 "$ROOT/LectureRecorder.swift" "$ROOT/LectureNotesPaths.swift" -o "$ROOT/lecture-recorder"

echo "Compiling TranscribeRecording.swift -> transcribe-recording..."
swiftc -O -parse-as-library -target arm64-apple-macos26.0 "$ROOT/TranscribeRecording.swift" "$ROOT/LectureNotesPaths.swift" -o "$ROOT/transcribe-recording"

echo "Compiling SummarizeTranscript.swift -> summarize-transcript..."
swiftc -O -parse-as-library -target arm64-apple-macos26.0 "$ROOT/SummarizeTranscript.swift" -o "$ROOT/summarize-transcript"

echo "Updating Wondernotes.app bundle..."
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

echo "Signing Wondernotes.app with \"$SIGN_IDENTITY\"..."
codesign --force --sign "$SIGN_IDENTITY" "$APP_BUNDLE"

echo "Verifying code signature and designated requirement..."
VERIFY_OUTPUT="$(codesign -dv --requirements - "$APP_BUNDLE" 2>&1)"
printf '%s\n' "$VERIFY_OUTPUT"

if ! printf '%s\n' "$VERIFY_OUTPUT" | grep -Fq "$EXPECTED_REQ"; then
  echo "ERROR: Designated requirement did not match expected value:" >&2
  echo "  $EXPECTED_REQ" >&2
  exit 1
fi

echo "Build and signing verification succeeded."
