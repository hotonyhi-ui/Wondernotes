#!/usr/bin/env python3
"""Patch LectureNotesApp.swift to add the Qwen mixed-language picker option."""
from pathlib import Path
import sys

path = Path(__file__).resolve().parent / "LectureNotesApp.swift"
text = path.read_text()
if "qwen_yue_en" in text:
    print("Already patched")
    sys.exit(0)

old_preferred = """    /// Preferred picker entries. Only those supported by SpeechTranscriber on this Mac are shown.
    private var preferredLanguageOptions: [LanguageOption] {
        [
            LanguageOption(title: "English", localeIdentifier: "en_US"),
            LanguageOption(title: "Cantonese", localeIdentifier: "yue_CN"),
            LanguageOption(title: "Chinese (Hong Kong)", localeIdentifier: "zh_HK"),
            LanguageOption(title: "Chinese (Taiwan)", localeIdentifier: "zh_TW"),
            LanguageOption(title: "Mandarin (Simplified)", localeIdentifier: "zh_CN"),
        ]
    }"""

new_preferred = """    /// Preferred Apple Speech picker entries. Only those supported by SpeechTranscriber on this Mac are shown.
    private var preferredLanguageOptions: [LanguageOption] {
        [
            LanguageOption(title: "English", localeIdentifier: "en_US"),
            LanguageOption(title: "Cantonese", localeIdentifier: "yue_CN"),
            LanguageOption(title: "Chinese (Hong Kong)", localeIdentifier: "zh_HK"),
            LanguageOption(title: "Chinese (Taiwan)", localeIdentifier: "zh_TW"),
            LanguageOption(title: "Mandarin (Simplified)", localeIdentifier: "zh_CN"),
        ]
    }

    /// Local Qwen3-ASR option for mixed English + Cantonese. Always offered; does not use Apple Speech.
    private var qwenLanguageOption: LanguageOption {
        LanguageOption(title: "Mixed English & Cantonese (Qwen)", localeIdentifier: "qwen_yue_en")
    }"""

if old_preferred not in text:
    print("preferredLanguageOptions block not found", file=sys.stderr)
    sys.exit(1)
text = text.replace(old_preferred, new_preferred, 1)

old_populate_body = """        let saved = UserDefaults.standard.string(forKey: languageDefaultsKey) ?? defaultLocaleIdentifier
        let options = preferredLanguageOptions.filter { supportedIds.contains($0.localeIdentifier) }
        let finalOptions = options.isEmpty
            ? [LanguageOption(title: "English", localeIdentifier: defaultLocaleIdentifier)]
            : options

        languagePopup.removeAllItems()
        for option in finalOptions {
            languagePopup.addItem(withTitle: option.title)
            languagePopup.lastItem?.representedObject = option.localeIdentifier
        }

        if let idx = finalOptions.firstIndex(where: { $0.localeIdentifier == saved }) {
            languagePopup.selectItem(at: idx)
        } else if let idx = finalOptions.firstIndex(where: { $0.localeIdentifier == defaultLocaleIdentifier }) {
            languagePopup.selectItem(at: idx)
        } else {
            languagePopup.selectItem(at: 0)
        }
        persistSelectedLanguage()"""

new_populate_body = """        let saved = UserDefaults.standard.string(forKey: languageDefaultsKey) ?? defaultLocaleIdentifier
        var options = preferredLanguageOptions.filter { supportedIds.contains($0.localeIdentifier) }
        if options.isEmpty {
            options = [LanguageOption(title: "English", localeIdentifier: defaultLocaleIdentifier)]
        }
        // Keep Apple choices first (English default), then add the local Qwen mixed option.
        if !options.contains(where: { $0.localeIdentifier == qwenLanguageOption.localeIdentifier }) {
            options.append(qwenLanguageOption)
        }
        let finalOptions = options

        languagePopup.removeAllItems()
        for option in finalOptions {
            languagePopup.addItem(withTitle: option.title)
            languagePopup.lastItem?.representedObject = option.localeIdentifier
        }

        if let idx = finalOptions.firstIndex(where: { $0.localeIdentifier == saved }) {
            languagePopup.selectItem(at: idx)
        } else if let idx = finalOptions.firstIndex(where: { $0.localeIdentifier == defaultLocaleIdentifier }) {
            languagePopup.selectItem(at: idx)
        } else {
            languagePopup.selectItem(at: 0)
        }
        persistSelectedLanguage()"""

if old_populate_body not in text:
    print("populateLanguagePopup body not found", file=sys.stderr)
    sys.exit(1)
text = text.replace(old_populate_body, new_populate_body, 1)
path.write_text(text)
print("Patched", path)
print("qwen option present:", "qwen_yue_en" in text)
