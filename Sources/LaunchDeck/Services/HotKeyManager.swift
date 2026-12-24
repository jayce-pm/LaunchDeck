import Carbon
import Foundation

final class HotKeyManager {
    static let shared = HotKeyManager()

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var onTrigger: (() -> Void)?

    private init() {}

    func configure(enabled: Bool, preset: HotKeyPreset, onTrigger: @escaping () -> Void) {
        unregister()
        self.onTrigger = onTrigger
        guard enabled else { return }

        installHandlerIfNeeded()

        let keyCode: UInt32
        let modifiers: UInt32

        switch preset {
        case .optionSpace:
            keyCode = UInt32(kVK_Space)
            modifiers = UInt32(optionKey)
        case .f4:
            keyCode = UInt32(kVK_F4)
            modifiers = 0
        case .controlSpace:
            keyCode = UInt32(kVK_Space)
            modifiers = UInt32(controlKey)
        }

        var hotKeyID = EventHotKeyID()
        hotKeyID.signature = OSType(0x4C444B31) // 'LDK1'
        hotKeyID.id = 1

        RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetEventDispatcherTarget(),
            0,
            &hotKeyRef
        )
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
    }

    private func installHandlerIfNeeded() {
        guard eventHandlerRef == nil else { return }
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let callback: EventHandlerUPP = { _, _, _ in
            DispatchQueue.main.async {
                HotKeyManager.shared.onTrigger?()
            }
            return noErr
        }

        InstallEventHandler(
            GetEventDispatcherTarget(),
            callback,
            1,
            &eventType,
            nil,
            &eventHandlerRef
        )
    }
}
