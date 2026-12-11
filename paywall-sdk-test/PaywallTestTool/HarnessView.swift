import PaywallSDK
import SwiftUI
import UIKit

/// "Test" tab: progress, A) create, B) account and cards, new card, C) payment.
struct HarnessView: View {
    @ObservedObject var state: HarnessState

    var body: some View {
        VStack(spacing: 24) {
            ProgressHeader(state: state, create: state.create, getAccount: state.getAccount, pay: state.pay)
            CreateSection(state: state)
            AccountSection(state: state, removeCard: state.removeCard)
            NewCardSection(state: state, cardNumber: state.cardNumber, cvv: state.cvv, terms: state.terms)
            PaymentSection(state: state)
        }
    }
}

// MARK: - Progress

private struct ProgressHeader: View {
    @ObservedObject var state: HarnessState
    @ObservedObject var create: ActionState
    @ObservedObject var getAccount: ActionState
    @ObservedObject var pay: ActionState

    /// The server still has to commit: `ready_to_commit`, or `redirect_3d` (the server commits at the return address).
    private var commitKind: StatusKind { state.readyToCommit != nil || state.threeD != nil ? .action : .idle }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Step(number: 1, title: "SDK", kind: create.kind, loading: create.loading)
            Connector()
            Step(
                number: 2,
                title: state.cards.isEmpty ? "Hesap" : "Kartlar (\(state.cards.count))",
                kind: getAccount.kind,
                loading: getAccount.loading
            )
            Connector()
            Step(number: 3, title: "Ödeme", kind: pay.kind, loading: pay.loading)
            Connector()
            Step(number: 4, title: "Commit", kind: commitKind, loading: false)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 8)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surfaceContainer))
    }

    private struct Step: View {
        let number: Int
        let title: String
        let kind: StatusKind
        let loading: Bool

        var body: some View {
            VStack(spacing: 6) {
                ZStack {
                    if loading {
                        ProgressView()
                    } else if kind == .idle {
                        Circle().strokeBorder(Color.secondary.opacity(0.4), lineWidth: 1.5)
                        Text("\(number)").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    } else {
                        Image(systemName: kind.icon).font(.title2).foregroundStyle(kind.color)
                    }
                }
                .frame(width: 28, height: 28)
                Text(title)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(kind == .idle ? .secondary : .primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private struct Connector: View {
        var body: some View {
            Rectangle().fill(Color.secondary.opacity(0.25)).frame(width: 14, height: 1.5).padding(.top, 14)
        }
    }
}

// MARK: - A) create

private struct CreateSection: View {
    @ObservedObject var state: HarnessState

    var body: some View {
        FormSection(
            title: "A · SDK'yı başlat",
            footer: "Yeni bir temp token için create yeniden çağrılır; eski örnek ve okunan hesap bırakılır. "
                + "create başarılı olunca getAccount kendiliğinden çağrılır."
        ) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Ortam (environment)").font(.caption).foregroundStyle(.secondary)
                Picker("Ortam", selection: $state.environment) {
                    ForEach([PaywallEnvironment.dev, .test, .prod], id: \.self) { Text($0.rawValue.uppercased()).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Dil (language)").font(.caption).foregroundStyle(.secondary)
                Picker("Dil", selection: $state.language) {
                    ForEach([PaywallLanguage.tr, .en], id: \.self) { Text($0.rawValue.uppercased()).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            VStack(alignment: .leading, spacing: 4) {
                PasteField(label: "Temp token", text: $state.tempToken, placeholder: "Token'ı buraya yapıştır", multiline: true)
                Hint(text: "Sunucunuzun temptoken/sdk (IncludeMasterpassSession: true) ile aldığı Body.Token")
            }
            ActionRow(
                function: "PaywallSdk.create",
                label: "Temp token'ı doğrular, SDK'yı hazırlar",
                action: state.create,
                enabled: !state.tempToken.isBlankText
            ) { state.createSdk() }
        }
    }
}

// MARK: - B) account and cards

private struct AccountSection: View {
    @ObservedObject var state: HarnessState
    @ObservedObject var removeCard: ActionState

    private var ready: Bool { state.sdk != nil }

    var body: some View {
        FormSection(
            title: "B · Hesap ve kartlar",
            footer: ready ? nil : "Önce A bölümünde PaywallSdk.create çağır."
        ) {
            ActionRow(
                function: "sdk.masterpass.getAccount()",
                label: "Hesap durumunu ve kartları okur",
                action: state.getAccount,
                enabled: ready
            ) { state.refreshAccount() }

            if let accountState = state.accountState {
                HStack {
                    Text("Hesap durumu").font(.subheadline)
                    Spacer()
                    Text(accountState.wireValue).font(.system(.subheadline, design: .monospaced).weight(.semibold))
                }
            }

            if !state.cards.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Hint(text: "Kartlar (\(state.cards.count)) · seçili kart kayıtlı kartla ödemede kullanılır")
                    VStack(spacing: 0) {
                        ForEach(state.cards, id: \.alias) { card in
                            CardListRow(
                                card: card,
                                selected: state.selectedAlias == card.alias,
                                removing: removeCard.loading,
                                select: { state.selectedAlias = card.alias },
                                remove: { state.confirmRemove(card) }
                            )
                            if card.alias != state.cards.last?.alias { Divider().padding(.leading, 48) }
                        }
                    }
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.surfaceVariant))
                }
            }

            if removeCard.hasResult || removeCard.loading {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        if removeCard.loading { ProgressView().controlSize(.small) }
                        Text("sdk.masterpass.removeCard").font(.system(.footnote, design: .monospaced).weight(.semibold))
                    }
                    ResultView(action: removeCard)
                }
            }

            ActionRow(
                function: "sdk.masterpass.link()",
                label: "Hesabı bu üye işyerine bağlar",
                action: state.link,
                enabled: ready
            ) { state.linkAccount() }
            Hint(text: "link() Masterpass kodu (MASTERPASS) ister. Hesap zaten bu kullanıcıya bağlıysa completed, başka bir üyeliğe bağlıysa ACCOUNT_LINKED_TO_OTHER_USER döner.")
        }
    }
}

