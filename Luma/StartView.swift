import SwiftUI

struct StartView: View {
    @EnvironmentObject var browser: Browser
    @Binding var panel: Panel?
    let changeMode: () -> Void
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)
    private var night: Bool { browser.isPrivate }
    private var ink: Color { night ? .white : Color(red: 0.08, green: 0.14, blue: 0.27) }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 600
            let hero = min(280, max(160, geo.size.height - (compact ? 397 : 412)))
            ScrollView {
                VStack(spacing: 0) {
                    ZStack(alignment: .top) {
                        HStack {
                            Button(action: changeMode) {
                                Image(systemName: "eyeglasses").frame(width: 44, height: 44)
                            }.accessibilityLabel(night ? "Выйти из приватного режима" : "Приватный режим")
                            Spacer()
                            Button { panel = .settings } label: {
                                Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44)
                            }.accessibilityLabel("Настройки")
                        }.font(.system(size: 20, weight: .medium)).foregroundStyle(.white)
                            .buttonStyle(SkyButton()).padding(.top, 6)
                        HStack(spacing: 6) {
                            Image("Mark").resizable().frame(width: 51, height: 51)
                            Text("Luma").font(.system(size: 44, weight: .semibold, design: .rounded)).tracking(-1.6)
                        }.foregroundStyle(.white).shadow(color: .blue.opacity(0.3), radius: 8, y: 3)
                            .padding(.top, hero * 0.29)
                    }.frame(height: hero, alignment: .top)
                    Button { panel = .search } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "magnifyingglass").font(.system(size: 20, weight: .medium))
                            Text("Поиск или адрес сайта").lineLimit(1).minimumScaleFactor(0.8)
                            Spacer()
                            Image(systemName: "arrow.up.right").font(.system(size: 17, weight: .semibold))
                        }.foregroundStyle(ink.opacity(0.67)).padding(.horizontal, 19).frame(height: 58)
                            .background(night ? Color(white: 0.16) : .white, in: Capsule())
                            .shadow(color: .black.opacity(0.12), radius: 16, y: 7)
                    }
                    HStack {
                        Text(night ? "Приватный режим" : "Избранное").font(.title3.bold())
                        Spacer()
                        if !night {
                            Button("Изменить") { panel = .favorites }.font(.subheadline.weight(.medium))
                                .foregroundStyle(Color(red: 0.13, green: 0.30, blue: 0.72))
                        }
                    }.frame(height: 44).padding(.top, compact ? 12 : 22).padding(.horizontal, 5)
                    LazyVGrid(columns: columns, spacing: compact ? 12 : 18) {
                        ForEach(browser.favorites) { item in
                            Button { browser.current.load(item.url) } label: {
                                tile(item.title) {
                                    if let icon = item.icon {
                                        Image(icon).resizable().frame(width: 44, height: 44)
                                    } else {
                                        Text(String(item.title.prefix(1)).uppercased()).font(.title.bold()).foregroundStyle(.blue)
                                    }
                                }
                            }.contextMenu {
                                Button("В новой вкладке", systemImage: "plus.square") { browser.add(item.url) }
                            }
                        }
                        if !night {
                            Button { panel = .favorites } label: {
                                tile("Добавить") {
                                    Image(systemName: "plus").font(.system(size: 25)).foregroundStyle(.blue)
                                }
                            }
                        }
                    }.padding(.top, 10)
                    if night {
                        Text("Сайты не попадут в историю. При выходе вкладки закроются, а временные данные сайтов будут удалены.")
                            .font(.footnote).foregroundStyle(.secondary).padding(.top, 22)
                    } else {
                        HStack(spacing: 12) {
                            shortcut(.bookmarks, "bookmark")
                            shortcut(.history, "clock.arrow.circlepath")
                        }.padding(.top, compact ? 16 : 26)
                    }
                }
                .buttonStyle(.plain).foregroundStyle(ink).padding(.horizontal, 20).padding(.bottom, 14)
                .background(alignment: .top) {
                    Image("Lake").resizable()
                        .overlay {
                            LinearGradient(stops: [
                                .init(color: night ? .black.opacity(0.55) : .clear, location: 0.37),
                                .init(color: night ? Color(red: 0.08, green: 0.09, blue: 0.16) : Color(red: 0.91, green: 0.95, blue: 1), location: 0.65)
                            ], startPoint: .top, endPoint: .bottom)
                        }
                        .frame(width: geo.size.width, height: (hero + geo.safeAreaInsets.top + 28) / 0.40)
                        .offset(y: -geo.safeAreaInsets.top)
                }
            }.scrollIndicators(.hidden).scrollClipDisabled()
        }
        .clipped(antialiased: false)
        .background {
            (night ? Color(red: 0.23, green: 0.29, blue: 0.48) : Color(red: 0.43, green: 0.57, blue: 0.9))
                .frame(height: 100).frame(maxHeight: .infinity, alignment: .top).ignoresSafeArea(edges: .top)
        }
    }

    private func tile<Icon: View>(_ name: String, @ViewBuilder icon: () -> Icon) -> some View {
        VStack(spacing: 7) {
            icon().frame(width: 58, height: 58)
                .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: .blue.opacity(0.09), radius: 9, y: 4)
            Text(name).font(.system(size: 12.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.76)
        }
    }
    private func shortcut(_ target: Panel, _ symbol: String) -> some View {
        Button { panel = target } label: {
            HStack(spacing: 9) {
                Image(systemName: symbol).font(.system(size: 18, weight: .medium)).foregroundStyle(.blue)
                Text(target.rawValue).font(.subheadline.weight(.medium))
            }.frame(maxWidth: .infinity, minHeight: 52).background(.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 17))
        }
    }
}

struct SkyButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(.white.opacity(configuration.isPressed ? 0.35 : 0.18), in: Circle())
            .overlay(Circle().stroke(.white.opacity(0.25)))
    }
}
