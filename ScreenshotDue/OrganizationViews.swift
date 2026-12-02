import SwiftUI

struct PaletteView: View {
    @EnvironmentObject private var model: AppModel
    @State private var preview: AppPalette?
    @State private var prompt: PremiumPrompt?
    let open: (AppRoute) -> Void

    private var selected: AppPalette { model.hasPro ? model.state.palette ?? .forest : .forest }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HeroCard(due: model.state.sections(at: model.now, calendar: CivilDay.calendar()).today.count,
                         cleared: model.state.progress(at: model.now).cleared, palette: preview ?? selected)
                if preview != nil {
                    Text(L.t("theme.preview")).font(.subheadline).foregroundStyle(Theme.muted)
                }
                ForEach(AppPalette.allCases) { palette in
                    IconTile(title: palette.title, id: "theme." + palette.rawValue,
                             systemImage: (preview ?? selected) == palette ? "checkmark.circle.fill" : "paintpalette",
                             color: palette.ink, tint: palette.surface) {
                        if palette == .forest && !model.hasPro {
                            preview = nil
                        } else {
                            prompt = model.premiumPrompt(for: .theme, open: open) { sample in
                                apply(palette, sample: sample)
                            }
                        }
                    }
                }
            }
            .padding(18)
        }
        .background(Theme.background)
        .foregroundStyle(Theme.text)
        .navigationTitle(L.t("theme.title"))
        .navigationBarTitleDisplayMode(.inline)
        .premiumPrompt($prompt)
    }

    private func apply(_ palette: AppPalette, sample: Bool) {
        Task {
            do {
                if sample {
                    try await model.consumeSample(.theme)
                    preview = palette
                } else {
                    try await model.apply { store in
                        try store.change { state in
                            guard state.hasPro() else { throw StorageError.needsPro }
                            state.palette = palette
                        }
                    }
                    preview = nil
                }
            } catch StorageError.needsPro { open(.paywall) }
            catch { model.message = L.t("error.storage") }
        }
    }
}

struct ListsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var editor: Editor?
    @State private var name = ""
    @State private var deleting: ScreenshotList?
    let open: (AppRoute) -> Void

    private struct Editor {
        var id: UUID?
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L.t("list.help")).font(.subheadline).foregroundStyle(Theme.muted)
                Paper { Label(L.t("list.inbox"), systemImage: "tray") }
                ForEach(model.state.lists ?? []) { list in
                    Paper {
                        HStack {
                            Label(list.name, systemImage: "folder")
                            Spacer()
                            Menu {
                                Button(L.t("action.edit")) { name = list.name; editor = Editor(id: list.id) }
                                Button(L.t("action.delete"), role: .destructive) { deleting = list }
                            } label: {
                                Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                                    .accessibilityLabel(L.t("list.actions"))
                            }
                        }
                    }
                }
                PrimaryButton(title: L.t("list.add"), id: "list.add", systemImage: "plus") {
                    guard model.hasPro else { open(.paywall); return }
                    name = ""
                    editor = Editor()
                }
            }
            .padding(18)
        }
        .background(Theme.background)
        .foregroundStyle(Theme.text)
        .navigationTitle(L.t("list.title"))
        .navigationBarTitleDisplayMode(.inline)
        .alert(L.t("list.name"), isPresented: Binding(get: { editor != nil }, set: { if !$0 { editor = nil } }),
               presenting: editor) { edit in
            TextField(L.t("list.name"), text: $name)
            Button(L.t("action.save")) { save(edit.id) }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button(L.t("action.cancel"), role: .cancel) {}
        } message: { _ in
            EmptyView()
        }
        .alert(L.t("list.delete"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { list in
            Button(L.t("action.delete"), role: .destructive) { remove(list.id) }
            Button(L.t("action.cancel"), role: .cancel) {}
        } message: { _ in
            Text(L.t("list.deleteHelp"))
        }
    }

    private func save(_ id: UUID?) {
        let title = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(50))
        guard !title.isEmpty else { return }
        Task {
            do {
                try await model.apply { store in
                    try store.change { state in
                        var lists = state.lists ?? []
                        if let id {
                            guard let index = lists.firstIndex(where: { $0.id == id }) else { throw StorageError.missing }
                            lists[index].name = title
                        } else {
                            guard state.hasPro() else { throw StorageError.needsPro }
                            lists.append(ScreenshotList(name: title))
                        }
                        state.lists = lists
                    }
                }
            } catch StorageError.needsPro { open(.paywall) }
            catch { model.message = L.t("error.storage") }
        }
    }

    private func remove(_ id: UUID) {
        Task {
            await model.perform { store in
                try store.change { state in
                    state.lists?.removeAll { $0.id == id }
                    for index in state.tasks.indices where state.tasks[index].listID == id {
                        state.tasks[index].listID = nil
                    }
                }
            }
        }
    }
}
