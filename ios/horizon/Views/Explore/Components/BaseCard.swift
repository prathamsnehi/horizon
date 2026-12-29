import SwiftUI

/// Also presented from Search without advancing the swipe queue.
struct BaseCard: View {
    let areaName: String
    let activePinCount: Int
    let emptyMessage: String?
    let errorMessage: String?
    let activePick: QuickPick?
    let onSearch: (QuickPick?) -> Void
    let onViewMap: () -> Void
    let onSwitchArea: (() -> Void)?

    @State private var selection: QuickPick?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 16) {
                    Image(systemName: "safari.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(Color("AppPrimary"))
                        .accessibilityHidden(true)
                    Text("What are you in the mood for?")
                        .font(.title2.bold())
                        .frame(maxWidth: 245)
                    if let message = errorMessage ?? emptyMessage {
                        Text(message).font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        Text(AreaLabelFormatter.shortDisplayName(areaName))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }

                    VStack(spacing: 8) {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()),
                                                 count: typeSize >= .xxLarge ? 1 : 2)) {
                            ForEach(QuickPick.allCases.filter { $0 != .surprise }) { pick in
                                pickButton(pick)
                            }
                        }
                        pickButton(.surprise)
                    }

                    Button { onSearch(selection) } label: {
                        Text(actionTitle).fontWeight(.semibold).frame(maxWidth: .infinity, minHeight: 32)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .tint(Color("AppPrimary"))
                    .foregroundStyle(Color("AppOnPrimary"))

                    if activePinCount > 0 {
                        Button("View Map", action: onViewMap)
                            .tint(.primary)
                    }
                    if let onSwitchArea, emptyMessage != nil || errorMessage != nil {
                        Button("Change Area", action: onSwitchArea).tint(.primary)
                    }
                }
                .multilineTextAlignment(.center)
                .padding(20)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .onAppear { selection = activePick }
    }

    private func pickButton(_ pick: QuickPick) -> some View {
        Button {
            selection = selection == pick ? nil : pick
        } label: {
            HStack(spacing: 4) {
                if selection == pick { Image(systemName: "checkmark") }
                else if pick == .surprise { Image(systemName: "shuffle") }
                Text(pick.label)
            }
            .font(.subheadline.weight(.medium))
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(selection == pick ? Color("AppPrimary").opacity(0.35)
                        : Color.secondary.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selection == pick ? .isSelected : [])
    }

    private var actionTitle: String {
        if errorMessage != nil && selection == activePick { return "Try Again" }
        return selection == nil ? "Find More Sidequests" : "Find Sidequests"
    }
}
