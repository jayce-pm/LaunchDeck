import AppKit
import Foundation
import SwiftUI

enum PinchSensitivity: String, Codable, CaseIterable, Identifiable {
    case high
    case medium
    case low

    var id: String { rawValue }

    var label: String {
        switch self {
        case .high: return "灵敏"
        case .medium: return "适中"
        case .low: return "稳重"
        }
    }

    /// Fraction of initial radius to trigger pinch-in (e.g. 0.78 means 22% shrink).
    var pinchInRatio: Float {
        switch self {
        case .high: return 0.80
        case .medium: return 0.72
        case .low: return 0.64
        }
    }

    /// Minimum absolute shrink in normalized trackpad coordinates.
    var minRadiusDelta: Float {
        switch self {
        case .high: return 0.045
        case .medium: return 0.065
        case .low: return 0.085
        }
    }
}

enum PinchFingerMode: String, Codable, CaseIterable, Identifiable {
    case fourOrFive
    case fourOnly

    var id: String { rawValue }

    var label: String {
        switch self {
        case .fourOrFive: return "4~5 指捏合（推荐）"
        case .fourOnly: return "仅 4 指捏合"
        }
    }
}

enum HotKeyPreset: String, Codable, CaseIterable, Identifiable {
    case optionSpace
    case f4
    case controlSpace

    var id: String { rawValue }

    var label: String {
        switch self {
        case .optionSpace: return "⌥ Option + Space"
        case .f4: return "F4"
        case .controlSpace: return "⌃ Control + Space"
        }
    }
}

struct DeckSettings: Codable, Equatable {
    var columns: Int = 7
    var rows: Int = 4
    var fourFingerPinchEnabled: Bool = true
    var pinchSensitivity: PinchSensitivity = .medium
    var pinchFingerMode: PinchFingerMode = .fourOrFive
    var hotKeyEnabled: Bool = true
    var hotKeyPreset: HotKeyPreset = .optionSpace
    var includeSystemApps: Bool = true
    var includeUserHomeApps: Bool = true
    var showDockIcon: Bool = false
    var showMenuBarIcon: Bool = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        columns = try c.decodeIfPresent(Int.self, forKey: .columns) ?? 7
        rows = try c.decodeIfPresent(Int.self, forKey: .rows) ?? 4
        fourFingerPinchEnabled = try c.decodeIfPresent(Bool.self, forKey: .fourFingerPinchEnabled) ?? true
        pinchSensitivity = try c.decodeIfPresent(PinchSensitivity.self, forKey: .pinchSensitivity) ?? .medium
        pinchFingerMode = try c.decodeIfPresent(PinchFingerMode.self, forKey: .pinchFingerMode) ?? .fourOrFive
        hotKeyEnabled = try c.decodeIfPresent(Bool.self, forKey: .hotKeyEnabled) ?? true
        hotKeyPreset = try c.decodeIfPresent(HotKeyPreset.self, forKey: .hotKeyPreset) ?? .optionSpace
        includeSystemApps = try c.decodeIfPresent(Bool.self, forKey: .includeSystemApps) ?? true
        includeUserHomeApps = try c.decodeIfPresent(Bool.self, forKey: .includeUserHomeApps) ?? true
        showDockIcon = try c.decodeIfPresent(Bool.self, forKey: .showDockIcon) ?? false
        showMenuBarIcon = try c.decodeIfPresent(Bool.self, forKey: .showMenuBarIcon) ?? false
    }

    var pageCapacity: Int {
        max(1, columns * rows)
    }
}

private struct PersistedDeckState: Codable {
    var schemaVersion: Int = 1
    var pages: [[String]]
    var hiddenAppIDs: [String]
    var settings: DeckSettings
}

@MainActor
final class DeckStore: ObservableObject {
    @Published var appsByID: [String: AppItem] = [:]
    @Published var pages: [[String]] = [[]]
    @Published var hiddenAppIDs: Set<String> = []
    @Published var settings: DeckSettings = DeckSettings()

