import Foundation
import PaywallSDK

enum Tone { case success, action, error }

/// "Ne yapılmalı?": what an SDK result means and what the merchant app does next.
struct Guidance {
    let tone: Tone
    let title: String
    let meaning: String
    let nextSteps: [String]
}

/// What one SDK call returned: a short label for the status badge, the result as JSON and its guidance.
struct Outcome {
    let label: String
    let json: JSON
    let guidance: Guidance

    var tone: Tone { guidance.tone }
}

enum Outcomes {
    static func created() -> Outcome {
        Outcome(
            label: "PaywallSdkInstance",
            json: .obj(["result": "PaywallSdkInstance"]),
            guidance: Guidance(
                tone: .success,
                title: "SDK hazır",
                meaning: "Temp token doğrulandı. Bu örnek token'ın oturumunu kullanır; yeni temp token için yeniden create çağrılır.",
                nextSteps: ["sdk.masterpass.getAccount() ile hesap durumunu okuyun (test aracı bunu kendiliğinden çağırır)."]
            )
        )
    }

    static func account(_ account: Account) -> Outcome {
        let meaning: String
        let next: String
        switch account.state {
        case .noAccount:
            meaning = "Ödeyicinin Masterpass hesabı yok."
            next = "Yeni kart formunu gösterin. Ödeyici kartını kaydederek öderse hesap o anda oluşur."
        case .notLinked:
            meaning = "Hesap var ama bu üye işyerine bağlı değil."
            next = "\"Masterpass kartlarımı kullan\" seçeneği sunun ve link() çağırın."
        case .linked:
            meaning = "Hesap bağlı; \(account.cards.count) kart listelendi."
            next = "Ödeyici kart seçer; kart ekleyebilir ya da silebilir."
        }
        let title = "Account · \(account.state.wireValue)"
        return Outcome(
            label: title,
            json: SdkJSON.account(account),
            guidance: Guidance(tone: .success, title: title, meaning: meaning, nextSteps: [next])
        )
    }

    static func step<S: SdkStep>(_ step: S) -> Outcome {
        let json = SdkJSON.step(step)
        switch step.stepCase {
        case let .otpRequired(otp):
            return Outcome(label: "otp_required · \(otp.kind.wireValue)", json: json, guidance: otpGuidance(otp))
        case .redirect3d:
            return Outcome(
                label: "redirect_3d",
                json: json,
                guidance: Guidance(
                    tone: .action,
                    title: "redirect_3d: 3D sayfası",
                    meaning: "Ödeyici bankanın 3D sayfasına gidecek. SDK sayfayı kendiliğinden açmaz.",
                    nextSteps: [
                        "Önce step.commit'i (sessionId, masterpassPaymentId, paymentId, uniqueCode, merchantUniqueCode) sunucunuza "
                            + "kaydedin; sonuç uygulamaya gelmez.",
                        "Sonra step.redirect(from: viewController) çağırın ya da step.url'i kendiniz açın.",
                        "Banka ödeyiciyi pay'e verilen dönüş adresine gönderir; sunucunuz kaydettiği değerlerle orada commit eder.",
                    ]
                )
            )
        case .readyToCommit:
            return Outcome(
                label: "ready_to_commit",
                json: json,
                guidance: Guidance(
                    tone: .success,
                    title: "ready_to_commit: Sunucu commit etmeli",
                    meaning: "Doğrulama bitti, Paywall işlem bilgisini aldı. Para çekilmedi.",
                    nextSteps: [
                        "step.commit'i sunucunuza gönderin; sunucu masterpass/payment/commit çağrısını SessionId ve "
                            + "MasterpassPaymentId ile yapar.",
                        "Commit Result: true dönünce ödemeyi private/query/v2 ile siparişe karşı (sipariş kodu, tutar) "
                            + "doğrulayıp siparişi onaylayın.",
                    ]
                )
            )
        case .completed:
            return Outcome(
                label: "completed",
                json: json,
                guidance: Guidance(tone: .success, title: "completed", meaning: "İşlem bitti. Para hareketi yok.", nextSteps: [])
            )
        case let .failed(failure):
            let title = "failed · \(failure.code)"
            return Outcome(
                label: title,
                json: json,
                guidance: errorGuidance(title, failure.code, failure.message, failure.origin, failure.retryable)
            )
        case .unknown:
            return Outcome(
                label: step.status.wireValue,
                json: json,
                guidance: Guidance(
                    tone: .error,
                    title: "Bilinmeyen adım: \(step.status.wireValue)",
                    meaning: "SDK bu test aracının tanımadığı bir adım döndü.",
                    nextSteps: ["Test aracını SDK'nın bu sürümüne göre güncelleyin."]
                )
            )
        }
    }

