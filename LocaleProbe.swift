import Foundation
import Speech

@main
struct LocaleProbe {
    static func main() async {
        print("SpeechTranscriber.isAvailable:", SpeechTranscriber.isAvailable)
        let locales = await SpeechTranscriber.supportedLocales
        print("supportedLocales count:", locales.count)
        for loc in locales.sorted(by: { $0.identifier < $1.identifier }) {
            print("SUPPORTED:", loc.identifier)
        }
        let candidates = [
            "en-US", "en-GB", "en-HK",
            "zh-Hant-HK", "zh-Hant", "zh-TW", "zh-HK",
            "yue-Hant-HK", "yue-HK", "zh-Hans", "zh-CN",
            "cmn-Hant-HK", "cmn-Hans-CN"
        ]
        print("--- equivalent checks ---")
        for id in candidates {
            let locale = Locale(identifier: id)
            if let eq = await SpeechTranscriber.supportedLocale(equivalentTo: locale) {
                print("EQ:", id, "->", eq.identifier)
            } else {
                print("EQ:", id, "-> nil")
            }
        }
    }
}
