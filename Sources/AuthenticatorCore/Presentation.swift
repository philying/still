import Foundation

public enum AdaptiveLayout: Equatable, Sendable {
    case compact, expanded
    public static func resolve(width: Double, accessibility: Bool) -> AdaptiveLayout {
        width >= 640 && !accessibility ? .expanded : .compact
    }
}

public enum AppLanguage: String, CaseIterable, Sendable {
    case system, chinese, english
    public func localeIdentifier(preferred: [String]) -> String {
        switch self {
        case .chinese: "zh-Hans"
        case .english: "en"
        case .system: preferred.first?.lowercased().hasPrefix("zh") == true ? "zh-Hans" : "en"
        }
    }
}
