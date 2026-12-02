import Charts
import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct ProgressShareView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var series = false
    @State private var share: ShareRequest?
    @State private var requested = false
    @State private var copied = false
    @State private var rendering = false
    @State private var showStatistics = false
    @State private var prompt: PremiumPrompt?
    let milestone: Bool
    let open: (AppRoute) -> Void

    private var counts: ProgressCounts { model.state.progress(at: model.now) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Paper {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L.t("app.name")).font(.subheadline).foregroundStyle(Theme.muted)
                        Text(L.t(milestone ? "milestone.title" : "share.week")).font(.title2.bold())
                        if milestone || model.hasPro || showStatistics {
                            stat(milestone ? 100 : counts.cleared, key: "share.cleared")
                            if !milestone {
                                stat(counts.done, key: "share.done")
                                chart
                            }
                        } else {
                            TextAction(title: L.t("share.showStats"), id: "share.statistics", systemImage: "chart.bar.xaxis") {
                                prompt = model.premiumPrompt(for: .statistics, open: open) { _ in
                                    Task {
                                        do { try await model.consumeSample(.statistics); showStatistics = true }
                                        catch StorageError.needsPro { open(.paywall) }
                                        catch { model.message = L.t("error.storage") }
                                    }
                                }
                            }
                        }
                        HStack {
                            if let qr = ShareCard.qr(AppLinks.download) {
                                Image(uiImage: UIImage(cgImage: qr)).interpolation(.none).resizable()
                                    .frame(width: 66, height: 66).padding(8).background(.white)
                                    .accessibilityLabel(L.t("share.qr"))
                                    .accessibilityIdentifier("share.qr")
                            }
                            VStack(alignment: .leading) {
                                Text(L.t(AppLinks.storeID == nil ? "share.qrPlaceholder" : "share.qr"))
                                Text("#ScreenshotToDo").fontWeight(.semibold)
                            }.font(.subheadline)
                        }
                        if series { Text(L.t("share.series")).font(.footnote).foregroundStyle(Theme.muted) }
                    }
                    .padding(7)
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("share.preview")
                Toggle(L.t("share.includeSeries"), isOn: $series).accessibilityIdentifier("share.series")
                PrimaryButton(title: L.t("share.image"), id: "share.image", disabled: rendering) {
                    prompt = model.premiumPrompt(for: .progressImage, open: open) { _ in makeCard() }
                }
                TextAction(title: L.t("share.csv"), id: "share.csv", systemImage: "tablecells") {
                    prompt = model.premiumPrompt(for: .csvExport, open: open) { _ in
                        makeFile(name: "Screenshot-To-Do.csv", feature: .csvExport, data: exportCSV())
                    }
                }
                .disabled(rendering)
                TextAction(title: L.t("template.copy"), id: "share.copyTemplate", systemImage: "doc.on.doc") {
                    prompt = model.premiumPrompt(for: .templateExport, open: open) { _ in
                        Task {
                            do {
                                let code = try TemplateCode.encode()
                                try await model.consumeSample(.templateExport)
                                UIPasteboard.general.string = code
                                copied = true
                            } catch StorageError.needsPro { open(.paywall) }
                            catch { model.message = L.t("error.template") }
                        }
                    }
                }
                TextAction(title: L.t("template.shareFile"), id: "share.templateFile", systemImage: "doc") {
                    prompt = model.premiumPrompt(for: .templateExport, open: open) { _ in
                        guard let code = try? TemplateCode.encode() else { model.message = L.t("error.template"); return }
                        makeFile(name: "Screenshot-To-Do.stdtemplate", feature: .templateExport, data: Data(code.utf8))
                    }
                }
                .disabled(rendering)
                if copied { Text(L.t("template.copied")).accessibilityIdentifier("share.copied") }
                if requested { Text(L.t("share.requested")).accessibilityIdentifier("share.requested") }
                CleanerLink()
            }
            .padding(18)
        }
        .background(Theme.background)
        .foregroundStyle(Theme.text)
        .navigationTitle(L.t(milestone ? "milestone.title" : "share.progress"))
        .navigationBarTitleDisplayMode(.inline)
        .premiumPrompt($prompt)
        .sheet(item: $share) { request in SystemShare(items: request.items) }
        .task {
            if milestone && model.state.milestonePending {
                await model.perform { try $0.change { $0.milestonePending = false } }
            }
        }
    }

    private struct DayProgress: Identifiable {
        let date: Date
        let count: Int
        var id: Date { date }
    }

    private var chart: some View {
        let calendar = CivilDay.calendar()
        let today = CivilDay(model.now, calendar: calendar)
        let completed = model.state.tasks.filter { $0.completedAt != nil }.compactMap(\.firstCompletedAt)
        let cleared = model.state.deletedAssets.values
        let activity = Dictionary(grouping: completed + Array(cleared), by: { CivilDay($0, calendar: calendar) })
        let days = (0..<7).map { offset in
            let day = today.adding(offset - 6, in: calendar)
            return DayProgress(date: day.date(in: calendar), count: activity[day]?.count ?? 0)
        }
        return VStack(alignment: .leading, spacing: 6) {
            Text(L.t("share.chart")).font(.subheadline.weight(.semibold))
            Chart(days) { day in
                BarMark(x: .value(L.t("share.chartDate"), day.date, unit: .day),
                        y: .value(L.t("share.chartActions"), day.count))
                    .foregroundStyle(Theme.forest)
            }
            .frame(height: 120)
            .accessibilityIdentifier("share.chart")
        }
    }

    private func stat(_ value: Int, key: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value.formatted()).font((typeSize.isAccessibilitySize ? Font.title : .largeTitle).bold()).monospacedDigit()
            Text(L.t(key)).font(.headline)
        }
    }

    private func makeCard() {
        guard !rendering else { return }
        rendering = true
        let content = ShareCardContent(counts: counts, milestone: milestone, appName: L.t("app.name"),
                                       download: AppLinks.download, isPlaceholder: AppLinks.storeID == nil, series: series)
        Task {
            defer { rendering = false }
            let card = await Task.detached(priority: .userInitiated) { ShareCard.render(content) }.value
            do {
                try await model.consumeSample(.progressImage)
                present([card])
            } catch StorageError.needsPro { open(.paywall) }
            catch { model.message = L.t("error.storage") }
        }
    }

    private func makeFile(name: String, feature: PremiumFeature, data: Data) {
        guard !rendering else { return }
        rendering = true
        Task {
            var written: URL?
            defer { rendering = false }
            do {
                let url = try await Task.detached(priority: .utility) {
                    let dir = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
                    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    let url = dir.appendingPathComponent(name)
                    do { try data.write(to: url, options: .atomic) }
                    catch { try? FileManager.default.removeItem(at: dir); throw error }
                    return url
                }.value
                written = url
                try await model.consumeSample(feature)
                if Launch.testing { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
                present([url])
            } catch {
                if let written { try? FileManager.default.removeItem(at: written.deletingLastPathComponent()) }
                if let failure = error as? StorageError, case .needsPro = failure { open(.paywall) }
                else { model.message = L.t("error.storage") }
            }
        }
    }

    private func exportCSV() -> Data {
        let columns = ["form.purpose", "form.date", "task.completedDate", "list.title"].map(L.t)
        let calendar = CivilDay.calendar()
        let lists = Dictionary(uniqueKeysWithValues: (model.state.lists ?? []).map { ($0.id, $0.name) })
        let rows = model.state.tasks.map { task in
            [task.purpose, task.due.date(in: calendar).formatted(.iso8601),
             task.completedAt?.formatted(.iso8601) ?? "", task.listID.flatMap { lists[$0] } ?? L.t("list.inbox")]
        }
        let csv = ([columns] + rows).map { row in
            row.map { field in
                let first = field.trimmingCharacters(in: .whitespacesAndNewlines).first
                let safe = first.map { "=+-@".contains($0) } == true ? "'" + field : field
                return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            }.joined(separator: ",")
        }.joined(separator: "\r\n")
        return Data(("\u{feff}" + csv + "\r\n").utf8)
    }

    private func present(_ items: [Any]) {
        if Launch.testing { requested = true }
        else { share = ShareRequest(items: items) }
    }
}

