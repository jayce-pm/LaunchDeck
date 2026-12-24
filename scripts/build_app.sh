#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/.build"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/LaunchDeck.app"
ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"

cd "$ROOT_DIR"

echo "==> 1. Compiling LaunchDeck (Release)..."
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/LaunchDeck"
if [[ ! -f "$BIN_PATH" ]]; then
    echo "Error: Binary not found at $BIN_PATH"
    exit 1
fi

echo "==> 2. Generating AppIcon.icns..."
rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"

swift - "$ICONSET_DIR" <<'EOF'
import AppKit
import CoreGraphics

let outDir = CommandLine.arguments[1]
let sizes: [(String, CGFloat)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

func renderIcon(size: CGFloat) -> Data? {
    let intSize = Int(size)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: intSize,
        pixelsHigh: intSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    guard let ctx = NSGraphicsContext(bitmapImageRep: rep)?.cgContext else { return nil }
    let rect = CGRect(x: 0, y: 0, width: size, height: size)
    let inset = size * 0.08
    let cardRect = rect.insetBy(dx: inset, dy: inset)
    let cornerRadius = cardRect.width * 0.225

    // Background rounded squircle with rich blue-indigo macOS gradient
    let bgPath = CGPath(roundedRect: cardRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    let colors = [
        CGColor(red: 0.16, green: 0.44, blue: 0.96, alpha: 1.0),
        CGColor(red: 0.34, green: 0.24, blue: 0.88, alpha: 1.0)
    ] as CFArray
    let space = CGColorSpaceCreateDeviceRGB()
    if let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: cardRect.minX, y: cardRect.maxY),
            end: CGPoint(x: cardRect.maxX, y: cardRect.minY),
            options: []
        )
    }

    // Soft top highlight sheen
    let sheenColors = [
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.24),
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.0)
    ] as CFArray
    if let sheen = CGGradient(colorsSpace: space, colors: sheenColors, locations: [0.0, 0.55]) {
        ctx.drawLinearGradient(
            sheen,
            start: CGPoint(x: cardRect.midX, y: cardRect.maxY),
            end: CGPoint(x: cardRect.midX, y: cardRect.minY),
            options: []
        )
    }
    ctx.restoreGState()

    // Subtle border
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.28))
    ctx.setLineWidth(max(1.0, size * 0.012))
    ctx.strokePath()
    ctx.restoreGState()

    // 3x3 frosted rounded tiles inside
    let gridInset = cardRect.width * 0.18
    let gridRect = cardRect.insetBy(dx: gridInset, dy: gridInset)
    let gap = gridRect.width * 0.10
    let tileSize = (gridRect.width - gap * 2) / 3.0
    let tileRadius = tileSize * 0.28

    let tileTints: [CGColor] = [
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.95),
        CGColor(red: 0.72, green: 0.92, blue: 1.0, alpha: 0.92),
        CGColor(red: 1.0, green: 0.88, blue: 0.65, alpha: 0.94),
        CGColor(red: 0.76, green: 0.98, blue: 0.82, alpha: 0.92),
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.96),
        CGColor(red: 0.98, green: 0.74, blue: 0.86, alpha: 0.92),
        CGColor(red: 0.82, green: 0.86, blue: 1.0, alpha: 0.92),
        CGColor(red: 1.0, green: 0.96, blue: 0.76, alpha: 0.92),
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.95)
    ]

    for row in 0..<3 {
        for col in 0..<3 {
            let x = gridRect.minX + CGFloat(col) * (tileSize + gap)
            let y = gridRect.maxY - tileSize - CGFloat(row) * (tileSize + gap)
            let tileRect = CGRect(x: x, y: y, width: tileSize, height: tileSize)
            let tilePath = CGPath(roundedRect: tileRect, cornerWidth: tileRadius, cornerHeight: tileRadius, transform: nil)
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -size * 0.01), blur: size * 0.025, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.22))
            ctx.addPath(tilePath)
            ctx.setFillColor(tileTints[row * 3 + col])
            ctx.fillPath()
            ctx.restoreGState()
        }
    }

    return rep.representation(using: .png, properties: [:])
}

for (filename, size) in sizes {
    if let data = renderIcon(size: size) {
        let url = URL(fileURLWithPath: outDir).appendingPathComponent(filename)
        try data.write(to: url)
    }
}
EOF

ICNS_PATH="$BUILD_DIR/AppIcon.icns"
iconutil -c icns "$ICONSET_DIR" -o "$ICNS_PATH"

echo "==> 3. Assembling LaunchDeck.app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/LaunchDeck"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$ICNS_PATH" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
printf "APPL????" > "$APP_BUNDLE/Contents/PkgInfo"

echo "==> 4. Ad-hoc signing LaunchDeck.app..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "==> Done! App bundle created at: $APP_BUNDLE"
