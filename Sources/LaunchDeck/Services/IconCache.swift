import AppKit
import Foundation

final class IconCache: @unchecked Sendable {
    static let shared = IconCache()

    private let cache = NSCache<NSString, NSImage>()
    private let queue = DispatchQueue(label: "com.launchdeck.iconcache", qos: .userInitiated, attributes: .concurrent)

    private init() {
        cache.countLimit = 400
    }

    func icon(for path: String, size: CGFloat = 128) -> NSImage {
        let key = "\(path)_\(Int(size))" as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        let image = loadIconSync(for: path, size: size)
        cache.setObject(image, forKey: key)
        return image
    }

    func preheat(paths: [String], size: CGFloat = 128) {
        queue.async { [weak self] in
            guard let self else { return }
            for path in paths {
                let key = "\(path)_\(Int(size))" as NSString
                if self.cache.object(forKey: key) == nil {
                    let image = self.loadIconSync(for: path, size: size)
                    self.cache.setObject(image, forKey: key)
                }
            }
        }
    }

    func clear() {
        cache.removeAllObjects()
    }

    private func loadIconSync(for path: String, size: CGFloat) -> NSImage {
        let icon = NSWorkspace.shared.icon(forFile: path)
        let targetSize = NSSize(width: size, height: size)
        let resized = NSImage(size: targetSize)
        resized.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        icon.draw(
            in: NSRect(origin: .zero, size: targetSize),
            from: NSRect(origin: .zero, size: icon.size),
            operation: .copy,
            fraction: 1.0
        )
        resized.unlockFocus()
        return resized
    }
}
