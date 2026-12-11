import Foundation
import PaywallSDK
import SwiftUI
import UIKit

/// Loading state, last result and merchant code of one action button.
final class ActionState: ObservableObject {
    @Published var loading = false
    @Published var outcome: Outcome?
    /// A check of the test tool itself, made before the SDK is called.
    @Published var error: String?
    @Published var code: String?
    @Published var showCode = false
    @Published var showResult = false

    func start() {
        loading = true
        outcome = nil
        error = nil
    }

    func reset() {
        start()
        loading = false
        code = nil
        showCode = false
        showResult = false
    }
}

/// What `pay` is called with.
enum PaySource: String, CaseIterable, Identifiable {
    case saved, new, save

    var id: String { rawValue }

    var title: String {
        switch self {
        case .saved: return "Kayıtlı kart"
        case .new: return "Yeni kart"
        case .save: return "Yeni kart, kaydederek"
        }
    }
}

/// One product of the order details, as typed; the amount is checked when `pay` is called.
struct ProductInput: Identifiable {
    let id = UUID()
    var productId: String
    var productName: String
    var productAmount: String
}

/// One SDK call in the "Akış" tab: merchant code, parameters and result. The HTTP requests it caused are the
/// network events between `startedAt` and `endedAt`.
struct FlowStep: Identifiable {
    let id = UUID()
    let startedAt: Date
    let endedAt: Date
    let actionName: String
    var code: String?
    var request: JSON?
    var outcome: Outcome?
    var note: String?
}

// MARK: - Steps

/// The cases of `PaymentStep` and `AccountStep`, so one code sheet, one result view and one JSON view serve both.
enum StepCase<Next: Sendable> {
    case otpRequired(OtpRequiredStep<Next>)
    case redirect3d(Redirect3dStep)
    case readyToCommit(ReadyToCommitStep)
    case completed(Any)
    case failed(FailedStep)
    /// A case added in a later SDK version.
    case unknown
}

/// A step of `pay` or of an account function.
protocol SdkStep: Sendable {
    var status: StepStatus { get }
    var success: Bool { get }
    var stepCase: StepCase<Self> { get }
}

extension PaymentStep: SdkStep {
    var stepCase: StepCase<PaymentStep> {
        switch self {
        case let .otpRequired(step): return .otpRequired(step)
        case let .redirect3d(step): return .redirect3d(step)
        case let .readyToCommit(step): return .readyToCommit(step)
        case let .failed(step): return .failed(step)
        @unknown default: return .unknown
        }
    }
}

extension AccountStep: SdkStep {
    var stepCase: StepCase<AccountStep<Result>> {
        switch self {
        case let .otpRequired(step): return .otpRequired(step)
        case let .completed(result): return .completed(result)
        case let .failed(step): return .failed(step)
        @unknown default: return .unknown
        }
    }
}

/// A code step waiting for the payer: its fields, the button whose flow asked for it, and how to go on.
struct OtpPrompt: Identifiable {
    let id: UUID
    let kind: OtpKind
    let canResend: Bool
    let remainingResends: Int
    let lastError: OtpError?
    /// The button that started the flow; the step's result shows under it.
    let action: ActionState
    /// `step.submit(code)`, then the step it returns is followed. The `Int` is the digit count, for the log.
    let submit: @MainActor (OtpInput, Int) async -> Void
    /// `step.resend()`, then the step it returns is followed.
    let resend: @MainActor () async -> Void
}

// MARK: - State

/// Form fields kept between launches (UserDefaults).
/// Card number, CVV and codes are never saved: they live only in the SDK secure fields.
enum SavedField: String, CaseIterable {
    case language, tempToken, selectedAlias
    case holderName, expMonth, expYear, cardAlias
    case intentId, paySource, successUrl, failUrl, products, customerName, customerEmail, customerPhone

    /// A new suite for 2.0, so 1.x values (other defaults, other URLs) do not come back.
    static let suiteName = "test-tool-fields-v2"
}

