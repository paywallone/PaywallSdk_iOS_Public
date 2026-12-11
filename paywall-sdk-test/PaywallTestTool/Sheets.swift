import PaywallSDK
import SwiftUI

/// The code screen of an `.otpRequired` step. Shows the step's fields as they come from the SDK; the code is entered
/// in `PaywallRtaField` for `.rta` and in `PaywallOtpField` otherwise.
struct OtpSheet: View {
    @ObservedObject var state: HarnessState
    @ObservedObject var action: ActionState
    @ObservedObject var otp: PaywallSecureTextState
    @ObservedObject var rta: PaywallSecureTextState
    let prompt: OtpPrompt

    init(state: HarnessState, prompt: OtpPrompt) {
        self.state = state
        action = prompt.action
        otp = state.otp
        rta = state.rta
        self.prompt = prompt
    }

    private var busy: Bool { action.loading }

    private var asked: String {
        switch prompt.kind {
        case .bank: return "Bankanın telefonunuza gönderdiği kodu girin."
        case .masterpass: return "Masterpass'in telefonunuza gönderdiği kodu girin."
        case .rta: return "RTA doğrulama kodunu girin."
        case .cvv: return "Kartın güvenlik kodu isteniyor (iOS'ta desteklenmez)."
        }
    }

    private var lastErrorText: String? {
        switch prompt.lastError {
        case nil: return nil
        case .invalidCode?: return "INVALID_CODE: Kod yanlış. Yeniden girin."
        case .codeLocked?: return "CODE_LOCKED: Kod kapandı. Yeni kod isteyin."
        case .tooSoon?: return "TOO_SOON: Yeni kod için biraz bekleyin; elinizdeki kod geçerli."
        case .limitReached?: return "LIMIT_REACHED: Yeniden gönderme hakkı bitti; elinizdeki kod geçerli."
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(asked).font(.subheadline)
                    if let lastErrorText {
                        Label(lastErrorText, systemImage: StatusKind.failed.icon).font(.footnote).foregroundStyle(.red)
                    }
                    Text("canResend: \(String(prompt.canResend)) · remainingResends: \(prompt.remainingResends) · lastError: "
                        + (prompt.lastError?.wireValue ?? "nil"))
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                    if prompt.kind == .rta {
                        SecureFieldFrame(label: "RTA kodu (PaywallRtaField)", info: "\(rta.digitCount) hane") {
                            PaywallSecureTextFieldView(state: rta, placeholder: "RTA kodu", configure: plainSecureField)
                        }
                    } else {
                        SecureFieldFrame(label: "Kod (PaywallOtpField)", info: "\(otp.digitCount) hane") {
                            PaywallSecureTextFieldView(state: otp, placeholder: "6 haneli kod", configure: plainSecureField)
                        }
                    }
                    Hint(text: "Eksik kod da gönderilebilir: SDK onu Masterpass'e göndermeden INVALID_CODE ile döner.")
                    sheetButton("step.submit(code)", busy ? "Gönderiliyor…" : "Kodu gönderir, dönen adıma geçer", enabled: !busy) {
                        state.submitCode()
                    }
                    sheetButton(
                        "step.resend()",
                        prompt.canResend ? "Yeni kod ister" : "Bu adımda yeniden gönderilemez",
                        enabled: !busy && prompt.canResend
                    ) { state.resendCode() }
                }
                .padding()
            }
            .navigationTitle("Kod adımı · \(prompt.kind.wireValue)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Kapat") { state.cancelCode() }.disabled(busy)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled()
    }

    private func sheetButton(_ function: String, _ label: String, enabled: Bool, _ perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            HStack(spacing: 10) {
                if busy { ProgressView().controlSize(.small).tint(Theme.onPrimary) }
                VStack(spacing: 2) {
                    Text(function).font(.system(.subheadline, design: .monospaced).weight(.semibold))
                    Text(label).font(.caption).opacity(0.85)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 40)
        }
        .buttonStyle(PaywallButtonStyle())
        .disabled(!enabled)
    }
}
