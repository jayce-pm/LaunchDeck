import SwiftUI

struct DeckGridLayout {
    let viewportSize: CGSize
    let columns: Int
    let rows: Int

    let horizontalPadding: CGFloat = 26
    let verticalPadding: CGFloat = 14
    let columnSpacing: CGFloat = 10

    var iconSize: CGFloat {
        if columns <= 6 { return 66 }
        if rows >= 5 { return 52 }
        return 60
    }

    var tileWidth: CGFloat {
        let gridWidth = max(100, viewportSize.width - horizontalPadding * 2)
        return (gridWidth - columnSpacing * CGFloat(max(0, columns - 1))) / CGFloat(max(1, columns))
    }

    var tileHeight: CGFloat {
        let usableHeight = max(200, viewportSize.height - verticalPadding * 2)
        let preferred: CGFloat = rows >= 5 ? 94 : (columns <= 6 ? 116 : 112)
        let minRowSpacing: CGFloat = 10
        let maxFitting = (usableHeight - CGFloat(max(0, rows - 1)) * minRowSpacing) / CGFloat(max(1, rows))
        return min(preferred, max(86, floor(maxFitting)))
    }

    var rowSpacing: CGFloat {
        guard rows > 1 else { return 0 }
        let usableHeight = max(200, viewportSize.height - verticalPadding * 2)
        let leftover = usableHeight - CGFloat(rows) * tileHeight
        return max(10, floor(leftover / CGFloat(rows - 1)))
    }

    func rect(for index: Int) -> CGRect {
        let col = index % max(1, columns)
        let row = index / max(1, columns)
        let x = horizontalPadding + CGFloat(col) * (tileWidth + columnSpacing)
        let y = verticalPadding + CGFloat(row) * (tileHeight + rowSpacing)
        return CGRect(x: x, y: y, width: tileWidth, height: tileHeight)
    }

    func center(for index: Int) -> CGPoint {
        let r = rect(for: index)
        return CGPoint(x: r.midX, y: r.midY)
    }

    /// Strict hit-test used on drag start to find which existing tile the user pressed.
    func hitTestExistingIndex(at point: CGPoint, itemCount: Int) -> Int? {
        for i in 0..<min(itemCount, columns * rows) {
            if rect(for: i).contains(point) {
                return i
            }
        }
        return nil
    }

    /// Computes target slot index while dragging across the grid.
    func targetSlotIndex(at point: CGPoint, maxIndex: Int) -> Int {
        let stepX = tileWidth + columnSpacing
        let stepY = tileHeight + rowSpacing
        let rawCol = Int(floor((point.x - horizontalPadding + columnSpacing * 0.5) / max(1, stepX)))
        let rawRow = Int(floor((point.y - verticalPadding + rowSpacing * 0.5) / max(1, stepY)))
        let col = min(max(0, rawCol), max(0, columns - 1))
        let row = min(max(0, rawRow), max(0, rows - 1))
        let linear = row * columns + col
        return min(max(0, linear), max(0, maxIndex))
    }

    /// Checks whether the point is well inside the target slot (inner 78%) to avoid border oscillation.
    func isComfortablyInsideSlot(_ index: Int, point: CGPoint) -> Bool {
        let r = rect(for: index)
        let insetX = r.width * 0.11
        let insetY = r.height * 0.11
        return r.insetBy(dx: insetX, dy: insetY).contains(point)
    }
}

struct AppGridPageView: View {
    @ObservedObject var store: DeckStore
    let pageIndex: Int
    let layout: DeckGridLayout

    private var columns: [GridItem] {
        Array(repeating: GridItem(.fixed(layout.tileWidth), spacing: layout.columnSpacing), count: layout.columns)
    }

    private var pageApps: [AppItem] {
        store.apps(on: pageIndex)
    }

    var body: some View {
        Group {
            if pageApps.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "square.grid.2x2.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(.tertiary)
                    Text(store.draggingAppID != nil ? "松手将应用放到这一页" : "这一页还没有应用")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: layout.rowSpacing) {
                    ForEach(pageApps) { item in
                        AppTileView(
                            item: item,
                            isEditing: store.isEditing,
                            isDragging: store.draggingAppID == item.id,
                            isHighlighted: false,
                            pageCount: store.pages.count,
                            currentPage: pageIndex,
                            iconSize: layout.iconSize,
                            tileHeight: layout.tileHeight,
                            onLaunch: { store.launchApp(item) },
                            onHide: { store.hideApp(item.id) },
                            onReveal: { store.revealInFinder(item) },
                            onMoveToPage: { target in
                                store.moveApp(item.id, toPage: target)
                            },
                            onMoveToNewPage: {
                                store.moveAppToNewPage(item.id)
                            }
                        )
                    }
                }
                .padding(.horizontal, layout.horizontalPadding)
                .padding(.vertical, layout.verticalPadding)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }
}