    @Published var currentPage: Int = 0
    @Published var pageSwipeOffset: CGFloat = 0
    @Published var isInteractiveSwiping: Bool = false
    @Published var searchText: String = ""
    @Published var isEditing: Bool = false
    @Published var isSettingsPresented: Bool = false
    @Published var draggingAppID: String? = nil
    @Published var selectedSearchIndex: Int = 0
    @Published var lastScanSummary: String = ""

    var onRequestDismiss: (() -> Void)?
    var onSettingsChanged: ((DeckSettings) -> Void)?

    private let stateURL: URL
    private var hasInitializedFromDisk = false
    private var isFirstRun = false

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("LaunchDeck", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.stateURL = dir.appendingPathComponent("state.json")

        loadState()
        rescanApps(initial: true)
    }

    var pageCapacity: Int {
        settings.pageCapacity
    }

    var visibleAppsCount: Int {
        pages.reduce(0) { $0 + $1.count }
    }

    var hiddenApps: [AppItem] {
        hiddenAppIDs
            .compactMap { appsByID[$0] }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var filteredSearchApps: [AppItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        // Keep page order for visible apps matching the query
        let orderedVisibleIDs = pages.flatMap { $0 }
        return orderedVisibleIDs
            .compactMap { appsByID[$0] }
            .filter { $0.matches(query: query) }
    }

    func apps(on pageIndex: Int) -> [AppItem] {
        guard pages.indices.contains(pageIndex) else { return [] }
        return pages[pageIndex].compactMap { appsByID[$0] }
    }

    // MARK: - Persistence

    private func loadState() {
        guard FileManager.default.fileExists(atPath: stateURL.path),
              let data = try? Data(contentsOf: stateURL),
              let decoded = try? JSONDecoder().decode(PersistedDeckState.self, from: data) else {
            isFirstRun = true
            hasInitializedFromDisk = true
            return
        }
        self.pages = decoded.pages.isEmpty ? [[]] : decoded.pages
        self.hiddenAppIDs = Set(decoded.hiddenAppIDs)
        self.settings = decoded.settings
        self.hasInitializedFromDisk = true
    }

    func saveState() {
        guard hasInitializedFromDisk else { return }
        let snapshot = PersistedDeckState(
            pages: pages,
            hiddenAppIDs: Array(hiddenAppIDs).sorted(),
            settings: settings
        )
        let url = stateURL
        DispatchQueue.global(qos: .utility).async {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            if let data = try? encoder.encode(snapshot) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    // MARK: - Scanning & Reconciliation

    func rescanApps(initial: Bool = false) {
        let includeSystem = settings.includeSystemApps
        let includeHome = settings.includeUserHomeApps

        let scanned = AppScanner.scan(
            includeSystemApps: includeSystem,
            includeUserHomeApps: includeHome
        )

        var newDict: [String: AppItem] = [:]
        for item in scanned {
            newDict[item.id] = item
        }

        if isFirstRun {
            // Pre-hide well-known unused system clutter apps so first launch is clean
            var preHidden = Set<String>()
            var visible: [AppItem] = []
            for item in scanned {
                if AppScanner.shouldPreHideByDefault(item) {
                    preHidden.insert(item.id)
                } else {
                    visible.append(item)
                }
            }
            self.appsByID = newDict
            self.hiddenAppIDs = preHidden
            self.pages = Self.paginate(visible.map(\.id), capacity: pageCapacity)
            self.currentPage = 0
            self.isFirstRun = false
            saveState()
        } else {
            // Reconcile existing layout with newly installed / uninstalled apps
            let validIDs = Set(newDict.keys)

            // 1. Remove uninstalled apps from pages (and deduplicate)
            var seenOnPages = Set<String>()
            var updatedPages: [[String]] = []
            for page in pages {
                var cleanPage: [String] = []
                for id in page {
                    guard validIDs.contains(id),
                          !hiddenAppIDs.contains(id),
                          !seenOnPages.contains(id) else { continue }
                    seenOnPages.insert(id)
                    cleanPage.append(id)
                }
                if !cleanPage.isEmpty {
                    updatedPages.append(cleanPage)
                }
            }

            // 2. Remove uninstalled apps from hidden list only if the file truly doesn't exist on disk
            // (so toggling "includeSystemApps" off and back on remembers which system apps were hidden)
            hiddenAppIDs = hiddenAppIDs.filter { FileManager.default.fileExists(atPath: $0) }

            // 3. Find newly installed apps (not on any page and not hidden)
            let newApps = scanned.filter { !seenOnPages.contains($0.id) && !hiddenAppIDs.contains($0.id) }

            if updatedPages.isEmpty {
                updatedPages = [[]]
            }

            let cap = pageCapacity
            for item in newApps {
                if let lastCount = updatedPages.last?.count, lastCount < cap {
                    updatedPages[updatedPages.count - 1].append(item.id)
                } else {
                    updatedPages.append([item.id])
                }
            }

            self.appsByID = newDict
            self.pages = updatedPages
            if currentPage >= pages.count {
                currentPage = max(0, pages.count - 1)
            }
            saveState()
        }

        lastScanSummary = "已加载 \(visibleAppsCount) 个应用（隐藏 \(hiddenApps.count) 个）"
        IconCache.shared.preheat(paths: scanned.map(\.path))
    }

    private static func paginate(_ ids: [String], capacity: Int) -> [[String]] {
        guard !ids.isEmpty else { return [[]] }
        var result: [[String]] = []
        var idx = 0
        while idx < ids.count {
            let end = min(idx + capacity, ids.count)
            result.append(Array(ids[idx..<end]))
            idx = end
        }
        return result
    }

    // MARK: - Hide / Unhide

    func hideApp(_ id: String) {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
            hiddenAppIDs.insert(id)
            for p in pages.indices {
                pages[p].removeAll { $0 == id }
            }
            if !isEditing {
                pruneEmptyPages()
            }
        }
        saveState()
    }

    func unhideApp(_ id: String) {
        guard appsByID[id] != nil else { return }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
            hiddenAppIDs.remove(id)
            // Always append to the last page (or a new page if full) so earlier pages keep their custom empty tail slots
            if let lastCount = pages.last?.count, lastCount < pageCapacity {
                pages[pages.count - 1].append(id)
            } else {
                pages.append([id])
            }
        }
        saveState()
    }

    func unhideAll() {
        let toRestore = hiddenApps.map(\.id)
        guard !toRestore.isEmpty else { return }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
            for id in toRestore {
                hiddenAppIDs.remove(id)
                if let lastCount = pages.last?.count, lastCount < pageCapacity {
                    pages[pages.count - 1].append(id)
                } else {
                    pages.append([id])
                }
            }
        }
        saveState()
    }

