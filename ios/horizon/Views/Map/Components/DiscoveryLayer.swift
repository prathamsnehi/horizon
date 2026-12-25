//
//  DiscoveryLayer.swift
//  horizon
//
//  Synchronous direct-Metal GPU SDF fog view (`FogMetalView`) backed by a
//  `CAMetalLayer` with `presentsWithTransaction = true`.
//  - Renders atomically inside the SAME CoreAnimation frame as `MKMapView`
//    during pans/zooms (eliminates SwiftUI UIHostingConfiguration 1-frame lag).
//  - Rasterizes at up to 2x Retina scale (eliminates 1x edge stair-stepping).
//  - Drives calm 30 Hz wind drift (15 Hz Low Power Mode, paused under Reduce
//    Motion / serious thermals / hidden) and 60 Hz 1.2s unlock reveal waves.
//

import Metal
import MetalKit
import QuartzCore
import UIKit
import simd

/// Byte-identical to `struct FogUniforms` in `Discovery.metal` (160 bytes).
private struct FogUniforms {
    var screen: SIMD2<Float>
    var meters: SIMD2<Float>
    var metersPerPoint: SIMD2<Float>
    var viewSize: SIMD2<Float>
    var phaseA: SIMD4<Float>
    var phaseB: SIMD4<Float>
    var shade: SIMD4<Float>
    var highlight: SIMD4<Float>
    var accent: SIMD4<Float>
    var revealCenter: SIMD2<Float>
    var revealRadius: Float
    var revealSeed: Float
    var perspective: Float
    var time: Float
    var progress: Float
    var contentScale: Float
    var fogOpacity: Float
    var pocketCount: Int32
    var _pad: SIMD2<Float> = .zero
}

