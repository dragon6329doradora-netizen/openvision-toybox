// TOYBOX customization - JapaneseVoice.swift
// Japanese wake word and spoken-command matching. Pure text logic, no audio or UI.
//
// Japanese has no spaces between words, so the word-based English matchers can't be reused.
// Commands that change state (stop, record, new topic) must be the WHOLE utterance, so
// "タイマーを止めて" or "録音して大丈夫か聞いて" is still sent to the AI as an ordinary request.

import Foundation

enum JapaneseVoice {

    // MARK: - Wake word

    /// Names the assistant answers to, set from the settings. Only touched on the main thread.
    static var wakePhrases: [String] = ["OKビジョン"] {
        didSet { if wakePhrases != oldValue { wakePatterns = wakePhrases.map(wakePattern) } }
    }
    private static var wakePatterns = ["OKビジョン"].map(wakePattern)

    private static let okSpellings = "(?:ok|o\\.k\\.|okay|オーケー|オッケー|オーケイ|オッケイ|おっけー|おーけー|ヘイ|へい|hey)"
    private static let heySpellings = "(?:hey|ヘイ|へい|ヘーイ|へーい|ヘー|へー)"
    private static let visionSpellings = "(?:vision|ビジョン|ヴィジョン|びじょん)"
    private static let gap = "[\\s、,。.・]*"

    /// Short names would be heard in ordinary talk all the time.
    static func isUsableWakePhrase(_ phrase: String) -> Bool { letters(phrase).count >= 4 }

    static func isVision(_ phrase: String) -> Bool {
        phrase.range(of: visionSpellings, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func letters(_ phrase: String) -> [Character] {
        phrase.filter { $0.isLetter || $0.isNumber || $0 == "ー" }.map { $0 }
    }

    /// Accepts the spellings the recognizer may choose: hiragana or katakana, small or long
    /// vowels, pauses between words, "OK" and "Hey" in Latin letters or kana.
    private static func wakePattern(_ phrase: String) -> String {
        var rest = phrase.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        var parts: [String] = []
        let latinNext = "(?![a-z])"
        if let r = rest.range(of: "^(?:okay|ok|オーケー|オッケー|オーケイ|オッケイ|おっけー|おーけー)", options: .regularExpression) {
            parts.append(okSpellings)
            rest.removeSubrange(r)
        } else if let r = rest.range(of: "^(?:hey" + latinNext + "|ヘイ|へい)", options: .regularExpression) {
            parts.append(heySpellings)
            rest.removeSubrange(r)
        }
        if let r = rest.range(of: "(?:vision|ビジョン|ヴィジョン|びじょん)", options: .regularExpression),
           letters(String(rest[..<r.lowerBound])).isEmpty, letters(String(rest[r.upperBound...])).isEmpty {
            parts.append(visionSpellings)
        } else {
            parts += letters(rest).map(spellings)
        }
        return parts.joined(separator: gap)
    }

    private static let sameSound: [(String, String)] = [
        ("あぁアァ", "ー"), ("いぃイィ", "ー"), ("うぅウゥ", "ー"), ("えぇエェ", "ー"), ("おぉオォ", "ー"),
    ]

    private static func spellings(_ c: Character) -> String {
        if c == "ー" { return "[ーぁ-おァ-オ]?" }
        for (vowels, long) in sameSound where vowels.contains(c) { return "[" + vowels + long + "]" }
        if "っッ".contains(c) { return "[っッ]?" }
        let s = String(c)
        let hira = s.applyingTransform(.hiraganaToKatakana, reverse: true) ?? s
        let kata = s.applyingTransform(.hiraganaToKatakana, reverse: false) ?? s
        if hira != kata, hira.count == 1, kata.count == 1 { return "[" + hira + kata + "]" + "ー?" }
        return NSRegularExpression.escapedPattern(for: s)
    }

    static func wakeRange(in text: String) -> Range<String.Index>? { wakeMatch(in: text)?.range }

    /// Which of `wakePhrases` was said, and where. The earliest one wins.
    static func wakeMatch(in text: String) -> (index: Int, range: Range<String.Index>)? {
        wakePatterns.enumerated().compactMap { index, pattern in
            text.range(of: pattern, options: [.regularExpression, .caseInsensitive]).map { (index, $0) }
        }.min { $0.1.lowerBound < $1.1.lowerBound }
    }

    static func afterWakeWord(_ text: String) -> String? {
        guard let range = wakeRange(in: text) else { return nil }
        return String(text[range.upperBound...]).trimmingCharacters(in: edges)
    }

    private static let edges = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "、。，．,.！？!?・"))

    // MARK: - Whole-utterance matching

    /// Wake word, spaces, punctuation and politeness removed.
    static func core(_ text: String) -> String {
        var s = afterWakeWord(text) ?? text
        s = s.lowercased().replacingOccurrences(of: "[\\s\\p{P}]+", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "^(?:えっと|えーと|じゃあ|じゃ|では|ちょっと|もう一回)+", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "(?:ください|下さい|お願いします|お願い|おねがい|ね|よ)+$", with: "", options: .regularExpression)
        return s
    }

    private static func matches(_ text: String, _ pattern: String) -> Bool {
        core(text).range(of: "^(?:" + pattern + ")$", options: .regularExpression) != nil
    }

