import UIKit
import simd

/// Orbit deltas are relative to the exercise's own calibrated starting angle.
@MainActor
final class MovementCamera {
    private(set) var yaw: Float = 0
    private(set) var pitch: Float = 0
    private(set) var zoom: Float = 1
    private(set) var pan = SIMD2<Float>.zero
    var homeYaw: Float = 0
    var homePitch: Float = 0
    var changed: (() -> Void)?

    func turn(horizontal: Float, vertical: Float) {
        yaw = (yaw + horizontal).truncatingRemainder(dividingBy: 360)
        pitch = min(86, max(-82, homePitch + pitch + vertical)) - homePitch
        changed?()
    }

    func magnify(by scale: Float, from previous: SIMD2<Float> = .zero, to current: SIMD2<Float> = .zero) {
        let next = min(4, max(1, zoom * scale))
        // Keep the point between the fingers steady while zooming.
        let limit = SIMD2<Float>(repeating: next - 1)
        pan = simd_clamp(current + (pan - previous) * (next / zoom), -limit, limit)
        zoom = next
        changed?()
    }

    func viewFrom(yaw: Float, pitch: Float) {
        self.yaw = yaw - homeYaw
        self.pitch = pitch - homePitch
        zoom = 1
        pan = .zero
        changed?()
    }

    func reset() {
        yaw = 0
        pitch = 0
        zoom = 1
        pan = .zero
        changed?()
    }
}

/// UIKit keeps one-finger orbit and two-finger zoom independent, even as touches change.
@MainActor
final class OrbitInput: NSObject {
    let camera: MovementCamera
    let onGesture: () -> Void
    private var lastCenter = SIMD2<Float>.zero

    init(view: UIView, camera: MovementCamera, onGesture: @escaping () -> Void) {
        self.camera = camera
        self.onGesture = onGesture
        super.init()
        let drag = UIPanGestureRecognizer(target: self, action: #selector(orbit))
        drag.maximumNumberOfTouches = 1
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(zoom))
        drag.delegate = self
        let reset = UITapGestureRecognizer(target: self, action: #selector(recenter))
        reset.numberOfTapsRequired = 2
        view.isMultipleTouchEnabled = true
        view.addGestureRecognizer(drag)
        view.addGestureRecognizer(pinch)
        view.addGestureRecognizer(reset)
    }

    @objc private func recenter() {
        camera.reset()
        onGesture()
    }

    @objc private func orbit(_ gesture: UIPanGestureRecognizer) {
        guard let view = gesture.view, gesture.numberOfTouches == 1 else { return }
        if gesture.state == .began { onGesture() }
        let delta = gesture.translation(in: view)
        gesture.setTranslation(.zero, in: view)
        let degrees = 180 / max(320, min(view.bounds.width, view.bounds.height))
        camera.turn(horizontal: Float(-delta.x * degrees), vertical: Float(delta.y * degrees * 0.78))
    }

    @objc private func zoom(_ gesture: UIPinchGestureRecognizer) {
        guard let view = gesture.view, gesture.numberOfTouches == 2 else { return }
        let p = gesture.location(in: view)
        let center = SIMD2(Float(2 * p.x / max(1, view.bounds.width) - 1),
                           Float(1 - 2 * p.y / max(1, view.bounds.height)))
        if gesture.state == .began {
            lastCenter = center
            onGesture()
        }
        camera.magnify(by: Float(gesture.scale), from: lastCenter, to: center)
        gesture.scale = 1
        lastCenter = center
    }
}

extension OrbitInput: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        otherGestureRecognizer is UIPinchGestureRecognizer
    }
}
