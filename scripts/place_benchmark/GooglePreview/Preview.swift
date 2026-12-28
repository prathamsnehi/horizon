import SwiftUI
import CoreLocation
import GooglePlacesSwift

struct Card: Decodable {
    let name, location, title, task, why, intent, filter, search: String
    let mins: Int
}

@main
struct PreviewApp: App {
    let cards: [Card]
    let ready: Bool
    init() {
        let environment = ProcessInfo.processInfo.environment
        let url = URL.documentsDirectory.appending(path: "cards.json")
        cards = (try? JSONDecoder().decode([Card].self, from: Data(contentsOf: url))) ?? []
        ready = environment["PREVIEW_KEY"].map { PlacesClient.provideAPIKey($0) } ?? false
    }
    private var start: Int { Int(ProcessInfo.processInfo.environment["PREVIEW_INDEX"] ?? "") ?? 0 }

    var body: some Scene {
        WindowGroup {
            if ready && !cards.isEmpty {
                Deck(cards: cards, index: cards.indices.contains(start) ? start : 0,
                     mode: Mode(rawValue: ProcessInfo.processInfo.environment["PREVIEW_MODE"] ?? "") ?? .photo)
            } else {
                ContentUnavailableView("Launch with run.py", systemImage: "key",
                    description: Text("The benchmark supplies its cards and key at launch."))
            }
        }
    }
}

enum Mode: String, CaseIterable {
    case photo = "Photo", filtered = "Filtered · Pro", check = "Check place"
}

struct GoogleMedia: View {
    @State var query: PlaceDetailsQuery
    let mode: Mode
    let filter: String
    let retry: () -> Void
    @State private var failure: String?

    private var integratedTheme: PlacesMaterialTheme {
        var theme = PlacesMaterialTheme()
        theme.measurement.borderWidth = 0
        theme.shape.cornerRadiusCard = 0
        theme.shape.cornerRadius = 0
        theme.color.surface = Color(uiColor: .systemBackground)
        return theme
    }

