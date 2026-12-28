import AppKit
import CMultitouch
import Foundation
import QuartzCore

struct MultitouchStatusSnapshot: Sendable {
    let isRunning: Bool
    let deviceCount: Int
}

final class MultitouchManager: @unchecked Sendable {
    static let shared = MultitouchManager()

    private let lock = NSLock()
    private var isEnabled: Bool = true
    private var sensitivity: PinchSensitivity = .medium
    private var fingerMode: PinchFingerMode = .fourOrFive
    private var onPinchIn: (@Sendable () -> Void)?
    private var onPinchOut: (@Sendable () -> Void)?

    // Gesture tracking state (protected by lock)
    private var isTracking = false
    private var frameCount = 0
    private var peakRadius: Float = 0
    private var minRadius: Float = .greatestFiniteMagnitude
    private var initialCentroidX: Float = 0
    private var initialCentroidY: Float = 0
    private var hasTriggered = false
    private var gestureInvalidated = false
    private var lastTriggerMonotonicTime: Double = 0
    private var isRunning = false
    private var observersInstalled = false
    private var restartWorkItem: DispatchWorkItem?
    private var appNapActivity: NSObjectProtocol?

    private init() {}

    func statusSnapshot() -> MultitouchStatusSnapshot {
        lock.lock()
        let running = isRunning
        lock.unlock()
        return MultitouchStatusSnapshot(
            isRunning: running,
            deviceCount: Int(ld_multitouch_device_count())
        )
    }

    func configure(
        enabled: Bool,
        sensitivity: PinchSensitivity,
        fingerMode: PinchFingerMode,
        onPinchIn: @escaping @Sendable () -> Void,
        onPinchOut: @escaping @Sendable () -> Void
    ) {
        lock.lock()
        self.isEnabled = enabled
        self.sensitivity = sensitivity
        self.fingerMode = fingerMode
        self.onPinchIn = onPinchIn
        self.onPinchOut = onPinchOut
        lock.unlock()

        if enabled {
            start()
        } else {
            stop()
        }
    }

    func start() {
        beginPreventAppNapIfNeeded()

        lock.lock()
        resetTrackingLocked()
        lastTriggerMonotonicTime = 0
        lock.unlock()

        let startedCount = ld_multitouch_start(multitouchCCallback)

        lock.lock()
        isRunning = startedCount > 0
        lock.unlock()

        installSystemObserversIfNeeded()
    }

    func stop() {
        restartWorkItem?.cancel()
        restartWorkItem = nil
        ld_multitouch_stop()
        endPreventAppNap()

        lock.lock()
        isRunning = false
        resetTrackingLocked()
        lock.unlock()
    }

