import SwiftUI

struct PaywallView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var commerce: StoreAccess
    @Environment(\.dynamicTypeSize) private var typeSize
    var close: (() -> Void)? = nil

    private var owned: Bool { model.state.entitlement?.purchasedPro == true }

    var body: some View {
        VStack(spacing: 0) {
            if let close {
                HStack {
                    Spacer(minLength: 0)
                    Button(action: close) {
                        Label(L.t(owned ? "action.done" : "store.continueFree"), systemImage: "xmark")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .background(Theme.card, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("paywall.continue")
                }
                .padding(.horizontal, 18)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PremiumHero(owned: owned, compact: false)
                    if owned {
                        Label(L.t("store.owned"), systemImage: "checkmark.seal.fill")
                            .accessibilityIdentifier("paywall.owned")
                    } else if let days = model.state.entitlement?.remainingDays(at: model.now), days > 0, model.hasPro {
                        Text(L.f("store.legacyRemaining", days)).font(.subheadline)
                            .accessibilityIdentifier("paywall.ends")
                    }
                    comparison
                    Paper(elevated: true) {
                        VStack(alignment: .leading, spacing: 14) {
                            feature("store.featureCapacity", icon: "rectangle.stack.fill", ink: Theme.forest, fill: Theme.tint)
                            feature("store.featureHistory", icon: "chart.bar.xaxis", ink: Theme.slate, fill: Theme.slateTint)
                            feature("store.featureExport", icon: "square.and.arrow.up", ink: Theme.ochre, fill: Theme.ochreTint)
                            feature("store.featureWidgets", icon: "rectangle.grid.1x2.fill", ink: Theme.slate, fill: Theme.slateTint)
                            feature("store.featureReminders", icon: "bell.badge.fill", ink: Theme.ochre, fill: Theme.ochreTint)
                            feature("store.featureOrganize", icon: "folder.fill", ink: Theme.forest, fill: Theme.tint)
                            feature("store.featureReview", icon: "photo.on.rectangle", ink: Theme.danger, fill: Theme.dangerTint)
                        }
                    }
                }
                .padding(18)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { purchaseControls }
        }
        .background(Theme.background)
        .foregroundStyle(Theme.text)
        .navigationTitle(L.t("store.open"))
        .navigationBarTitleDisplayMode(.inline)
        .task { if !owned { await commerce.loadProducts() } }
    }

    private var purchaseControls: some View {
        VStack(spacing: 2) {
            if !owned {
                PrimaryButton(title: commerce.price.map { L.f("store.buy", $0) } ?? L.t("store.loadPrice"),
                              id: "paywall.buy", disabled: commerce.working, systemImage: "lock.open.fill") {
                    Task {
                        if commerce.price == nil { await commerce.loadProducts() }
                        else { await commerce.buy { await model.refresh(scheduleReminders: true) } }
                    }
                }
                Text(L.t("store.lifetime")).font(.footnote.weight(.semibold))
            }
            Text(L.t("store.noRecurring")).font(.footnote).foregroundStyle(Theme.muted)
            TextAction(title: L.t("store.restore"), id: "paywall.restore") {
                Task { await commerce.restore { await model.refresh(scheduleReminders: true) } }
            }
            .disabled(commerce.working)
            if commerce.working { ProgressView(L.t("action.loading")) }
            if let status = commerce.status {
                Text(status).font(.footnote).accessibilityIdentifier("paywall.status")
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 9)
        .background(Theme.background)
    }

    private var comparison: some View {
        Paper(elevated: true) {
            VStack(spacing: 7) {
                compareRow("store.compareFeature", "store.freeTier", "store.premiumTier", header: true)
                Divider()
                compareRow("store.compareCapacity", "store.freeCapacity", "store.unlimitedValue")
                compareRow("settings.history", "store.freeHistory", "store.allHistory")
                compareRow("task.reminders", "store.basicReminders", "store.advancedReminders")
                compareRow("widget.guide", "store.basicWidget", "store.allWidgets")
            }
        }
    }

    private func compareRow(_ name: String, _ free: String, _ pro: String, header: Bool = false) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        return layout {
            Text(L.t(name)).fontWeight(.semibold).frame(maxWidth: .infinity, alignment: .leading)
            Text(L.t(free)).foregroundStyle(Theme.muted).frame(maxWidth: .infinity, alignment: .leading)
            Text(L.t(pro)).foregroundStyle(Theme.forest).fontWeight(.semibold)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(header ? .subheadline : .footnote)
        .accessibilityElement(children: .combine)
    }

    private func feature(_ key: String, icon: String, ink: Color, fill: Color) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon).font(.subheadline.weight(.semibold)).foregroundStyle(ink)
                .frame(width: 40, height: 40)
                .background(fill, in: RoundedRectangle(cornerRadius: 11))
                .accessibilityHidden(true)
            Text(L.t(key)).font(.subheadline)
        }
    }
}

struct PremiumHero: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let owned: Bool
    let compact: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L.t(owned ? "store.owned" : "store.open"))
                    .font(compact ? .headline : .largeTitle.bold())
                    .accessibilityIdentifier(compact ? "settings.premiumTitle" : "paywall.title")
                    .accessibilityAddTraits(.isHeader)
                Text(L.t(compact ? "store.lifetime" : "store.heroBody"))
                    .font(.subheadline)
                    .foregroundStyle(Theme.forest)
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            if !typeSize.isAccessibilitySize {
                ZStack(alignment: .bottomTrailing) {
                    Circle().fill(Theme.card.opacity(0.8))
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: compact ? 28 : 42, weight: .medium))
                        .rotationEffect(.degrees(-8))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Image(systemName: "checkmark")
                        .font(.footnote.bold()).foregroundStyle(Theme.ochre)
                        .frame(width: 31, height: 31).background(Theme.ochreTint, in: Circle())
                }
                .frame(width: compact ? 58 : 88, height: compact ? 58 : 88)
                .accessibilityHidden(true)
            }
            if compact { Image(systemName: "chevron.right").font(.caption.bold()).accessibilityHidden(true) }
        }
        .foregroundStyle(Theme.forest)
        .padding(18)
        .background {
            RoundedRectangle(cornerRadius: 20)
                .fill(LinearGradient(colors: [Theme.accent.opacity(0.43), Theme.tint, Theme.card],
                                     startPoint: .topTrailing, endPoint: .bottomLeading))
        }
        .shadow(color: Theme.ink.opacity(0.08), radius: 12, y: 4)
    }
}
