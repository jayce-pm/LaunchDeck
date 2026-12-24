import Foundation

enum AppSourceCategory: String, Codable, Hashable {
    case userApplications
    case homeApplications
    case systemApplications
    case systemUtilities

    var priority: Int {
        switch self {
        case .userApplications: return 0
        case .homeApplications: return 1
        case .systemApplications: return 2
        case .systemUtilities: return 3
        }
    }

    var displayLabel: String {
        switch self {
        case .userApplications: return "应用程序"
        case .homeApplications: return "用户应用"
        case .systemApplications: return "系统应用"
        case .systemUtilities: return "实用工具"
        }
    }
}

struct AppItem: Identifiable, Hashable, Codable {
    let id: String // Canonical standardized path
    let name: String // Localized display name
    let englishName: String // Filename without .app
    let bundleIdentifier: String?
    let path: String
    let category: AppSourceCategory
    let searchKey: String

    var url: URL {
        URL(fileURLWithPath: path)
    }

    static func makeSearchKey(name: String, englishName: String, bundleID: String?) -> String {
        var parts: [String] = [
            name.lowercased(),
            englishName.lowercased()
        ]
        if let bundleID = bundleID?.lowercased() {
            parts.append(bundleID)
        }

        // Add Pinyin full string and initials for Chinese app names
        let mutable = NSMutableString(string: name) as CFMutableString
        if CFStringTransform(mutable, nil, kCFStringTransformToLatin, false),
           CFStringTransform(mutable, nil, kCFStringTransformStripDiacritics, false) {
            let latin = (mutable as String).lowercased()
            let words = latin.split { !$0.isLetter && !$0.isNumber }
            let joined = words.joined()
            let initials = words.compactMap { $0.first }.map(String.init).joined()
            if !joined.isEmpty {
                parts.append(joined)
            }
            if !initials.isEmpty {
                parts.append(initials)
            }
        }

        // Add English initials (e.g. "Visual Studio Code" -> "vsc")
        let engWords = englishName.lowercased().split { !$0.isLetter && !$0.isNumber }
        let engInitials = engWords.compactMap { $0.first }.map(String.init).joined()
        if engInitials.count >= 2 {
            parts.append(engInitials)
        }

        return parts.joined(separator: " ")
    }

    func matches(query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.isEmpty { return true }
        let terms = trimmed.split(separator: " ")
        return terms.allSatisfy { searchKey.contains($0) }
    }
}
