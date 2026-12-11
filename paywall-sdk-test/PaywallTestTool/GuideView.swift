import PaywallSDK
import SwiftUI

/// "Rehber" tab: how to use the tool, the flow, the steps and the error codes, as in the README.
struct GuideView: View {
    @State private var query = ""

    var body: some View {
        VStack(spacing: 24) {
            FormSection(title: "Test aracı nasıl kullanılır") {
                VStack(alignment: .leading, spacing: 10) {
                    numbered(1, "Sunucunuz Paywall'dan temp token alır (temptoken/sdk, IncludeMasterpassSession: true). "
                        + "Token'ı A bölümüne yapıştırın.")
                    numbered(2, "PaywallSdk.create: SDK hazırlanır, hesap durumu (getAccount) kendiliğinden okunur.")
                    numbered(3, "Hesap: NOT_LINKED ise link(); kart ekleme ve silme.")
                    numbered(4, "Ödeme: sunucunuzun açtığı intent ID, dönüş adresleri ve ürünlerle pay. Kod istenirse kod "
                        + "penceresi açılır; 3D istenirse adres gösterilir. Her deneme için yeni intent gerekir.")
                    numbered(5, "ready_to_commit gelince sunucunuz adımın commit değerleriyle (SessionId, MasterpassPaymentId) "
                        + "commit eder. SDK'da commit yoktur.")
                }
                Hint(text: "Her butonun altında sonucun anlamı ve sıradaki adım (\"Ne yapılmalı?\"), merchant'ın yazacağı kod ve "
                    + "SDK'nın döndüğü sonuç görünür. Tüm çağrılar Akış, ham HTTP trafiği Ağ sekmesinde.")
                HStack(spacing: 6) {
                    StatusPill(text: "success", kind: .success)
                    StatusPill(text: "kod / 3D adımı", kind: .action)
                    StatusPill(text: "failed / hata", kind: .failed)
                }
            }

            FormSection(title: "Akış") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("1. Sunucu: POST /api/paywall/temptoken/sdk (IncludeMasterpassSession: true) → Body.Token uygulamaya.")
                    Text("2. Uygulama: PaywallSdk.create(environment:token:language:), sonra sdk.masterpass.getAccount().")
                    Text("3. Sunucu: ödeyici \"Öde\"ye basınca POST /api/paywall/masterpass/v2/intent → MasterpassIntentId, "
                        + "dönüş adresleri ve ürünler uygulamaya.")
                    Text("4. Uygulama: sdk.masterpass.pay(PayParams(intentId:source:successUrl:failUrl:products:)); kod "
                        + "adımlarını submit / resend ile yürütür. Bir intent ile bir deneme yapılır.")
                    Text("5. Sunucu: ready_to_commit (ya da 3D dönüşü) sonrası adımın commit değerleriyle POST "
                        + "/api/paywall/masterpass/payment/commit (SessionId, MasterpassPaymentId). Para yalnızca burada çekilir.")
                    Text("6. Sunucu: commit Result: true dönünce ödemeyi private/query/v2 ile siparişe karşı (sipariş kodu, "
                        + "tutar) doğrulayıp siparişi onaylar.")
                }
                .font(.footnote)
                Hint(text: "Hiçbir SDK fonksiyonu tutar, taksit, sipariş kodu, telefon ya da kullanıcı kimliği almaz. Dönüş "
                    + "adreslerini ve ürünleri yalnızca pay alır.")
                Link(destination: URL(string: "https://developer.paywall.one")!) {
                    Label("Detaylı dokümantasyon", systemImage: "arrow.up.right.square").font(.subheadline)
                }
            }

            FormSection(
                title: "Adımlar",
                footer: "Akış fonksiyonları her zaman bir adım döner, hata fırlatmaz. create ve getAccount veri döner ve "
                    + "PaywallSdkError fırlatır."
            ) {
                VStack(alignment: .leading, spacing: 6) {
                    bullet(".otpRequired (otp_required, success = true): kind, canResend, remainingResends, lastError · "
                        + "submit(_:), resend()")
                    bullet(".redirect3d (redirect_3d, success = true): url, commit · redirect(from:). commit'i önce sunucuya "
                        + "kaydedin; akışı dönüş adresinde sunucu sürdürür.")
                    bullet(".readyToCommit (ready_to_commit, success = true): commit (sessionId, masterpassPaymentId, paymentId, "
                        + "uniqueCode, merchantUniqueCode). "
                        + "Doğrulama bitti, para çekilmedi. Sunucu bu değerlerle commit eder.")
                    bullet(".completed (completed, success = true): result. Para hareketi olmayan işlem bitti.")
                    bullet(".failed (failed, success = false): code, message, origin, retryable.")
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Bir adım tek bir sonraki adıma götürür: aynı adımda yalnızca ilk submit / resend çalışır, sonraki "
                        + "çağrılar aynı adımı döner.")
                    Text("Yeniden gönderme hakkı doğrulama başına 3. lastError: INVALID_CODE, CODE_LOCKED, TOO_SOON, LIMIT_REACHED.")
                    Text("retryable yalnızca INTENT_PAID, PAYMENT_IN_PROGRESS, INTENT_USER_MISMATCH, INTEGRATION_ERROR ve "
                        + "SESSION_EXPIRED'da false. Ödemeyi yeniden denemek her zaman yeni intent ile yapılır.")
                    Text("success = true paranın çekildiği anlamına gelmez.")
                    Text("iOS: Masterpass iOS SDK güvenlik kodu (.cvv) doğrulamasını desteklemez; adım .failed "
                        + "(UNSUPPORTED_VERIFICATION) olur.")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                DetailDisclosure(title: "Hesap adımlarını yürüten döngü") { Mono(text: CodeSamples.stepLoop) }
            }

            FormSection(
                title: "Hata kodları",
                footer: "failed adımının ve PaywallSdkError'ın code değeri; anlamı ve ekranın yapacağı."
            ) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Ara (kod veya açıklama)", text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                .inputBackground()
                ForEach(GuideData.errorGroups, id: \.title) { group in
                    let codes = filtered(group.codes)
                    if !codes.isEmpty {
                        ErrorGroupView(title: group.title, codes: codes, forceOpen: !query.isBlankText)
                    }
                }
            }
        }
    }

    private func numbered(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(number)")
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.onPrimary)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Theme.primary))
            Text(text).font(.footnote).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("•")
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote)
    }

    private func filtered(_ codes: [ErrorInfo]) -> [ErrorInfo] {
        let text = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !text.isEmpty else { return codes }
        return codes.filter { $0.code.lowercased().contains(text) || $0.meaning.lowercased().contains(text) }
    }
}

private struct ErrorGroupView: View {
    let title: String
    let codes: [ErrorInfo]
    let forceOpen: Bool
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation(.easeInOut(duration: 0.2)) { open.toggle() } } label: {
                HStack {
                    Text(title).foregroundStyle(.primary)
                    Spacer()
                    Text("\(codes.count)").foregroundStyle(.secondary)
                    Chevron(open: open || forceOpen)
                }
                .font(.footnote)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open || forceOpen {
                ForEach(codes, id: \.self) { info in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(info.code).font(.system(.caption, design: .monospaced).weight(.bold))
                        Text(info.meaning).font(.caption).foregroundStyle(.secondary)
                        if let action = info.action {
                            Text("→ \(action)").font(.caption)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}
