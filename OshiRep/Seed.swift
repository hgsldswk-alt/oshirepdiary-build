import Foundation

@MainActor
enum Seed {
    static func fill(_ s: DiaryStore, now: Date = Date()) {
        let ja = L.isJapanese
        let cal = Calendar.current
        let j = Journal(name: L.t("journal.default"))
        var mina = Oshi(name: ja ? "ミナ" : "Mina", tone: .casual, suffix: ja ? "〜だよ✨" : "", callsYou: ja ? "あなた" : "you",
                        frequency: 1, emojis: ["✨", "🎤", "💗"])
        mina.preset = "oshi_a"
        var ren = Oshi(name: ja ? "レン" : "Ren", tone: .butler, suffix: ja ? "〜でございます" : "", callsYou: ja ? "お嬢様" : "my lady",
                       frequency: 1, emojis: ["☕️"])
        ren.preset = "oshi_b"
        s.journals = [j]; s.prefs.journalID = j.id
        if Launch.has("-empty") { s.oshis = []; return }
        s.oshis = [mina, ren]
        s.prefs.replyChoiceMade = true

        let filler = ja
            ? ["コンビニの新作おいしい", "眠い", "#ライブ の余韻がすごい", "推しの新曲リピート中", "#ごはん 作った", "雨だった", "早起きできた", "電車で寝落ち", "推しの配信見た", "今日はがんばった", "#ライブ 次の当落まだかな", "カフェで作業"]
            : ["New snack at the store was great", "So sleepy", "Still buzzing from the #live show", "New song on repeat", "Cooked #dinner", "Rainy day", "Woke up early", "Fell asleep on the train", "Watched the stream", "Worked hard today", "When are #live results out", "Working at a cafe"]
        var notes: [Note] = []
        let today = cal.startOfDay(for: now)
        let day = cal.component(.day, from: now)
        var k = 0
        for back in stride(from: day - 1, through: 1, by: -1) {
            guard let d = cal.date(byAdding: .day, value: -back, to: today) else { continue }
            if back % 9 == 4 { continue }
            for i in 0..<(3 + (back * 7) % 6) {
                let t = d.addingTimeInterval(Double(8 * 3600 + i * 4100 + back * 37))
                var n = Note(journalID: j.id, text: filler[k % filler.count], created: t, hearts: (k * 5) % 9)
                n.tags = n.text.matches(of: /#([^\s#]+)/).map { "#" + $0.1 }
                notes.append(n); k += 1
            }
        }
        func featured(_ text: String, _ minutesAgo: Double, hearts: Int, _ o: Oshi, _ reply: String) {
            var n = Note(journalID: j.id, text: text, created: now.addingTimeInterval(-minutesAgo * 60), hearts: hearts)
            n.tags = text.matches(of: /#([^\s#]+)/).map { "#" + $0.1 }
            n.oshiReplies = [OshiReply(oshiID: o.id, text: reply, kind: .ai, created: n.created.addingTimeInterval(4))]
            notes.append(n)
        }
        featured(ja ? "仕事やっと終わった。今日は長かった" : "Finally done with work. Long day.", 60, hearts: 3, ren,
                 ja ? "お疲れさまでございます。温かいお茶でもいかがですか" : "Welcome back, my lady. Shall I make you some tea?")
        featured(ja ? "ライブ最高だった…！アンコールで泣いた #ライブ" : "The show was amazing… cried at the encore #live", 1, hearts: 12, mina,
                 ja ? "来てくれてありがとう！あなたの声、ちゃんと届いてたよ✨" : "Thanks for coming! I heard you singing along ✨")
        s.notes = notes
    }
}