/// State and actions behind the "Test" tab. Things to know:
/// - card number, CVV and codes come from the Paywall secure fields (the SDK accepts nothing else);
/// - the tool does not check card fields itself, so the SDK's own checks (INVALID_CARD_NUMBER...) can be tried;
/// - a code step opens the code sheet; the sheet calls submit / resend on that step and follows the step it returns.
@MainActor
final class HarnessState: ObservableObject {
    /// example.com is reserved for examples; after 3D the bank sends the payer there.
    private static let returnUrl = "https://example.com/odeme-sonuc?result="
    private static let defaultProducts = [ProductInput(productId: "P1", productName: "Test ürün", productAmount: "10")]

    private let defaults = UserDefaults(suiteName: SavedField.suiteName) ?? .standard

    // Secure inputs (SDK components). Created once so values survive tab switches.
    let cardNumber = PaywallCardNumberState()
    let cvv = PaywallSecureTextState(kind: .cvv)
    let otp = PaywallSecureTextState(kind: .otp)
    let rta = PaywallSecureTextState(kind: .rta)
    let terms = PaywallTermsState(titleText: "Masterpass kullanım koşullarını kabul ediyorum (kart kaydı için zorunlu)")

    // ========== A) CREATE ==========
    /// Not saved: every launch starts on DEV.
    @Published var environment: PaywallEnvironment = .dev
    @Published var language: PaywallLanguage { didSet { save(.language, language.rawValue) } }
    @Published var tempToken: String { didSet { save(.tempToken, tempToken) } }
    @Published private(set) var sdk: (any PaywallSdkInstance)?
    let create = ActionState()

    // ========== B) ACCOUNT ==========
    let getAccount = ActionState()
    let link = ActionState()
    let addCard = ActionState()
    let removeCard = ActionState()
    @Published private(set) var accountState: AccountState?
    @Published private(set) var cards: [MasterpassCard] = []
    /// Used by `pay` with `.saved(alias:)`.
    @Published var selectedAlias: String { didSet { save(.selectedAlias, selectedAlias) } }
    @Published var cardToRemove: MasterpassCard?

    // ========== NEW CARD ==========
    @Published var holderName: String { didSet { save(.holderName, holderName) } }
    @Published var expMonth: String { didSet { save(.expMonth, expMonth) } }
    @Published var expYear: String { didSet { save(.expYear, expYear) } }
    @Published var cardAlias: String { didSet { save(.cardAlias, cardAlias) } }

    // ========== C) PAYMENT ==========
    let pay = ActionState()
    @Published var intentId: String { didSet { save(.intentId, intentId) } }
    @Published var paySource: PaySource { didSet { save(.paySource, paySource.rawValue) } }
    @Published var successUrl: String { didSet { save(.successUrl, successUrl) } }
    @Published var failUrl: String { didSet { save(.failUrl, failUrl) } }
    @Published var products: [ProductInput] { didSet { saveProducts() } }
    @Published var customerName: String { didSet { save(.customerName, customerName) } }
    @Published var customerEmail: String { didSet { save(.customerEmail, customerEmail) } }
    @Published var customerPhone: String { didSet { save(.customerPhone, customerPhone) } }
    @Published private(set) var threeD: Redirect3dStep?
    /// The commit values of the last `ready_to_commit`; the server commits with them.
    @Published private(set) var readyToCommit: CommitParams?

    // ========== CODE STEPS ==========
    @Published var otpPrompt: OtpPrompt?

    // ========== DEBUG ==========
    @Published private(set) var logs: [FlowStep] = []

    private var tasks: [Task<Void, Never>] = []

    init() {
        let defaults = self.defaults
        func text(_ field: SavedField, _ fallback: String) -> String { defaults.string(forKey: field.rawValue) ?? fallback }
        language = PaywallLanguage(rawValue: text(.language, "")) ?? .tr
        tempToken = text(.tempToken, "")
        selectedAlias = text(.selectedAlias, "")
        holderName = text(.holderName, "")
        expMonth = text(.expMonth, "12")
        expYear = text(.expYear, "2030")
        cardAlias = text(.cardAlias, "")
        intentId = text(.intentId, "")
        paySource = PaySource(rawValue: text(.paySource, "")) ?? .saved
        successUrl = text(.successUrl, Self.returnUrl + "success")
        failUrl = text(.failUrl, Self.returnUrl + "fail")
        products = Self.loadProducts(defaults) ?? Self.defaultProducts
        customerName = text(.customerName, "")
        customerEmail = text(.customerEmail, "")
        customerPhone = text(.customerPhone, "")
    }

