import AppKit
import SwiftUI

struct AppTileView: View {
    let item: AppItem
    let isEditing: Bool
    let isDragging: Bool
    let isHighlighted: Bool
    let pageCount: Int
    let currentPage: Int
    var iconSize: CGFloat = 60
    var tileHeight: CGFloat = 112
    let onLaunch: () -> Void
    let onHide: () -> Void
    let onReveal: () -> Void
    let onMoveToPage: (Int) -> Void
    let onMoveToNewPage: () -> Void

    @State private var isHovering = false

    private var iconImage: NSImage {
        IconCache.shared.icon(for: item.path, size: 128)
    }

    var body: some View {
        VStack(spacing: 7) {
            ZStack(alignment: .topLeading) {
                Image(nsImage: iconImage)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: iconSize, height: iconSize)
                    .shadow(color: .black.opacity(0.22), radius: 5, x: 0, y: 3)
                    .scaleEffect(isHovering && !isDragging ? 1.07 : 1.0)
                    .animation(.spring(response: 0.22, dampingFraction: 0.72), value: isHovering)

                if isEditing {
                    Button(action: onHide) {
                        Image(systemName: "minus.circle.fill")
                            .font(.system(size: 18, weight: .bold))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, Color.red.opacity(0.92))
                            .shadow(color: .black.opacity(0.25), radius: 2, x: 0, y: 1)
                    }
                    .buttonStyle(.plain)
                    .offset(x: -6, y: -6)
                    .help("隐藏「\(item.name)」")
                    .transition(.scale.combined(with: .opacity))
                }
            }

            Text(item.name)
                .font(.system(size: iconSize >= 64 ? 12.5 : 12, weight: .medium))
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
        .frame(maxWidth: .infinity, minHeight: tileHeight, maxHeight: tileHeight, alignment: .center)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(tileBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isHighlighted ? Color.accentColor.opacity(0.7) : Color.clear, lineWidth: 1.5)
        )
        .opacity(isDragging ? 0.0 : 1.0)
        .overlay(
            Group {
                if isDragging {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.14), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color.primary.opacity(0.03))
                        )
                        .padding(4)
                }
            }
        )
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onHover { hovering in
            isHovering = hovering
        }
        .onTapGesture {
            if !isEditing {
                onLaunch()
            }
        }
        .contextMenu {
            Button {
                onLaunch()
            } label: {
                Label("打开", systemImage: "arrow.up.forward.app")
            }

            Button {
                onHide()
            } label: {
                Label("隐藏此应用", systemImage: "eye.slash")
            }

            Divider()

            Menu("移动到页面") {
                ForEach(0..<pageCount, id: \.self) { idx in
                    if idx != currentPage {
                        Button("第 \(idx + 1) 页") {
                            onMoveToPage(idx)
                        }
                    }
                }
                Divider()
                Button("新建页面并移入") {
                    onMoveToNewPage()
                }
            }

            Divider()

            Button {
                onReveal()
            } label: {
                Label("在访达中显示", systemImage: "folder")
            }
        }
    }

    private var tileBackground: Color {
        if isHighlighted {
            return Color.accentColor.opacity(0.18)
        }
        if isHovering {
            return Color.primary.opacity(0.08)
        }
        if isEditing {
            return Color.primary.opacity(0.035)
        }
        return Color.clear
    }
}
