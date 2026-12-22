import Foundation

struct AnoRoutine: Identifiable, Equatable {
    let id: String
    let title: String
    let symbol: String
    let value: String

    static let links: [Self] = [
        .init(id: "aws", title: "Resume AWS learning", symbol: "book", value: "https://www.udemy.com/home/my-courses/learning/"),
        .init(id: "portfolio", title: "My engineering portfolio", symbol: "laptopcomputer", value: "https://dev.anowebstudio.com/"),
        .init(id: "studio", title: "Ano Web Studio", symbol: "globe", value: "https://anowebstudio.com/"),
        .init(id: "github", title: "My GitHub projects", symbol: "chevron.left.forwardslash.chevron.right", value: "https://github.com/AnoHondz")
    ]
    static let voicePrompts: [Self] = [
        .init(id: "agenda", title: "Morning check", symbol: "sun.max", value: "Open Calendar and summarize my next events. Do not change or send anything."),
        .init(id: "study", title: "Study session", symbol: "book.closed", value: "Open Udemy so I can continue my AWS course. Stop when it is open."),
        .init(id: "gym", title: "Gym", symbol: "figure.strengthtraining.traditional", value: "Open my workout app, if available. Show my recent workout without editing it."),
        .init(id: "test", title: "Test phone control", symbol: "plus.forwardslash.minus", value: "Open Calculator and tap seven, then stop.")
    ]
}

enum AnoFocusClock {
    static func remaining(deadline: Double, now: Double) -> Int {
        let delta = deadline - now
        guard delta.isFinite && delta > 0 else { return 0 }
        return Int(min(86400, ceil(delta)))
    }

    static func label(seconds: Int) -> String {
        let value = max(0, seconds)
        return String(format: "%02d:%02d", value / 60, value % 60)
    }
}

/// Allow-listed, deterministic local commands. Unknown sentences never execute.
enum AnoLocalCommand: Equatable {
    case startFocus(Int)
    case stopFocus
    case openLink(String)

    static func parse(_ input: String) -> Self? {
        let words = input.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let normalized = words.joined(separator: " ")
        switch normalized {
        case "stop timer", "stop focus", "cancel timer": return .stopFocus
        case "open aws", "open udemy", "resume aws": return .openLink("aws")
        case "open portfolio", "my portfolio": return .openLink("portfolio")
        case "open studio", "open ano web studio": return .openLink("studio")
        case "open github", "my projects": return .openLink("github")
        default: break
        }
        if words.count == 4,
           words[0] == "start",
           let minutes = Int(words[1]), [15, 25, 45].contains(minutes),
           ["minute", "minutes", "min"].contains(words[2]),
           ["timer", "focus"].contains(words[3]) {
            return .startFocus(minutes)
        }
        return nil
    }
}
