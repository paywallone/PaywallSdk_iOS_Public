import Foundation
import PaywallSDK

/// "Merchant kodu": the Swift a merchant app writes for each call, with the values used in this run. Card number,
/// CVV and codes come from the Paywall secure fields, so they appear as field references, never as values.
enum CodeSamples {
    private static func q(_ value: String?) -> String {
        guard let value else { return "nil" }
        return "\"" + value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    /// The SwiftUI states the samples refer to.
    private static let fieldNote =
        "// cardNumberState: PaywallCardNumberState · cvvState: PaywallSecureTextState(kind: .cvv) · termsState: PaywallTermsState"

    static func create(_ environment: PaywallEnvironment, _ language: PaywallLanguage) -> String {
        """
        // Temp token: sunucunuz Paywall'dan alır (temptoken/sdk, IncludeMasterpassSession: true).
        let sdk = try await PaywallSdk.create(
            environment: .\(environment.rawValue),
            token: tempTokenFromServer,
            language: .\(language.rawValue)
        ) // hata: PaywallSdkError
        """
    }

    static func getAccount() -> String {
        """
        let account = try await sdk.masterpass.getAccount() // hata: PaywallSdkError
        switch account.state {
        case .noAccount: showNewCardForm()
        case .notLinked: offerLink()
        case .linked: showCards(account.cards)
        }
        """
    }

    static func link() -> String {
        """
        let step = try await runAccountStep(await sdk.masterpass.link()) // MASTERPASS kodu istenir
        if case .completed = step {
            let account = try await sdk.masterpass.getAccount() // artık .linked; kartlar geldi
        }
        """
    }

    static func addCard(_ alias: String, _ holderName: String, _ expMonth: Int, _ expYear: Int) -> String {
        """
        \(fieldNote)
        let step = try await runAccountStep(
            await sdk.masterpass.addCard(AddCardParams(
                card: \(newCard(holderName, expMonth, expYear)),
                alias: \(q(alias)),
                termsConsent: termsState.input // PaywallTermsCheckBoxView
            ))
        ) // BANK kodu istenir; .completed(AddedCard)
        """
    }

    static func removeCard(_ alias: String) -> String {
        """
        let step = await sdk.masterpass.removeCard(RemoveCardParams(alias: \(q(alias))))
        if case .completed = step {
            // kart listesini getAccount() ile yenileyin
        }
        """
    }

    static func pay(
        intentId: String,
        source: String,
        usesCard: Bool,
        successUrl: String,
        failUrl: String,
        products: [Product],
        customer: Customer?
    ) -> String {
        var lines: [String] = []
        if usesCard { lines.append(fieldNote) }
        lines += [
            "// intentId, dönüş adresleri ve ürünler sunucunuzdan gelir (masterpass/v2/intent'i açan uç nokta)",
            "var step = await sdk.masterpass.pay(PayParams(",
            "    intentId: \(q(intentId)),",
            "    source: \(source),",
            "    successUrl: \(q(successUrl)),",
            "    failUrl: \(q(failUrl)),",
            "    products: [",
        ]
        lines += products.map { "        \(productCode($0))," }
        if let customer {
            lines += ["    ],", "    customer: \(customerCode(customer))"]
        } else {
            lines.append("    ]")
        }
        lines += [
            "))",
            "while case let .otpRequired(otp) = step {",
            "    let input = try await askCode(otp) // ödeyici kodu girer ya da \"tekrar gönder\" der",
            "    step = input.resend ? await otp.resend() : await otp.submit(input.code)",
            "}",
            "switch step {",
            "case let .failed(failure):",
            "    showError(failure.message, retry: failure.retryable) // tekrar denerken yeni intent alın",
            "case let .redirect3d(threeD):",
            "    // Sonuç uygulamaya gelmez: commit değerlerini önce sunucunuza kaydedin",
            "    try await backend.saveCommitParams(orderId: orderId, commit: threeD.commit)",
            "    await threeD.redirect(from: viewController)",
            "case let .readyToCommit(ready):",
            "    showResult(try await backend.confirm(orderId: orderId, commit: ready.commit)) // sunucu commit eder",
            "case .otpRequired:",
            "    break // döngü bunu bitirdi",
            "}",
        ]
        return lines.joined(separator: "\n")
    }

    static func savedSource(_ alias: String) -> String { ".saved(alias: \(q(alias)))" }

    /// `.new(card:)`, or `.new(card:save:)` when `saveAlias` is given; indented to sit after `    source: `.
    static func newSource(_ holderName: String, _ expMonth: Int, _ expYear: Int, saveAlias: String?) -> String {
        guard let saveAlias else { return ".new(card: \(newCard(holderName, expMonth, expYear)))" }
        return [
            ".new(",
            "        card: \(newCard(holderName, expMonth, expYear)),",
            "        save: CardSave(alias: \(q(saveAlias)), termsConsent: termsState.input)",
            "    )",
        ].joined(separator: "\n")
    }

    private static func newCard(_ holderName: String, _ expMonth: Int, _ expYear: Int) -> String {
        "NewCard(number: cardNumberState.input, expMonth: \(expMonth), expYear: \(expYear), "
            + "cvv: cvvState.cvvInput!, holderName: \(q(holderName)))"
    }

    private static func productCode(_ product: Product) -> String {
        let amount = NSDecimalNumber(decimal: product.productAmount).stringValue
        return "Product(productId: \(q(product.productId)), productName: \(q(product.productName)), "
            + "productAmount: Decimal(string: \(q(amount)))!)"
    }

    private static func customerCode(_ customer: Customer) -> String {
        var fields: [String] = []
        if let value = customer.fullName { fields.append("fullName: \(q(value))") }
        if let value = customer.phone { fields.append("phone: \(q(value))") }
        if let value = customer.email { fields.append("email: \(q(value))") }
        return "Customer(" + fields.joined(separator: ", ") + ")"
    }

    static func submit(_ kind: OtpKind) -> String {
        let input = kind == .rta
            ? "rtaState.otpInput!) // PaywallSecureTextState(kind: .rta): PaywallRtaField"
            : "otpState.otpInput!) // PaywallSecureTextState(kind: .otp): PaywallOtpField"
        return """
        // Aynı adımda yalnızca ilk submit / resend çalışır; dönen yeni adımı kullanın.
        let next = await otp.submit(\(input)
        """
    }

    static func resend() -> String {
        "let next = await otp.resend() // lastError: .tooSoon / .limitReached olabilir"
    }

    static func redirect() -> String {
        """
        // Önce threeD.commit'i sunucunuza kaydedin; sonuç uygulamaya gelmez.
        threeD.redirect(from: viewController) // SFSafariViewController; ya da threeD.url'i kendiniz açın
        """
    }

    static func commit(_ commit: CommitParams) -> String {
        """
        // Sunucu (Private anahtar): POST /api/paywall/masterpass/payment/commit
        \(commitBody(commit))
        // paymentId: \(commit.paymentId), uniqueCode: \(commit.uniqueCode), merchantUniqueCode: \(commit.merchantUniqueCode)
        // (Paywall'daki ödeme numarası, ödemenin benzersiz kodu ve sipariş kodu; commit gövdesinde yoktur, siparişle saklayın)
        """
    }

    /// The commit body alone, for copying into Postman or the merchant server.
    static func commitBody(_ commit: CommitParams) -> String {
        JSON.obj(["SessionId": commit.sessionId, "MasterpassPaymentId": commit.masterpassPaymentId]).pretty
    }

    /// The README's loop for the account functions.
    static let stepLoop = """
    func runAccountStep<T>(_ first: AccountStep<T>) async throws -> AccountStep<T> {
        var step = first
        while case let .otpRequired(otp) = step {
            let input = try await askCode(otp)
            step = input.resend ? await otp.resend() : await otp.submit(input.code)
        }
        return step
    }
    """
}
