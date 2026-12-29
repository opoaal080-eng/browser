import SwiftUI
import WebKit

struct Library: View {
    @EnvironmentObject var browser: Browser
    @Environment(\.dismiss) private var dismiss
    @AppStorage("engine") private var engine = Engine.google
    @AppStorage("look") private var look = Look.dusk
    let panel: Panel
    let initial: String
    @State private var input = ""
    @State private var name = ""
    @State private var error = ""
    @State private var clearing = false
    @State private var busy = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            List {
                switch panel {
                case .search: search
                case .settings: settings
                case .tabs: tabs
                case .favorites: favorites
                case .history: links($browser.history)
                case .bookmarks: links($browser.bookmarks)
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle(panel.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(panel == .search ? "Отмена" : "Готово") { dismiss() }
                }
                ToolbarItem(placement: .cancellationAction) {
                    if panel == .history && !browser.history.isEmpty {
                        Button("Очистить", role: .destructive) { clearing = true }
                    } else if panel == .favorites || panel == .bookmarks { EditButton() }
                }
            }
            .confirmationDialog(panel == .settings ? "Удалить cookies и кэш всех сайтов? Потребуется повторный вход." : "Удалить всю историю?", isPresented: $clearing, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) {
                    if panel == .settings {
                        busy = true
                        WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) { busy = false }
                    } else { browser.history = [] }
                }
            }
        }
        .onAppear {
            if panel == .search {
                input = initial
                focused = true
            }
        }
    }

    private func open(_ target: URL) {
        browser.current.load(target)
        dismiss()
    }

    private func submit() {
        if let url = engine.resolve(input) { open(url) }
        else { error = "Введите запрос или ссылку HTTP или HTTPS." }
    }

    private func field(_ hint: String) -> some View {
        HStack {
            TextField(hint, text: $input).keyboardType(.webSearch)
                .textInputAutocapitalization(.never).autocorrectionDisabled().focused($focused)
                .onChange(of: input) { _, _ in error = "" }
            if !input.isEmpty {
                Button("Стереть", systemImage: "xmark.circle.fill") { input = ""; focused = true }
                    .buttonStyle(.borderless).labelStyle(.iconOnly).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var search: some View {
        Section {
            field("Поиск или адрес сайта").submitLabel(.go).onSubmit(submit)
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            if !input.isEmpty {
                Button(action: submit) {
                    Label(Engine.address(input) == nil ? "Найти в \(engine.rawValue)" : "Открыть сайт", systemImage: "arrow.right.circle")
                }
            }
        }
        let items = browser.bookmarks + (browser.isPrivate ? [] : browser.history)
        let filtered = items.filter { input.isEmpty || $0.title.localizedCaseInsensitiveContains(input) || $0.url.absoluteString.localizedCaseInsensitiveContains(input) }
        if !filtered.isEmpty {
            Section(browser.isPrivate ? "Закладки" : "Закладки и история") {
                ForEach(filtered.prefix(8)) { item in row(item) }
            }
        }
    }

    @ViewBuilder private var settings: some View {
        if !browser.isPrivate {
            Section("Оформление") {
                Picker("Тема", selection: $look) {
                    ForEach(Look.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
            }
        }
        Section {
            Picker("Поисковик", selection: $engine) {
                ForEach(Engine.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
        }
        if !browser.isPrivate {
            Section {
                Button("Удалить данные сайтов", role: .destructive) { clearing = true }.disabled(busy)
                if busy { ProgressView() }
            } footer: {
                Text("Закладки, избранное и история останутся на этом устройстве. В истории хранятся последние 200 адресов.")
            }
        }
        Section("Приватный режим") {
            Text("Нажмите на очки на главной странице. История не записывается, а данные сайтов хранятся до выхода из режима. Сайты и провайдер по-прежнему могут видеть вашу активность.")
        }
    }

    @ViewBuilder private var tabs: some View {
        Button("Новая вкладка", systemImage: "plus") { dismiss(); browser.add() }
        ForEach(browser.tabs, id: \.self) { page in
            HStack {
                Button {
                    dismiss()
                    if let i = browser.tabs.firstIndex(of: page) { browser.index = i }
                } label: {
                    HStack {
                        Image(systemName: page.home ? "house.fill" : "globe")
                            .font(.title3)
                            .frame(width: 40, height: 40)
                            .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 13))
                        Text(page.home ? "Luma" : page.item?.title ?? "Загрузка…")
                            .lineLimit(2).foregroundStyle(.primary)
                        Spacer()
                        if page === browser.current { Image(systemName: "checkmark.circle.fill") }
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.borderless)
                Button("Закрыть", systemImage: "xmark") { browser.close(page) }
                    .labelStyle(.iconOnly).buttonStyle(.bordered)
            }
        }
    }

    @ViewBuilder private var favorites: some View {
        Section("Новый сайт") {
            TextField("Название", text: $name)
            field("Адрес сайта")
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            Button("Добавить") {
                guard let url = Engine.address(input) else { error = "Проверьте адрес сайта."; return }
                guard !browser.favorites.contains(where: { $0.url == url }) else { error = "Такой адрес уже есть."; return }
                let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
                browser.favorites.append(LinkItem(title: title.isEmpty ? url.host ?? input : title, url: url))
                input = ""
                name = ""
                focused = false
            }.disabled(input.isEmpty)
        }
        links($browser.favorites)
    }

    @ViewBuilder private func links(_ items: Binding<[LinkItem]>) -> some View {
        if items.wrappedValue.isEmpty {
            Text("Здесь пока пусто").foregroundStyle(.secondary)
        } else {
            ForEach(items.wrappedValue) { item in row(item) }
                .onDelete { items.wrappedValue.remove(atOffsets: $0) }
                .onMove { items.wrappedValue.move(fromOffsets: $0, toOffset: $1) }
        }
    }

    private func row(_ item: LinkItem) -> some View {
        Button { open(item.url) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).foregroundStyle(.primary).lineLimit(1)
                Text(item.url.absoluteString).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }.buttonStyle(.plain)
    }
}
