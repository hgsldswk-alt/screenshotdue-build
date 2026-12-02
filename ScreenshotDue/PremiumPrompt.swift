import SwiftUI

struct PremiumPrompt {
    let confirm: () -> Void
    let buy: () -> Void
}

extension AppModel {
    func premiumPrompt(for feature: PremiumFeature, open: @escaping (AppRoute) -> Void,
                       perform: @escaping (_ sample: Bool) -> Void) -> PremiumPrompt? {
        if hasPro { perform(false); return nil }
        guard state.canSample(feature) else { open(.paywall); return nil }
        return PremiumPrompt(confirm: { perform(true) }, buy: { open(.paywall) })
    }
}

extension View {
    func premiumPrompt(_ request: Binding<PremiumPrompt?>) -> some View {
        alert(L.t("premium.sample"), isPresented: Binding(
            get: { request.wrappedValue != nil },
            set: { if !$0 { request.wrappedValue = nil } }
        ), presenting: request.wrappedValue) { prompt in
            Button(L.t("premium.sampleUse"), action: prompt.confirm)
            Button(L.t("store.open"), action: prompt.buy)
            Button(L.t("action.cancel"), role: .cancel) {}
        } message: { _ in
            EmptyView()
        }
    }
}