    func hideAllSystemUtilities() {
        let utilityIDs = appsByID.values
            .filter { $0.category == .systemUtilities }
            .map(\.id)
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
            for id in utilityIDs {
                hiddenAppIDs.insert(id)
                for p in pages.indices {
                    pages[p].removeAll { $0 == id }
                }
            }
            pruneEmptyPages()
        }
        saveState()
    }

    // MARK: - Reordering & Cross-Page Moves

    func location(of appID: String) -> (page: Int, index: Int)? {
        for (p, list) in pages.enumerated() {
            if let idx = list.firstIndex(of: appID) {
                return (p, idx)
            }
        }
        return nil
    }

    func moveApp(_ draggedID: String, before targetID: String) {
        guard draggedID != targetID,
              let source = location(of: draggedID),
              let target = location(of: targetID) else {
            return
        }

        withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
            if source.page == target.page {
                var page = pages[source.page]
                let item = page.remove(at: source.index)
                let adjustedTarget = target.index
                page.insert(item, at: min(adjustedTarget, page.count))
                pages[source.page] = page
            } else {
                pages[source.page].remove(at: source.index)
                pages[target.page].insert(draggedID, at: min(target.index, pages[target.page].count))
                cascadeOverflow(startingAt: target.page)
            }
        }
        saveState()
    }

    func moveApp(_ draggedID: String, toPage targetPage: Int, at index: Int? = nil, persist: Bool = true) {
        guard let source = location(of: draggedID) else { return }

        withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
            while pages.count <= targetPage {
                pages.append([])
            }
            pages[source.page].remove(at: source.index)
            let insertionIndex = min(index ?? pages[targetPage].count, pages[targetPage].count)
            pages[targetPage].insert(draggedID, at: insertionIndex)
            cascadeOverflow(startingAt: targetPage)
        }
        if persist {
            saveState()
        }
    }

    func moveAppToNewPage(_ appID: String) {
        let newPageIndex = pages.count
        moveApp(appID, toPage: newPageIndex, at: 0)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            currentPage = min(newPageIndex, pages.count - 1)
        }
    }

    private func cascadeOverflow(startingAt startPage: Int) {
        let cap = pageCapacity
        var p = startPage
        while p < pages.count {
            if pages[p].count > cap {
                let overflow = pages[p].removeLast()
                if p + 1 >= pages.count {
                    pages.append([overflow])
                } else {
                    pages[p + 1].insert(overflow, at: 0)
                }
            }
            p += 1
        }
    }

    @discardableResult
    func addEmptyPage() -> Int {
        pages.append([])
        let idx = pages.count - 1
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            currentPage = idx
        }
        return idx
    }

    func pruneEmptyPages() {
        var cleaned = pages.filter { !$0.isEmpty }
        if cleaned.isEmpty {
            cleaned = [[]]
        }
        pages = cleaned
        if currentPage >= pages.count {
            currentPage = max(0, pages.count - 1)
        }
    }

    func reflowForCurrentGridSize() {
        // Keep every page strictly independent: never pull apps from later pages into an earlier page's empty slots.
        // Only split an individual page if it now exceeds the new smaller pageCapacity.
        let cap = pageCapacity
        var updated: [[String]] = []
        for page in pages {
            if page.isEmpty {
                continue
            }
            if page.count <= cap {
                updated.append(page)
            } else {
                var idx = 0
                while idx < page.count {
                    let end = min(idx + cap, page.count)
                    updated.append(Array(page[idx..<end]))
                    idx = end
                }
            }
        }
        if updated.isEmpty {
            updated = [[]]
        }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            pages = updated
            currentPage = min(currentPage, max(0, pages.count - 1))
        }
        saveState()
    }

    func resetDefaultLayout() {
        let visible = appsByID.values
            .filter { !hiddenAppIDs.contains($0.id) }
            .sorted { lhs, rhs in
                if lhs.category.priority != rhs.category.priority {
                    return lhs.category.priority < rhs.category.priority
                }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            pages = Self.paginate(visible.map(\.id), capacity: pageCapacity)
            currentPage = 0
        }
        saveState()
    }

    // MARK: - Settings Update

    func updateSettings(_ mutate: (inout DeckSettings) -> Void) {
        let old = settings
        mutate(&settings)
        guard settings != old else { return }
        saveState()

        if old.columns != settings.columns || old.rows != settings.rows {
            reflowForCurrentGridSize()
        }
        if old.includeSystemApps != settings.includeSystemApps ||
            old.includeUserHomeApps != settings.includeUserHomeApps {
            rescanApps()
        }
        onSettingsChanged?(settings)
    }

    // MARK: - Launching & Actions

    func launchApp(_ item: AppItem) {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: item.url, configuration: config) { _, _ in }
        onRequestDismiss?()
    }

    func revealInFinder(_ item: AppItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
        onRequestDismiss?()
    }

    // MARK: - Page Navigation

    func goToPreviousPage() {
        guard currentPage > 0 else { return }
        withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) {
            currentPage -= 1
        }
    }

    func goToNextPage() {
        guard currentPage < pages.count - 1 else { return }
        withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) {
            currentPage += 1
        }
    }
}
