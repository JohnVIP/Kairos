import AppKit
import Metal
import MetalKit

struct FlipFrameMetrics {
    private(set) var drawCostMs: [Double] = []
    private(set) var frameIntervalMs: [Double] = []
    private let capacity = 240

    mutating func record(drawMs: Double, intervalMs: Double?) {
        drawCostMs.append(drawMs)
        if drawCostMs.count > capacity { drawCostMs.removeFirst() }
        if let intervalMs, intervalMs > 0, intervalMs < 250 {
            frameIntervalMs.append(intervalMs)
            if frameIntervalMs.count > capacity { frameIntervalMs.removeFirst() }
        }
    }

    mutating func reset() {
        drawCostMs.removeAll(keepingCapacity: true)
        frameIntervalMs.removeAll(keepingCapacity: true)
    }

    var medianDrawMs: Double { Self.percentile(0.5, of: drawCostMs) }
    var p95DrawMs: Double { Self.percentile(0.95, of: drawCostMs) }
    var medianIntervalMs: Double { Self.percentile(0.5, of: frameIntervalMs) }
    var p95IntervalMs: Double { Self.percentile(0.95, of: frameIntervalMs) }

    static func percentile(_ p: Double, of samples: [Double]) -> Double {
        guard !samples.isEmpty else { return 0 }
        let sorted = samples.sorted()
        let index = min(sorted.count - 1, max(0, Int((Double(sorted.count - 1) * p).rounded())))
        return sorted[index]
    }
}

