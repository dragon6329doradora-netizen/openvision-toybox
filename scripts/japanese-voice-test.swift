// Run by the IPA build: a wrong pattern stops the build instead of failing on the glasses.
import Foundation

var failures = 0
func check(_ ok: Bool, _ name: String) { if !ok { failures += 1; print("FAIL: \(name)") } }
typealias J = JapaneseVoice

for t in ["OKビジョン", "オッケービジョン、今日の天気は", "Ok Vision 明日の予定", "オーケー ビジョン"] { check(J.wakeRange(in: t) != nil, "wake \(t)") }
for t in ["テレビジョンを見た", "ビジョンが大事", "今日はOKです"] { check(J.wakeRange(in: t) == nil, "not wake \(t)") }
check(J.afterWakeWord("OKビジョン、今日の天気は？") == "今日の天気は", "after wake")
for t in ["ストップ", "OKビジョン、止めて", "会話を終了して", "もういいよ", "静かにしてください"] { check(J.isStop(t), "stop \(t)") }
for t in ["タイマーを止めて", "録音を終了して", "ストップウォッチとは何", "雨が止まってるか教えて"] { check(!J.isStop(t), "not stop \(t)") }
for t in ["録音開始", "録音を始めて", "録音してください", "議事録を取って", "OKビジョン、文字起こしを開始して"] { check(J.isRecordingStart(t), "rec \(t)") }
for t in ["録音して大丈夫か聞いて", "録音を終了して", "明日の会議で録音するのを思い出させて"] { check(!J.isRecordingStart(t), "not rec \(t)") }
check(J.textBeforeRecordingStop("金曜に作業します。録音を終了して。") == "金曜に作業します", "rec stop")
check(J.textBeforeRecordingStop("以上です。OKビジョン、録音終了") == "以上です", "rec stop wake")
check(J.textBeforeRecordingStop("録音を終了してから片付けます") == nil, "rec stop mid")
for t in ["写真を撮って", "これは何？", "これ何", "これを読んで", "何て書いてある", "目の前のものを教えて"] { check(J.isPhotoRequest(t), "photo \(t)") }
for t in ["明日の天気は", "これからの予定", "何時ですか"] { check(!J.isPhotoRequest(t), "not photo \(t)") }
for t in ["写真を撮って", "写真だけ撮って", "写真撮っておいて", "撮影して", "OKビジョン、これを撮って"] { check(J.isPhotoOnly(t), "photo only \(t)") }
for t in ["写真を撮って、これは何", "これを読んで", "写真を撮って説明して", "昨日撮った写真の話"] { check(!J.isPhotoOnly(t), "not photo only \(t)") }
for t in ["新しい話題", "話題を変えて", "リセットして"] { check(J.isNewTopic(t), "topic \(t)") }
check(!J.isNewTopic("パスワードをリセットして"), "not topic")
for t in ["はい", "はい、実行して", "オッケー", "許可します"] { check(J.isYes(t) == true, "yes \(t)") }
for t in ["いいえ", "やめて", "はいじゃない", "いいえ、実行しないで", "よくない"] { check(J.isYes(t) == false, "no \(t)") }
check(J.isYes("yes") == nil, "english yes")
J.wakePhrases = ["OKビジョン", "ヘイジャービス", "ねえキリちゃん", "OKトイボックス"]
func who(_ t: String) -> Int? { J.wakeMatch(in: t)?.index }
for t in ["OKビジョン", "ok vision", "オッケービジョン、天気は"] { check(who(t) == 0, "name 0 \(t)") }
for t in ["ヘイジャービス", "Hey ジャービス 天気は", "へい、じゃーびす", "ヘイ ジャビス"] { check(who(t) == 1, "name 1 \(t)") }
for t in ["ねえキリちゃん", "ねぇきりちゃん、写真を撮って", "ねーキリちゃん"] { check(who(t) == 2, "name 2 \(t)") }
check(who("オーケー、トイボックス") == 3, "name 3")
for t in ["ジャービスは映画です", "キリンちゃん", "ねえ今日は切り上げよう", "トイボックスを片付けて"] { check(who(t) == nil, "no name \(t)") }
check(J.afterWakeWord("ねぇキリちゃん、明日の予定は？") == "明日の予定は", "after name")
check(J.isStop("ヘイジャービス、ストップ"), "stop with name")
check(J.isPhotoOnly("ねえキリちゃん、写真を撮って"), "photo with name")
J.wakePhrases = ["ヘイジャービス"]
check(J.wakeRange(in: "OKビジョン") == nil, "switched-off name")
for t in ["OK", "ねえ", "きり"] { check(!J.isUsableWakePhrase(t), "too short \(t)") }
check(J.isUsableWakePhrase("キリちゃん") && J.isUsableWakePhrase("ジャービス"), "long enough")
print(failures == 0 ? "Japanese commands: all passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
