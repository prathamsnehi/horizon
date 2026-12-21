import SwiftUI

struct MapScreen: View {
    let model: MapScreenModel
    let openQuest: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @State private var headingHeight: CGFloat = 62
    @State private var mapRevision = 0
    private let token = Bundle.main.object(forInfoDictionaryKey: "HorizonMapboxPublicToken") as? String ?? ""

    private var mapAvailable: Bool { token.hasPrefix("pk.") && model.camera.failure == nil }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if mapAvailable {
                    MapboxView(model: model, token: token, reducedMotion: reducedMotion,
                               topInset: proxy.safeAreaInsets.top + headingHeight + 12)
                        .id(mapRevision)
                        .ignoresSafeArea()
                    DiscoveryLayer(model: model)
                        .ignoresSafeArea()
                        .clipped()
                } else {
                    unavailable
                }
                VStack(spacing: 0) {
                    MapControls(model: model, mapAvailable: mapAvailable, openQuest: openQuest)
                        .padding(.horizontal, 20)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headingHeight = $0 }
                    Spacer(minLength: 10)
                    if mapAvailable {
                        MapQuestSheet(model: model, height: proxy.size.height)
                            .padding(.horizontal, 8)
                            .padding(.bottom, 12)
                            .liquidGlass(in: RoundedRectangle(cornerRadius: 30), tint: .black.opacity(0.4))
                            .padding(.horizontal, 12)
                            .padding(.bottom, 8)
                            .animation(motion, value: model.selected)
                            .animation(motion, value: model.active)
                            .animation(motion, value: model.expanded)
                    }
                }
                .padding(.top, 8)
            }
        }
        .background(Color.mapGraphite.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .tint(Color.mapAccent)
        .task { await model.prepareShader() }
    }

    private var motion: Animation? { reducedMotion ? nil : .snappy(duration: 0.34) }

    private var unavailable: some View {
        ContentUnavailableView {
            Label("Map unavailable", systemImage: "map")
        } description: {
            Text(model.camera.failure ?? "Mapbox is not configured for this build. You can still use My quest, Explore, and Logbook.")
        } actions: {
            if token.hasPrefix("pk.") {
                Button("Retry") {
                    model.camera.failure = nil
                    mapRevision += 1
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }
}