final class PaperFlipView: NSView {
    private let surface = CAMetalLayer()
    private let ringsLayer = CALayer()
    private let renderer = PaperMeshRenderer()
    private var displayLink: CADisplayLink?
    private var lastSampleTime: CFTimeInterval = 0
    private var lastTickWallTime: CFTimeInterval = 0
    private var trackingTarget: CGFloat?
    private var bias: CGFloat = 0
    private var trackingVelocity: CGFloat = 0
    private var settleVelocity: CGFloat = 0
    private var settleFrom: CGFloat = 0
    private var settleTo: CGFloat = 0
    private var settleStart: CFTimeInterval = 0
    private var settleDuration: CFTimeInterval = 0
    private var settleCompletion: (() -> Void)?
    private(set) var frameMetrics = FlipFrameMetrics()
    var progress: CGFloat = 0 {
        didSet { apply(progress: progress) }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.isGeometryFlipped = true
        isHidden = true
        surface.device = renderer?.device
        surface.pixelFormat = .bgra8Unorm
        surface.isOpaque = false
        surface.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        layer?.addSublayer(surface)
        layer?.addSublayer(ringsLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }

    func prewarm(front: NSImage, kind: PaperKind, scale: CGFloat) {
        let size = CGSize(width: max(1, (bounds.width * scale).rounded()),
                          height: max(1, (bounds.height * scale).rounded()))
        renderer?.prewarm(image: front, kind: kind, drawableSize: size)
    }

    func prepare(front: NSImage, kind: PaperKind, rings: NSImage, bias: CGFloat) -> Bool {
        guard let renderer, renderer.prepare(image: front, kind: kind) else { return false }
        self.bias = bias
        lastSampleTime = 0
        lastTickWallTime = 0
        trackingVelocity = 0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ringsLayer.contents = rings.cgImage(forProposedRect: nil, context: nil, hints: nil)
        isHidden = false
        CATransaction.commit()
        updateSurfaceLayout()
        return true
    }

    func hideFlip() {
        stopDisplayLink()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        isHidden = true
        CATransaction.commit()
        trackingTarget = nil
        settleCompletion = nil
    }

    func track(_ value: CGFloat) {
        guard !isHidden else { return }
        if trackingTarget == nil { lastSampleTime = CACurrentMediaTime() }
        trackingTarget = value
        startDisplayLink()
    }

    func settle(to target: CGFloat, duration: CFTimeInterval, completion: @escaping () -> Void) {
        settleFrom = progress
        settleTo = target
        settleDuration = max(0.12, duration)
        settleStart = CACurrentMediaTime()
        let distance = settleTo - settleFrom
        trackingTarget = nil
        settleVelocity = settleStart - lastSampleTime < 0.08 && abs(distance) > 0.001
            ? trackingVelocity * settleDuration / distance : 0
        settleCompletion = completion
        startDisplayLink()
    }

    override func layout() {
        super.layout()
        updateSurfaceLayout()
        if !isHidden { apply(progress: progress) }
    }

    private func updateSurfaceLayout() {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let scale = window?.backingScaleFactor ?? 2
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ringsLayer.frame = bounds
        surface.frame = bounds
        surface.contentsScale = scale
        surface.drawableSize = CGSize(width: (bounds.width * scale).rounded(),
                                      height: (bounds.height * scale).rounded())
        CATransaction.commit()
    }

    private func apply(progress: CGFloat) {
        guard !isHidden, window?.isVisible == true else { return }
        let start = CACurrentMediaTime()
        renderer?.draw(on: surface, progress: progress, bias: bias)
        let drawMs = (CACurrentMediaTime() - start) * 1000
        let intervalMs = lastTickWallTime > 0 ? (start - lastTickWallTime) * 1000 : nil
        lastTickWallTime = start
        frameMetrics.record(drawMs: drawMs, intervalMs: intervalMs)
    }

    private func startDisplayLink() {
        guard displayLink == nil else { return }
        let link = displayLink(target: self, selector: #selector(tick))
        displayLink = link
        link.add(to: .main, forMode: .common)
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
    }

    @objc private func tick() {
        let now = displayLink?.targetTimestamp ?? CACurrentMediaTime()
        if let target = trackingTarget {
            let elapsed = now - lastSampleTime
            guard elapsed > 0 else { return }
            let next = PageMotion.follow(from: progress, to: target, elapsed: elapsed)
            trackingVelocity = (next - progress) / elapsed
            lastSampleTime = now
            if abs(target - next) < 0.0003 {
                progress = target
                trackingTarget = nil
                stopDisplayLink()
            } else {
                progress = next
            }
            return
        }
        let t = (now - settleStart) / settleDuration
        if t < 1 {
            let fraction = PageMotion.fraction(time: t, initialSpeed: settleVelocity)
            progress = settleFrom + (settleTo - settleFrom) * fraction
        } else {
            progress = settleTo
            let done = settleCompletion
            settleCompletion = nil
            done?()
            // Stop displayLink only if completion did not immediately queue another turn.
            if settleCompletion == nil && trackingTarget == nil {
                stopDisplayLink()
            }
        }
    }
}

private final class PaperMeshRenderer {
    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let shadowPipeline: MTLRenderPipelineState
    private let samples: Int
    private let indexBuffer: MTLBuffer
    private let meshBuffers: [MTLBuffer]
    private let available = DispatchSemaphore(value: 3)
    private var frameIndex = 0
    private var colorTexture: MTLTexture?
    private let depthState: MTLDepthStencilState
    private let textureLoader: MTKTextureLoader
    private var texture: MTLTexture?
    private var recentPages: [(image: NSImage, texture: MTLTexture)] = []
    private var stockTextures = [PaperKind: MTLTexture]()
    private var stock: MTLTexture?
    private var depthTexture: MTLTexture?

    init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let indices = device.makeBuffer(bytes: PageGeometry.indices,
                  length: PageGeometry.indices.count * MemoryLayout<UInt16>.stride) else { return nil }
        let bytes = (PageGeometry.vertexCount + PageGeometry.shadowCount) * MemoryLayout<PaperVertex>.stride
        let buffers = (0..<3).compactMap { _ in device.makeBuffer(length: bytes, options: .storageModeShared) }
        guard buffers.count == 3 else { return nil }
        meshBuffers = buffers
        indexBuffer = indices
        samples = device.supportsTextureSampleCount(4) ? 4 : 1
        self.device = device
        self.queue = queue
        textureLoader = MTKTextureLoader(device: device)
        let depth = MTLDepthStencilDescriptor()
        depth.depthCompareFunction = .less
        depth.isDepthWriteEnabled = true
        guard let depthState = device.makeDepthStencilState(descriptor: depth) else { return nil }
        self.depthState = depthState
        do {
            let library = try device.makeLibrary(source: Self.shader, options: nil)
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: "projectPaper")
            descriptor.fragmentFunction = library.makeFunction(name: "paintPaper")
            descriptor.depthAttachmentPixelFormat = .depth32Float
            descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
            descriptor.rasterSampleCount = samples
            pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
            descriptor.fragmentFunction = library.makeFunction(name: "castShadow")
            shadowPipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            NSLog("Could not build paper renderer: %@", error.localizedDescription)
            return nil
        }
    }

