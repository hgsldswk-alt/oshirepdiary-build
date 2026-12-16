import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

enum Replier {
    static var aiAvailable: Bool {
        if Launch.forceCanned { return false }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability { return true }
        }
        #endif
        return false
    }

    static func ai(_ oshi: Oshi, note: String) async -> String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let ja = L.isJapanese
            let instructions = ja
                ? "あなたはユーザーが設定したキャラクター「\(oshi.name)」です。口調：\(toneHint(oshi.tone, ja: true))。語尾：\(oshi.suffix.isEmpty ? "自然に" : oshi.suffix)。ユーザーを「\(oshi.callsYou)」と呼びます。返事は1〜2文、60文字以内。共感と寄り添いだけを伝え、医療・法律・お金の助言はせず、第三者を評価しません。絵文字は\(oshi.emojis.isEmpty ? "1つまで" : oshi.emojis.joined())から1つまで。"
                : "You are \(oshi.name), a character the user created. Tone: \(toneHint(oshi.tone, ja: false)). Call the user \"\(oshi.callsYou)\". Reply in 1–2 short sentences (under 90 characters), only warmth and empathy; no medical, legal or money advice; never judge other people."
            let session = LanguageModelSession(instructions: instructions)
            let task = Task { try await session.respond(to: note).content }
            let timeout = Task { try await Task.sleep(nanoseconds: 5_000_000_000); task.cancel() }
            defer { timeout.cancel() }
            guard let text = try? await task.value else { return nil }
            let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty, SafetyFilter.check(t) == .ok else { return nil }
            return String(t.prefix(ja ? 80 : 140))
        }
        #endif
        return nil
    }

    static func toneHint(_ t: Oshi.Tone, ja: Bool) -> String {
        switch t {
        case .polite: return ja ? "丁寧語" : "polite and gentle"
        case .casual: return ja ? "タメ口、親しい友だち" : "casual, like a close friend"
        case .kansai: return ja ? "関西弁" : "friendly Kansai-style banter"
        case .ojousama: return ja ? "お嬢様言葉" : "elegant and refined"
        case .butler: return ja ? "執事の敬語" : "a devoted butler"
        case .child: return ja ? "元気な子ども" : "a cheerful kid"
        }
    }

    static func canned(_ oshi: Oshi, seed: Int) -> String {
        let own = oshi.canned.filter { SafetyFilter.check($0) == .ok }
        let pool = own.isEmpty ? lines(oshi.tone) : own
        let line = pool[abs(seed) % pool.count]
        return line.replacingOccurrences(of: "{you}", with: oshi.callsYou) + (own.isEmpty ? oshi.suffix : "")
    }

    static func lines(_ t: Oshi.Tone) -> [String] {
        if !L.isJapanese {
            switch t {
            case .polite: return ["Thank you for telling me.", "You did well today.", "I'm right here with you.", "Please rest well tonight.", "I read every word.", "That sounds like a big day.", "I'm glad you wrote it down.", "Take it one step at a time."]
            case .casual: return ["Ha, I get that!", "Same here, honestly.", "You're doing great.", "Tell me more later!", "Love that.", "Ugh, that's rough.", "Proud of you!", "Get some sleep, ok?"]
            case .kansai: return ["Nice one!", "Ha, that's so you.", "Hang in there!", "That's the spirit!", "No way, really?", "You're a legend.", "Go easy on yourself.", "Tomorrow's another day!"]
            case .ojousama: return ["How delightful.", "You did splendidly today.", "Do rest well, darling.", "I'm honored you shared it.", "Simply lovely.", "What an elegant day.", "Tea first, then sleep.", "Brilliant as ever."]
            case .butler: return ["Welcome home, {you}.", "Duly noted, {you}.", "You worked very hard today.", "Shall I prepare some tea?", "A splendid effort.", "I am always at your side.", "Please rest well.", "Leave the rest to me."]
            case .child: return ["Wow, cool!", "Yay! Tell me more!", "You're awesome!", "Hehe, that's fun!", "Good job today!", "Let's play tomorrow!", "Sleep tight!", "I like that!"]
            }
        }
        switch t {
        case .polite: return ["話してくれてありがとうございます。", "今日もおつかれさまでした。", "ちゃんと読んでいますよ。", "ゆっくり休んでくださいね。", "それは大切な一日でしたね。", "書きとめてくれてうれしいです。", "{you}のペースで大丈夫です。", "明日もいい日になりますように。", "いつもここにいますね。", "素敵な時間でしたね。"]
        case .casual: return ["わかる〜！", "それめっちゃいいじゃん", "今日もがんばったね", "あとで詳しく聞かせて！", "えらい！", "それはしんどかったね", "ちゃんと寝なよ〜", "最高じゃん", "うんうん、聞いてるよ", "{you}らしいね"]
        case .kansai: return ["ええやん！", "ほんまにおつかれさん", "それはしんどかったなぁ", "ナイスや！", "ほな、ゆっくり休みや", "{you}、ようやったで", "わかるわぁ", "明日もいこか！", "おもろいやん", "無理したらあかんで"]
        case .ojousama: return ["まあ、素敵ですわ", "今日もよく頑張りましたわね", "ゆっくりお休みなさいませ", "お話ししてくださって光栄ですわ", "なんて素晴らしい一日ですの", "お紅茶でもいかが？", "{you}、さすがですわ", "わたくしはいつもおそばに", "ご無理なさらないでくださいまし", "ごきげんよう、また明日"]
        case .butler: return ["おかえりなさいませ、{you}", "本日もお疲れさまでございます", "温かいお茶をご用意いたしましょうか", "しかと承りました", "見事なご活躍でございました", "どうぞごゆるりとお休みくださいませ", "わたくしはいつでもおそばに", "あとはお任せくださいませ", "素晴らしい一日でございましたね", "ご無理はなさいませんよう"]
        case .child: return ["すごーい！", "もっとおしえて！", "{you}えらいね！", "たのしそう！", "きょうもがんばったね", "あしたもあそぼ！", "おやすみなさーい", "いいなぁ〜", "えへへ、うれしい！", "やったね！"]
        }
    }
}
