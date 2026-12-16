import SwiftUI
import UIKit

enum BotArkTab: Hashable, CaseIterable {
    case chats
    case rooms
    case approvals
    case sync

    var label: String {
        switch self {
        case .chats: return String(localized: "Chats")
        case .rooms: return String(localized: "Rooms")
        case .approvals: return String(localized: "Approvals")
        case .sync: return String(localized: "Sync")
        }
    }

    var icon: String {
        switch self {
        case .chats: return "bubble.left.and.bubble.right.fill"
        case .rooms: return "person.3.fill"
        case .approvals: return "checkmark.shield.fill"
        case .sync: return "dot.radiowaves.left.and.right"
        }
    }
}


// MARK: - Duo side navigation (right status band) + liquid glass

private struct SideNavigationKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True on foldable forms where the status cluster lives in a right-hand
    /// band (Duo outer/inner) or on wide windows; navigation moves to a
    /// right liquid-glass rail and back buttons sit on the right.
    var sideNavigation: Bool {
        get { self[SideNavigationKey.self] }
        set { self[SideNavigationKey.self] = newValue }
    }
}

struct LiquidGlassBackground<S: InsettableShape>: View {
    let shape: S

    // #available branches inside a ViewBuilder must share one type
    // (buildLimitedAvailability), so erase both branches to AnyView.
    private var content: AnyView {
        if #available(iOS 26.0, *) {
            return AnyView(shape.fill(.clear).glassEffect(.regular, in: shape))
        }
        return AnyView(
            shape.fill(.ultraThinMaterial)
                .overlay(shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8))
        )
    }

    var body: some View {
        content
            .shadow(color: .black.opacity(0.20), radius: 14, y: 6)
    }
}

struct GlassBackButton: View {
    let sideNavigation: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: sideNavigation ? "chevron.right" : "chevron.left")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 40, height: 40)
                .background(LiquidGlassBackground(shape: Circle()))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Back"))
    }
}

struct RootTabView: View {
    @Bindable var store: BotArkStore
    @State private var selectedTab: BotArkTab = .chats
    @State private var activeChatBotId: String? = nil
    @State private var activeRoomId: String? = nil
    @State private var showQRScanner = false
    @State private var showAddHermes = false
    @State private var showAddPicker = false
    @State private var pendingWebPlatform: PlatformId? = nil
    @Namespace private var dockNamespace

    private func handlePickPlatform(_ platform: PlatformId) {
        if platform == .hermes {
            showAddHermes = true
        } else {
            pendingWebPlatform = platform
        }
    }

