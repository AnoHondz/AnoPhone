import Foundation

enum PairingHostLabel {
    private static let letters = Array("ABCDEFGHJKLMNPQRSTUVWXYZ")
    private static let key = "skyphone.pairingLabel"

    @MainActor static func load(from defaults: UserDefaults = .standard) -> String {
        if let suffix = defaults.string(forKey:key), suffix.count == 3,
           suffix.allSatisfy({ letters.contains($0) }) {
            return "SkyPhone " + suffix
        }
        let suffix = String((0..<3).map { _ in letters.randomElement()! })
        defaults.set(suffix,forKey:key)
        return "SkyPhone " + suffix
    }
}
