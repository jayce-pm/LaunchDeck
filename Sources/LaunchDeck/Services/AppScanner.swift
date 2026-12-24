import AppKit
import Foundation

enum AppScanner {
    /// System clutter apps pre-hidden on first launch (user can restore any of them in 1 click).
    static let defaultPreHiddenBundleIDs: Set<String> = [
        "com.apple.launchpad.launcher",
        "com.apple.apps.launcher",
        "com.apple.exposelauncher", // Mission Control
        "com.apple.Siri",
        "com.apple.Siri.launcher",
        "com.apple.Chess",
        "com.apple.tips",
        "com.apple.MigrateAssistant",
        "com.apple.VoiceOverUtility",
        "com.apple.BluetoothFileExchange",
        "com.apple.ColorSyncUtility",
        "com.apple.printcenter",
        "com.apple.grapher",
        "com.apple.airport.airportutility",
        "com.apple.audio.AudioMIDISetup",
        "com.apple.DigitalColorMeter",
        "com.apple.ScreenSharing",
        "com.apple.SystemProfiler",
        "com.apple.Image_Capture",
        "com.apple.PhotoBooth",
        "com.apple.Magnifier",
        "com.apple.ScriptEditor2",
        "com.apple.Automator",
        "com.apple.Stickies",
        "com.apple.backup.launcher", // Time Machine
        "com.apple.stocks",
        "com.apple.news",
        "com.apple.iBooksX",
        "com.apple.Home",
        "com.apple.games",
        "com.apple.FontBook",
        "com.apple.Console",
        "com.apple.Dictionary",
        "com.apple.DVDPlayer",
        "com.apple.ImagePlayground"
    ]

    static let defaultPreHiddenEnglishNames: Set<String> = [
        "Apps",
        "Mission Control",
        "Siri",
        "Siri AI",
        "Chess",
        "Tips",
        "Migration Assistant",
        "VoiceOver Utility",
        "Bluetooth File Exchange",
        "ColorSync Utility",
        "Print Center",
        "Grapher",
        "AirPort Utility",
        "Audio MIDI Setup",
        "Digital Color Meter",
        "Screen Sharing",
        "System Information",
        "Image Capture",
        "Photo Booth",
        "Magnifier",
        "Script Editor",
        "Automator",
        "Stickies",
        "Time Machine",
        "Stocks",
        "News",
        "Home",
        "Games",
        "Image Playground"
    ]

    static func scanDirectories(includeSystemApps: Bool, includeUserHomeApps: Bool) -> [(URL, AppSourceCategory, Int)] {
        var dirs: [(URL, AppSourceCategory, Int)] = [
            (URL(fileURLWithPath: "/Applications"), .userApplications, 2)
        ]
        if includeUserHomeApps {
            let homeApps = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
            dirs.append((homeApps, .homeApplications, 2))
        }
        if includeSystemApps {
            dirs.append((URL(fileURLWithPath: "/System/Applications"), .systemApplications, 1))
            dirs.append((URL(fileURLWithPath: "/System/Applications/Utilities"), .systemUtilities, 1))
        }
        return dirs
    }

    static func scan(includeSystemApps: Bool, includeUserHomeApps: Bool) -> [AppItem] {
        let fm = FileManager.default
        let roots = scanDirectories(includeSystemApps: includeSystemApps, includeUserHomeApps: includeUserHomeApps)

        var seenPaths = Set<String>()
        var results: [AppItem] = []

        for (rootURL, category, maxDepth) in roots {
            guard fm.fileExists(atPath: rootURL.path) else { continue }
            collectApps(
                in: rootURL,
                category: category,
                depth: 0,
                maxDepth: maxDepth,
                fm: fm,
                seenPaths: &seenPaths,
                results: &results
            )
        }

        results.sort { lhs, rhs in
            if lhs.category.priority != rhs.category.priority {
                return lhs.category.priority < rhs.category.priority
            }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
        return results
    }

    private static func collectApps(
        in directory: URL,
        category: AppSourceCategory,
        depth: Int,
        maxDepth: Int,
        fm: FileManager,
        seenPaths: inout Set<String>,
        results: inout [AppItem]
    ) {
        guard depth <= maxDepth else { return }
        guard let entries = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }

        for entry in entries {
            let standardizedPath = entry.standardizedFileURL.path
            let ext = entry.pathExtension.lowercased()

            if ext == "app" {
                guard !seenPaths.contains(standardizedPath) else { continue }
                if let item = buildAppItem(at: entry, standardizedPath: standardizedPath, category: category, fm: fm) {
                    // Exclude LaunchDeck itself from appearing inside LaunchDeck
                    if item.bundleIdentifier == "com.launchdeck.app" || item.englishName == "LaunchDeck" {
                        continue
                    }
                    seenPaths.insert(standardizedPath)
                    results.append(item)
                }
                // Never recurse inside a .app bundle
                continue
            }

            // Recurse into non-package subdirectories (e.g. /Applications/Utilities, ~/Applications/Chrome Apps.localized)
            if depth < maxDepth {
                let values = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
                if values?.isDirectory == true && values?.isPackage != true {
                    let subCategory: AppSourceCategory = (entry.lastPathComponent == "Utilities" && category == .systemApplications)
                        ? .systemUtilities
                        : category
                    collectApps(
                        in: entry,
                        category: subCategory,
                        depth: depth + 1,
                        maxDepth: maxDepth,
                        fm: fm,
                        seenPaths: &seenPaths,
                        results: &results
                    )
                }
            }
        }
    }

    private static func buildAppItem(
        at url: URL,
        standardizedPath: String,
        category: AppSourceCategory,
        fm: FileManager
    ) -> AppItem? {
        let bundle = Bundle(url: url)
        let bundleID = bundle?.bundleIdentifier

        // Skip background-only agent helpers that shouldn't appear as launchable GUI apps
        if let info = bundle?.infoDictionary {
            if (info["LSBackgroundOnly"] as? Bool) == true {
                return nil
            }
        }

        let rawFileName = url.deletingPathExtension().lastPathComponent
        var localizedName = fm.displayName(atPath: standardizedPath)
        if localizedName.lowercased().hasSuffix(".app") {
            localizedName = String(localizedName.dropLast(4))
        }
        if localizedName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            localizedName = rawFileName
        }

        let searchKey = AppItem.makeSearchKey(name: localizedName, englishName: rawFileName, bundleID: bundleID)

        return AppItem(
            id: standardizedPath,
            name: localizedName,
            englishName: rawFileName,
            bundleIdentifier: bundleID,
            path: standardizedPath,
            category: category,
            searchKey: searchKey
        )
    }

    static func shouldPreHideByDefault(_ item: AppItem) -> Bool {
        if let bundleID = item.bundleIdentifier, defaultPreHiddenBundleIDs.contains(bundleID) {
            return true
        }
        if defaultPreHiddenEnglishNames.contains(item.englishName) {
            return true
        }
        return false
    }
}
