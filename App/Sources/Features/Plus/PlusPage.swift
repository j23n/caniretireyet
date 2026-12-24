import StoreKit
import SwiftUI

/// Plus in the new design (UI.md, "Plus"): what's free for good, what Plus
/// adds, and the two ways to pay. Settings pushes it, and the paywall is
/// the same page in a sheet (``PlusPaywall``).
struct PlusPage: View {
    /// What it was opened for; `nil` from Settings.
    var feature: PlusFeature?

    @Environment(PlusStore.self) private var plus
    @Environment(\.purchase) private var purchase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var chosen = PlusProduct.yearly
    @State private var isBuying = false
    @State private var isRestoring = false
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                header
                VStack(alignment: .leading, spacing: Metrics.m) {
                    line("Free for good", PlusWords.free)
                    line("With Plus", PlusWords.withPlus)
                }
                .calmCard()
                if plus.hasPlus {
                    line("You have Plus", PlusSection.status(plus.access))
                        .privacySensitiveInFeedback()
                        .calmCard()
                } else {
                    offers
                }
                if let message {
                    Text(verbatim: message)
                        .font(.app(.callout))
                        .foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("If you stop paying, everything you made stays yours. A year renews until you cancel it in your "
                    + "Apple Account’s subscriptions.")
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Restore Purchases") { restore() }
                    .buttonStyle(.calm(.quiet))
                    .disabled(isBuying || isRestoring)
            }
            .padding(Metrics.l)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("Plus")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task { await plus.loadPrices() }
    }

    private var header: some View {
        let tint = BlockTint(.orange)
        return VStack(alignment: .leading, spacing: Metrics.m) {
            Text(verbatim: "⭐️")
                .font(.app(.largeTitle))
                .accessibilityHidden(true)
            Text(verbatim: feature?.title ?? "Plus tells you how to get there sooner")
                .font(.app(.title).bold())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
        .foregroundStyle(tint.ink)
        .padding(Metrics.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.surface, in: RoundedRectangle(cornerRadius: Calm.cardRadius, style: .continuous))
    }

    private func line(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title)
                .font(.app(.body).weight(.semibold))
                .foregroundStyle(Palette.ink)
            Text(verbatim: text)
                .font(.app(.body))
                .foregroundStyle(Palette.secondaryInk)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    // MARK: Paying

    @ViewBuilder
    private var offers: some View {
        if let prices = plus.prices {
            let shape = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Metrics.s))
                : AnyLayout(HStackLayout(spacing: Metrics.s))
            shape {
                offer(.yearly, "A year", prices.yearly, prices.freeTrial.map { "The first \($0) is free" }
                    ?? "Renews each year")
                offer(.lifetime, "Once and for all", prices.lifetime, "Nothing renews")
            }
            .fixedSize(horizontal: false, vertical: true)
            .disabled(isBuying || isRestoring)
            Button { buy() } label: {
                Group {
                    if isBuying { ProgressView() } else { Text("Get Plus") }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.calm(.main))
            .disabled(isBuying || isRestoring)
        } else {
            HStack(spacing: Metrics.s) {
                ProgressView().controlSize(.small)
                Text("Asking the App Store for prices…")
            }
            .font(.app(.callout))
            .foregroundStyle(Palette.secondaryInk)
        }
    }

    private func offer(_ product: PlusProduct, _ title: String, _ price: String, _ detail: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: Calm.cardRadius, style: .continuous)
        let isChosen = chosen == product
        return Button { chosen = product } label: {
            VStack(alignment: .leading, spacing: Metrics.xs) {
                Text(verbatim: title)
                    .font(.app(.body).weight(.semibold))
                Spacer(minLength: Metrics.m)
                Text(verbatim: price)
                    .font(.app(.title).bold())
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(verbatim: detail)
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.leading)
            .foregroundStyle(Palette.ink)
            .padding(Metrics.l)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Palette.card, in: shape)
            .overlay { shape.strokeBorder(isChosen ? Calm.accent : Palette.border, lineWidth: isChosen ? 3 : 1) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func buy() {
        guard let product = plus.product(chosen) else { return }
        isBuying = true
        message = nil
        Task {
            defer { isBuying = false }
            do {
                // The paywall closes, and this page changes, once ``PlusStore/hasPlus`` does.
                _ = try await plus.complete(purchase(product))
            } catch {
                message = error.localizedDescription
            }
        }
    }

    private func restore() {
        isRestoring = true
        message = nil
        Task {
            message = await plus.restore()
            isRestoring = false
        }
    }
}

#Preview("Plus") {
    NavigationStack { PlusPage() }
        .environment(PlusStore(access: .free, prices: .sample))
}
