import SwiftUI
import UIKit

struct WidgetGuideView: View {
    @EnvironmentObject private var model: AppModel
    @State private var samples: Set<PremiumFeature> = []
    @State private var prompt: PremiumPrompt?
    let open: (AppRoute) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(L.t("widget.help")).font(.subheadline).foregroundStyle(Theme.muted)
                Paper(elevated: true) {
                    VStack(alignment: .leading, spacing: 12) {
                        heading("widget.home", icon: "square.grid.2x2.fill", color: Theme.slate, tint: Theme.slateTint)
                        homePreview(data(.small, showImages: samples.contains(.widgetStyle)))
                        if model.hasPro {
                            Toggle(L.t("settings.thumbnails"), isOn: Binding(
                                get: { model.state.widgetThumbnails },
                                set: { value in
                                    Task { await model.perform({ try $0.change { $0.widgetThumbnails = value } }, reminders: true) }
                                }
                            ))
                            .accessibilityIdentifier("settings.thumbnails")
                        } else {
                            sampleButton("widget.photoStyle", feature: .widgetStyle, id: "widget.style")
                        }
                        if samples.contains(.homeWidget) {
                            homePreview(data(.large, preview: samples.contains(.homeWidget)), large: true)
                        }
                        sampleButton("widget.moreSizes", feature: .homeWidget, id: "widget.sizes")
                    }
                }
                Paper(elevated: true) {
                    VStack(alignment: .leading, spacing: 12) {
                        heading("widget.lock", icon: "lock.fill", color: Theme.forest, tint: Theme.tint)
                        lockPreview(data(.lock, preview: samples.contains(.lockWidget)))
                        if !model.hasPro {
                            sampleButton("widget.lockPreview", feature: .lockWidget, id: "widget.tryLock")
                        }
                        Text(L.t("settings.widgetPrivacy")).font(.footnote).foregroundStyle(Theme.muted)
                    }
                }
                if !model.hasPro { Text(L.t("widget.locked")).accessibilityIdentifier("widget.locked") }
            }
            .padding(18)
        }
        .background(Theme.background)
        .foregroundStyle(Theme.text)
        .navigationTitle(L.t("widget.guide"))
        .navigationBarTitleDisplayMode(.inline)
        .premiumPrompt($prompt)
    }

    private func heading(_ title: String, icon: String, color: Color, tint: Color) -> some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 32, height: 32)
                .background(tint, in: Circle())
                .accessibilityHidden(true)
            Text(L.t(title)).font(.headline).accessibilityAddTraits(.isHeader)
        }
    }

    private func homePreview(_ preview: TodayWidgetData, large: Bool = false) -> some View {
        TodayWidgetPanel(data: preview, lock: false, limit: large ? 6 : 2)
            .padding(13)
            .frame(maxWidth: 285, minHeight: large ? 210 : 112)
            .background(Theme.background, in: RoundedRectangle(cornerRadius: 22))
            .shadow(color: Theme.ink.opacity(0.12), radius: 8, y: 4)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(large ? "widget.largePreview" : "widget.homePreview")
            .padding(13)
            .frame(maxWidth: .infinity)
            .background {
                RoundedRectangle(cornerRadius: 16)
                    .fill(LinearGradient(colors: [Theme.tint, Theme.slateTint], startPoint: .topLeading,
                                         endPoint: .bottomTrailing))
            }
    }

    private func lockPreview(_ preview: TodayWidgetData) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "lock.fill").font(.caption).accessibilityHidden(true)
            TodayWidgetPanel(data: preview, lock: true)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: 190, minHeight: 52)
                .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 13))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("widget.lockPreview")
        }
        .foregroundStyle(.white)
        .padding(12)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 16)
                .fill(LinearGradient(colors: [Theme.forestFill, Theme.ink], startPoint: .topLeading,
                                     endPoint: .bottomTrailing))
        }
    }

    private func data(_ variant: DueWidgetVariant, preview: Bool = false, showImages: Bool = false) -> TodayWidgetData {
        let data = TodayWidgetData.prepare(state: model.state, at: model.now, variant: variant, preview: preview,
                                           previewThumbnails: showImages) { id in
            guard let store = model.store else { return nil }
            return PhotoData.image(at: store.imageURL(id, thumbnail: true), edge: 75)
        }
        guard preview || showImages, data.count == 0 else { return data }
        let example = TodayWidgetData.Row(id: UUID(), purpose: L.t("demo.ticket"), time: L.t("form.today"),
                                          thumbnail: showImages ? UIImage(systemName: "photo.fill") : nil)
        return TodayWidgetData(enabled: true, count: 1, nextTime: nil, rows: [example])
    }

    private func sampleButton(_ key: String, feature: PremiumFeature, id: String) -> some View {
        TextAction(title: L.t(key), id: id, systemImage: "square.dashed") {
            if model.hasPro {
                if samples.contains(feature) { samples.remove(feature) }
                else { samples.insert(feature) }
                return
            }
            prompt = model.premiumPrompt(for: feature, open: open) { _ in
                Task {
                    do { try await model.consumeSample(feature); samples.insert(feature) }
                    catch StorageError.needsPro { open(.paywall) }
                    catch { model.message = L.t("error.storage") }
                }
            }
        }
    }
}
