import SwiftUI

struct StartView: View {
    @EnvironmentObject var browser: Browser
    @Binding var panel: Panel?
    let changeMode: () -> Void
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)
    @Environment(\.colorScheme) private var scheme
    private var night: Bool { scheme == .dark }
    private var accent: Color { browser.isPrivate ? .lilac : night ? .glacier : .cobalt }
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
                            }.accessibilityLabel(browser.isPrivate ? "Выйти из приватного режима" : "Приватный режим")
                            Spacer()
                            Button { panel = .settings } label: {
                                Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44)
                            }.accessibilityLabel("Настройки")
                        }.font(.system(size: 20, weight: .medium)).foregroundStyle(.white)
                            .buttonStyle(SkyButton()).padding(.top, 6)
                        HStack(spacing: 6) {
                            Image("Mark").resizable().frame(width: 51, height: 51)
                            Text("Luma").font(.system(size: 46, weight: .bold, design: .rounded)).tracking(-2)
                        }.foregroundStyle(.white).shadow(color: .blue.opacity(0.3), radius: 8, y: 3)
                            .padding(.top, hero * 0.22)
                    }.frame(height: hero, alignment: .top)
                    Button { panel = .search } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "magnifyingglass").font(.system(size: 20, weight: .medium))
                            Text("Поиск или адрес сайта").lineLimit(1).minimumScaleFactor(0.8)
                            Spacer()
                            Image(systemName: "arrow.up.right").font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(night ? Color.midnight : .white)
                                .frame(width: 34, height: 34).background(accent.gradient, in: Circle())
                        }.foregroundStyle(ink.opacity(0.88)).padding(.leading, 19).padding(.trailing, 12).frame(height: 58)
                            .background(.regularMaterial, in: Capsule())
                            .overlay(Capsule().stroke(.white.opacity(night ? 0.29 : 0.75)))
                            .shadow(color: .black.opacity(0.12), radius: 16, y: 7)
                    }
                    HStack {
                        Text(browser.isPrivate ? "Приватный режим" : "Избранное").font(.system(size: 21, weight: .bold, design: .rounded)).tracking(-0.4)
                        Spacer()
                        if !browser.isPrivate {
                            Button("Изменить") { panel = .favorites }.font(.subheadline.weight(.medium))
                                .foregroundStyle(accent)
                        }
                    }.frame(height: 44).padding(.top, compact ? 12 : 22).padding(.horizontal, 5)
                    LazyVGrid(columns: columns, spacing: compact ? 12 : 18) {
                        ForEach(browser.favorites) { item in
                            Button { browser.current.load(item.url) } label: {
                                tile(item.title) {
                                    if let icon = item.icon {
                                        Image(icon).resizable().frame(width: 43, height: 43)
                                            .background(icon == "Zen" || icon == "Wikipedia" ? Color.white : .clear, in: RoundedRectangle(cornerRadius: 13))
                                    } else {
                                        Text(String(item.title.prefix(1)).uppercased()).font(.title.bold()).foregroundStyle(accent)
                                    }
                                }
                            }.contextMenu {
                                Button("В новой вкладке", systemImage: "plus.square") { browser.add(item.url) }
                            }
                        }
                        if !browser.isPrivate {
                            Button { panel = .favorites } label: {
                                tile("Добавить") {
                                    Image(systemName: "plus").font(.system(size: 25)).foregroundStyle(accent)
                                }
                            }
                        }
                    }.padding(.top, 10)
                    if browser.isPrivate {
                        Text("Сайты не попадут в историю. При выходе вкладки закроются, а временные данные сайтов будут удалены.")
                            .font(.footnote).foregroundStyle(.secondary).padding(.top, 22)
                    } else {
                        HStack(spacing: 12) {
                            shortcut(.bookmarks, "bookmark")
                            shortcut(.history, "clock.arrow.circlepath")
                        }.padding(.top, compact ? 16 : 26)
                    }
                }
                .buttonStyle(SoftPress()).foregroundStyle(ink).padding(.horizontal, 20).padding(.bottom, 14)
                .background(alignment: .top) {
                    Image(night ? "Dusk" : "Lake").resizable()
                        .overlay {
                            LinearGradient(stops: [
                                .init(color: browser.isPrivate ? Color.purple.opacity(0.28) : .clear, location: 0.34),
                                .init(color: (night ? Color.midnight : .dawn).opacity(0.82), location: 0.49),
                                .init(color: night ? Color.midnight : .dawn, location: 0.62)
                            ], startPoint: .top, endPoint: .bottom)
                        }
                        .frame(width: geo.size.width, height: (hero + geo.safeAreaInsets.top + 28) / 0.40)
                        .offset(y: -geo.safeAreaInsets.top)
                        .allowsHitTesting(false)
                }
            }.scrollIndicators(.hidden)
            .scrollClipDisabled()
            .mask(alignment: .top) {
                Rectangle().frame(height: geo.size.height + geo.safeAreaInsets.top)
                    .offset(y: -geo.safeAreaInsets.top)
            }
        }
        .background {
            (night ? Color.midnight : .dawn).ignoresSafeArea()
        }
    }

    private func tile<Icon: View>(_ name: String, @ViewBuilder icon: () -> Icon) -> some View {
        VStack(spacing: 7) {
            icon().frame(width: 58, height: 58)
                .background {
                    let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
                    shape.fill(.white.opacity(night ? 0.085 : 0.88))
                        .overlay(shape.stroke(.white.opacity(night ? 0.12 : 0.85)))
                        .shadow(color: .black.opacity(0.06), radius: 9, y: 4)
                }
            Text(name).font(.system(size: 13, weight: .medium, design: .rounded)).lineLimit(1).minimumScaleFactor(0.76)
        }
    }
    private func shortcut(_ target: Panel, _ symbol: String) -> some View {
        Button { panel = target } label: {
            HStack(spacing: 9) {
                Image(systemName: symbol).font(.system(size: 18, weight: .medium)).foregroundStyle(accent)
                Text(target.rawValue).font(.subheadline.weight(.medium))
            }.frame(maxWidth: .infinity, minHeight: 52)
                .background(.white.opacity(night ? 0.07 : 0.7), in: RoundedRectangle(cornerRadius: 17))
                .overlay(RoundedRectangle(cornerRadius: 17).stroke(.white.opacity(night ? 0.10 : 0.75)))
        }
    }
}

struct SkyButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(.white.opacity(configuration.isPressed ? 0.35 : 0.18), in: Circle())
            .overlay(Circle().stroke(.white.opacity(0.25)))
    }
}

struct SoftPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.76 : 1)
            .scaleEffect(configuration.isPressed && !reduced ? 0.95 : 1)
            .animation(reduced ? nil : .snappy(duration: 0.19), value: configuration.isPressed)
    }
}
