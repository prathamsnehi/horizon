import SwiftUI

extension Color {
    static let mapAccent = Color(red: 0.38, green: 0.76, blue: 1)
    static let mapGraphite = Color(uiColor: FogGuard.graphite)
}

struct DiscoveryLayer: View {
    let model: MapScreenModel
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    var body: some View {
        let pose = model.camera.pose
        GeometryReader { proxy in
            if pose.fog > 0 {
                let projection = model.camera.projection
                let terrain = ShaderLibrary.contours(.float2(projection.screen), .float2(projection.meters),
                                                     .float2(projection.step), .float(projection.perspective))
                Path { path in
                    path.addRect(CGRect(origin: .zero, size: proxy.size))
                    path.addPath(Path(model.camera.footprint))
                }
                .fill(terrain, style: FillStyle(eoFill: true))
                .opacity(pose.fog)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            if let active = model.active, model.reveal > 0, pose.fog > 0,
               let previous = model.camera.previousFootprint, model.previousCoverage != nil {
                reward(active.pocket, previous: previous)
                    .opacity(pose.fog)
                    .mask { Rectangle().padding(.bottom, 70) }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder private func reward(_ pocket: MapPocket, previous: CGPath) -> some View {
        let unlocked = Path(model.camera.footprint).subtracting(Path(previous))
        if model.shaderReady && !reducedMotion {
            unlocked.fill(model.shader(for: pocket))
        } else {
            unlocked.fill(Color.mapAccent.opacity(0.36 * sin(Double.pi * Double(model.reveal))))
        }
    }
}
