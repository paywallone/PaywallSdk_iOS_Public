import PaywallSDK
import SwiftUI

@main
struct PaywallTestToolApp: App {
    @StateObject private var state = HarnessState()
    @StateObject private var network = NetworkCapture()

    var body: some Scene {
        WindowGroup {
            ContentView(state: state, network: network)
                .tint(Theme.primary)
                // Debug-only SDK hook: every Paywall and Masterpass request appears in the "Ağ" tab.
                .onAppear { PaywallSdk.setNetworkListener(network) }
        }
    }
}

/// Top bar, 4 tabs (Test / Akış / Ağ / Rehber) and the sheets.
struct ContentView: View {
    @ObservedObject var state: HarnessState
    @ObservedObject var network: NetworkCapture
    @State private var tab = 0
    @State private var showRefresh = false

    var body: some View {
        TabView(selection: $tab) {
            page { HarnessView(state: state) }
                .tabItem { Label("Test", systemImage: "creditcard") }
                .tag(0)
            page { FlowView(state: state, network: network) }
                .tabItem { Label("Akış", systemImage: "list.bullet.rectangle") }
                .badge(state.logs.count)
                .tag(1)
            page { NetworkView(network: network) }
                .tabItem { Label("Ağ", systemImage: "network") }
                .badge(network.events.count)
                .tag(2)
            page { GuideView() }
                .tabItem { Label("Rehber", systemImage: "book") }
                .tag(3)
        }
        .confirmationDialog("Test aracını yenile", isPresented: $showRefresh, titleVisibility: .visible) {
            Button("Yenile") { refresh(clearSavedFields: false) }
            Button("Yenile ve alanları sil", role: .destructive) { refresh(clearSavedFields: true) }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("SDK örneği, hesap, kartlar, kod / 3D adımları, Akış ve Ağ kayıtları sıfırlanır. Girdiğin alanlar "
                + "(temp token, intent ID, kart sahibi...) kalır. Kart numarası ve CVV güvenlik gereği hiç kaydedilmez. "
                + "Koşul onay kutusu programla kaldırılamaz.")
        }
        .sheet(item: $state.otpPrompt) { prompt in
            OtpSheet(state: state, prompt: prompt)
        }
        .alert(
            "Kart silinsin mi?",
            isPresented: Binding(get: { state.cardToRemove != nil }, set: { if !$0 { state.cardToRemove = nil } }),
            presenting: state.cardToRemove
        ) { card in
            Button("sdk.masterpass.removeCard", role: .destructive) { state.removeSavedCard(card) }
            Button("Vazgeç", role: .cancel) { state.cardToRemove = nil }
        } message: { card in
            Text("\(card.alias) (\(card.maskedNumber)) Masterpass hesabından silinecek.")
        }
    }

    /// One tab: grouped background, scrollable content, shared toolbar.
    private func page<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        NavigationStack {
            ScrollView {
                content().padding(.horizontal, 16).padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 1) {
                        Text("Paywall Test").font(.headline)
                        HStack(spacing: 4) {
                            Text("PaywallSDK \(PaywallSdk.version) ·").foregroundStyle(.secondary)
                            Text(state.environment.rawValue.uppercased()).bold().foregroundStyle(environmentColor)
                        }
                        .font(.caption2)
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showRefresh = true } label: { Image(systemName: "arrow.counterclockwise") }
                        .accessibilityLabel("Yenile")
                }
            }
        }
    }

    private var environmentColor: Color {
        switch state.environment {
        case .prod: return .red
        case .test: return .orange
        case .dev: return Theme.primary
        }
    }

    private func refresh(clearSavedFields: Bool) {
        state.refresh(clearSavedFields: clearSavedFields)
        network.clear()
        tab = 0
    }
}
