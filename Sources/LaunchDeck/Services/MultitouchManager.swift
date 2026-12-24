import AppKit
import CMultitouch
import Foundation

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
    private var settleFrames = 0
    private var trackedFingerCount = 0
    private var initialRadius: Float = 0
    private var initialCentroidX: Float = 0
    private var initialCentroidY: Float = 0
    private var hasTriggered = false
    private var gestureInvalidated = false
    private var lastTriggerTime: Double = 0
    private var isRunning = false
    private var wakeObserver: NSObjectProtocol?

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
        lock.lock()
        resetTrackingLocked()
        lock.unlock()

        let startedCount = ld_multitouch_start(multitouchCCallback)

        lock.lock()
        isRunning = startedCount > 0
        lock.unlock()

        installWakeObserverIfNeeded()
    }

    func stop() {
        ld_multitouch_stop()
        lock.lock()
        isRunning = false
        resetTrackingLocked()
        lock.unlock()
    }

    private func installWakeObserverIfNeeded() {
        guard wakeObserver == nil else { return }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.lock.lock()
            let shouldRestart = self.isEnabled
            self.lock.unlock()
            if shouldRestart {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    self.start()
                }
            }
        }
    }

    private func resetTrackingLocked() {
        isTracking = false
        settleFrames = 0
        trackedFingerCount = 0
        initialRadius = 0
        initialCentroidX = 0
        initialCentroidY = 0
        hasTriggered = false
        gestureInvalidated = false
    }

    fileprivate func handleFrame(count: Int32, points: UnsafePointer<LDTouchPoint>?, timestamp: Double) {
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
            if activeCount < 3 {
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

        if !isTracking || trackedFingerCount != activeCount {
            isTracking = true
            trackedFingerCount = activeCount
            settleFrames = 1
            initialRadius = radius
            initialCentroidX = cx
            initialCentroidY = cy
            gestureInvalidated = false
            lock.unlock()
            return
        }

        // Let finger positions settle for 2 frames so thumb touchdown doesn't skew baseline
        if settleFrames < 3 {
            settleFrames += 1
            initialRadius = (initialRadius + radius) * 0.5
            initialCentroidX = (initialCentroidX + cx) * 0.5
            initialCentroidY = (initialCentroidY + cy) * 0.5
            lock.unlock()
            return
        }

        if hasTriggered || gestureInvalidated {
            lock.unlock()
            return
        }

        // Reject 4-finger swipes where the centroid translates significantly
        let drift = hypotf(cx - initialCentroidX, cy - initialCentroidY)
        if drift > 0.17 {
            gestureInvalidated = true
            lock.unlock()
            return
        }

        let cooldown: Double = 0.55
        if timestamp - lastTriggerTime < cooldown {
            lock.unlock()
            return
        }

        let pinchInRatio = sensitivity.pinchInRatio
        let minDelta = sensitivity.minRadiusDelta

        // Pinch-in: fingers move noticeably closer toward centroid
        if initialRadius > 0.08,
           radius <= initialRadius * pinchInRatio,
           (initialRadius - radius) >= minDelta {
            hasTriggered = true
            lastTriggerTime = timestamp
            let callback = onPinchIn
            lock.unlock()
            if let callback {
                DispatchQueue.main.async {
                    callback()
                }
            }
            return
        }

        // Pinch-out: fingers spread noticeably outward from centroid
        if initialRadius > 0.04,
           radius >= initialRadius * 1.32,
           (radius - initialRadius) >= minDelta {
            hasTriggered = true
            lastTriggerTime = timestamp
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
