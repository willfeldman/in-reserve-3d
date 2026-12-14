import MetalKit
import SwiftUI

struct MovementStage: View {
    let exercise: Lift
    let active: Bool
    var speed: Float = 1
    var camera: MovementCamera?
    var onGesture: () -> Void = {}
    @State private var loaded: LoadedMovement?
    @State private var failed = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            if let loaded, loaded.id == exercise.id {
                MetalStage(movement: loaded, active: active, speed: speed, camera: camera,
                           light: scheme == .light, onGesture: onGesture)
                    .id(loaded.id)
            } else if failed {
                Text("3D preview unavailable").font(.footnote).padding(8).background(.regularMaterial, in: Capsule())
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: exercise.id) {
            failed = false
            do {
                let result = try await MovementLoader.shared.load(exercise.id)
                try Task.checkCancellation()
                loaded = result
            } catch {
                if !Task.isCancelled {
                    failed = true
                    print("Cannot open movement \(exercise.id): \(error)")
                }
            }
        }
    }
}

private struct LoadedMovement: @unchecked Sendable {
    let id: String
    let pipeline: MovementPipeline
    let asset: MovementAsset
}

/// Compile the shared shader once and inflate only the selected animation off the UI thread.
private actor MovementLoader {
    static let shared = MovementLoader()
    private var previous: LoadedMovement?
    private var pipeline: MovementPipeline?

    func load(_ id: String) throws -> LoadedMovement {
        try Task.checkCancellation()
        if let previous, previous.id == id { return previous }
        let pipeline = try self.pipeline ?? MovementPipeline()
        self.pipeline = pipeline
        let asset = try MovementAsset(id: id, device: pipeline.device)
        let result = LoadedMovement(id: id, pipeline: pipeline, asset: asset)
        previous = result
        return result
    }
}

private struct MetalStage: UIViewRepresentable {
    let movement: LoadedMovement
    let active: Bool
    let speed: Float
    let camera: MovementCamera?
    let light: Bool
    let onGesture: () -> Void

    func makeCoordinator() -> MovementRenderer { MovementRenderer(movement: movement, camera: camera ?? MovementCamera()) }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: movement.pipeline.device)
        view.depthStencilPixelFormat = .depth32Float
        view.sampleCount = movement.pipeline.samples
        view.preferredFramesPerSecond = camera == nil ? 30 : 60
        view.backgroundColor = .clear
        view.isOpaque = false
        view.clearColor = MTLClearColorMake(0, 0, 0, 0)
        view.delegate = context.coordinator
        if let camera {
            camera.homeYaw = movement.asset.info.yaw
            camera.homePitch = movement.asset.info.pitch
            context.coordinator.input = OrbitInput(view: view, camera: camera, onGesture: onGesture)
            camera.changed = { [weak view] in
                if let view, view.isPaused { view.draw() }
            }
        }
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {
        let renderer = context.coordinator
        renderer.speed = speed
        renderer.light = light
        let pause = !active || speed == 0
        if view.isPaused != pause { renderer.last = nil }
        view.isPaused = pause
        if pause && active {
            // A paused preview may be created before SwiftUI attaches its window.
            DispatchQueue.main.async { [weak view] in view?.draw() }
        }
    }

    static func dismantleUIView(_ view: MTKView, coordinator: MovementRenderer) {
        view.isPaused = true
        view.delegate = nil
        coordinator.camera.changed = nil
    }
}

@MainActor
private final class MovementRenderer: NSObject, MTKViewDelegate {
    let movement: LoadedMovement
    let camera: MovementCamera
    var input: OrbitInput?
    var speed: Float = 1
    var light = false
    var last: CFTimeInterval?
    private var elapsed: Float = 0

    init(movement: LoadedMovement, camera: MovementCamera) {
        self.movement = movement
        self.camera = camera
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        if view.isPaused { view.draw() }
    }

    func draw(in view: MTKView) {
        let pipeline = movement.pipeline
        guard view.window != nil, view.drawableSize.width > 0, view.drawableSize.height > 0,
              let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let command = pipeline.queue.makeCommandBuffer(),
              let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { return }
        let now = CACurrentMediaTime()
        let asset = movement.asset
        elapsed += Float(min(0.1, now - (last ?? now))) * speed
        elapsed = elapsed.truncatingRemainder(dividingBy: asset.info.duration)
        last = now
        asset.encode(into: encoder, pipeline: pipeline, aspect: Float(view.drawableSize.width / view.drawableSize.height),
                     elapsed: elapsed, light: light ? 1 : 0, yaw: camera.yaw, pitch: camera.pitch,
                     zoom: camera.zoom, pan: camera.pan)
        encoder.endEncoding()
        command.present(drawable)
        command.commit()
    }
}