    var currentState: JSON {
        .obj([
            "sdkReady": sdk != nil,
            "environment": environment.wireValue,
            "language": language.wireValue,
            "tempToken": SdkJSON.maskToken(tempToken.nonBlank),
            "accountState": accountState?.wireValue,
            "cardCount": cards.count,
            "selectedAlias": selectedAlias.nonBlank,
            "intentId": intentId.nonBlank,
            "pendingCode": otpPrompt?.kind.wireValue,
            "redirect3dUrl": threeD?.url,
            "commit": (readyToCommit ?? threeD?.commit).map(SdkJSON.commit),
        ])
    }

    /// "Yenile": starts over. Running calls are stopped; the SDK instance, account, cards, steps, logs and the secure
    /// fields are cleared. Saved form fields stay unless `clearSavedFields` is set. Card number and CVV are never
    /// saved (they live only in the secure fields).
    func refresh(clearSavedFields: Bool) {
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
        [create, getAccount, link, addCard, removeCard, pay].forEach { $0.reset() }
        sdk = nil
        accountState = nil
        cards = []
        cardToRemove = nil
        threeD = nil
        readyToCommit = nil
        otpPrompt = nil
        logs = []
        cardNumber.clear()
        cvv.clear()
        otp.clear()
        rta.clear()
        guard clearSavedFields else { return }
        environment = .dev
        language = .tr
        tempToken = ""
        selectedAlias = ""
        holderName = ""
        expMonth = "12"
        expYear = "2030"
        cardAlias = ""
        intentId = ""
        paySource = .saved
        successUrl = Self.returnUrl + "success"
        failUrl = Self.returnUrl + "fail"
        products = Self.defaultProducts
        customerName = ""
        customerEmail = ""
        customerPhone = ""
        // The assignments above saved the defaults again; remove them so nothing is left on the device.
        SavedField.allCases.forEach { defaults.removeObject(forKey: $0.rawValue) }
    }

    // ========== A) CREATE ==========

    func createSdk() {
        let token = tempToken.trimmingCharacters(in: .whitespacesAndNewlines)
        if token.isEmpty {
            toolError(create, "Temp token gerekli")
            return
        }
        let environment = environment
        let language = language
        let request = JSON.obj([
            "environment": environment.wireValue,
            "token": SdkJSON.maskToken(token),
            "language": language.wireValue,
        ])
        launch(create) { [self] in
            // A new instance replaces the old one and everything read with it.
            sdk = nil
            accountState = nil
            cards = []
            let instance = await record(
                create,
                "PaywallSdk.create",
                CodeSamples.create(environment, language),
                request,
                { _ in Outcomes.created() }
            ) { try await PaywallSdk.create(environment: environment, token: token, language: language) }
            guard let instance else { return }
            sdk = instance
            await readAccount(instance)
        }
    }

    // ========== B) ACCOUNT AND CARDS ==========

    func refreshAccount() {
        guard let sdk else { return }
        launch(getAccount) { [self] in await readAccount(sdk) }
    }

    private func readAccount(_ sdk: any PaywallSdkInstance) async {
        getAccount.start()
        defer { getAccount.loading = false }
        let account = await record(
            getAccount,
            "sdk.masterpass.getAccount()",
            CodeSamples.getAccount(),
            .obj([:]),
            { Outcomes.account($0) }
        ) { try await sdk.masterpass.getAccount() }
        guard let account else { return }
        accountState = account.state
        cards = account.cards
        if !cards.contains(where: { $0.alias == selectedAlias }) { selectedAlias = cards.first?.alias ?? "" }
    }

    func linkAccount() {
        guard let sdk else { return }
        launch(link) { [self] in
            let step = await record(link, "sdk.masterpass.link()", CodeSamples.link(), .obj([:]), { Outcomes.step($0) }) {
                await sdk.masterpass.link()
            }
            guard let step else { return }
            await follow(link, step) { [unowned self] end in
                if case .completed = end { await self.readAccount(sdk) }
            }
        }
    }