@MainActor
final class FogMetalView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }

    private var metalLayer: CAMetalLayer { layer as! CAMetalLayer }
    private let device: MTLDevice?
    private let commandQueue: MTLCommandQueue?
    private let pipelineState: MTLRenderPipelineState?
    private let fogTexture: MTLTexture?

    private var displayLink: CADisplayLink?
    private var thermalObserver: NSObjectProtocol?
    private var thermalState = ProcessInfo.processInfo.thermalState

    private var windStart = ContinuousClock.now
    private var pausedAt: ContinuousClock.Instant?
    private var revealStart: ContinuousClock.Instant?
    private var lastRevealNonce = -1

    private weak var camera: MapCameraModel?
    private var onRevealComplete: (() -> Void)?

    // Cached resolved colors (updated live on Light/Dark trait changes).
    private var shadeRGBA = SIMD4<Float>(0.10, 0.12, 0.16, 1.0)
    private var highlightRGBA = SIMD4<Float>(0.22, 0.25, 0.30, 1.0)
    private var accentRGBA = SIMD4<Float>(0.97, 0.69, 0.56, 1.0)
    private var pocketSIMD: [SIMD4<Float>] = [SIMD4<Float>(0, 0, 0, 0)]
    private var lastPackedFloats: [Float] = []

    init(camera: MapCameraModel, onRevealComplete: @escaping () -> Void) {
        self.camera = camera
        self.onRevealComplete = onRevealComplete

        let mtlDevice = MTLCreateSystemDefaultDevice()
        self.device = mtlDevice
        self.commandQueue = mtlDevice?.makeCommandQueue()
        self.pipelineState = mtlDevice.flatMap(Self.makePipeline(device:))
        self.fogTexture = mtlDevice.flatMap(Self.loadFogTexture(device:))

        super.init(frame: .zero)

        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true

        let renderScale = min(UIScreen.main.scale, 2.0)
        contentScaleFactor = renderScale
        metalLayer.device = mtlDevice
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.isOpaque = false
        metalLayer.framebufferOnly = true
        metalLayer.contentsScale = renderScale
        // Atomic sync with MKMapView's CoreAnimation frame during pan/zoom!
        metalLayer.presentsWithTransaction = true

        resolvePaletteColors()

        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: FogMetalView, _) in
            view.resolvePaletteColors()
            view.renderSynchronously()
        }

        thermalObserver = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.thermalState = ProcessInfo.processInfo.thermalState
                self.syncDisplayLink()
            }
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    deinit {
        displayLink?.invalidate()
        if let thermalObserver {
            NotificationCenter.default.removeObserver(thermalObserver)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = metalLayer.contentsScale
        let targetW = max(1, Int((bounds.width * scale).rounded()))
        let targetH = max(1, Int((bounds.height * scale).rounded()))
        if Int(metalLayer.drawableSize.width) != targetW || Int(metalLayer.drawableSize.height) != targetH {
            metalLayer.drawableSize = CGSize(width: targetW, height: targetH)
        }
        renderSynchronously()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            stopDisplayLink()
        } else {
            syncDisplayLink()
            renderSynchronously()
        }
    }

    /// Called synchronously from `MapSurface.refreshGPUFog` inside the exact
    /// same CoreAnimation commit as `MKMapView`'s visible-region update.
    func syncAndRenderNow() {
        guard let camera else { return }

        // Reconcile reveal nonce transitions.
        if camera.revealNonce != lastRevealNonce {
            lastRevealNonce = camera.revealNonce
            if camera.activeRevealArea != nil {
                revealStart = .now
                if pipelineState == nil || camera.fogOpacity <= 0.001 {
                    onRevealComplete?()
                }
            } else {
                revealStart = nil
            }
        }

        if camera.fogOpacity <= 0.001 && camera.activeRevealArea != nil {
            onRevealComplete?()
        }

        // Convert flat [Float] pockets to [SIMD4<Float>] only when changed.
        if camera.gpuPocketFloats != lastPackedFloats {
            lastPackedFloats = camera.gpuPocketFloats
            let count = lastPackedFloats.count / 4
            if count > 0 {
                var arr: [SIMD4<Float>] = []
                arr.reserveCapacity(count)
                for i in 0..<count {
                    let b = i * 4
                    arr.append(SIMD4<Float>(
                        lastPackedFloats[b],
                        lastPackedFloats[b + 1],
                        lastPackedFloats[b + 2],
                        lastPackedFloats[b + 3]
                    ))
                }
                pocketSIMD = arr
            } else {
                pocketSIMD = [SIMD4<Float>(0, 0, 0, 0)]
            }
        }

        syncDisplayLink()
        renderSynchronously()
    }

    // MARK: DisplayLink for Wind & Reveal Animation

    private func syncDisplayLink() {
        guard let camera, window != nil else {
            stopDisplayLink()
            return
        }

        let isRevealing = camera.activeRevealArea != nil
        let moving = camera.animateFog && thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue
        let visible = camera.fogOpacity > 0.001 && !isHidden

        if !moving {
            if pausedAt == nil { pausedAt = .now }
        } else if let pausedAt {
            windStart += pausedAt.duration(to: .now)
            self.pausedAt = nil
        }

        let shouldTick = visible && (moving || isRevealing) && pipelineState != nil
        if shouldTick {
            let link: CADisplayLink
            if let existing = displayLink {
                link = existing
            } else {
                link = CADisplayLink(target: self, selector: #selector(tick))
                link.add(to: .main, forMode: .common)
                displayLink = link
            }
            let targetFPS: Float = isRevealing ? 60 : (ProcessInfo.processInfo.isLowPowerModeEnabled ? 15 : 30)
            link.preferredFrameRateRange = CAFrameRateRange(
                minimum: min(15, targetFPS),
                maximum: targetFPS,
                preferred: targetFPS
            )
        } else {
            stopDisplayLink()
        }
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
    }

    @objc private func tick() {
        renderSynchronously()
    }

    // MARK: Synchronous Metal Render Pass

    private func renderSynchronously() {
        guard let camera,
              !isHidden,
              camera.fogOpacity > 0.001,
              bounds.width > 1,
              bounds.height > 1,
              let commandQueue,
              let pipelineState,
              let fogTexture else {
            return
        }

        // Ensure drawableSize is valid before acquiring nextDrawable.
        let scale = metalLayer.contentsScale
        let targetW = max(1, Int((bounds.width * scale).rounded()))
        let targetH = max(1, Int((bounds.height * scale).rounded()))
        if Int(metalLayer.drawableSize.width) != targetW || Int(metalLayer.drawableSize.height) != targetH {
            metalLayer.drawableSize = CGSize(width: targetW, height: targetH)
        }

        guard let drawable = metalLayer.nextDrawable(),
              let commandBuffer = commandQueue.makeCommandBuffer() else {
            return
        }

        let now = ContinuousClock.now
        let time = Float((windStart.duration(to: pausedAt ?? now) / .seconds(1)) * 2.4)
        let revealArea = camera.activeRevealArea
        let progress: Float = {
            guard revealArea != nil, let revealStart else { return 0 }
            return Float(min(1.0, revealStart.duration(to: now) / .seconds(1.2)))
        }()

        let projection = camera.projection
        let phases = camera.cloudPhases
        var uniforms = FogUniforms(
            screen: SIMD2<Float>(Float(projection.screen.x), Float(projection.screen.y)),
            meters: SIMD2<Float>(Float(projection.meters.x), Float(projection.meters.y)),
            metersPerPoint: SIMD2<Float>(Float(projection.metersPerPoint.x), Float(projection.metersPerPoint.y)),
            viewSize: SIMD2<Float>(Float(bounds.width), Float(bounds.height)),
            phaseA: phases.phaseA,
            phaseB: phases.phaseB,
            shade: shadeRGBA,
            highlight: highlightRGBA,
            accent: accentRGBA,
            revealCenter: SIMD2<Float>(Float(revealArea?.center.x ?? 0), Float(revealArea?.center.y ?? 0)),
            revealRadius: Float(revealArea?.radius ?? 0),
            revealSeed: Float(revealArea?.seed ?? 0),
            perspective: Float(projection.perspective),
            time: time,
            progress: progress,
            contentScale: Float(scale),
            fogOpacity: Float(camera.fogOpacity),
            pocketCount: Int32(pocketSIMD.count)
        )

        let passDesc = MTLRenderPassDescriptor()
        passDesc.colorAttachments[0].texture = drawable.texture
        passDesc.colorAttachments[0].loadAction = .clear
        passDesc.colorAttachments[0].storeAction = .store
        passDesc.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)

        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: passDesc) else {
            return
        }
        encoder.setRenderPipelineState(pipelineState)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<FogUniforms>.stride, index: 0)
        pocketSIMD.withUnsafeBytes { raw in
            if let base = raw.baseAddress, raw.count > 0 {
                encoder.setFragmentBytes(base, length: raw.count, index: 1)
            }
        }
        encoder.setFragmentTexture(fogTexture, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()

        // Atomic CoreAnimation presentation locks fog to MKMapView's exact frame!
        commandBuffer.commit()
        commandBuffer.waitUntilScheduled()
        drawable.present()

        if revealArea != nil && progress >= 1.0 {
            onRevealComplete?()
        }
    }

    // MARK: Asset & Color Resolution

    private func resolvePaletteColors() {
        shadeRGBA = Self.rgba(for: UIColor(named: "CloudShadow", in: .main, compatibleWith: traitCollection), fallback: SIMD4(0.10, 0.12, 0.16, 1))
        highlightRGBA = Self.rgba(for: UIColor(named: "CloudHighlight", in: .main, compatibleWith: traitCollection), fallback: SIMD4(0.22, 0.25, 0.30, 1))
        accentRGBA = Self.rgba(for: UIColor(named: "AppMapAccent", in: .main, compatibleWith: traitCollection), fallback: SIMD4(0.97, 0.69, 0.56, 1))
    }

    private static func rgba(for color: UIColor?, fallback: SIMD4<Float>) -> SIMD4<Float> {
        guard let color else { return fallback }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        if color.getRed(&r, green: &g, blue: &b, alpha: &a) {
            return SIMD4<Float>(Float(r), Float(g), Float(b), Float(a))
        }
        var white: CGFloat = 0
        if color.getWhite(&white, alpha: &a) {
            return SIMD4<Float>(Float(white), Float(white), Float(white), Float(a))
        }
        return fallback
    }

    private static func makePipeline(device: MTLDevice) -> MTLRenderPipelineState? {
        guard let library = device.makeDefaultLibrary(),
              let vertexFn = library.makeFunction(name: "fogVertex"),
              let fragmentFn = library.makeFunction(name: "fogFragment") else {
            return nil
        }
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = vertexFn
        desc.fragmentFunction = fragmentFn
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        return try? device.makeRenderPipelineState(descriptor: desc)
    }

    private static func loadFogTexture(device: MTLDevice) -> MTLTexture? {
        guard let cgImage = UIImage(named: "FogDensity")?.cgImage else { return nil }
        let width = cgImage.width
        let height = cgImage.height
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        let texDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        texDesc.usage = [.shaderRead]
        guard let texture = device.makeTexture(descriptor: texDesc) else { return nil }
        texture.replace(
            region: MTLRegionMake2D(0, 0, width, height),
            mipmapLevel: 0,
            withBytes: pixels,
            bytesPerRow: bytesPerRow
        )
        return texture
    }
}
