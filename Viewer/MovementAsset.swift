import Foundation
import Metal
import simd

/// Each file has a little-endian JSON length, JSON metadata, and binary buffers, compressed together with raw DEFLATE.
/// Only load trusted motion and mesh resources supplied with the app.
private struct MovementFile {
    var data: Data
    var offset = 0
    enum Failure: Error { case invalid }

    init(_ id: String, _ ext: String, directory: URL?) throws {
        guard let url = directory?.appendingPathComponent(id).appendingPathExtension(ext)
                ?? Bundle.main.url(forResource: id, withExtension: ext) else { throw Failure.invalid }
        data = try (NSData(contentsOf: url) as NSData).decompressed(using: .zlib) as Data
    }

    mutating func take(_ count: Int) throws -> Data {
        guard count > 0, count <= data.count - offset else { throw Failure.invalid }
        defer { offset += count }
        return data.subdata(in: offset..<(offset + count))
    }

    mutating func header<T: Decodable>() throws -> T {
        let size = try take(4).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
        return try JSONDecoder().decode(T.self, from: take(Int(size)))
    }

    mutating func buffer(_ length: Int, device: MTLDevice) throws -> MTLBuffer {
        guard length > 0, length <= data.count - offset,
              let result = data.withUnsafeBytes({ raw in
                  device.makeBuffer(bytes: raw.baseAddress! + offset, length: length, options: .storageModeShared)
              }) else { throw Failure.invalid }
        offset += length
        return result
    }
}

struct MovementMesh {
    let vertices, indices: MTLBuffer
    let indexCount: Int
    struct Layout: Decodable { let vertices, indices: Int }

    fileprivate init(file: inout MovementFile, layout: Layout, device: MTLDevice) throws {
        vertices = try file.buffer(layout.vertices * 48, device: device)
        indices = try file.buffer(layout.indices * 4, device: device)
        indexCount = layout.indices
    }
}

struct MovementAsset {
    struct Info: Decodable {
        let actor: String
        let duration, yaw, pitch: Float
        let times: [Float]
        let joints, bodyVertices: Int
        let equipment: MovementMesh.Layout?
        let envelope: [Float]
        let phases: [Float]
    }
    let info: Info
    let body: MovementMesh
    let equipment: MovementMesh?
    let poses, regions: MTLBuffer
    let bounds: [SIMD3<Float>]
    let center: SIMD3<Float>
    let distance: Float

    init(id: String, device: MTLDevice, directory: URL? = nil) throws {
        var clip = try MovementFile(id, "llmotion", directory: directory)
        let meta: Info = try clip.header()
        var actor = try MovementFile(meta.actor, "llmesh", directory: directory)
        let layout: MovementMesh.Layout = try actor.header()
        guard layout.vertices == meta.bodyVertices, meta.times.count >= 2, meta.joints > 0, meta.duration > 0,
              meta.phases.first == 0, !meta.envelope.isEmpty, meta.envelope.count % 3 == 0 else {
            throw MovementFile.Failure.invalid
        }
        info = meta
        body = try MovementMesh(file: &actor, layout: layout, device: device)
        equipment = try meta.equipment.map { try MovementMesh(file: &clip, layout: $0, device: device) }
        poses = try clip.buffer(meta.times.count * meta.joints * 24, device: device)
        regions = try clip.buffer(meta.phases.count * meta.bodyVertices, device: device)
        guard actor.offset == actor.data.count, clip.offset == clip.data.count else { throw MovementFile.Failure.invalid }
        let e = meta.envelope
        let points = stride(from: 0, to: e.count, by: 3).map { SIMD3(e[$0], e[$0+1], e[$0+2]) * 0.001 }
        let low = points.reduce(points[0], simd_min)
        let high = points.reduce(points[0], simd_max)
        let center = (low + high) * 0.5
        self.center = center
        bounds = points.map { $0 - center }
        distance = max(6.5, simd_length(high - low) * 2.22)
    }
}