    func addNewCard() {
        guard let sdk else { return }
        let alias = cardAlias.trimmingCharacters(in: .whitespaces)
        let params = AddCardParams(card: newCard(), alias: alias, termsConsent: terms.input)
        let request = cardRequest([("alias", .string(alias)), ("termsConsent", .bool(terms.isChecked))])
        let code = CodeSamples.addCard(alias, holderName, expMonthValue, expYearValue)
        launch(addCard) { [self] in
            let step = await record(addCard, "sdk.masterpass.addCard", code, request, { Outcomes.step($0) }) {
                await sdk.masterpass.addCard(params)
            }
            guard let step else { return }
            await follow(addCard, step) { [unowned self] end in
                if case .completed = end { await self.readAccount(sdk) }
            }
        }
    }

    func confirmRemove(_ card: MasterpassCard) {
        cardToRemove = card
    }

    func removeSavedCard(_ card: MasterpassCard) {
        cardToRemove = nil
        guard let sdk else { return }
        launch(removeCard) { [self] in
            let step = await record(
                removeCard,
                "sdk.masterpass.removeCard",
                CodeSamples.removeCard(card.alias),
                .obj(["alias": card.alias]),
                { Outcomes.step($0) }
            ) { await sdk.masterpass.removeCard(RemoveCardParams(alias: card.alias)) }
            guard let step else { return }
            await follow(removeCard, step) { [unowned self] end in
                if case .completed = end { await self.readAccount(sdk) }
            }
        }
    }

    // ========== C) PAYMENT ==========

    /// Sum of the amounts typed; Paywall refuses the payment unless it equals the intent's amount.
    var productTotal: Decimal {
        products.reduce(Decimal(0)) { $0 + (Self.amount($1.productAmount) ?? 0) }
    }

    func addProduct() {
        products.append(ProductInput(productId: "P\(products.count + 1)", productName: "", productAmount: "0"))
    }

    func removeProduct(_ id: UUID) {
        products.removeAll { $0.id == id }
    }

    func startPayment() {
        guard let sdk else { return }
        var productList: [Product] = []
        for product in products {
            guard let amount = Self.amount(product.productAmount) else {
                toolError(pay, "Ürün tutarı sayı olmalı (örneğin 10 ya da 10.50)")
                return
            }
            productList.append(Product(productId: product.productId, productName: product.productName, productAmount: amount))
        }
        let intent = intentId.trimmingCharacters(in: .whitespacesAndNewlines)
        let success = successUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        let fail = failUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        let alias = cardAlias.trimmingCharacters(in: .whitespaces)
        let customer = customer()

        let source: PaymentSource
        let sourceCode: String
        let sourceJSON: JSON
        switch paySource {
        case .saved:
            source = .saved(alias: selectedAlias)
            sourceCode = CodeSamples.savedSource(selectedAlias)
            sourceJSON = .obj(["saved": selectedAlias])
        case .new:
            source = .new(card: newCard())
            sourceCode = CodeSamples.newSource(holderName, expMonthValue, expYearValue, saveAlias: nil)
            sourceJSON = .obj(["new": cardRequest()])
        case .save:
            source = .new(card: newCard(), save: CardSave(alias: alias, termsConsent: terms.input))
            sourceCode = CodeSamples.newSource(holderName, expMonthValue, expYearValue, saveAlias: alias)
            sourceJSON = .obj([
                "new": cardRequest(),
                "save": JSON.obj(["alias": alias, "termsConsent": terms.isChecked]),
            ])
        }
        let request = JSON.obj([
            "intentId": intent,
            "source": sourceJSON,
            "successUrl": success,
            "failUrl": fail,
            "products": JSON.array(productList.map(SdkJSON.product)),
            "customer": customer.map(SdkJSON.customer),
        ])
        let code = CodeSamples.pay(
            intentId: intent,
            source: sourceCode,
            usesCard: paySource != .saved,
            successUrl: success,
            failUrl: fail,
            products: productList,
            customer: customer
        )
        let params = PayParams(
            intentId: intent,
            source: source,
            successUrl: success,
            failUrl: fail,
            products: productList,
            customer: customer
        )
        launch(pay) { [self] in
            threeD = nil
            readyToCommit = nil
            let step = await record(pay, "sdk.masterpass.pay", code, request, { Outcomes.step($0) }) {
                await sdk.masterpass.pay(params)
            }
            guard let step else { return }
            await follow(pay, step) { [unowned self] end in
                if case let .readyToCommit(ready) = end { self.readyToCommit = ready.commit }
            }
        }
    }

