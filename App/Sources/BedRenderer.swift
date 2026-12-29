import MetalKit
import Workshop

/// Draws the machine: enamel, wells, cams, holes and pegs, in one pass.
@MainActor final class BedRenderer: NSObject, MTKViewDelegate {
    struct Uniforms { var size: SIMD2<Float>; var scale: Float; var dark: Float; var light: SIMD2<Float>; var contrast: Float; var pad: Float = 0 }
    struct Instance {
        var pos: SIMD2<Float>; var radius: Float; var kind: Float
        var color: SIMD4<Float>
        var rot: Float = 0; var lift: Float = 0; var wobble: Float = 0; var slice: Float = 0
        var grooves: SIMD4<Float> = .zero
        var alpha: Float = 1; var zoom: Float = 1; var hover: Float = 0; var kept: Float = 0
    }

    private let device: any MTLDevice
    private let queue: any MTLCommandQueue
    private let bed: any MTLRenderPipelineState
    private let part: any MTLRenderPipelineState
    private let cams: any MTLTexture
    private let buffers: [any MTLBuffer]
    private var frame = 0
    private let gate = DispatchSemaphore(value: 3)
    private let stage: StageState
    var layout = BenchLayout(size: CGSize(width: 1180, height: 800))
    var isDark = false
    var showsFocus = false
    static let maxInstances = keyCount * 3 + 320 + 4

    /// Frame intervals over 1.5 times the display's own, for the test harness.
    private(set) var framesDrawn = 0

    static let colors: [SIMD4<Float>] = [0xD9A21B, 0xC9CED1, 0xC93A22, 0x2B62A8, 0x2F8A5B].map { h in
        func c(_ s: Int) -> Float { pow(Float(h >> s & 255) / 255, 2.2) }
        return SIMD4(c(16), c(8), c(0), 1)
    }

    init?(stage: StageState, view: MTKView) {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(), let source = Bundle.main.url(forResource: "Bed", withExtension: "shader").flatMap({ try? String(contentsOf: $0, encoding: .utf8) }),
              let lib = try? device.makeLibrary(source: source, options: nil) else { return nil }
        self.device = device; self.queue = queue; self.stage = stage
        view.device = device
        view.colorPixelFormat = .bgra8Unorm_srgb
        func pipeline(_ v: String, _ f: String, blend: Bool) -> (any MTLRenderPipelineState)? {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = lib.makeFunction(name: v); d.fragmentFunction = lib.makeFunction(name: f)
            let a = d.colorAttachments[0]!
            a.pixelFormat = view.colorPixelFormat
            a.isBlendingEnabled = blend
            a.sourceRGBBlendFactor = .one; a.sourceAlphaBlendFactor = .one
            a.destinationRGBBlendFactor = .oneMinusSourceAlpha; a.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            return try? device.makeRenderPipelineState(descriptor: d)
        }
        let t = MTLTextureDescriptor()
        t.textureType = .type2DArray; t.pixelFormat = .r16Float
        t.width = CamBaker.side; t.height = CamBaker.side; t.arrayLength = keyCount * 2
        t.usage = .shaderRead; t.storageMode = .shared
        guard let bed = pipeline("bedVertex", "bedFragment", blend: false), let part = pipeline("partVertex", "partFragment", blend: true),
              let cams = device.makeTexture(descriptor: t) else { return nil }
        self.bed = bed; self.part = part; self.cams = cams
        buffers = (0..<3).compactMap { _ in device.makeBuffer(length: Self.maxInstances * MemoryLayout<Instance>.stride, options: .storageModeShared) }
        guard buffers.count == 3 else { return nil }
        super.init()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        upload()
        guard view.bounds.width > 1, let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let commands = queue.makeCommandBuffer(), let e = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        gate.wait()
        frame = (frame + 1) % 3
        let buffer = buffers[frame]
        let items = build(at: stage.now + (view.window?.screen.map { 1 / Double(max($0.maximumFramesPerSecond, 30)) } ?? 0))
        items.withUnsafeBytes { buffer.contents().copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
        var u = Uniforms(size: SIMD2(Float(view.bounds.width), Float(view.bounds.height)), scale: Float(view.drawableSize.width / view.bounds.width),
                         dark: isDark ? 1 : 0, light: normalize(SIMD2(-0.55, -0.83)),
                         contrast: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast ? 1 : 0)
        e.setVertexBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        e.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        e.setRenderPipelineState(bed)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.setRenderPipelineState(part)
        e.setVertexBuffer(buffer, offset: 0, index: 1)
        e.setFragmentBuffer(buffer, offset: 0, index: 1)
        e.setFragmentTexture(cams, index: 0)
        e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: items.count)
        e.endEncoding()
        let gate = gate
        commands.addCompletedHandler(Self.release(gate))
        commands.present(drawable)
        commands.commit()
        framesDrawn += 1
    }

    // Runs on Metal's own thread, so it must not belong to the main actor.
    private nonisolated static func release(_ gate: DispatchSemaphore) -> @Sendable (any MTLCommandBuffer) -> Void { { _ in gate.signal() } }

