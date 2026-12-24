import SwiftUI

struct DeckRootView: View {
    @ObservedObject var store: DeckStore
    let multitouchStatusProvider: () -> MultitouchStatusSnapshot
    let onRequestSettingsReload: () -> Void

    @FocusState private var isSearchFocused: Bool

    // Smooth 120fps custom drag state (no AppKit NSDraggingSession lag)
    @State private var draggedItem: AppItem? = nil
    @State private var dragPosition: CGPoint = .zero
    @State private var dragGrabOffset: CGSize = .zero
    @State private var isSettlingDrop = false
    @State private var activeEdgeDirection: Int = 0 // -1 left, 0 none, +1 right
    @State private var edgeFlipTask: Task<Void, Never>?
    @State private var lastReorderTime: TimeInterval = 0

    private var searchColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 10), count: store.settings.columns)
    }

    var body: some View {
        ZStack {
            // Native macOS frosted glass card
            VisualEffectView(material: .hudWindow, blendingMode: .behindWindow)
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))

            VStack(spacing: 0) {
                headerBar
                    .padding(.horizontal, 24)
                    .padding(.top, 18)
                    .padding(.bottom, 12)

                Divider()
                    .opacity(0.35)
                    .padding(.horizontal, 20)

                // Content Area
                ZStack {
                    if !store.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        searchResultsView
                    } else {
                        pagedGridArea
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, 8)

                footerBar
                    .padding(.horizontal, 24)
                    .padding(.bottom, 14)
                    .padding(.top, 6)
            }

            // Inline Settings / Hidden Manager Sheet
            if store.isSettingsPresented {
                Color.black.opacity(0.24)
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .onTapGesture {
                        withAnimation(.easeOut(duration: 0.16)) {
                            store.isSettingsPresented = false
                        }
                    }
                    .transition(.opacity)

                SettingsSheetView(
                    store: store,
                    multitouchStatus: multitouchStatusProvider(),
                    onClose: {
                        withAnimation(.easeOut(duration: 0.16)) {
                            store.isSettingsPresented = false
                        }
                        onRequestSettingsReload()
                    }
                )
                .transition(.scale(scale: 0.95).combined(with: .opacity))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
        )
        .onChange(of: store.searchText) { _, _ in
            store.selectedSearchIndex = 0
        }
        .onChange(of: store.draggingAppID) { _, newValue in
            if newValue == nil && !isSettlingDrop {
                cancelEdgeFlip()
                draggedItem = nil
            }
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 14) {
            // Left: App brand
            HStack(spacing: 8) {
                Image(systemName: "square.grid.3x3.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.accentColor)

                Text("LaunchDeck")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)
            }
            .frame(minWidth: 170, alignment: .leading)

            Spacer()

            // Center: Search field
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)

                TextField("搜索应用", text: $store.searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($isSearchFocused)
                    .onSubmit {
                        let results = store.filteredSearchApps
                        if !results.isEmpty {
                            let idx = min(max(0, store.selectedSearchIndex), results.count - 1)
                            store.launchApp(results[idx])
                        }
                    }

                if !store.searchText.isEmpty {
                    Button {
                        store.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .frame(width: 300)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.08))
            )

            Spacer()

            // Right: Single minimal Settings icon button
            HStack(spacing: 6) {
                HeaderIconButton(
                    systemName: "gearshape",
                    isActive: store.isSettingsPresented,
                    helpText: "应用显示与偏好设置"
                ) {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                        store.isSettingsPresented.toggle()
                    }
                }
            }
            .frame(minWidth: 170, alignment: .trailing)
        }
    }

    // MARK: - Paged Grid Area (120fps Interactive Slide + Floating Drag)

    private var pagedGridArea: some View {
        GeometryReader { geo in
            let pageWidth = max(1, geo.size.width)
            let layout = DeckGridLayout(
                viewportSize: geo.size,
                columns: store.settings.columns,
                rows: store.settings.rows
            )

            ZStack {
                // Horizontal sliding page carousel (explicit .topLeading so even page counts stay aligned to x = 0)
                HStack(spacing: 0) {
                    ForEach(0..<max(1, store.pages.count), id: \.self) { index in
                        AppGridPageView(store: store, pageIndex: index, layout: layout)
                            .frame(width: pageWidth, height: geo.size.height)
                    }
                }
                .offset(x: -CGFloat(store.currentPage) * pageWidth + store.pageSwipeOffset)
                .animation(
                    store.isInteractiveSwiping ? nil : .spring(response: 0.34, dampingFraction: 0.86),
                    value: store.currentPage
                )
                .animation(
                    store.isInteractiveSwiping ? nil : .spring(response: 0.34, dampingFraction: 0.86),
                    value: store.pageSwipeOffset
                )
                .frame(width: pageWidth, height: geo.size.height, alignment: .topLeading)
                .clipped()

                // Edge paging fade-gradient indicators while dragging
                if draggedItem != nil && !isSettlingDrop {
                    HStack(spacing: 0) {
                        if store.currentPage > 0 {
                            dragEdgeIndicator(
                                title: "上一页",
                                systemImage: "chevron.left",
                                isLeading: true,
                                isActive: activeEdgeDirection == -1
                            )
                        }
                        Spacer()
                        let isLastPage = store.currentPage >= store.pages.count - 1
                        let canFlipRight = !isLastPage || (store.pages.indices.contains(store.currentPage) && store.pages[store.currentPage].count > 1)
                        if canFlipRight {
                            dragEdgeIndicator(
                                title: isLastPage ? "新建页" : "下一页",
                                systemImage: isLastPage ? "plus" : "chevron.right",
                                isLeading: false,
                                isActive: activeEdgeDirection == 1
                            )
                        }
                    }
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }

                // Floating elevated dragged app icon tracking cursor 1:1
                if let item = draggedItem {
                    floatingDraggedTile(item: item, layout: layout)
                        .position(
                            x: dragPosition.x - dragGrabOffset.width,
                            y: dragPosition.y - dragGrabOffset.height
                        )
                        .allowsHitTesting(false)
                        .zIndex(100)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
            .contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 7, coordinateSpace: .local)
                    .onChanged { value in
                        handleDragChanged(value: value, layout: layout, viewportSize: geo.size)
                    }
                    .onEnded { value in
                        handleDragEnded(value: value, layout: layout, viewportSize: geo.size)
                    }
            )
        }
    }

    // MARK: - Smooth Drag Engine

    private func handleDragChanged(value: DragGesture.Value, layout: DeckGridLayout, viewportSize: CGSize) {
        guard !store.isSettingsPresented, store.searchText.isEmpty, !isSettlingDrop else { return }

        // Initialize drag on first movement beyond threshold
        if draggedItem == nil {
            let currentApps = store.apps(on: store.currentPage)
            guard let hitIndex = layout.hitTestExistingIndex(at: value.startLocation, itemCount: currentApps.count) else {
                return
            }
            let item = currentApps[hitIndex]
            let tileCenter = layout.center(for: hitIndex)
            dragGrabOffset = CGSize(
                width: value.startLocation.x - tileCenter.x,
                height: value.startLocation.y - tileCenter.y
            )
            dragPosition = value.location
            draggedItem = item
            store.draggingAppID = item.id
            lastReorderTime = ProcessInfo.processInfo.systemUptime
        }

        guard let item = draggedItem else { return }
        dragPosition = value.location

        // Check left/right edge auto-paging zones
        let edgeZoneWidth: CGFloat = 46
        if value.location.x < edgeZoneWidth && store.currentPage > 0 {
            updateEdgeFlip(direction: -1)
            return
        } else if value.location.x > viewportSize.width - edgeZoneWidth {
            let isLastPage = store.currentPage >= store.pages.count - 1
            let canFlipRight = !isLastPage || (store.pages.indices.contains(store.currentPage) && store.pages[store.currentPage].count > 1)
            if canFlipRight {
                updateEdgeFlip(direction: 1)
                return
            }
        }

        // Cursor is inside the main grid area: stop edge flip timer
        cancelEdgeFlip()

        // Compute target slot on the currently visible page
        let targetPage = store.currentPage
        guard store.pages.indices.contains(targetPage) else { return }

        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastReorderTime >= 0.085 else { return }

        let currentLoc = store.location(of: item.id)
        let pageCountOnTarget = store.pages[targetPage].count

        if currentLoc?.page == targetPage {
            // Reordering within the same page
            let maxIdx = max(0, pageCountOnTarget - 1)
            let desired = layout.targetSlotIndex(at: value.location, maxIndex: maxIdx)
            if desired != currentLoc?.index && layout.isComfortablyInsideSlot(desired, point: value.location) {
                store.moveApp(item.id, toPage: targetPage, at: desired, persist: false)
                lastReorderTime = now
            }
        } else {
            // Moving onto a newly flipped page once cursor moves inward from the edge
            let maxIdx = min(pageCountOnTarget, store.pageCapacity)
            let desired = layout.targetSlotIndex(at: value.location, maxIndex: maxIdx)
            store.moveApp(item.id, toPage: targetPage, at: desired, persist: false)
            lastReorderTime = now
        }
    }

    private func handleDragEnded(value: DragGesture.Value, layout: DeckGridLayout, viewportSize: CGSize) {
        guard let item = draggedItem else { return }
        let pendingDirection = activeEdgeDirection
        cancelEdgeFlip()

        let currentLoc = store.location(of: item.id)

        // If user dropped right inside the edge zone before the dwell flip fired, flip & place there
        if pendingDirection != 0 && currentLoc?.page == store.currentPage {
            if performEdgePageFlip(direction: pendingDirection) {
                store.moveApp(item.id, toPage: store.currentPage, persist: false)
            }
        } else if currentLoc?.page != store.currentPage {
            // Dropped on a flipped page before moving inward: place cleanly at the end of current page
            store.moveApp(item.id, toPage: store.currentPage, persist: false)
        }

        // Animate the floating icon springing cleanly into its final tile slot
        let finalCenter: CGPoint
        if let finalLoc = store.location(of: item.id), finalLoc.page == store.currentPage {
            finalCenter = layout.center(for: finalLoc.index)
        } else {
            finalCenter = CGPoint(x: dragPosition.x - dragGrabOffset.width, y: dragPosition.y - dragGrabOffset.height)
        }

        isSettlingDrop = true
        withAnimation(.spring(response: 0.18, dampingFraction: 0.88)) {
            dragPosition = finalCenter
            dragGrabOffset = .zero
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            self.draggedItem = nil
            self.isSettlingDrop = false
            self.store.draggingAppID = nil
            if !self.store.isEditing && self.store.pages.contains(where: \.isEmpty) {
                self.store.pruneEmptyPages()
            }
            self.store.saveState()
        }
    }

    private func updateEdgeFlip(direction: Int) {
        guard activeEdgeDirection != direction else { return }
        cancelEdgeFlip()
        activeEdgeDirection = direction
        edgeFlipTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 340_000_000)
            while !Task.isCancelled && draggedItem != nil && activeEdgeDirection == direction {
                let flipped = performEdgePageFlip(direction: direction)
                if !flipped {
                    break
                }
                try? await Task.sleep(nanoseconds: 620_000_000)
            }
        }
    }

    private func cancelEdgeFlip() {
        edgeFlipTask?.cancel()
        edgeFlipTask = nil
        activeEdgeDirection = 0
    }

    @discardableResult
    private func performEdgePageFlip(direction: Int) -> Bool {
        if direction < 0 {
            guard store.currentPage > 0 else { return false }
            withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                store.currentPage -= 1
            }
            return true
        } else {
            let target = store.currentPage + 1
            if target < store.pages.count {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                    store.currentPage = target
                }
                return true
            } else if store.pages.indices.contains(store.currentPage),
                      store.pages[store.currentPage].count > 1 {
                store.addEmptyPage()
                return true
            }
            return false
        }
    }

    private func floatingDraggedTile(item: AppItem, layout: DeckGridLayout) -> some View {
        VStack(spacing: 7) {
            Image(nsImage: IconCache.shared.icon(for: item.path, size: 128))
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: layout.iconSize, height: layout.iconSize)
                .shadow(color: .black.opacity(0.32), radius: 14, x: 0, y: 10)

            Text(item.name)
                .font(.system(size: layout.iconSize >= 64 ? 12.5 : 12, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(2)
                .truncationMode(.tail)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
        .padding(.top, 8)
        .padding(.bottom, 12)
        .padding(.horizontal, 6)
        .frame(width: layout.tileWidth, height: layout.tileHeight, alignment: .center)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.primary.opacity(isSettlingDrop ? 0.0 : 0.08))
        )
        .scaleEffect(isSettlingDrop ? 1.0 : 1.12)
        .animation(.spring(response: 0.22, dampingFraction: 0.78), value: isSettlingDrop)
    }

    private func dragEdgeIndicator(title: String, systemImage: String, isLeading: Bool, isActive: Bool) -> some View {
        let baseColor: Color = isActive ? Color.accentColor : Color.primary
        let startOpacity: Double = isActive ? 0.22 : 0.07
        let midOpacity: Double = isActive ? 0.07 : 0.02

        return ZStack(alignment: isLeading ? .leading : .trailing) {
            LinearGradient(
                stops: [
                    .init(color: baseColor.opacity(startOpacity), location: 0.0),
                    .init(color: baseColor.opacity(midOpacity), location: 0.55),
                    .init(color: .clear, location: 1.0)
                ],
                startPoint: isLeading ? .leading : .trailing,
                endPoint: isLeading ? .trailing : .leading
            )
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .black, location: 0.22),
                        .init(color: .black, location: 0.78),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            VStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: .semibold))
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
            }
            .foregroundStyle(isActive ? Color.accentColor : Color.secondary.opacity(0.85))
            .scaleEffect(isActive ? 1.06 : 1.0)
            .padding(isLeading ? .leading : .trailing, 8)
        }
        .frame(width: isActive ? 74 : 56)
        .frame(maxHeight: .infinity)
        .animation(.easeOut(duration: 0.18), value: isActive)
    }

    // MARK: - Search Results

    private var searchResultsView: some View {
        let results = store.filteredSearchApps
        return Group {
            if results.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 32))
                        .foregroundStyle(.tertiary)
                    Text("没有找到匹配「\(store.searchText)」的应用")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                    if !store.hiddenApps.isEmpty {
                        Button("在已隐藏应用中查看") {
                            withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                                store.isSettingsPresented = true
                            }
                        }
                        .buttonStyle(.link)
                        .font(.system(size: 12))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: searchColumns, spacing: 14) {
                        ForEach(Array(results.enumerated()), id: \.element.id) { index, item in
                            AppTileView(
                                item: item,
                                isEditing: store.isEditing,
                                isDragging: false,
                                isHighlighted: index == store.selectedSearchIndex,
                                pageCount: store.pages.count,
                                currentPage: store.currentPage,
                                iconSize: store.settings.columns <= 6 ? 66 : (store.settings.rows >= 5 ? 52 : 60),
                                tileHeight: store.settings.rows >= 5 ? 94 : (store.settings.columns <= 6 ? 116 : 112),
                                onLaunch: { store.launchApp(item) },
                                onHide: { store.hideApp(item.id) },
                                onReveal: { store.revealInFinder(item) },
                                onMoveToPage: { target in store.moveApp(item.id, toPage: target) },
                                onMoveToNewPage: { store.moveAppToNewPage(item.id) }
                            )
                        }
                    }
                    .padding(.horizontal, 26)
                    .padding(.vertical, 8)
                }
            }
        }
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack {
            Spacer()

            // Page indicator dots
            if store.searchText.isEmpty && store.pages.count > 1 {
                HStack(spacing: 7) {
                    ForEach(0..<store.pages.count, id: \.self) { index in
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                                store.currentPage = index
                            }
                        } label: {
                            Capsule()
                                .fill(index == store.currentPage ? Color.primary.opacity(0.85) : Color.primary.opacity(0.24))
                                .frame(width: index == store.currentPage ? 20 : 7, height: 7)
                                .animation(.spring(response: 0.25, dampingFraction: 0.8), value: store.currentPage)
                        }
                        .buttonStyle(.plain)
                        .help("第 \(index + 1) 页")
                    }
                }
            }

            Spacer()
        }
        .frame(height: 16)
    }
}

private struct HeaderIconButton: View {
    let systemName: String
    let isActive: Bool
    let helpText: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isActive ? Color.white : (isHovering ? Color.primary.opacity(0.85) : Color.secondary.opacity(0.8)))
                .frame(width: 30, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(backgroundFill)
                )
        }
        .buttonStyle(.plain)
        .help(helpText)
        .onHover { hovering in
            isHovering = hovering
        }
        .animation(.easeOut(duration: 0.14), value: isHovering)
    }

    private var backgroundFill: Color {
        if isActive {
            return Color.accentColor
        }
        return Color.primary.opacity(isHovering ? 0.09 : 0.05)
    }
}