    var body: some View {
        VStack(spacing: 4) {
            if mode == .filtered {
                AdvancedPlaceDetailsCompactView(orientation: .vertical, query: $query,
                    configuration: .init(content: [.media(lightbox: true)], theme: integratedTheme),
                    placeDetailsCallback: receive)
                    .mainActions { _ in [] }
                    .cornerActions { _ in [] }
                    .searchMediaOptions(.init(query: filter, rankPreference: .mostRelevant))
            } else {
                PlaceDetailsCompactView(orientation: .vertical, query: $query,
                    configuration: .init(content: mode == .check ? [.name(), .address(), .media(lightbox: true)] : [.media(lightbox: true)], theme: .init()),
                    placeDetailsCallback: receive)
            }
            if let failure {
                Text(failure).font(.caption)
                Button("Retry", action: retry)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    func receive(_ result: PlaceDetailsResult) {
        failure = result.error.map { message(for: $0) }
    }
}

struct Deck: View {
    let cards: [Card]
    @State var index = 0
    @State var mode = Mode.photo
    @State private var ids: [Int: String] = [:]
    @State private var error: String?
    @State private var retry = 0
    @State private var pins = Set<Int>()
    private let peach = Color(red: 1, green: 182/255, blue: 147/255)
    var card: Card { cards[index] }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Button { move(-1) } label: { Image(systemName: "chevron.left").frame(width: 42, height: 40) }
                Spacer()
                Menu {
                    ForEach(cards.indices, id: \.self) { i in
                        Button(cards[i].name) { index = i }
                    }
                } label: {
                    Text(index < 5 ? "Twin Cities" : "San Francisco").bold()
                    Image(systemName: "chevron.down").font(.caption)
                }
                Spacer()
                Button { move(1) } label: { Image(systemName: "chevron.right").frame(width: 42, height: 40) }
            }
            .tint(.primary)
            Picker("Google display", selection: $mode) {
                ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            ProgressView(value: Double(index+1), total: Double(cards.count)).tint(peach)
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Group {
                            if let id = ids[index] {
                                GoogleMedia(query: .init(identifier: .placeID(id)), mode: mode, filter: card.filter) { retry += 1 }
                                    .id("\(index)-\(mode.rawValue)-\(retry)")
                            } else if let error {
                                VStack {
                                    Text(error).font(.callout)
                                    Button("Retry") { retry += 1 }
                                }.frame(height: 200)
                            } else {
                                ProgressView("Finding place…").frame(height: 200)
                            }
                        }.frame(maxWidth: .infinity).padding(.top, mode == .filtered ? 0 : 12).padding(.horizontal, mode == .filtered ? 0 : 10)
                        VStack(alignment: .leading, spacing: 10) {
                            Text(card.title).font(.title2.bold())
                            Label(card.name, systemImage: "mappin.and.ellipse").font(.subheadline.weight(.medium))
                            Text("\(card.mins) min · \(card.intent)").font(.footnote).foregroundStyle(.secondary)
                            Text(card.task).font(.subheadline)
                            Text(card.why).font(.footnote).foregroundStyle(.secondary)
                        }.padding(.horizontal, 20).padding(.vertical, 6)
                    }
                }.id(index)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32))
                HStack(spacing: 60) {
                    action("Pass", "xmark", Color.secondary.opacity(0.14)) { pins.remove(index); move(1) }
                    action(pins.contains(index) ? "Pinned" : "Pin", "mappin.and.ellipse", peach) { pins.insert(index); move(1) }
                }.padding(.vertical, 13)
            }
            .background(.background, in: RoundedRectangle(cornerRadius: 32))
            .shadow(color: .black.opacity(0.03), radius: 9, y: 4)
            .simultaneousGesture(DragGesture(minimumDistance: 35).onEnded { e in
                let t = e.translation
                if abs(t.width) > max(90,abs(t.height)) {
                    if t.width > 0 { pins.insert(index) } else { pins.remove(index) }
                    move(1)
                }
            })
            Text("\(index + 1) of \(cards.count) · " + (mode == .filtered ? "Search “\(card.filter)”" : card.location))
                .font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 18).padding(.bottom, 8)
        .background(Color(uiColor: .systemGroupedBackground))
        .task(id: "\(index)-\(retry)") { await resolve(index) }
    }

    func action(_ title: String, _ icon: String, _ color: Color, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.title2.weight(.semibold))
                    .foregroundStyle(icon == "xmark" ? Color.primary : .black)
                    .frame(width: 64, height: 64).background(color, in: Circle())
                Text(title).font(.caption).foregroundStyle(.secondary)
            }
        }.buttonStyle(.plain)
    }

    func move(_ offset: Int) { index = (index + offset + cards.count) % cards.count }

    func resolve(_ i: Int) async {
        error = nil
        guard ids[i] == nil else { return }
        let center = i < 5 ? CLLocationCoordinate2D(latitude: 44.97, longitude: -93.19)
                           : CLLocationCoordinate2D(latitude: 37.78, longitude: -122.42)
        let request = SearchByTextRequest(textQuery: cards[i].search, placeProperties: [.placeID],
            locationBias: CircularCoordinateRegion(center: center, radius: 25000),
            maxResultCount: 1, isOpenNow: false, rankPreference: .relevance)
        let result = await PlacesClient.shared.responseForSearchByText(with: request)
        guard !Task.isCancelled else { return }
        switch result {
        case .success(let places):
            if let id = places.places?.first?.placeID { ids[i] = id }
            else { error = "No Google place found." }
        case .failure(let failure):
            error = message(for: failure)
        }
    }
}

private func message(for error: Error) -> String {
    switch error as? PlacesError {
    case .network: return "Check your internet connection."
    case .keyInvalid, .keyExpired: return "Check the Google key in .env and relaunch."
    case .incorrectBundleIdentifier: return "Allow the preview bundle ID on the Google key."
    case .usageLimitExceeded, .rateLimitExceeded, .deviceRateLimitExceeded: return "Google request limit reached."
    case .accessNotConfigured: return "Check Places API (New) access for this key."
    default:
        if String(describing: error).localizedCaseInsensitiveContains("permission denied") {
            return "Google denied access. Check Places API (New), billing and key restrictions."
        }
        if String(describing: error).localizedCaseInsensitiveContains("authentication failed") {
            return "Check that Places UI Kit is enabled on both the project and the key."
        }
        return "Google couldn’t load this place."
    }
}
