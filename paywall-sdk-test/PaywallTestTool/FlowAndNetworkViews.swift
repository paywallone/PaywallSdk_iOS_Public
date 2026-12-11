import PaywallSDK
import SwiftUI
import UIKit

private let timeFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateFormat = "HH:mm:ss.SSS"
    return formatter
}()

/// Placeholder for an empty list (iOS 16 has no `ContentUnavailableView`).
private struct EmptyState: View {
    let systemImage: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage).font(.largeTitle).foregroundStyle(.tertiary)
            Text(title).font(.headline)
            Text(message).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
        .padding(.horizontal, 24)
    }
}

/// "Akış" tab: every SDK call as one card, newest first. Answers three questions for merchants and testers:
/// how the call is written, which HTTP requests it makes, what the SDK returns and what to do next.
struct FlowView: View {
    @ObservedObject var state: HarnessState
    @ObservedObject var network: NetworkCapture

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(state.logs.isEmpty ? "Her SDK çağrısı burada bir kart olur." : "\(state.logs.count) çağrı · en yeni üstte")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
                Menu {
                    Button { UIPasteboard.general.string = state.logsAsJSON() } label: {
                        Label("Akışı kopyala (JSON)", systemImage: "doc.on.doc")
                    }
                    Button { UIPasteboard.general.string = state.currentState.pretty } label: {
                        Label("Anlık durumu kopyala", systemImage: "doc.on.doc")
                    }
                    Button(role: .destructive) { state.clearLogs() } label: { Label("Temizle", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title3)
                }
            }
            .padding(.horizontal, 4)
            Hint(text: "Üstte sonucun anlamı ve sıradaki adım; altta: ① merchant'ın yazdığı kod · ② SDK'ya verilen parametreler · "
                + "③ SDK'nın arka planda attığı HTTP istekleri (Paywall / Masterpass) · ④ SDK'nın döndüğü adım, veri ya da hata.")
                .padding(.horizontal, 4)

            if state.logs.isEmpty {
                EmptyState(
                    systemImage: "list.bullet.rectangle",
                    title: "Henüz çağrı yok",
                    message: "Test sekmesinde PaywallSdk.create ile başla."
                )
            }
            ForEach(Array(state.logs.enumerated().reversed()), id: \.element.id) { index, step in
                FlowCard(number: index + 1, step: step, requests: requests(for: step))
            }
            if !state.logs.isEmpty {
                DetailDisclosure(title: "Anlık durum (current state)") {
                    Mono(text: state.currentState.pretty)
                }
                .padding(.horizontal, 4)
            }
        }
    }

    private func requests(for step: FlowStep) -> [PaywallNetworkEvent] {
        let from = step.startedAt.addingTimeInterval(-0.05)
        let to = step.endedAt.addingTimeInterval(0.05)
        return network.events.filter { $0.startedAt >= from && $0.startedAt <= to }.sorted { $0.startedAt < $1.startedAt }
    }
}

private struct FlowCard: View {
    let number: Int
    let step: FlowStep
    let requests: [PaywallNetworkEvent]

    private var status: (text: String, kind: StatusKind) {
        guard let outcome = step.outcome else { return ("Bilgi", .idle) }
        return (outcome.label, StatusKind(outcome.tone))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(step.actionName).font(.system(.subheadline, design: .monospaced).weight(.semibold))
                Text("#\(number) · \(timeFormatter.string(from: step.startedAt)) · \(Int(step.endedAt.timeIntervalSince(step.startedAt) * 1000)) ms")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                StatusPill(text: status.text, kind: status.kind)
            }
            if let outcome = step.outcome {
                GuidanceBox(guidance: outcome.guidance)
            }
            if let note = step.note {
                Text(note).font(.footnote).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 6) {
                if let code = step.code {
                    DetailDisclosure(title: "① Merchant kodu") { Mono(text: code) }
                }
                if let request = step.request {
                    DetailDisclosure(title: "② SDK'ya verilen parametreler") { Mono(text: request.pretty) }
                }
                if let outcome = step.outcome {
                    DetailDisclosure(title: "③ Arka planda giden HTTP istekleri (\(requests.count))") {
                        VStack(spacing: 8) {
                            if requests.isEmpty {
                                Hint(text: "İstek yok: SDK sonucu istek göndermeden üretti (ör. parametre kontrolü).")
                            }
                            ForEach(Array(requests.enumerated()), id: \.offset) { _, event in NetworkRow(event: event) }
                        }
                    }
                    DetailDisclosure(title: "④ SDK'nın döndüğü sonuç") { Mono(text: outcome.json.pretty) }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surfaceContainer))
    }
}