private struct ShareRequest: Identifiable {
    let id = UUID()
    let items: [Any]
}

private struct SystemShare: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in
            for case let url as URL in items where ["stdtemplate", "csv"].contains(url.pathExtension) {
                try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
            }
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

extension UTType {
    static let screenshotDueTemplate = UTType(exportedAs: "com.hgsldswk.screenshotdue.template")
}

func readTemplateFile(_ url: URL) async throws -> String {
    try await Task.detached(priority: .utility) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: TemplateCode.maxBytes + 1) ?? Data()
        guard data.count <= TemplateCode.maxBytes, let code = String(data: data, encoding: .utf8) else {
            throw StorageError.invalidTemplate
        }
        _ = try TemplateCode.decode(code)
        return code
    }.value
}

struct TemplateImportView: View {
    @EnvironmentObject private var model: AppModel
    @State private var code: String
    @State private var message: String?
    @State private var importing = false
    @State private var prompt: PremiumPrompt?
    let open: (AppRoute) -> Void
    let chooseFile: () -> Void

    init(initial: String?, open: @escaping (AppRoute) -> Void, chooseFile: @escaping () -> Void) {
        _code = State(initialValue: initial ?? "")
        self.open = open
        self.chooseFile = chooseFile
    }

    private var parsed: [TemplateItem]? { try? TemplateCode.decode(code) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L.t("template.help")).foregroundStyle(Theme.muted)
                PasteButton(payloadType: String.self) { values in
                    if let value = values.first { code = value; message = nil }
                }.accessibilityIdentifier("template.paste")
                TextField(L.t("template.placeholder"), text: $code, axis: .vertical)
                    .font(.system(.body, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .lineLimit(2...5)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("template.code")
                TextAction(title: L.t("template.file"), id: "template.file", systemImage: "folder", action: chooseFile)
                    .disabled(importing)
                if let parsed {
                    Paper {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(parsed) { item in
                                Text(L.f("template.summary", item.kind.title, item.days, item.hour))
                            }
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("template.preview")
                } else if !code.isEmpty {
                    Text(L.t("error.template")).foregroundStyle(Theme.danger)
                }
                if let message { Text(message).accessibilityIdentifier("template.result") }
                PrimaryButton(title: L.t("template.import"), id: "template.import", disabled: parsed == nil || importing) {
                    guard let parsed, !importing else { return }
                    prompt = model.premiumPrompt(for: .templateImport, open: open) { sample in
                        importItems(parsed, sample: sample)
                    }
                }
            }
            .padding(18)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background)
        .foregroundStyle(Theme.text)
        .navigationTitle(L.t("template.open"))
        .navigationBarTitleDisplayMode(.inline)
        .premiumPrompt($prompt)
    }

    private func importItems(_ items: [TemplateItem], sample: Bool) {
        importing = true
        Task {
            defer { importing = false }
            do {
                let updated = try await model.apply { try $0.importTemplates(items, sample: sample) }
                message = L.t(updated ? "template.added" : "template.duplicate")
            } catch StorageError.needsPro { open(.paywall) }
            catch { message = L.t("error.storage") }
        }
    }
}
