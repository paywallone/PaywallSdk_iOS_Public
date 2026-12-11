import PaywallSDK
import SwiftUI
import UIKit

// MARK: - Theme

/// Material 3 baseline palette (purple), with light and dark variants.
enum Theme {
    static let primary = dynamic(light: 0x6750A4, dark: 0xD0BCFF)
    static let onPrimary = dynamic(light: 0xFFFFFF, dark: 0x381E72)
    static let primaryContainer = dynamic(light: 0xEADDFF, dark: 0x4F378B)
    static let onPrimaryContainer = dynamic(light: 0x21005D, dark: 0xEADDFF)
    static let background = dynamic(light: 0xFEF7FF, dark: 0x141218)
    static let surfaceContainer = dynamic(light: 0xF3EDF7, dark: 0x211F26)
    static let surfaceVariant = dynamic(light: 0xE7E0EC, dark: 0x36343B)

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? uiColor(dark) : uiColor(light) })
    }

    private static func uiColor(_ hex: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

/// Filled purple button. `compact` for the small buttons inside a section (copy, redirect, add row).
struct PaywallButtonStyle: ButtonStyle {
    var compact = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, compact ? 12 : 14)
            .padding(.vertical, compact ? 6 : 8)
            .foregroundStyle(Theme.onPrimary)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.primary))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.38)
    }
}

/// Small purple button for secondary actions inside a section.
struct CompactButton: View {
    let title: String
    var systemImage: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if let systemImage {
                    Label(title, systemImage: systemImage)
                } else {
                    Text(title)
                }
            }
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .frame(minHeight: 30)
        }
        .buttonStyle(PaywallButtonStyle(compact: true))
    }
}

/// Copies `text`; the title briefly turns into "Kopyalandı".
struct CopyButton: View {
    let title: String
    let text: String
    @State private var copied = false

    var body: some View {
        CompactButton(title: copied ? "Kopyalandı" : title, systemImage: copied ? "checkmark" : "doc.on.doc") {
            UIPasteboard.general.string = text
            copied = true
        }
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            copied = false
        }
    }
}

// MARK: - Layout

/// Grouped-form section: small header above, card body, optional footer (iOS Settings look).
struct FormSection<Content: View>: View {
    let title: String
    var footer: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased(with: Locale(identifier: "tr_TR")))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
            VStack(alignment: .leading, spacing: 14) { content }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surfaceContainer))
            if let footer {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
            }
        }
    }
}

/// Collapsible group inside a section; `summary` is shown on the right while closed.
struct Collapsible<Content: View>: View {
    let title: String
    var summary: String?
    var systemImage: String?
    @ViewBuilder let content: Content
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { withAnimation(.easeInOut(duration: 0.2)) { open.toggle() } } label: {
                HStack(spacing: 10) {
                    if let systemImage {
                        Image(systemName: systemImage).foregroundStyle(Theme.primary).frame(width: 22)
                    }
                    Text(title).foregroundStyle(.primary)
                    Spacer()
                    if let summary, !open {
                        Text(summary).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Chevron(open: open)
                }
                .font(.subheadline)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open { content }
        }
    }
}

/// Small disclosure for technical details (code, JSON).
struct DetailDisclosure<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            DisclosureToggle(title: title, open: $open)
            if open { content }
        }
    }
}

/// The header of a disclosure: title and chevron.
struct DisclosureToggle: View {
    let title: String
    @Binding var open: Bool

    var body: some View {
        Button { withAnimation(.easeInOut(duration: 0.2)) { open.toggle() } } label: {
            HStack(spacing: 4) {
                Text(title)
                Chevron(open: open)
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct Chevron: View {
    let open: Bool

    var body: some View {
        Image(systemName: "chevron.right")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.tertiary)
            .rotationEffect(.degrees(open ? 90 : 0))
    }
}

struct Hint: View {
    let text: String

    var body: some View {
        Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

/// Tinted box for a step that waits on the merchant (redirect_3d, ready_to_commit).
struct Callout<Content: View>: View {
    let title: String
    let systemImage: String
    let kind: StatusKind
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(kind.color)
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(kind.color.opacity(0.1)))
    }
}

/// Radio mark for single-choice rows.
struct RadioMark: View {
    let selected: Bool

    var body: some View {
        Image(systemName: selected ? "largecircle.fill.circle" : "circle")
            .font(.title3)
            .foregroundStyle(selected ? Theme.primary : Color.secondary)
    }
}

// MARK: - Inputs

extension View {
    /// Shared input look for text fields and the SDK secure fields.
    func inputBackground() -> some View {
        padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.surfaceVariant))
    }
}

/// Labelled text field.
struct Field: View {
    let label: String
    @Binding var text: String
    var placeholder: String?
    var keyboard: UIKeyboardType = .default

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            TextField(placeholder ?? label, text: $text)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .inputBackground()
        }
    }
}