/// "Ağ" tab: HTTP traffic.
struct NetworkView: View {
    @ObservedObject var network: NetworkCapture
    @State private var filter: PaywallNetworkSource?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Picker("Filtre", selection: $filter) {
                    Text("Tümü").tag(PaywallNetworkSource?.none)
                    Text("Paywall").tag(Optional(PaywallNetworkSource.paywall))
                    Text("Masterpass").tag(Optional(PaywallNetworkSource.masterpass))
                }
                .pickerStyle(.segmented)
                Menu {
                    Button {
                        UIPasteboard.general.string = visible.map(NetworkCapture.describe)
                            .joined(separator: "\n\n" + String(repeating: "=", count: 40) + "\n\n")
                    } label: { Label("Görünenleri kopyala", systemImage: "doc.on.doc") }
                    Button(role: .destructive) { network.clear() } label: { Label("Temizle", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title3)
                }
            }
            if visible.isEmpty {
                EmptyState(systemImage: "network", title: "Henüz istek yok", message: "Bir SDK fonksiyonu çağırınca istekler burada görünür.")
            } else {
                ForEach(Array(visible.enumerated()), id: \.offset) { _, event in NetworkRow(event: event) }
            }
            Hint(text: "Paywall istekleri eksiksizdir (token ve Authorization maskeli). Masterpass istekleri Masterpass SDK'nın "
                + "içinde yapılır: cevap ve Masterpass'ın kendi log satırları gösterilir; kart verisi Masterpass tarafından şifrelenir.")
                .padding(.horizontal, 4)
        }
    }

    private var visible: [PaywallNetworkEvent] {
        guard let filter else { return network.events }
        return network.events.filter { $0.source == filter }
    }
}

struct NetworkRow: View {
    let event: PaywallNetworkEvent
    @State private var open = false

    private var failed: Bool { event.error != nil || (event.statusCode ?? 0) >= 400 }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation(.easeInOut(duration: 0.15)) { open.toggle() } } label: {
                HStack(alignment: .center, spacing: 10) {
                    Text(event.statusCode.map(String.init) ?? "HATA")
                        .font(.system(.caption, design: .monospaced).weight(.bold))
                        .foregroundStyle(failed ? .red : .green)
                        .frame(width: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(event.method) \(URL(string: event.url)?.path ?? event.url)")
                            .font(.system(.caption, design: .monospaced))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text("\(event.source == .paywall ? "Paywall" : "Masterpass") · \(event.durationMs) ms · \(timeFormatter.string(from: event.startedAt))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Chevron(open: open)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                detail("URL", event.url)
                detail(
                    "Request headers",
                    event.requestHeaders.isEmpty
                        ? "(boş)"
                        : event.requestHeaders.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: "\n")
                )
                detail("Request", NetworkCapture.prettyJSON(event.requestBody))
                detail("Response", event.error ?? NetworkCapture.prettyJSON(event.responseBody))
                if !event.vendorLogs.isEmpty {
                    detail("Masterpass logları", event.vendorLogs.joined(separator: "\n"))
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(failed ? Color.red.opacity(0.08) : Theme.surfaceContainer)
        )
    }

    private func detail(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold))
            Mono(text: text)
        }
    }
}
