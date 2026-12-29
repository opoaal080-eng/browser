import SwiftUI
import WebKit

enum Look: String, CaseIterable {
    case dusk = "Сумерки", sunrise = "Рассвет", automatic = "Как на iPhone"
    var scheme: ColorScheme? {
        switch self {
        case .dusk: return .dark
        case .sunrise: return .light
        case .automatic: return nil
        }
    }
}

extension Color {
    static let midnight = Color(red: 0.045, green: 0.065, blue: 0.13)
    static let dawn = Color(red: 0.91, green: 0.95, blue: 1)
    static let lilac = Color(red: 0.73, green: 0.63, blue: 1)
    static let glacier = Color(red: 0.41, green: 0.83, blue: 1)
    static let cobalt = Color(red: 0.18, green: 0.35, blue: 0.92)
}

@main
struct LumaApp: App {
    @StateObject private var browser = Browser()
    @AppStorage("look") private var look = Look.dusk
    var body: some Scene {
        WindowGroup {
            Chrome(page: browser.current)
                .id(ObjectIdentifier(browser.current))
                .environmentObject(browser)
                .preferredColorScheme(browser.isPrivate ? .dark : look.scheme)
                .tint(browser.isPrivate ? Color.lilac : Color.accentColor)
        }
    }
}

struct Site: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> WKWebView { web }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

enum Panel: String, Identifiable {
    case search = "Поиск", favorites = "Избранное", bookmarks = "Закладки"
    case history = "История", settings = "Настройки", tabs = "Вкладки"
    var id: String { rawValue }
}

struct Chrome: View {
    @EnvironmentObject var browser: Browser
    @ObservedObject var page: Page
    @State private var panel: Panel?
    @State private var confirmExit = false
    @State private var find = false
    @State private var query = ""
    @State private var missing = false
    @State private var initial = ""
    @Environment(\.scenePhase) private var phase

    @Environment(\.colorScheme) private var scheme
    private var dark: Bool { scheme == .dark }
    private var accent: Color { browser.isPrivate ? .lilac : dark ? .glacier : .cobalt }

    var body: some View {
        VStack(spacing: 0) {
            if page.home {
                StartView(panel: $panel, changeMode: changeMode)
            } else {
                ZStack {
                    Site(web: page.web)
                    if page.requested != nil {
                        Color(uiColor: .systemBackground).overlay(ProgressView())
                    }
                    if let failure = page.failure {
                        ContentUnavailableView {
                            Label("Не удалось открыть страницу", systemImage: "network.slash")
                        } description: {
                            Text(failure)
                        } actions: {
                            Button("Повторить") { page.refresh() }
                        }.background(Color(uiColor: .systemBackground))
                    }
                }
                if page.loading { ProgressView(value: page.progress) }
                address
                if find { findBar }
            }
            if !find || page.home { toolbar }
        }
        .background(page.home ? (dark ? Color.midnight : .dawn) : Color(uiColor: .secondarySystemBackground))
        .sheet(item: $panel) { selected in
            Library(panel: selected, initial: initial)
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(32)
                .presentationBackground(.regularMaterial)
        }
        .confirmationDialog("Закрыть все приватные вкладки?", isPresented: $confirmExit, titleVisibility: .visible) {
            Button("Закрыть и выйти", role: .destructive) { browser.switchMode() }
            Button("Отмена", role: .cancel) {}
        }
        .overlay {
            if browser.isPrivate && phase != .active {
                Color.black.ignoresSafeArea().overlay(Image(systemName: "eyeglasses").font(.largeTitle))
            }
        }
        .onChange(of: page.home) { _, home in
            if home { find = false; initial = "" }
        }
    }

    private func changeMode() {
        if browser.isPrivate { confirmExit = true }
        else { browser.switchMode() }
    }