    /// Opens the 3D page with `Redirect3dStep.redirect(from:)` from the top-most view controller.
    func openThreeD() {
        guard let step = threeD else { return }
        let now = Date()
        let note: String
        if let controller = UIApplication.shared.topViewController {
            step.redirect(from: controller)
            note = "Adres uygulama içi Safari ekranında (SFSafariViewController) açıldı. Dönüş adresinde commit'i sunucu yapar."
        } else {
            note = "Açılamadı: sayfayı gösterecek bir UIViewController bulunamadı."
        }
        logs.append(FlowStep(startedAt: now, endedAt: now, actionName: "step.redirect(from:)", code: CodeSamples.redirect(), note: note))
    }

    // ========== CODE STEPS ==========

    /// Follows `step`: a code step opens the code sheet, a 3D step is offered, any other step ends the flow.
    private func follow<S: SdkStep>(_ action: ActionState, _ step: S, _ onEnd: @escaping @MainActor (S) async -> Void) async {
        switch step.stepCase {
        case let .otpRequired(otpStep):
            otp.clear()
            rta.clear()
            otpPrompt = prompt(otpStep, action, onEnd)
        case let .redirect3d(redirect):
            threeD = redirect
        case .readyToCommit, .completed, .failed, .unknown:
            await onEnd(step)
        }
    }

    private func prompt<S: SdkStep>(
        _ step: OtpRequiredStep<S>,
        _ action: ActionState,
        _ onEnd: @escaping @MainActor (S) async -> Void
    ) -> OtpPrompt {
        let id = UUID()
        let kind = step.kind
        return OtpPrompt(
            id: id,
            kind: kind,
            canResend: step.canResend,
            remainingResends: step.remainingResends,
            lastError: step.lastError,
            action: action,
            submit: { [unowned self] input, digits in
                let next = await self.record(
                    action,
                    "step.submit(code)",
                    CodeSamples.submit(kind),
                    .obj(["kind": kind.wireValue, "code": "\(digits) hane (güvenli alan)"]),
                    { Outcomes.step($0) }
                ) { await step.submit(input) }
                self.closePrompt(id)
                if let next { await self.follow(action, next, onEnd) }
            },
            resend: { [unowned self] in
                let next = await self.record(action, "step.resend()", CodeSamples.resend(), .obj([:]), { Outcomes.step($0) }) {
                    await step.resend()
                }
                self.closePrompt(id)
                if let next { await self.follow(action, next, onEnd) }
            }
        )
    }

    func submitCode() {
        guard let prompt = otpPrompt else { return }
        let field = prompt.kind == .rta ? rta : otp
        guard let input = field.otpInput else { return }
        let digits = field.digitCount
        launch(prompt.action) { await prompt.submit(input, digits) }
    }

    func resendCode() {
        guard let prompt = otpPrompt else { return }
        launch(prompt.action) { await prompt.resend() }
    }

    /// The payer left the code screen: the step is dropped, nothing is sent.
    func cancelCode() {
        guard let prompt = otpPrompt else { return }
        otpPrompt = nil
        let now = Date()
        logs.append(FlowStep(
            startedAt: now,
            endedAt: now,
            actionName: "Kod ekranı kapatıldı",
            note: "Adım (\(prompt.kind.wireValue)) bırakıldı; Masterpass'e bir şey gönderilmedi."
        ))
    }

    private func closePrompt(_ id: UUID) {
        if otpPrompt?.id == id { otpPrompt = nil }
    }

    // ========== DEBUG ==========

    func clearLogs() { logs = [] }