/// Labelled monospaced field with a "Yapıştır" button (temp token, intent ID).
struct PasteField: View {
    let label: String
    @Binding var text: String
    let placeholder: String
    var multiline = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button {
                    if let value = UIPasteboard.general.string { text = value.trimmingCharacters(in: .whitespacesAndNewlines) }
                } label: {
                    Label("Yapıştır", systemImage: "doc.on.clipboard").font(.caption)
                }
            }
            TextField(placeholder, text: $text, axis: .vertical)
                .lineLimit(multiline ? 1...3 : 1...1)
                .font(.system(.footnote, design: .monospaced))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.vertical, 10)
                .inputBackground()
        }
    }
}

/// Label + SDK secure field (the value is never readable) + live info line.
struct SecureFieldFrame<Content: View>: View {
    let label: String
    var info: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            content.frame(height: 44).inputBackground()
            if let info { Text(info).font(.caption2).foregroundStyle(.secondary) }
        }
    }
}

/// Style for the SDK secure fields, so they match `inputBackground()`.
@MainActor func plainSecureField(_ field: PaywallSecureTextField) {
    field.borderStyle = .none
    field.fieldBackgroundColor = .clear
    field.font = .preferredFont(forTextStyle: .body)
}

struct Mono: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11, design: .monospaced))
            .textSelection(.enabled)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.surfaceVariant))
    }
}

// MARK: - Status

enum StatusKind {
    case success, action, failed, idle

    init(_ tone: Tone) {
        switch tone {
        case .success: self = .success
        case .action: self = .action
        case .error: self = .failed
        }
    }

    var color: Color {
        switch self {
        case .success: return .green
        case .action: return .orange
        case .failed: return .red
        case .idle: return .secondary
        }
    }

    var icon: String {
        switch self {
        case .success: return "checkmark.circle.fill"
        case .action: return "exclamationmark.triangle.fill"
        case .failed: return "xmark.octagon.fill"
        case .idle: return "circle"
        }
    }
}

extension ActionState {
    var kind: StatusKind {
        if let outcome { return StatusKind(outcome.tone) }
        if error != nil { return .failed }
        return .idle
    }

    var hasResult: Bool { outcome != nil || error != nil }
}

struct StatusPill: View {
    let text: String
    let kind: StatusKind

    var body: some View {
        Label(text, systemImage: kind.icon)
            .font(.caption.weight(.semibold))
            .foregroundStyle(kind.color)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(kind.color.opacity(0.14)))
    }
}

/// "Ne yapılmalı?" box.
struct GuidanceBox: View {
    let guidance: Guidance

    private var kind: StatusKind { StatusKind(guidance.tone) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(guidance.title, systemImage: kind.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(kind.color)
            if !guidance.meaning.isEmpty {
                Text(guidance.meaning).font(.footnote)
            }
            if !guidance.nextSteps.isEmpty {
                Text("Ne yapılmalı?").font(.footnote.weight(.semibold)).padding(.top, 2)
                ForEach(guidance.nextSteps, id: \.self) { step in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("•")
                        Text(step)
                    }
                    .font(.footnote)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(kind.color.opacity(0.1)))
    }
}

// MARK: - Actions

/// Full-width purple button showing the SDK function it calls, and below it the result of the last call.
struct ActionRow: View {
    /// SDK call, e.g. `sdk.masterpass.getAccount()`.
    let function: String
    /// What it does, in plain words.
    let label: String
    @ObservedObject var action: ActionState
    var enabled = true
    let perform: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: perform) {
                HStack(spacing: 10) {
                    if action.loading { ProgressView().controlSize(.small).tint(Theme.onPrimary) }
                    VStack(spacing: 2) {
                        Text(function)
                            .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                            .lineLimit(2)
                            .minimumScaleFactor(0.6)
                            .multilineTextAlignment(.center)
                        Text(action.loading ? "Bekleniyor…" : label).font(.caption).opacity(0.85)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 40)
            }
            .buttonStyle(PaywallButtonStyle())
            .disabled(!enabled || action.loading)
            ResultView(action: action)
        }
    }
}

/// Status badge, tool check message, "Ne yapılmalı?", and the merchant code and result JSON toggles.
struct ResultView: View {
    @ObservedObject var action: ActionState

    var body: some View {
        if action.hasResult {
            VStack(alignment: .leading, spacing: 8) {
                if let outcome = action.outcome {
                    StatusPill(text: outcome.label, kind: StatusKind(outcome.tone))
                } else if action.error != nil {
                    StatusPill(text: "Araç kontrolü", kind: .failed)
                }
                if let error = action.error {
                    Label(error, systemImage: StatusKind.failed.icon).font(.footnote).foregroundStyle(.red)
                }
                if let outcome = action.outcome {
                    GuidanceBox(guidance: outcome.guidance)
                }
                if action.code != nil || action.outcome != nil {
                    HStack(spacing: 16) {
                        if action.code != nil { DisclosureToggle(title: "Merchant kodu", open: $action.showCode) }
                        if action.outcome != nil { DisclosureToggle(title: "Sonuç JSON", open: $action.showResult) }
                        Spacer()
                    }
                    if action.showCode, let code = action.code {
                        Mono(text: code)
                    }
                    if action.showResult, let outcome = action.outcome {
                        Mono(text: outcome.json.pretty)
                    }
                }
            }
        }
    }
}