    func prewarm(image: NSImage, kind: PaperKind, drawableSize: CGSize) {
        _ = uploadPageTexture(image)
        ensureStockTexture(kind)
        let width = Int(drawableSize.width)
        let height = Int(drawableSize.height)
        if width > 1, height > 1 {
            ensureRenderTargets(width: width, height: height)
        }
    }

    func prepare(image: NSImage, kind: PaperKind) -> Bool {
        texture = uploadPageTexture(image)
        ensureStockTexture(kind)
        stock = stockTextures[kind]
        return texture != nil && stock != nil
    }

    private func uploadPageTexture(_ image: NSImage) -> MTLTexture? {
        if let index = recentPages.firstIndex(where: { $0.image === image }) {
            let entry = recentPages.remove(at: index)
            recentPages.append(entry)
            return entry.texture
        }
        let options: [MTKTextureLoader.Option: Any] = [
            .origin: MTKTextureLoader.Origin.topLeft,
            .generateMipmaps: true,
            .SRGB: false
        ]
        guard let bitmap = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let uploaded = try? textureLoader.newTexture(cgImage: bitmap, options: options) else { return nil }
        recentPages.append((image, uploaded))
        if recentPages.count > 8 { recentPages.removeFirst() }
        return uploaded
    }

    private func ensureStockTexture(_ kind: PaperKind) {
        guard stockTextures[kind] == nil, let paper = AssetStore.stock(for: kind) else { return }
        let options: [MTKTextureLoader.Option: Any] = [
            .origin: MTKTextureLoader.Origin.topLeft,
            .generateMipmaps: true,
            .SRGB: false
        ]
        stockTextures[kind] = try? textureLoader.newTexture(cgImage: paper, options: options)
    }

