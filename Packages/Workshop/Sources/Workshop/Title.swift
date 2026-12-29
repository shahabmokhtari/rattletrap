import Foundation
import Synchronization

/// Makes a file name fit to be read out loud: "end_call_tone_cept" becomes "End Call Tone Europe".
/// The real file name stays one hover away.
public enum Title {
    /// Labels for machines: builds, devices, dates, render settings.
    nonisolated(unsafe) private static let codes = try! Regex("^(EncoreInfinitum|ML|FPO|SAE|Announce|[DJb]\\d{2,3}|(?=[0-9A-F]*\\d)[0-9A-F]{8,}|[vV]\\d{1,2}|\\d{6,8})$").ignoresCase()
    /// Initials of the team a file belongs to: "KNMac", "PXPeople", "msosndSort", "MU_Out".
    nonisolated(unsafe) private static let owner = try! Regex("^(msosnd(?=[A-Z])|(?!MIDI)[A-Z]{2,3}(?=[A-Z][a-z])|[A-Z]{2,3}\\d?_(?=[A-Za-z])|vc~|ax_|(rt|dt)-)")
    private static let spelled: [String: String] = [
        "cept": "Europe", "uk": "UK", "hk": "Hong Kong", "aus": "Australia", "jbl": "JBL", "fx": "FX", "midi": "MIDI", "airdrop": "AirDrop", "cmdbar": "Toolbar", "dtmf": "Dial Tone", "ansi": "America",
        "carplay": "CarPlay", "siri": "Siri", "fmd": "Find My", "ii": "II", "3m": "3 Minutes", "10s": "10 Seconds", "usb": "USB",
    ]
    private static let small: Set<String> = ["a", "an", "and", "at", "in", "is", "of", "on", "or", "the", "to"]
    /// Words that developers write without a space between them.
    private static let glued: Set<String> = [
        "ax", "load", "complete", "no", "new", "mail", "sent", "error", "call", "waiting", "ring", "shop", "confirm", "touch", "down", "up", "timer",
        "start", "stop", "page", "flip", "key", "press", "click", "button", "lock", "un", "open", "close", "voice", "end", "camera", "shutter", "photo",
        "ringtone", "ringback", "tone", "sound", "alert", "message", "receive", "received", "send", "success", "fail", "failed", "low", "high", "battery",
    ]

    private static let known = Mutex<[String: String]>([:])
    /// The same, remembered: lists ask for thousands of names at a time.
    static func of(_ file: String) -> String {
        if let t = known.withLock({ $0[file] }) { return t }
        let t = plain(file)
        known.withLock { $0[file] = t }
        return t
    }

    public static func plain(_ file: String) -> String {
        // Two proper words with a hyphen are a name: "Tri-Tone".
        if file.wholeMatch(of: #/\p{Lu}\p{Ll}+-\p{Lu}\p{Ll}+/#) != nil { return file }
        var s = file.replacing(owner, with: "")
        // A name somebody wrote for people is left alone, apart from the codes in it.
        let written = s.contains(" ")
        s = s.replacing(#/[-_][Aa]nnounce$/#, with: "").replacingOccurrences(of: "~", with: " ")
        var words = s.split { $0 == " " || $0 == "_" || (!written && $0 == "-") }.map(String.init).filter { $0.wholeMatch(of: codes) == nil }
        if !written {
            words = words.flatMap { w in
                w.replacing(#/(\d)to(\d)/#) { "\($0.1) to \($0.2)" }
                    .replacing(#/(\p{Ll}|\d)(?=\p{Lu})/#) { "\($0.1) " }.replacing(#/(\p{Lu})(?=\p{Lu}\p{Ll})/#) { "\($0.1) " }
                    .replacing(#/(\p{L}\p{Ll})(?=\d)/#) { "\($0.1) " }.replacing(#/(\d)(?=\p{L}{3})/#) { "\($0.1) " }
                    .replacing(#/(\p{L})\.(?=\p{L}|\d)/#) { "\($0.1) " }
                    .split(separator: " ").map(String.init)
            }
            // Catalogue numbers at the end say nothing: "seagulls-chatting-385".
            if words.count > 1, let n = words.last, n.count >= 3, n.allSatisfy(\.isNumber) { words.removeLast() }
            words = words.flatMap { $0.count > 5 && $0.allSatisfy(\.isLowercase) ? split($0) : [$0] }
        }
        let isIntro = words.first?.lowercased() == "intro"
        let out = words.enumerated().map { i, w -> String in
            let low = w.lowercased()
            if isIntro, i == 1, low.count == 2, let language = Locale(identifier: "en").localizedString(forLanguageCode: low) { return language }
            if written { return w }
            if let s = spelled[low] { return s }
            if i > 0, i < words.count - 1, small.contains(low) { return low }
            return w.prefix(1).uppercased() + w.dropFirst()
        }.joined(separator: " ")
        // Too little left to be a name. A short name of its own, such as "A1" or one in Chinese, was never the problem.
        if out.count(where: \.isLetter) < 3 { return file.isEmpty || file.count > 12 ? "Unnamed Sound" : file }
        return out
    }

    /// Takes a word apart if it is nothing but words from the list: "axloadcomplete".
    private static func split(_ w: String) -> [String] {
        func cut(_ rest: Substring) -> [String]? {
            if rest.isEmpty { return [] }
            for n in stride(from: rest.count, through: 2, by: -1) where glued.contains(String(rest.prefix(n))) {
                if let tail = cut(rest.dropFirst(n)) { return [String(rest.prefix(n))] + tail }
            }
            return nil
        }
        guard let words = cut(w[...]), words.count > 1, words.first != "un" else { return [w] }
        return words.first == "ax" ? Array(words.dropFirst()) : words
    }
}
