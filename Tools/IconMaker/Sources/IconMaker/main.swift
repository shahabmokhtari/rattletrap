// Draws the app icon with the app's own shader. The part on it is cut from Basso, the sound a Mac makes when something is wrong.
// Usage: swift run IconMaker <Bed.shader> <AppIcon.appiconset>
import AppKit
import MetalKit
import Workshop

let shader = CommandLine.arguments[1], out = URL(fileURLWithPath: CommandLine.arguments[2])
struct Uniforms { var size: SIMD2<Float>; var scale: Float; var dark: Float; var light: SIMD2<Float>; var contrast: Float; var pad: Float = 0 }
struct Instance {
    var pos: SIMD2<Float>; var radius: Float; var kind: Float; var color: SIMD4<Float>
    var rot: Float = 0; var lift: Float = 0; var wobble: Float = 0; var slice: Float = 0
    var grooves: SIMD4<Float> = .zero; var alpha: Float = 1; var zoom: Float = 1; var hover: Float = 0; var kept: Float = 0
}
let sound = ProcessInfo.processInfo.environment["ICON_SOUND"] ?? "Basso", key = Int(ProcessInfo.processInfo.environment["ICON_KEY"] ?? "24")!, turn = Float(ProcessInfo.processInfo.environment["ICON_TURN"] ?? "0.42")!
let path = "/System/Library/Sounds/\(sound).aiff"
let part = Part(path: path, bytes: 0, source: Prospector.source(of: path), features: Analyzer.analyze(path: path)!)
let cam = Machinist.machine(part, forKey: key)!.cam

let device = MTLCreateSystemDefaultDevice()!, lib = try device.makeLibrary(source: String(contentsOfFile: shader, encoding: .utf8), options: nil)
func pipeline(_ v: String, _ f: String) throws -> MTLRenderPipelineState {
    let d = MTLRenderPipelineDescriptor()
    d.vertexFunction = lib.makeFunction(name: v); d.fragmentFunction = lib.makeFunction(name: f)
    let a = d.colorAttachments[0]!
    a.pixelFormat = .bgra8Unorm_srgb; a.isBlendingEnabled = true
    a.sourceRGBBlendFactor = .one; a.sourceAlphaBlendFactor = .one; a.destinationRGBBlendFactor = .oneMinusSourceAlpha; a.destinationAlphaBlendFactor = .oneMinusSourceAlpha
    return try device.makeRenderPipelineState(descriptor: d)
}
/// The plate alone, `px` pixels square. Laid out at 206 pt so that paint grain and edges have a believable size.
func plate(_ px: Int) throws -> CGImage {
    let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb, width: px, height: px, mipmapped: false)
    t.usage = [.renderTarget, .shaderRead]; t.storageMode = .shared
    let target = device.makeTexture(descriptor: t)!
    let c = MTLTextureDescriptor(); c.textureType = .type2DArray; c.pixelFormat = .r32Float; c.width = CamBaker.side; c.height = CamBaker.side; c.arrayLength = 1
    let field = device.makeTexture(descriptor: c)!, n = CamBaker.side
    CamBaker.bake(cam).withUnsafeBytes { field.replace(region: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0, slice: 0, withBytes: $0.baseAddress!, bytesPerRow: n * 4, bytesPerImage: n * n * 4) }
    let red = SIMD4<Float>(pow(Float(0xD6) / 255, 2.2), pow(Float(0x3E) / 255, 2.2), pow(Float(0x24) / 255, 2.2), 1), side: Float = 206
    let items = [Instance(pos: SIMD2(side / 2, side / 2), radius: side * 0.405, kind: 0, color: .zero),
                 Instance(pos: SIMD2(side / 2, side / 2), radius: side * 0.405, kind: 3, color: red, rot: turn, lift: 0.25, wobble: 0.12,
                          grooves: SIMD4(cam.grooves[0], cam.grooves[1], cam.grooves[2], 0), zoom: 0.99, kept: 1)]
    var u = Uniforms(size: SIMD2(side, side), scale: Float(px) / side, dark: 0, light: normalize(SIMD2(-0.55, -0.83)), contrast: 0)
    let p = MTLRenderPassDescriptor(); p.colorAttachments[0].texture = target; p.colorAttachments[0].loadAction = .clear; p.colorAttachments[0].storeAction = .store
    let b = device.makeCommandQueue()!.makeCommandBuffer()!, e = b.makeRenderCommandEncoder(descriptor: p)!, buf = device.makeBuffer(bytes: items, length: items.count * MemoryLayout<Instance>.stride)!
    e.setVertexBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0); e.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
    e.setRenderPipelineState(try pipeline("bedVertex", "bedFragment")); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    e.setRenderPipelineState(try pipeline("partVertex", "partFragment")); e.setVertexBuffer(buf, offset: 0, index: 1); e.setFragmentBuffer(buf, offset: 0, index: 1); e.setFragmentTexture(field, index: 0)
    e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: items.count); e.endEncoding(); b.commit(); b.waitUntilCompleted()
    let ci = CIImage(mtlTexture: target)!.transformed(by: CGAffineTransform(scaleX: 1, y: -1).translatedBy(x: 0, y: -CGFloat(px)))
    return CIContext().createCGImage(ci, from: CGRect(x: 0, y: 0, width: px, height: px))!
}
var images: [[String: String]] = []
for (pt, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let px = pt * scale, s = CGFloat(px) / 1024
    let g = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    g.interpolationQuality = .high
    let r = CGRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    let shape = NSBezierPath(roundedRect: r, xRadius: 185 * s, yRadius: 185 * s).cgPath
    g.saveGState(); g.setShadow(offset: CGSize(width: 0, height: -10 * s), blur: 24 * s, color: CGColor(gray: 0, alpha: 0.32)); g.addPath(shape); g.setFillColor(CGColor(red: 0.69, green: 0.75, blue: 0.72, alpha: 1)); g.fillPath(); g.restoreGState()
    g.saveGState(); g.addPath(shape); g.clip(); g.draw(try plate(max(64, Int((824 * s).rounded()) * 2)), in: r)
    // A pressed edge: light along the top, shade along the bottom.
    g.addPath(shape); g.setLineWidth(10 * s); g.replacePathWithStrokedPath(); g.clip()
    g.drawLinearGradient(CGGradient(colorsSpace: nil, colors: [CGColor(gray: 1, alpha: 0.6), CGColor(gray: 1, alpha: 0.05), CGColor(gray: 0, alpha: 0.28)] as CFArray, locations: [0, 0.5, 1])!, start: CGPoint(x: 0, y: r.maxY), end: CGPoint(x: 0, y: r.minY), options: [])
    g.restoreGState()
    let name = "icon-\(pt)@\(scale)x.png"
    try NSBitmapImageRep(cgImage: g.makeImage()!).representation(using: .png, properties: [:])!.write(to: out.appending(path: name))
    images.append(["idiom": "mac", "size": "\(pt)x\(pt)", "scale": "\(scale)x", "filename": name])
}
try JSONSerialization.data(withJSONObject: ["images": images, "info": ["author": "xcode", "version": 1]], options: [.prettyPrinted, .sortedKeys]).write(to: out.appending(path: "Contents.json"))