    private static let start = "(?:開始|スタート|始めて|はじめて|オン)(?:して)?"
    private static let stop = "(?:終了|停止|ストップ|止めて|とめて|やめて|終わって|終わり|おわり|オフ)(?:して)?"

    /// Stop talking / end the conversation.
    static func isStop(_ text: String) -> Bool {
        matches(text, "ストップ|止めて|とめて|止まって|やめて|静かに(?:して)?|黙って|もういい|おしまい|終了(?:して)?|会話を?(?:は)?" + stop)
    }

    static func isNewTopic(_ text: String) -> Bool {
        matches(text, "新しい(?:話題|会話|チャット)(?:に(?:して|変えて))?|(?:話題|話)を?変えて|(?:会話を?)?リセット(?:して)?")
    }

    private static let recordingNoun = "(?:録音|議事録|文字起こし|会議メモ|会議の?録音)"

    static func isRecordingStart(_ text: String) -> Bool {
        matches(text, recordingNoun + "を?(?:" + start + "|して|取って|とって)|会議を?録音(?:して)?")
    }

    static func isLiveStart(_ text: String) -> Bool {
        matches(text, "(?:ライブ|ビデオ|ライブ映像|映像)(?:モード)?を?" + start)
    }

    static func isLiveStop(_ text: String) -> Bool {
        matches(text, "(?:ライブ|ビデオ|ライブ映像|映像)(?:モード)?を?" + stop)
    }

    /// Recording ends when the transcript ENDS with e.g. "録音を終了して". Returns the text before it.
    static func textBeforeRecordingStop(_ text: String) -> String? {
        let pattern = "(?:録音|議事録|文字起こし|会議メモ)[\\s、]*(?:を|は)?[\\s、]*" + stop
            + "(?:ください|下さい|お願いします|お願い|ね)?[\\s\\p{P}]*$"
        guard let range = text.range(of: pattern, options: .regularExpression) else { return nil }
        var before = String(text[..<range.lowerBound])
        if let wake = wakeRange(in: before),
           before[wake.upperBound...].trimmingCharacters(in: edges).isEmpty {
            before = String(before[..<wake.lowerBound])
        }
        return before.trimmingCharacters(in: edges)
    }

    // MARK: - Photo questions

    private static let takePhoto = "写真を?(?:撮って|とって|取って)"
    private static let photoPattern = takePhoto
        + "|(?:これ|この|それ)(?:は|って|を)?(?:何|なに|なん)(?:です|だ|？|\\?|$)"
        + "|(?:これ|ここ|この文字|この看板|この紙)を?(?:見て|みて|読んで|よんで|訳して|翻訳)"
        + "|(?:何|なに)が(?:見える|見えてる|見えている|写ってる)"
        + "|(?:何|なん)て書いて|目の前の?(?:もの|物|これ|にある|に何)|今見(?:てる|ている)(?:もの|物)"

    static func isPhotoRequest(_ text: String) -> Bool {
        let s = (afterWakeWord(text) ?? text).replacingOccurrences(of: "[\\s、。]+", with: "", options: .regularExpression)
        return s.range(of: photoPattern, options: .regularExpression) != nil
    }

    /// Just take and keep a photo, with no question for the AI. Must be the whole utterance:
    /// "写真を撮って、これは何" is a question.
    static func isPhotoOnly(_ text: String) -> Bool {
        matches(text, "(?:写真|しゃしん)(?:だけ|のみ)?を?(?:撮って|とって|取って|撮影(?:して)?|保存(?:して)?)(?:おいて|保存して)?|撮影(?:して)?|(?:これ|ここ)を?(?:撮って|撮影して)(?:おいて)?")
    }

    /// The question that goes with a photo, without the "take a photo" wording.
    static func photoPrompt(_ text: String) -> String {
        var s = afterWakeWord(text) ?? text
        s = s.replacingOccurrences(of: takePhoto + "(?:ください|下さい|、|。|\\s)*", with: "", options: .regularExpression)
            .trimmingCharacters(in: edges)
        if s.count < 2 { s = "目の前に写っている主なものは何？特徴も短く教えて" }
        return "添付画像は、いまメガネで見ている景色です。画像をよく見て、日本語で短く具体的に答えてください。質問：" + s
    }

    // MARK: - Yes / no (Hermes asks before risky actions)

    /// nil when the reply isn't Japanese. Anything unclear is a no.
    static func isYes(_ text: String) -> Bool? {
        guard containsJapanese(text) else { return nil }
        return matches(text, "はい|うん|いい|いいです|オーケー|オッケー|許可(?:します|する|して)?|承認(?:します|する|して)?|実行して|進めて|はい(?:実行して|進めて|許可します|いいです)")
    }

    static func containsJapanese(_ text: String) -> Bool {
        text.range(of: "[\\p{Hiragana}\\p{Katakana}\\p{Han}]", options: .regularExpression) != nil
    }

    // MARK: - Default instructions

    static let defaultInstructions = "必ず自然な日本語で答えてください。音声で読み上げるので、1〜3文で短く、記号・箇条書き・URLは使わないでください。文章を代わりに書くときの一人称は「私」にしてください。"
}