private struct CardListRow: View {
    let card: MasterpassCard
    let selected: Bool
    let removing: Bool
    let select: () -> Void
    let remove: () -> Void

    private var details: String {
        var parts = [card.maskedNumber, card.type]
        if card.isDefault { parts.append("varsayılan") }
        if card.isExpired { parts.append("süresi dolmuş") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 12) {
            Button(action: select) {
                HStack(spacing: 12) {
                    RadioMark(selected: selected).frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(card.alias).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                        Text(details).font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button(role: .destructive, action: remove) {
                Label("removeCard", systemImage: "trash").font(.system(.caption, design: .monospaced))
            }
            .buttonStyle(.borderless)
            .disabled(removing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }
}

// MARK: - New card

private struct NewCardSection: View {
    @ObservedObject var state: HarnessState
    @ObservedObject var cardNumber: PaywallCardNumberState
    @ObservedObject var cvv: PaywallSecureTextState
    @ObservedObject var terms: PaywallTermsState

    var body: some View {
        FormSection(
            title: "Yeni kart",
            footer: "addCard ve pay(.new) için ortak. Test aracı alanları kontrol etmez; geçersiz değerde SDK'nın kendi "
                + "kontrolü (INVALID_CARD_NUMBER, INVALID_EXPIRY_DATE...) görünür."
        ) {
            SecureFieldFrame(
                label: "Kart numarası (PaywallCardNumberField)",
                info: "BIN \(cardNumber.bin ?? "-") · \(cardNumber.digitCount) hane · \(cardNumber.isValid ? "geçerli" : "geçersiz")"
            ) {
                PaywallCardNumberFieldView(state: cardNumber, placeholder: "0000 0000 0000 0000", configure: plainSecureField)
            }
            Field(label: "Kart üzerindeki isim (holderName)", text: $state.holderName)
            HStack(alignment: .top, spacing: 10) {
                Field(label: "Ay (expMonth)", text: limited($state.expMonth, 2), placeholder: "AA", keyboard: .numberPad)
                Field(label: "Yıl (expYear)", text: limited($state.expYear, 4), placeholder: "YYYY", keyboard: .numberPad)
            }
            SecureFieldFrame(label: "CVV (PaywallCvvField)", info: "\(cvv.digitCount) hane") {
                PaywallSecureTextFieldView(state: cvv, placeholder: "•••", configure: plainSecureField)
            }
            VStack(alignment: .leading, spacing: 4) {
                Field(label: "Kart adı (alias)", text: $state.cardAlias)
                Hint(text: "addCard ve kartı kaydederek ödeme için")
            }
            PaywallTermsCheckBoxView(state: terms).frame(minHeight: 32)
            ActionRow(
                function: "sdk.masterpass.addCard",
                label: "Kartı hesaba ekler; banka kodu (BANK) istenir",
                action: state.addCard,
                enabled: state.sdk != nil
            ) { state.addNewCard() }
            Hint(text: "Kart eklenince kart listesi kendiliğinden yenilenir.")
        }
    }

    private func limited(_ binding: Binding<String>, _ length: Int) -> Binding<String> {
        Binding(get: { binding.wrappedValue }, set: { binding.wrappedValue = String($0.prefix(length)) })
    }
}

// MARK: - C) payment

private struct PaymentSection: View {
    @ObservedObject var state: HarnessState

    private var sourceHint: String {
        switch state.paySource {
        case .saved:
            return ".saved(alias: \"\(state.selectedAlias)\"): B bölümünde seçili kart. BIN ve maskeli numarayı SDK kart listesinden alır."
        case .new:
            return ".new(card:): Yeni kart bölümündeki kart, kaydedilmez."
        case .save:
            return ".new(card:save: CardSave(alias:termsConsent:)): Masterpass kartı ödemeyle kaydeder (registerAndPurchase); "
                + "banka kodu istenir. Kart adı ve koşul onayı gerekir."
        }
    }

    var body: some View {
        FormSection(
            title: "C · Ödeme",
            footer: state.sdk == nil ? "Ödeme için önce A bölümünde PaywallSdk.create çağır." : nil
        ) {
            Label(
                "Paywall v2 servisleri (intent, ödeme başlatma ve bildirimi) yayına alınana kadar bu çağrılar Paywall hatası "
                    + "(PAYWALL_ERROR, INVALID_RESPONSE...) dönebilir.",
                systemImage: "info.circle"
            )
            .font(.caption)
            .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 4) {
                PasteField(label: "Intent ID (MasterpassIntentId)", text: $state.intentId, placeholder: "Sunucunun açtığı intent ID")
                Hint(text: "Sunucunuzun masterpass/v2/intent ile açtığı intent. Tutar, taksit ve sipariş kodu buradan gelir. "
                    + "Bir intent ile bir ödeme denemesi yapılır.")
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Ödeme kaynağı (source)").font(.caption).foregroundStyle(.secondary)
                VStack(spacing: 0) {
                    ForEach(PaySource.allCases) { source in
                        Button { state.paySource = source } label: {
                            HStack(spacing: 12) {
                                RadioMark(selected: state.paySource == source).frame(width: 24)
                                Text(source.title).font(.subheadline).foregroundStyle(.primary)
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if source != PaySource.allCases.last { Divider().padding(.leading, 48) }
                    }
                }
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.surfaceVariant))
                Hint(text: sourceHint)
            }

            OrderDetails(state: state)

            ActionRow(
                function: "sdk.masterpass.pay",
                label: "Ödemeyi başlatır; son adım ready_to_commit",
                action: state.pay,
                enabled: state.sdk != nil
            ) { state.startPayment() }

            if let threeD = state.threeD {
                Callout(title: "redirect_3d", systemImage: "lock.shield", kind: .action) {
                    Mono(text: threeD.url)
                    HStack(spacing: 8) {
                        CompactButton(title: "redirect(from:)", systemImage: "safari") { state.openThreeD() }
                        CopyButton(title: "Adresi kopyala", text: threeD.url)
                    }
                    Hint(text: "Sonuç uygulamaya gelmez: banka ödeyiciyi dönüş adresine gönderir. Bankaya gitmeden önce aşağıdaki "
                        + "commit değerlerini sunucunuza kaydedin; sunucunuz dönüş adresinde bu değerlerle commit eder.")
                    CommitBox(commit: threeD.commit)
                }
            }
            if let commit = state.readyToCommit {
                Callout(title: "ready_to_commit: sunucu commit etmeli", systemImage: "checkmark.seal", kind: .success) {
                    Hint(text: "Para çekilmedi. Sunucunuz bu çağrıyı yapınca çekilir:")
                    CommitBox(commit: commit)
                }
            }
        }
    }
}

/// Order details `pay` sends to Paywall; in a real app the merchant server hands them over with the intent ID.
private struct OrderDetails: View {
    @ObservedObject var state: HarnessState

    private var total: String { formatted(state.productTotal) }

    private var customerSummary: String {
        state.customerName.nonBlank ?? state.customerEmail.nonBlank ?? state.customerPhone.nonBlank ?? "isteğe bağlı"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sipariş bilgileri (PayParams)").font(.subheadline.weight(.semibold))
            Hint(text: "Gerçek uygulamada bunları sunucunuz intent ID ile birlikte verir; uygulama kendisi oluşturmaz.")
            Collapsible(
                title: "Dönüş adresleri",
                summary: URL(string: state.successUrl)?.host ?? "successUrl / failUrl",
                systemImage: "arrow.uturn.backward"
            ) {
                Field(label: "Başarılı (successUrl)", text: $state.successUrl, keyboard: .URL)
                Field(label: "Başarısız (failUrl)", text: $state.failUrl, keyboard: .URL)
            }
            Collapsible(title: "Ürünler (products)", summary: "\(state.products.count) ürün · \(total)", systemImage: "cart") {
                Hint(text: "Her satır bir Product: productId, productName, productAmount (0'dan büyük).")
                ForEach($state.products) { $product in
                    ProductRowView(product: $product, canRemove: state.products.count > 1) { state.removeProduct(product.id) }
                }
                HStack(spacing: 10) {
                    CompactButton(title: "Ürün ekle", systemImage: "plus") { state.addProduct() }
                    Spacer()
                }
            }
            Text("Toplam: \(total) · intent tutarına eşit olmalı").font(.caption.weight(.semibold))
            Collapsible(title: "Müşteri (customer)", summary: customerSummary, systemImage: "person") {
                Field(label: "Ad soyad (fullName)", text: $state.customerName)
                Field(label: "E-posta (email)", text: $state.customerEmail, keyboard: .emailAddress)
                Field(label: "Telefon (phone)", text: $state.customerPhone, keyboard: .phonePad)
                Hint(text: "İsteğe bağlı. Boş bırakılan alanları Paywall doldurur; hepsi boşsa customer gönderilmez.")
            }
        }
    }
}

private struct ProductRowView: View {
    @Binding var product: ProductInput
    let canRemove: Bool
    let remove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Field(label: "ID", text: $product.productId)
                Field(label: "Ad", text: $product.productName)
            }
            HStack(alignment: .bottom, spacing: 10) {
                Field(label: "Tutar", text: $product.productAmount, keyboard: .decimalPad)
                Button("Sil", role: .destructive, action: remove)
                    .font(.subheadline)
                    .frame(minHeight: 44)
                    .disabled(!canRemove)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.secondary.opacity(0.2)))
    }
}

/// The commit body the merchant server sends, with a copy button.
private struct CommitBox: View {
    let commit: CommitParams

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Mono(text: CodeSamples.commit(commit))
            CopyButton(title: "Commit gövdesini kopyala", text: CodeSamples.commitBody(commit))
        }
    }
}

private func formatted(_ value: Decimal) -> String { NSDecimalNumber(decimal: value).stringValue }
