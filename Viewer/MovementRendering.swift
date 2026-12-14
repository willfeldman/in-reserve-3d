import Foundation
import Metal
import simd

/// The live stage and the offline thumbnail renderer share the same rig, camera and shader.
struct MovementPipeline {
    let device: MTLDevice
    let queue: MTLCommandQueue
    let state: MTLRenderPipelineState
    let depth: MTLDepthStencilState
    let samples: Int

    init(shader: URL? = Bundle.main.url(forResource: "MovementShader", withExtension: "txt")) throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let source = shader else {
            throw CocoaError(.fileReadUnknown)
        }
        self.device = device
        self.queue = queue
        let library = try device.makeLibrary(source: String(contentsOf: source, encoding: .utf8), options: nil)
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = library.makeFunction(name: "pose")
        desc.fragmentFunction = library.makeFunction(name: "studio")
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        desc.depthAttachmentPixelFormat = .depth32Float
        samples = device.supportsTextureSampleCount(4) ? 4 : 1
        desc.rasterSampleCount = samples
        state = try device.makeRenderPipelineState(descriptor: desc)
        let z = MTLDepthStencilDescriptor()
        z.depthCompareFunction = .less
        z.isDepthWriteEnabled = true
        guard let depth = device.makeDepthStencilState(descriptor: z) else { throw CocoaError(.fileReadUnknown) }
        self.depth = depth
    }
}

private struct SceneParams {
    var right, up, toward, center, framing: SIMD4<Float>
    var offsets: SIMD4<UInt32>
    var blends: SIMD4<Float>
}

extension MovementAsset {
    func encode(into encoder: MTLRenderCommandEncoder, pipeline: MovementPipeline,
                aspect: Float, elapsed: Float, light: Float, yaw: Float = 0, pitch: Float = 0,
                zoom: Float = 1, pan: SIMD2<Float> = .zero) {
        var scene = parameters(aspect: aspect, elapsed: elapsed, light: light,
                               yaw: yaw, pitch: pitch, zoom: zoom, pan: pan)
        encoder.setRenderPipelineState(pipeline.state)
        encoder.setDepthStencilState(pipeline.depth)
        encoder.setVertexBuffer(self.poses, offset: 0, index: 1)
        encoder.setVertexBuffer(self.regions, offset: 0, index: 2)
        func draw(_ mesh: MovementMesh) {
            encoder.setVertexBuffer(mesh.vertices, offset: 0, index: 0)
            encoder.setVertexBytes(&scene, length: MemoryLayout<SceneParams>.stride, index: 3)
            encoder.setFragmentBytes(&scene, length: MemoryLayout<SceneParams>.stride, index: 3)
            encoder.drawIndexedPrimitives(type: .triangle, indexCount: mesh.indexCount,
                                          indexType: .uint32, indexBuffer: mesh.indices, indexBufferOffset: 0)
        }
        draw(self.body)
        if let equipment = self.equipment {
            scene.blends.z = 0
            draw(equipment)
        }
    }

    /// Fit the complete movement at this angle so the camera stays still throughout a rep.
    private func parameters(aspect: Float, elapsed: Float, light: Float, yaw: Float, pitch: Float, zoom: Float, pan: SIMD2<Float>) -> SceneParams {
        let a = (info.yaw + yaw) * .pi / 180
        let b = (info.pitch + pitch) * .pi / 180
        let toward = SIMD3(sin(a) * cos(b), sin(b), cos(a) * cos(b))
        let right = SIMD3(cos(a), 0, -sin(a))
        let up = simd_cross(toward, right)
        var low = SIMD2<Float>(repeating: .infinity), high = -low
        for p in bounds {
            let xy = SIMD2(simd_dot(right, p), simd_dot(up, p)) / (1 - simd_dot(toward, p) / distance)
            low = simd_min(low, xy)
            high = simd_max(high, xy)
        }
        let span = max(0.01, max(high.y - low.y, (high.x - low.x) / aspect))
        let scale = SIMD2(1 / aspect, 1) * (1.84 * zoom / span)
        let offset = pan - (low + high) * 0.5 * scale
        let fraction = elapsed / info.duration
        let frame = min(info.times.count - 2, info.times.lastIndex(where: { $0 <= elapsed }) ?? 0)
        let mix = (elapsed - info.times[frame]) / (info.times[frame+1] - info.times[frame])
        let stride = info.joints * 3
        let stops = info.phases
        let current = stops.lastIndex(where: { $0 <= fraction }) ?? 0
        let next = (current + 1) % stops.count
        let end = next == 0 ? 1 : stops[next]
        let fade = min(0.15 / info.duration, (end - stops[current]) * 0.4)
        let blend = max(0, 1 - (end - fraction) / max(fade, 0.0001))
        return SceneParams(right: SIMD4(right, 0), up: SIMD4(up, 0), toward: SIMD4(toward, 0),
                           center: SIMD4(center, distance),
                           framing: SIMD4(scale.x, scale.y, offset.x, offset.y),
                           offsets: SIMD4(UInt32(frame * stride), UInt32((frame + 1) * stride),
                                          UInt32(current * info.bodyVertices), UInt32(next * info.bodyVertices)),
                           blends: SIMD4(mix, blend, 1, light))
    }
}