    var body: some View {
        GeometryReader { geo in
            // Duo forms expose a wide trailing safe-area band (right status
            // cluster); wide inner forms get the rail too. Ordinary iPhones
            // keep the bottom capsule dock.
            let sideNav = geo.safeAreaInsets.trailing > 24 || geo.size.width >= 560
            let dockVisible = activeChatBotId == nil && activeRoomId == nil
            ZStack(alignment: .bottom) {
            ArkTheme.canvas.ignoresSafeArea()

            // Main screen content
            Group {
                if let chatBotId = activeChatBotId, selectedTab == .chats {
                    let activeBot = store.snapshot.bots.first { $0.id == chatBotId }
                    if activeBot?.isStandaloneWeb == true {
                        StandaloneBotWebView(
                            store: store,
                            botId: chatBotId,
                            onBack: {
                                withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                                    activeChatBotId = nil
                                }
                            }
                        )
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                    } else {
                        ChatView(
                            store: store,
                            botId: chatBotId,
                            onBack: {
                                withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                                    activeChatBotId = nil
                                }
                            }
                        )
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                } else if let roomId = activeRoomId, selectedTab == .rooms {
                    RoomChatView(
                        store: store,
                        roomId: roomId,
                        onBack: {
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                                activeRoomId = nil
                            }
                        }
                    )
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                } else {
                    switch selectedTab {
                    case .chats:
                        BotListView(
                            store: store,
                            showQRScanner: $showQRScanner,
                            showAddPicker: $showAddPicker,
                            onPickPlatform: handlePickPlatform,
                            onSelectBot: { botId in
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                                    activeChatBotId = botId
                                }
                            }
                        )
                    case .rooms:
                        RoomsView(
                            store: store,
                            onOpenScanner: { showQRScanner = true },
                            onSelectRoom: { roomId in
                                withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                                    activeRoomId = roomId
                                }
                            }
                        )
                    case .approvals:
                        ApprovalsView(store: store)
                    case .sync:
                        SyncSettingsView(
                            store: store,
                            showQRScanner: $showQRScanner,
                            showAddHermes: $showAddHermes
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Reserve rail width only when the system did not already inset
            // content for the right status band (safe area counted once).
            .padding(.trailing, sideNav && dockVisible && geo.safeAreaInsets.trailing <= 24 ? 56 : 0)
            .environment(\.sideNavigation, sideNav)

            if dockVisible {
                if sideNav {
                    sideRail
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(.trailing, 10)
                        .padding(.top, geo.safeAreaInsets.trailing > 24
                            ? min(215, max(76, geo.size.height * 0.30))
                            : max(76, geo.size.height * 0.22))
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                } else {
                    floatingDock
                        .padding(.bottom, 10)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            }
        }
        .sheet(isPresented: $showQRScanner) {
            QRScannerSheet(store: store)
        }
        .sheet(isPresented: $showAddHermes) {
            AddStandaloneHermesSheet(store: store)
        }
        .sheet(isPresented: $showAddPicker) {
            AddBotPickerSheet(
                store: store,
                onPickPlatform: handlePickPlatform,
                onOpenScanner: { showQRScanner = true }
            )
        }
        .sheet(item: $pendingWebPlatform) { platform in
            AddStandaloneWebBotSheet(
                store: store,
                platform: platform,
                onCreated: { created in
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                        selectedTab = .chats
                        activeChatBotId = created.id
                    }
                },
                onSwitchToQR: { showQRScanner = true }
            )
        }
        #if DEBUG
        .task {
            switch ProcessInfo.processInfo.environment["BOTARK_TEST_TAB"] {
            case "approvals": selectedTab = .approvals
            case "sync": selectedTab = .sync
            default: break
            }
            if let openBot = ProcessInfo.processInfo.environment["BOTARK_TEST_OPEN_BOT"], !openBot.isEmpty {
                try? await Task.sleep(nanoseconds: 350_000_000)
                if store.snapshot.bots.contains(where: { $0.id == openBot }) {
                    activeChatBotId = openBot
                }
            }
        }
        #endif
    }


    /// Slim right liquid-glass rail (Duo forms): icon-only, fits inside the
    /// right status band, selected tab is a small white disc. Supports
    /// slide-to-select: dragging across items switches live.
    private var sideRail: some View {
        VStack(spacing: 2) {
            ForEach(BotArkTab.allCases, id: \.self) { tab in
                let active = selectedTab == tab
                let badge = tab == .approvals ? store.pendingApprovals.count : 0
                ZStack(alignment: .topTrailing) {
                    Image(systemName: tab.icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(active ? ArkTheme.obsidian : Color.white.opacity(0.66))
                        .frame(width: 34, height: 34)
                        .background {
                            if active {
                                Circle()
                                    .fill(Color(red: 0.985, green: 0.980, blue: 0.972))
                                    .matchedGeometryEffect(id: "rail-pill", in: dockNamespace)
                            }
                        }
                    if badge > 0 {
                        Circle()
                            .fill(ArkTheme.amber)
                            .frame(width: 7, height: 7)
                            .offset(x: -1, y: 3)
                    }
                }
                .frame(width: 40, height: 40)
                .contentShape(Rectangle())
                .accessibilityLabel(tab.label)
                .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 3)
        .background(LiquidGlassBackground(shape: Capsule()))
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let itemHeight: CGFloat = 42
                    let idx = Int((value.location.y - 6) / itemHeight)
                    guard BotArkTab.allCases.indices.contains(idx) else { return }
                    let tab = BotArkTab.allCases[idx]
                    guard tab != selectedTab else { return }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                        activeChatBotId = nil
                        activeRoomId = nil
                        selectedTab = tab
                    }
                }
        )
    }

    private var floatingDock: some View {
        HStack(spacing: 4) {
            ForEach(BotArkTab.allCases, id: \.self) { tab in
                let active = selectedTab == tab
                let badge = tab == .approvals ? store.pendingApprovals.count : 0

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                        activeChatBotId = nil
                        activeRoomId = nil
                        selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 6) {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 14, weight: .semibold))

                            if badge > 0 {
                                Text(badge > 9 ? "9+" : "\(badge)")
                                    .font(ArkFont.mono(9))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 4)
                                    .frame(minWidth: 14, minHeight: 14)
                                    .background(ArkTheme.amber, in: Capsule())
                                    .offset(x: 7, y: -6)
                            }
                        }

                        if active {
                            Text(tab.label)
                                .font(ArkFont.semibold(12.5))
                                .lineLimit(1)
                                .transition(.opacity.combined(with: .scale(scale: 0.9)))
                        }
                    }
                    .foregroundStyle(active ? ArkTheme.obsidian : Color.white.opacity(0.68))
                    .padding(.horizontal, active ? 16 : 14)
                    .frame(height: 40)
                    .background {
                        if active {
                            Capsule()
                                .fill(Color(red: 0.985, green: 0.980, blue: 0.972))
                                .matchedGeometryEffect(id: "dock-pill", in: dockNamespace)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .background(
            Capsule()
                .fill(ArkTheme.obsidian.opacity(0.95))
                .overlay(
                    Capsule()
                        .strokeBorder(Color.white.opacity(0.11), lineWidth: 0.8)
                )
                .shadow(color: .black.opacity(0.22), radius: 22, y: 10)
        )
    }
}