    private func ensureRenderTargets(width: Int, height: Int) {
        guard depthTexture?.width != width || depthTexture?.height != height else { return }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .depth32Float, width: width, height: height, mipmapped: false)
        if samples > 1 {
            descriptor.textureType = .type2DMultisample
            descriptor.sampleCount = samples
        }
        descriptor.storageMode = .private
        descriptor.usage = .renderTarget
        depthTexture = device.makeTexture(descriptor: descriptor)
        if samples > 1 {
            descriptor.pixelFormat = .bgra8Unorm
            colorTexture = device.makeTexture(descriptor: descriptor)
        }
    }

    func draw(on surface: CAMetalLayer, progress: CGFloat, bias: CGFloat) {
        guard let texture, let stock, available.wait(timeout: .now()) == .success else { return }
        var submitted = false
        defer { if !submitted { available.signal() } }
        guard let drawable = surface.nextDrawable(), let command = queue.makeCommandBuffer() else { return }
        let width = drawable.texture.width
        let height = drawable.texture.height
        ensureRenderTargets(width: width, height: height)
        guard let depthTexture else { return }
        let pass = MTLRenderPassDescriptor()
        if samples > 1 {
            guard let colorTexture else { return }
            pass.colorAttachments[0].texture = colorTexture
            pass.colorAttachments[0].resolveTexture = drawable.texture
        } else {
            pass.colorAttachments[0].texture = drawable.texture
        }
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = samples > 1 ? .multisampleResolve : .store
        pass.depthAttachment.texture = depthTexture
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        guard let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { return }
        command.addCompletedHandler { [available] _ in available.signal() }
        let buffer = meshBuffers[frameIndex]
        frameIndex = (frameIndex + 1) % meshBuffers.count
        let vertices = buffer.contents().bindMemory(to: PaperVertex.self,
            capacity: PageGeometry.vertexCount + PageGeometry.shadowCount)
        PageGeometry.writeMesh(progress: progress, bias: bias,
            into: .init(start: vertices, count: PageGeometry.vertexCount),
            shadow: .init(start: vertices + PageGeometry.vertexCount, count: PageGeometry.shadowCount))
        var parameters = SIMD4(Float(progress), Float(DesignMetrics.paperWidth),
                               Float(DesignMetrics.sheetHeight), Float(DesignMetrics.paperCorner))
        encoder.setDepthStencilState(depthState)
        encoder.setFragmentBytes(&parameters, length: MemoryLayout<SIMD4<Float>>.stride, index: 0)
        encoder.setRenderPipelineState(shadowPipeline)
        encoder.setVertexBuffer(buffer, offset: PageGeometry.vertexCount * MemoryLayout<PaperVertex>.stride, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: PageGeometry.shadowCount)
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBuffer(buffer, offset: 0, index: 0)
        encoder.setFragmentTexture(texture, index: 0)
        encoder.setFragmentTexture(stock, index: 1)
        encoder.drawIndexedPrimitives(type: .triangle, indexCount: PageGeometry.indices.count,
                                      indexType: .uint16, indexBuffer: indexBuffer, indexBufferOffset: 0)
        encoder.endEncoding()
        command.present(drawable)
        submitted = true
        command.commit()
    }

    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct Vertex {
        float x, y, z, u, v, facing, distanceToLip;
    };
    struct Surface {
        float4 position [[position]];
        float2 uv;
        float facing;
        float distanceToLip;
    };
    vertex Surface projectPaper(uint index [[vertex_id]], const device Vertex *vertices [[buffer(0)]]) {
        Vertex v = vertices[index];
        return { float4(v.x, v.y, v.z, 1), float2(v.u, v.v), v.facing, v.distanceToLip };
    }
    fragment float4 castShadow(Surface in [[stage_in]], constant float4 &params [[buffer(0)]]) {
        float2 size = params.yz;
        float2 corner = abs(in.uv - 0.5) * size - (0.5 * size - params.w);
        float mask = 1.0 - smoothstep(params.w - 1.0, params.w, length(max(corner, 0.0)));
        float lift = smoothstep(0.0, 0.21, params.x) * (1.0 - smoothstep(0.84, 1.0, params.x));
        float d = max(0.0, in.facing);
        float shadow = 0.19 * exp(-d / (4.0 + 9.0 * lift)) + 0.13 * exp(-d / 46.0);
        return float4(0.035, 0.026, 0.016, 1) * (shadow * mask * lift);
    }
    fragment float4 paintPaper(Surface in [[stage_in]], texture2d<float> paper [[texture(0)]],
                               texture2d<float> stockMap [[texture(1)]],
                               constant float4 &params [[buffer(0)]]) {
        constexpr sampler linearFilter(coord::normalized, address::clamp_to_edge, filter::linear, mip_filter::linear);
        float4 texel = paper.sample(linearFilter, in.uv);
        if (texel.a < 0.025) discard_fragment();
        float f = in.facing;
        float3 front = texel.rgb / max(texel.a, 0.025);
        float3 stock = stockMap.sample(linearFilter, in.uv).rgb;
        float3 back = mix(stock, float3(0.98, 0.962, 0.915), 0.22);
        float crown = sin(3.14159 * in.uv.x);
        float lip = smoothstep(0.87, 1.0, in.uv.y);
        float fold = smoothstep(0.15, 0.35, params.x);
        float selfShadow = exp(-abs(in.distanceToLip) / 29.0) * fold;
        back *= 0.79 + 0.115 * (-f) + 0.053 * crown + 0.045 * lip;
        back += 0.085 * exp(-14.0 * (f + 0.69) * (f + 0.69));
        front *= (0.76 + 0.24 * max(f, 0.0)) * (1.0 - 0.155 * selfShadow);
        back += 0.08 * smoothstep(0.997, 1.0, in.uv.y);
        float3 color = mix(back, front, smoothstep(-0.14, 0.22, f));
        float rim = 1.0 - smoothstep(0.0, 0.15, abs(f - 0.075));
        color += float3(1, 0.975, 0.91) * (0.095 * rim + 0.06 * smoothstep(0.996, 1.0, in.uv.y) * (1.0 - abs(f)));
        float alpha = texel.a * (1.0 - smoothstep(0.91, 1.0, params.x));
        return float4(color * alpha, alpha);
    }
    """
}
