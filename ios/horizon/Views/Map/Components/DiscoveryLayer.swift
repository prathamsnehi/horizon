import SwiftUI

struct DiscoveryLayer: View {
    let model: MapScreenModel
    @State private var shaderReady = false
    @State private var thermalState = ProcessInfo.processInfo.thermalState
    @State private var windStart = ContinuousClock.now
    @State private var pausedAt: ContinuousClock.Instant?
    @State private var revealStart: ContinuousClock.Instant?

    var body: some View {
        let camera = model.camera
        let projection = camera.projection
        let fogOpacity = camera.fogOpacity
        let previous = model.coverageBeforeReveal
        let area = previous == nil ? MapAtlas.start
            : model.completed.first?.pocket(in: model.city.atlas) ?? MapAtlas.start
        let moving = camera.animateFog && thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue
        let mask = FogMask(footprint: camera.footprint, previous: previous == nil ? nil : camera.previousFootprint,
                           fringe: min(24, 43 / projection.metersPerPoint.x))

        // Wind runs independently of camera updates. Keep reveals at 30 Hz in Low Power Mode.
        let interval = previous == nil && ProcessInfo.processInfo.isLowPowerModeEnabled ? 1.0 / 15 : 1.0 / 30
        let paused = !shaderReady || fogOpacity == 0 || (!moving && previous == nil)
        TimelineView(.animation(minimumInterval: interval, paused: paused)) { _ in
            let now = ContinuousClock.now
            let time = windStart.duration(to: pausedAt ?? now) / .seconds(1) * 2.4
            let progress = revealStart.map { min(1, $0.duration(to: now) / .seconds(1.2)) } ?? 0
            if fogOpacity > 0 && shaderReady {
                mask.equatable()
                    .colorEffect(projection.clouds(time: time, area: area, progress: progress))
                    .onChange(of: progress >= 1, initial: true) {
                        if progress >= 1, let previous, model.coverageBeforeReveal === previous { model.finishAnimations() }
                    }
            } else if fogOpacity > 0 {
                Color("CloudShadow").mask(mask).opacity(0.8)
            }
        }
        .onChange(of: previous.map(ObjectIdentifier.init), initial: true) {
            revealStart = previous == nil ? nil : .now
            if previous != nil && (!shaderReady || fogOpacity == 0) { model.finishAnimations() }
        }
        .onChange(of: fogOpacity == 0) {
            if fogOpacity == 0 && previous != nil { model.finishAnimations() }
        }
        .onChange(of: moving, initial: true) {
            if !moving {
                pausedAt = .now
            } else if let pausedAt {
                windStart += pausedAt.duration(to: .now)
                self.pausedAt = nil
            }
        }
        .task {
            do {
                try await projection.clouds(time: 0, area: MapAtlas.start, progress: 0).compile(as: .colorEffect)
                shaderReady = true
            } catch {
                // Leave a static mask in place if Metal is unavailable.
                return
            }
            thermalState = ProcessInfo.processInfo.thermalState
            for await _ in NotificationCenter.default.notifications(named: ProcessInfo.thermalStateDidChangeNotification) {
                thermalState = ProcessInfo.processInfo.thermalState
            }
        }
    }
}

// Soften only the unexplored side. During an unlock, encode the previous
// mask in white under the new black one so even the feather moves with the wave.
private struct FogMask: View, Equatable {
    let footprint: CGPath
    let previous: CGPath?
    let fringe: CGFloat

    var body: some View {
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size)
            if let previous {
                draw(previous, in: bounds, color: .white, context: &context)
                context.drawLayer { layer in
                    draw(footprint, in: bounds, color: .black, context: &layer)
                }
            } else {
                draw(footprint, in: bounds, color: .black, context: &context)
            }
        }
    }

    private func draw(_ path: CGPath, in bounds: CGRect, color: Color, context: inout GraphicsContext) {
        let explored = Path(path)
        var outside = Path(bounds)
        outside.addPath(explored)
        context.fill(outside, with: .color(color), style: FillStyle(eoFill: true))
        guard !explored.isEmpty else { return }
        context.blendMode = .destinationOut
        context.drawLayer { edge in
            edge.addFilter(.blur(radius: fringe * 0.55))
            edge.stroke(explored, with: .color(.black),
                        style: StrokeStyle(lineWidth: 2 * fringe, lineJoin: .round))
        }
        context.blendMode = .normal
    }
}

private extension GroundProjection {
    func clouds(time: Double, area: DiscoveryArea, progress: Double) -> Shader {
        ShaderLibrary.cloudCover(.image(Image("FogDensity")), .float2(screen), .float2(meters),
                                 .float2(metersPerPoint), .float(perspective), .float(time),
                                 .color(Color("CloudShadow")), .color(Color("CloudHighlight")),
                                 .float2(area.center), .float(area.radius), .float(area.seed),
                                 .float(progress), .color(Color("AppPrimary")))
    }
}