    private func beginPreventAppNapIfNeeded() {
        guard appNapActivity == nil else { return }
        appNapActivity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical],
            reason: "Listen for global four-finger trackpad pinch gesture"
        )
    }

    private func endPreventAppNap() {
        if let activity = appNapActivity {
            ProcessInfo.processInfo.endActivity(activity)
            appNapActivity = nil
        }
    }

    private func installSystemObserversIfNeeded() {
        guard !observersInstalled else { return }
        observersInstalled = true

        let scheduleRestart: () -> Void = { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let shouldRestart = self.isEnabled
            self.lock.unlock()
            guard shouldRestart else { return }

            self.restartWorkItem?.cancel()
            let work = DispatchWorkItem { [weak self] in
                self?.start()
            }
            self.restartWorkItem = work
            // Re-attach trackpad callbacks after wake / screen unlock settles
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: work)
        }

        let wsCenter = NSWorkspace.shared.notificationCenter
        wsCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            scheduleRestart()
        }
        wsCenter.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { _ in
            scheduleRestart()
        }
        wsCenter.addObserver(forName: NSWorkspace.sessionDidBecomeActiveNotification, object: nil, queue: .main) { _ in
            scheduleRestart()
        }

        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.screenIsUnlocked"),
            object: nil,
            queue: .main
        ) { _ in
            scheduleRestart()
        }
    }

    private func resetTrackingLocked() {
        isTracking = false
        frameCount = 0
        peakRadius = 0
        minRadius = .greatestFiniteMagnitude
        initialCentroidX = 0
        initialCentroidY = 0
        hasTriggered = false
        gestureInvalidated = false
    }

    fileprivate func handleFrame(count: Int32, points: UnsafePointer<LDTouchPoint>?, timestamp: Double) {
        _ = timestamp // Use monotonic CACurrentMediaTime() instead of HID timestamp which can reset after sleep

        guard let points, count > 0 else {
            lock.lock()
            resetTrackingLocked()
            lock.unlock()
            return
        }

        // Collect active touching fingers (state 3 = start, 4 = touching, 5 = lingering)
        var xs: [Float] = []
        var ys: [Float] = []
        xs.reserveCapacity(Int(count))
        ys.reserveCapacity(Int(count))

        for i in 0..<Int(count) {
            let p = points[i]
            if p.state >= 3 && p.state <= 5 {
                xs.append(p.x)
                ys.append(p.y)
            }
        }

        let activeCount = xs.count

        lock.lock()
        guard isEnabled else {
            lock.unlock()
            return
        }

        let matchesFingerCount: Bool
        switch fingerMode {
        case .fourOrFive:
            matchesFingerCount = (activeCount == 4 || activeCount == 5)
        case .fourOnly:
            matchesFingerCount = (activeCount == 4)
        }

        if !matchesFingerCount {
            if activeCount <= 2 {
                resetTrackingLocked()
            }
            lock.unlock()
            return
        }

        // Compute centroid and average spread radius
        var sumX: Float = 0
        var sumY: Float = 0
        for i in 0..<activeCount {
            sumX += xs[i]
            sumY += ys[i]
        }
        let cx = sumX / Float(activeCount)
        let cy = sumY / Float(activeCount)

        var radiusSum: Float = 0
        for i in 0..<activeCount {
            let dx = xs[i] - cx
            let dy = ys[i] - cy
            radiusSum += sqrtf(dx * dx + dy * dy)
        }
        let radius = radiusSum / Float(activeCount)

        if !isTracking {
            isTracking = true
            frameCount = 1
            peakRadius = radius
            minRadius = radius
            initialCentroidX = cx
            initialCentroidY = cy
            gestureInvalidated = false
            lock.unlock()
            return
        }

        frameCount += 1

        // Continuously track peak & min spread across 4<->5 finger fluctuations without resetting mid-pinch
        if radius > peakRadius {
            peakRadius = radius
        }
        if radius < minRadius {
            minRadius = radius
        }

        if frameCount < 2 || hasTriggered || gestureInvalidated {
            lock.unlock()
            return
        }

        let drift = hypotf(cx - initialCentroidX, cy - initialCentroidY)
        let shrinkDelta = peakRadius - radius
        let spreadDelta = radius - minRadius

        // Distinguish real 4-finger swipe (large centroid drift with almost no radius change)
        // from thumb-anchored pinch (moderate centroid drift accompanied by clear radius shrink)
        if drift > 0.24 && shrinkDelta < 0.035 && spreadDelta < 0.035 {
            gestureInvalidated = true
            lock.unlock()
            return
        }

        let now = CACurrentMediaTime()
        let cooldown: Double = 0.50
        if now - lastTriggerMonotonicTime < cooldown {
            lock.unlock()
            return
        }

        let pinchInRatio = sensitivity.pinchInRatio
        let minDelta = sensitivity.minRadiusDelta

        // Pinch-in: fingers move noticeably closer together from their peak spread
        if peakRadius > 0.075,
           radius <= peakRadius * pinchInRatio,
           shrinkDelta >= minDelta {
            hasTriggered = true
            lastTriggerMonotonicTime = now
            let callback = onPinchIn
            lock.unlock()
            if let callback {
                DispatchQueue.main.async {
                    callback()
                }
            }
            return
        }

        // Pinch-out: fingers spread noticeably outward from their minimum spread
        if minRadius > 0.035,
           radius >= minRadius * 1.32,
           spreadDelta >= minDelta {
            hasTriggered = true
            lastTriggerMonotonicTime = now
            let callback = onPinchOut
            lock.unlock()
            if let callback {
                DispatchQueue.main.async {
                    callback()
                }
            }
            return
        }

        lock.unlock()
    }
}

private let multitouchCCallback: LDMultitouchCallback = { count, points, timestamp in
    MultitouchManager.shared.handleFrame(count: count, points: points, timestamp: timestamp)
}