    private func upload() {
        guard !stage.pendingBakes.isEmpty else { return }
        let n = CamBaker.side
        for b in stage.pendingBakes {
            let half = b.field.map { Float16($0) }
            half.withUnsafeBytes {
                cams.replace(region: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0, slice: b.slice, withBytes: $0.baseAddress!, bytesPerRow: n * 2, bytesPerImage: n * n * 2)
            }
        }
        stage.pendingBakes = []
    }

    private func build(at t: Double) -> [Instance] {
        var out: [Instance] = []
        out.reserveCapacity(Self.maxInstances)
        let calm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        func v(_ p: CGPoint) -> SIMD2<Float> { SIMD2(Float(p.x), Float(p.y)) }
        let R = Float(layout.wellRadius), r = Float(layout.holeRadius)

        for k in 0..<keyCount { out.append(Instance(pos: v(layout.well(k)), radius: R, kind: 0, color: .zero, hover: stage.hover == .well(k) ? 1 : 0)) }
        for l in 0..<5 {
            for s in 0..<Groove.steps {
                let pos = v(layout.hole(l, s)), since = Float(t - stage.pegSince[l][s])
                let passing = t >= stage.stepAt[s] ? exp(-Float(t - stage.stepAt[s]) * 9) : 0
                let isCursor = showsFocus && stage.cursor.map { $0.lane == l && $0.step == s } ?? false
                let hover: Float = stage.hover == .hole(lane: l, step: s) || isCursor ? 1 : 0
                out.append(Instance(pos: pos, radius: r, kind: 1, color: .zero, grooves: SIMD4(0, 0, 0, stage.pegs[l][s] == nil ? passing : 0), hover: hover))
                guard let peg = stage.pegs[l][s] else { continue }
                let hit = t >= stage.pegStruckAt[l][s] ? Float(t - stage.pegStruckAt[l][s]) : 10
                let grow = calm ? 1 : 1 - exp(-since * 26) * cos(since * 34)
                let bounce = calm ? 0 : exp(-hit * 13) * abs(sin(hit * 21))
                // Quieter hits are smaller pegs.
                let size = 0.66 + 0.34 * peg.velocity
                out.append(Instance(pos: pos - SIMD2(0, bounce * r * 0.55), radius: r, kind: 2, color: Self.colors[l], lift: bounce,
                                    wobble: calm ? 0 : exp(-hit * 6) * sin(hit * 40) * 0.5,
                                    grooves: SIMD4(0, 0, 0, exp(-hit * 10)), zoom: max(0.01, grow) * size, hover: hover * 0.6))
            }
        }
        for k in 0..<keyCount {
            let p = stage.parts[k], pos = v(layout.well(k)), color = Self.colors[Family.of(key: k).rawValue]
            guard p.hasCam else { continue }
            let g = stage.cams[k].grooves
            if let old = p.oldSlice, p.leavesAt.isFinite {
                let a = calm ? 1 : Float(max(0, min(1, (t - p.leavesAt) / 0.20)))
                if a < 1 {
                    out.append(Instance(pos: pos - SIMD2(0, a * a * R * 0.5), radius: R, kind: 3, color: color, lift: a, slice: Float(old),
                                        grooves: SIMD4(0.5, 0.5, 0.5, 0), alpha: 1 - a * a, zoom: 1 + 0.28 * a * a))
                }
            }
            guard p.landsAt.isFinite else { continue }
            let drop = StageState.dropTime * 0.62, toGo = p.landsAt - t
            if toGo > drop, !calm { continue }
            // Falls, lands, and gives twice on the spindle.
            var zoom: Float = 1, alpha: Float = 1, lift: Float = 0, wobble: Float = 0
            if toGo > 0, !calm {
                let f = Float(toGo / drop)
                zoom = 1 + 0.55 * f * (2 - f) * f; lift = f; alpha = min(1, (1 - f) * 3)
            } else if !calm {
                let s = Float(-toGo)
                lift = exp(-s * 11) * abs(sin(s * 17)) * 0.35
                wobble = exp(-s * 5) * sin(s * 34) * 0.35
            }
            let dt = Float(t - p.struckAt)
            var flash: Float = 0, rot: Float = 0
            if dt >= 0, dt < 6 {
                if calm { flash = p.strength * exp(-dt * 5) } else {
                    flash = p.strength * exp(-dt * 16) * 0.75
                    lift += p.strength * exp(-dt * 9) * abs(sin(dt * 15 + 0.35))
                    wobble += p.strength * exp(-dt * 3.4) * sin(dt * 46) * 0.42
                }
            }
            if !calm { rot = stage.angle(p, at: t) }
            out.append(Instance(pos: pos, radius: R, kind: 3, color: color, rot: rot, lift: lift, wobble: wobble, slice: Float(p.slice),
                                grooves: SIMD4(g[0], g[1], g[2], flash), alpha: alpha, zoom: zoom,
                                hover: stage.hover == .well(k) ? 1 : 0, kept: p.kept ? 1 : 0))
        }
        return out
    }
}