    func logsAsJSON() -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let steps: [JSON] = logs.enumerated().map { index, step in
            var pairs: [(String, JSON)] = [
                ("step", (index + 1).json),
                ("timestamp", .string(formatter.string(from: step.startedAt))),
                ("durationMs", Int(step.endedAt.timeIntervalSince(step.startedAt) * 1000).json),
                ("actionName", .string(step.actionName)),
            ]
            if let request = step.request { pairs.append(("request", request)) }
            if let outcome = step.outcome { pairs.append(("result", outcome.json)) }
            if let code = step.code { pairs.append(("merchantKodu", .string(code))) }
            if let note = step.note { pairs.append(("not", .string(note))) }
            return .object(pairs)
        }
        return JSON.array(steps).pretty
    }

    // ========== helpers ==========

    /// Expiry values are passed as typed; an empty or invalid one becomes 0 so the SDK's own check answers.
    private var expMonthValue: Int { Int(expMonth.trimmingCharacters(in: .whitespaces)) ?? 0 }
    private var expYearValue: Int { Int(expYear.trimmingCharacters(in: .whitespaces)) ?? 0 }

    private func newCard() -> NewCard {
        NewCard(number: cardNumber.input, expMonth: expMonthValue, expYear: expYearValue, cvv: cvv.cvvInput!, holderName: holderName)
    }

    /// Card values for the log, masked: the secure fields never expose them to the app.
    private func cardRequest(_ extra: [(String, JSON)] = []) -> JSON {
        .object([
            ("number", .string("\(cardNumber.bin ?? "")******** (\(cardNumber.digitCount) hane, güvenli alan)")),
            ("expMonth", .string(expMonth)),
            ("expYear", .string(expYear)),
            ("cvv", .string("*** (\(cvv.digitCount) hane, güvenli alan)")),
            ("holderName", .string(holderName)),
        ] + extra)
    }

    /// `nil` when no customer field is filled: Paywall fills what is missing.
    private func customer() -> Customer? {
        let fullName = customerName.nonBlank
        let phone = customerPhone.nonBlank
        let email = customerEmail.nonBlank
        guard fullName != nil || phone != nil || email != nil else { return nil }
        return Customer(fullName: fullName, phone: phone, email: email)
    }

    /// `10`, `10.50` or `10,50`; anything else is not an amount. A minus sign is let through for the SDK's own check.
    static func amount(_ text: String) -> Decimal? {
        let value = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard value.range(of: #"^-?[0-9]+(\.[0-9]+)?$"#, options: .regularExpression) != nil else { return nil }
        return Decimal(string: value, locale: Locale(identifier: "en_US_POSIX"))
    }

    private func toolError(_ action: ActionState, _ message: String) {
        action.outcome = nil
        action.code = nil
        action.error = message
    }

    private func save(_ field: SavedField, _ value: String) { defaults.set(value, forKey: field.rawValue) }

    private func saveProducts() {
        let list = products.map { ["productId": $0.productId, "productName": $0.productName, "productAmount": $0.productAmount] }
        defaults.set(list, forKey: SavedField.products.rawValue)
    }

    private static func loadProducts(_ defaults: UserDefaults) -> [ProductInput]? {
        guard let list = defaults.array(forKey: SavedField.products.rawValue) as? [[String: String]] else { return nil }
        return list.map {
            ProductInput(productId: $0["productId"] ?? "", productName: $0["productName"] ?? "", productAmount: $0["productAmount"] ?? "")
        }
    }

    /// One SDK call: runs it, keeps the result on the button and adds one card to the "Akış" tab.
    /// A thrown error (`create`, `getAccount`) becomes the result; `nil` is returned then.
    private func record<T>(
        _ action: ActionState,
        _ name: String,
        _ code: String,
        _ request: JSON,
        _ describe: (T) -> Outcome,
        _ call: () async throws -> T
    ) async -> T? {
        let startedAt = Date()
        let value: T?
        let outcome: Outcome
        do {
            let result = try await call()
            value = result
            outcome = describe(result)
        } catch {
            value = nil
            outcome = Outcomes.error(error)
        }
        // "Yenile" stopped this call: its result belongs to the previous run.
        if Task.isCancelled { return nil }
        action.outcome = outcome
        action.code = code
        logs.append(FlowStep(startedAt: startedAt, endedAt: Date(), actionName: name, code: code, request: request, outcome: outcome))
        return value
    }

    /// Runs one button's work with loading state.
    private func launch(_ action: ActionState, _ block: @escaping @MainActor () async -> Void) {
        if action.loading { return }
        action.start()
        let task = Task { @MainActor in
            await block()
            action.loading = false
        }
        tasks.append(task)
    }
}

extension String {
    var isBlankText: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Trimmed, or `nil` when blank.
    var nonBlank: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

extension UIApplication {
    /// The view controller on top of the key window: the 3D page is presented from it.
    var topViewController: UIViewController? {
        let scenes = connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var top = scene?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
