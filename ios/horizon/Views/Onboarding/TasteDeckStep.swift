//
//  TasteDeckStep.swift
//  horizon
//
//  Screen 2 — 8-Card Taste Swipe Deck reusing SwipeDeck physics.
//  Primes muscle memory for Tab 2 Explore while capturing high-signal tastes.
//  Shows a live "Done" button once >= 2 cards are liked.
//

import SwiftUI

struct TasteDeckStep: View {
    @Bindable var model: OnboardingFlowScreenModel
    let onContinue: () -> Void

    private let cards = TasteCard.presets

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Eyebrow(text: "YOUR TASTE", color: Color("AppPrimary"))
                    Text("Swipe what draws you out.")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Color("AppPrimaryText"))
                }

                Spacer()

                if model.interests.count >= 2 {
                    Button(action: onContinue) {
                        HStack(spacing: 5) {
                            Text("Done (\(model.interests.count))")
                                .font(.footnote.weight(.bold))
                            Image(systemName: "arrow.right")
                                .font(.caption2.weight(.bold))
                        }
                        .foregroundStyle(.black)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(Color("AppPrimary"), in: Capsule())
                    }
                    .buttonStyle(PressableButtonStyle())
                } else {
                    Button("Skip") { onContinue() }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color("AppSecondaryText"))
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)

            SwipeDeck(
                items: cards,
                onFinished: onContinue,
                onSwipe: { card, direction in
                    if direction == .right {
                        if !model.interests.contains(card.label) {
                            model.toggleInterest(card.label)
                        }
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    } else {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                    return true
                }
            ) { deckCard in
                TasteCardFace(
                    card: deckCard.item,
                    position: deckCard.index + 1,
                    total: cards.count,
                    onSkip: { deckCard.swipe(.left) },
                    onLike: { deckCard.swipe(.right) }
                )
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 18)
        }
    }
}

private struct TasteCardFace: View {
    let card: TasteCard
    let position: Int
    let total: Int
    let onSkip: () -> Void
    let onLike: () -> Void

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                Image(card.photo)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()

                LinearGradient(
                    colors: [.black.opacity(0.25), .clear, .black.opacity(0.84)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Image(systemName: card.icon)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.black)
                            .frame(width: 34, height: 34)
                            .background(Color("AppPrimary"), in: Circle())

                        Spacer()

                        Text("\(position) of \(total)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(.black.opacity(0.5), in: Capsule())
                    }

                    Spacer()

                    VStack(alignment: .leading, spacing: 8) {
                        Text(card.label)
                            .font(.title.weight(.bold))
                            .foregroundStyle(.white)

                        Text(card.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.86))
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    DeckActionButtons(
                        passIcon: "xmark",
                        passLabel: "Not my vibe",
                        commitIcon: "heart.fill",
                        commitLabel: "Count me in",
                        captionColor: .white.opacity(0.86),
                        onPass: onSkip,
                        onCommit: onLike
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.top, 6)
                }
                .padding(22)
            }
        }
    }
}