    private var address: some View {
        HStack(spacing: 0) {
            Button { initial = page.url?.absoluteString ?? ""; panel = .search } label: {
                HStack(spacing: 7) {
                    Image(systemName: browser.isPrivate ? "eyeglasses" : page.url?.scheme == "https" ? "lock.fill" : "exclamationmark.triangle")
                        .font(.caption)
                    Text(page.url?.host ?? "Поиск").font(.subheadline).lineLimit(1).truncationMode(.middle)
                }.padding(.leading, 44).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
            Button(action: page.refresh) {
                Image(systemName: page.loading ? "xmark" : "arrow.clockwise").frame(width: 44, height: 44)
            }.accessibilityLabel(page.loading ? "Остановить" : "Обновить")
        }.foregroundStyle(.primary).background(.thinMaterial, in: Capsule())
            .overlay(Capsule().stroke(.primary.opacity(0.10)))
            .padding(.horizontal, 16).padding(.top, 8)
    }

    private func locate(_ reverse: Bool) {
        guard !query.isEmpty else { return }
        let config = WKFindConfiguration()
        config.backwards = reverse
        config.wraps = true
        page.web.find(query, configuration: config) { result in missing = !result.matchFound }
    }

    private var findBar: some View {
        HStack {
            TextField("Найти на странице", text: $query).submitLabel(.search).onSubmit { locate(false) }
                .onChange(of: query) { _, _ in missing = false }
            if missing { Text("Нет совпадений").font(.caption) }
            Button("Назад", systemImage: "chevron.up") { locate(true) }
            Button("Вперёд", systemImage: "chevron.down") { locate(false) }
            Button("Закрыть", systemImage: "xmark") {
                page.web.find("", configuration: WKFindConfiguration()) { _ in }
                find = false
            }
        }.labelStyle(.iconOnly).buttonStyle(.bordered).padding(10)
    }

    private var toolbar: some View {
        HStack(spacing: 0) {
            Button(action: page.goBack) { Image(systemName: "chevron.left").frame(width: 44, height: 46) }
                .disabled(page.home).accessibilityLabel("Назад")
            Spacer()
            Button(action: page.goForward) { Image(systemName: "chevron.right").frame(width: 44, height: 46) }
                .disabled(page.home ? page.url == nil : !page.forward || page.failure != nil).accessibilityLabel("Вперёд")
            Spacer()
            Button { browser.add() } label: {
                Image(systemName: "plus").foregroundStyle(dark ? Color.midnight : .white).font(.system(size: 23, weight: .semibold))
                    .frame(width: 46, height: 46)
                    .background(LinearGradient(colors: [dark ? .white : .blue, accent], startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
                    .shadow(color: accent.opacity(0.32), radius: 10, y: 3)
            }.accessibilityLabel("Новая вкладка")
            Spacer()
            Button { panel = .tabs } label: {
                Text(String(browser.tabs.count)).font(.system(size: 13, weight: .semibold)).minimumScaleFactor(0.5)
                    .frame(width: 21, height: 21).overlay(RoundedRectangle(cornerRadius: 6).stroke(lineWidth: 1.9))
                    .frame(width: 44, height: 46).contentShape(Rectangle())
            }.accessibilityLabel("Вкладки, \(browser.tabs.count)")
            Spacer()
            Menu { actions } label: {
                Image(systemName: "ellipsis").frame(width: 44, height: 46).contentShape(Rectangle())
            }.accessibilityLabel("Меню")
        }
        .font(.system(size: 21, weight: .medium)).buttonStyle(.plain)
        .padding(.horizontal, 13).padding(.vertical, page.home ? 9 : 3)
        .background {
            if page.home {
                Capsule().fill(.ultraThinMaterial)
                    .overlay(Capsule().stroke(.white.opacity(dark ? 0.16 : 0.8)))
                    .shadow(color: .black.opacity(dark ? 0.28 : 0.09), radius: 18, y: 8)
            }
        }
        .sensoryFeedback(.selection, trigger: browser.tabs.count)
        .padding(.horizontal, page.home ? 20 : 10).padding(.vertical, 7)
    }

    @ViewBuilder private var actions: some View {
        if !page.home {
            Button("На главную", systemImage: "house") { page.home = true }
            if let item = page.item {
                ShareLink(item: item.url) { Label("Поделиться", systemImage: "square.and.arrow.up") }
                if !browser.isPrivate {
                    let saved = browser.bookmarks.contains { $0.url == item.url }
                    Button(saved ? "Убрать из закладок" : "В закладки", systemImage: saved ? "bookmark.slash" : "bookmark") {
                        browser.toggleBookmark(item)
                    }
                    if !browser.favorites.contains(where: { $0.url == item.url }) {
                        Button("В избранное", systemImage: "star") { browser.favorites.append(item) }
                    }
                }
            }
            Button("Найти на странице", systemImage: "magnifyingglass") { find = true }
            Divider()
        }
        Button("Закладки", systemImage: "bookmark") { panel = .bookmarks }
        if !browser.isPrivate {
            Button("История", systemImage: "clock") { panel = .history }
        }
        Button(browser.isPrivate ? "Выйти из приватного режима" : "Приватный режим", systemImage: "eyeglasses", action: changeMode)
        Button("Настройки", systemImage: "slider.horizontal.3") { panel = .settings }
    }
}
