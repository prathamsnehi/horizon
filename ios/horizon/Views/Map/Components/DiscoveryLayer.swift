import SwiftUI

struct DiscoveryLayer: View {
    let model: MapScreenModel
    @State private var shaderReady = false

    var body: some View {
        let camera = model.camera
        GeometryReader { proxy in
            if camera.pose.fog > 0 {
                let projection = camera.projection
                let terrain = ShaderLibrary.contours(.float2(projection.screen), .float2(projection.meters),
                                                     .float2(projection.step), .float(projection.perspective),
                                                     .color(Color("AppSecondaryText")))
                Path { path in
                    path.addRect(CGRect(origin: .zero, size: proxy.size))
                    path.addPath(Path(camera.footprint))
                }
                .fill(terrain, style: FillStyle(eoFill: true))
                .opacity(camera.pose.fog)

                if let area = model.revealArea, let quest = model.completed.first,
                   let footprint = camera.revealFootprint {
                    UnlockEffect(path: Path(footprint), projection: projection, pocket: quest.pocket,
                                 shaderReady: shaderReady) {
                        if model.revealArea === area { model.finishAnimations() }
                    }
                    .id(ObjectIdentifier(area))
                    .opacity(camera.pose.fog)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            do {
                try await model.camera.projection.discovery(MapAtlas.start, progress: 0).compile(as: .shapeStyle)
                shaderReady = true
            } catch {
                shaderReady = false
            }
        }
    }
}

private struct UnlockEffect: View {
    let path: Path
    let projection: GroundProjection
    let pocket: MapPocket
    let shaderReady: Bool
    let finish: () -> Void
    @State private var start = ContinuousClock.now

    var body: some View {
        TimelineView(.animation) { _ in
            let progress = min(1, start.duration(to: .now) / .seconds(1.2))
            Group {
                if shaderReady {
                    path.fill(projection.discovery(pocket, progress: progress), style: FillStyle(eoFill: true))
                } else {
                    path.fill(Color("AppPrimary").opacity(0.36 * sin(.pi * progress)), style: FillStyle(eoFill: true))
                }
            }
            .onChange(of: progress >= 1, initial: true) { if progress >= 1 { finish() } }
        }
        .onDisappear(perform: finish)
    }
}

private extension GroundProjection {
    func discovery(_ pocket: MapPocket, progress: Double) -> Shader {
        ShaderLibrary.discovery(.float2(screen), .float2(meters), .float2(step), .float(perspective),
                                .float2(pocket.center), .float(pocket.radius), .float(pocket.seed),
                                .float(progress), .color(Color("AppPrimary")), .color(Color("AppBackground")),
                                .color(Color("AppSecondaryText")))
    }
}