    /// A thrown error: `create` and `getAccount` throw `PaywallSdkError` only.
    static func error(_ error: any Error) -> Outcome {
        if let error = error as? PaywallSdkError {
            let title = "PaywallSdkError · \(error.code)"
            return Outcome(
                label: title,
                json: SdkJSON.error(error),
                guidance: errorGuidance(title, error.code, error.message, error.origin, error.retryable)
            )
        }
        let typeName = String(describing: type(of: error))
        return Outcome(
            label: typeName,
            json: .obj(["type": String(reflecting: type(of: error)), "message": error.localizedDescription]),
            guidance: Guidance(
                tone: .error,
                title: "Beklenmeyen hata: \(typeName)",
                meaning: error.localizedDescription,
                nextSteps: ["SDK yalnızca PaywallSdkError fırlatır; bu bir SDK hatasıdır, Paywall'a bildirin."]
            )
        )
    }

    private static func otpGuidance<Next: Sendable>(_ step: OtpRequiredStep<Next>) -> Guidance {
        let asked: String
        switch step.kind {
        case .bank: asked = "Bankanın ödeyicinin telefonuna gönderdiği kod"
        case .masterpass: asked = "Masterpass'in ödeyicinin telefonuna gönderdiği kod (telefon doğrulaması)"
        case .rta: asked = "RTA doğrulama kodu (PaywallRtaField)"
        case .cvv: asked = "Kartın güvenlik kodu"
        }
        let error: String
        switch step.lastError {
        case nil: error = "Yeni bir doğrulama ya da yeni gönderilmiş bir kod."
        case .invalidCode?: error = "Önceki kod yanlıştı (INVALID_CODE)."
        case .codeLocked?: error = "Kod üç kez yanlış girildi ve kapandı (CODE_LOCKED); doğru kod da kabul edilmez."
        case .tooSoon?: error = "Yeniden gönderme çok erken istendi (TOO_SOON); elindeki kod geçerli."
        case .limitReached?: error = "Yeniden gönderme hakkı doldu (LIMIT_REACHED); elindeki kod geçerli."
        }
        var steps = ["Kod penceresi açıldı: step.submit(code) ya da step.resend() çağırın ve dönen yeni adıma bakın."]
        if step.lastError == .codeLocked { steps.append("step.resend() ile yeni kod isteyin.") }
        steps.append("canResend = \(step.canResend), remainingResends = \(step.remainingResends)")
        return Guidance(
            tone: .action,
            title: "otp_required: \(step.kind.wireValue) kodu",
            meaning: "\(asked) bekleniyor. \(error)",
            nextSteps: steps
        )
    }

    private static func errorGuidance(
        _ title: String,
        _ code: String,
        _ message: String,
        _ origin: ErrorOrigin,
        _ retryable: Bool
    ) -> Guidance {
        let info = GuideData.error(code, origin)
        var steps: [String] = []
        if let action = info?.action { steps.append(action) }
        steps.append(
            retryable
                ? "retryable = true: Yeniden denenebilir. Ödemede önce sunucudan yeni intent alın; bir intent ile bir deneme yapılır."
                : "retryable = false: Yeniden denemek işe yaramaz; code'a göre davranın."
        )
        return Guidance(
            tone: .error,
            title: title,
            meaning: "\(message)\n(origin: \(origin.wireValue)\(info.map { " · \($0.meaning)" } ?? ""))",
            nextSteps: steps
        )
    }
}
