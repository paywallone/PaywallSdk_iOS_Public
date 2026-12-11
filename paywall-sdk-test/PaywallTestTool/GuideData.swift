import PaywallSDK

// The README's error tables ("Hatalar"), shown in the "Rehber" tab and used by "Ne yapılmalı?".

/// One `code` of a failed step or a `PaywallSdkError`: what it means and what the screen does.
struct ErrorInfo: Hashable {
    let code: String
    let meaning: String
    let action: String?
}

struct ErrorGroup {
    let origin: ErrorOrigin
    let title: String
    let codes: [ErrorInfo]
}

enum GuideData {
    static let errorGroups: [ErrorGroup] = [
        ErrorGroup(
            origin: .sdk,
            title: "SDK kodları (origin = SDK)",
            codes: [
                ErrorInfo(code: "INVALID_OPTIONS", meaning: "create parametreleri geçersiz (örneğin boş token)", action: "Temp token'ı ve ortamı kontrol edin"),
                ErrorInfo(
                    code: "INVALID_PARAMETER",
                    meaning: "Fonksiyon parametresi eksik ya da geçersiz (örneğin boş intentId, geçersiz dönüş adresi, boş ürün listesi, 0 ya da daha küçük ürün tutarı), "
                        + "ya da Masterpass koşul kutusu işaretli değil",
                    action: "Parametreyi düzeltin; kart kaydında koşul kutusunu işaretletin"
                ),
                ErrorInfo(code: "INVALID_CARD_NUMBER", meaning: "Kart numarası geçersiz; Masterpass'e gidilmedi", action: "Kart bilgisini yeniden girdirin"),
                ErrorInfo(code: "INVALID_EXPIRY_DATE", meaning: "Son kullanma tarihi geçersiz; Masterpass'e gidilmedi", action: "Kart bilgisini yeniden girdirin"),
                ErrorInfo(code: "INVALID_CVV", meaning: "CVV geçersiz; Masterpass'e gidilmedi", action: "Kart bilgisini yeniden girdirin"),
                ErrorInfo(code: "INVALID_CARD_HOLDER_NAME", meaning: "Kart üzerindeki isim geçersiz; Masterpass'e gidilmedi", action: "Kart bilgisini yeniden girdirin"),
                ErrorInfo(code: "INVALID_CARD_ALIAS", meaning: "Kart adı boş ya da kart numarası içeriyor", action: "Başka bir kart adı isteyin"),
                ErrorInfo(code: "CARD_NOT_FOUND", meaning: "Kayıtlı kartla ödemede hesapta o adla kart yok", action: "Kart listesini getAccount() ile yenileyin"),
                ErrorInfo(code: "NETWORK_ERROR", meaning: "Paywall ya da Masterpass'e ulaşılamadı", action: "Bağlantıyı kontrol edip yeni intent ile yeniden deneyin; para çekilmedi"),
                ErrorInfo(code: "TIMEOUT", meaning: "Paywall ya da Masterpass zamanında cevap vermedi", action: "Yeni intent ile yeniden deneyin; para çekilmedi"),
                ErrorInfo(code: "INVALID_RESPONSE", meaning: "Sunucudan beklenmeyen cevap geldi", action: "Yeniden deneyin; sürerse Paywall'a bildirin"),
                ErrorInfo(code: "SESSION_EXPIRED", meaning: "Temp token ya da Masterpass oturumunun süresi doldu", action: "Yeni temp token alıp PaywallSdk.create ile yeniden başlatın"),
                ErrorInfo(code: "MASTERPASS_SESSION_MISSING", meaning: "Temp token Masterpass oturumu taşımıyor", action: "Sunucu temp token'ı IncludeMasterpassSession: true ile almalı"),
                ErrorInfo(code: "MARK_FAILED", meaning: "Doğrulama bitti ama bildirim Paywall'a ulaştırılamadı", action: "Yeni intent ile pay'i tekrarlayın"),
                ErrorInfo(code: "INVALID_3D_URL", meaning: "Masterpass'in döndüğü 3D adresi güvenli (https) değil", action: "Yeniden deneyin; sürerse Paywall'a bildirin"),
                ErrorInfo(
                    code: "UNSUPPORTED_VERIFICATION",
                    meaning: "Hesap işleminde (kart ekleme, hesap bağlama) Masterpass 3D istedi; ya da güvenlik kodu (CVV) doğrulaması "
                        + "istedi (iOS'ta desteklenmez)",
                    action: "Başka bir kart ya da ödeme yöntemi önerin"
                ),
                ErrorInfo(code: "CODE_LOCKED", meaning: "Kod kapandı ve yeniden gönderme hakkı kalmadı", action: "Ödemeyi baştan başlatın"),
                ErrorInfo(
                    code: "UNEXPECTED_ERROR",
                    meaning: "Beklenmeyen bir hata, örneğin Masterpass'in desteklemediği jailbreak'li bir cihaz. Asıl hata cause alanında",
                    action: "cause alanına bakın"
                ),
            ]
        ),
        ErrorGroup(
            origin: .paywall,
            title: "Paywall kodları (origin = PAYWALL)",
            codes: [
                ErrorInfo(code: "INTENT_NOT_FOUND", meaning: "(100) Intent bulunamadı", action: "Yeni intent ile yeniden deneyin"),
                ErrorInfo(code: "INTENT_EXPIRED", meaning: "(101) Intent'in 15 dakikası doldu", action: "Yeni intent ile yeniden deneyin"),
                ErrorInfo(code: "INTENT_CLOSED", meaning: "(102) Aynı sipariş koduyla yeni intent açıldığı için bu intent iptal edildi", action: "Güncel intent'i kullanın"),
                ErrorInfo(
                    code: "INTENT_PAID",
                    meaning: "(103; ödeme başlatmada 4) Sipariş ödenmiş ya da aynı gün o kodla ödeme yapılmış",
                    action: "Ödemeyi yeniden başlatmayın; siparişin durumunu sunucudan okuyun"
                ),
                ErrorInfo(code: "INTENT_ALREADY_USED", meaning: "(105) Bu intent ile ödeme zaten başlatılmış (örneğin başka bir cihazda)", action: "Yeni intent ile yeniden deneyin"),
                ErrorInfo(code: "INTENT_USER_MISMATCH", meaning: "(108) Intent başka bir telefonla açılmış", action: "Intent'i temp token'daki telefonla açın"),
                ErrorInfo(code: "PAYMENT_IN_PROGRESS", meaning: "(98, 99) Bu sipariş için devam eden bir ödeme var", action: "Siparişin durumunu sunucudan okuyun"),
                ErrorInfo(code: "INTEGRATION_ERROR", meaning: "(66) Masterpass ödeme geçidi tanımlı değil", action: "Geçit tanımını tamamlayın"),
                ErrorInfo(code: "SESSION_EXPIRED", meaning: "Temp token'ın süresi doldu", action: "Yeni temp token ile SDK'yı yeniden başlatın"),
                ErrorInfo(
                    code: "PAYWALL_ERROR",
                    meaning: "Paywall'ın diğer bütün hataları. Paywall'ın asıl kodu cause alanında",
                    action: "Mesajı gösterin; retryable ise yeniden deneyin"
                ),
            ]
        ),
        ErrorGroup(
            origin: .masterpass,
            title: "Masterpass kodları (origin = MASTERPASS)",
            codes: [
                ErrorInfo(
                    code: "SESSION_EXPIRED",
                    meaning: "Masterpass oturumunun süresi doldu ya da oturum token'ının istek hakkı bitti",
                    action: "Yeni temp token ile SDK'yı yeniden başlatın"
                ),
                ErrorInfo(
                    code: "AUTHENTICATION_FAILED",
                    meaning: "Ödeme denemesinin Masterpass token'ı kullanıldı (token başına en çok üç istek)",
                    action: "Yeni intent ile pay'i tekrarlayın; yeni deneme yeni token alır"
                ),
                ErrorInfo(
                    code: "PAYMENT_MISMATCH",
                    meaning: "İstekteki tutar, taksit, işlem türü, sipariş numarası ya da para birimi intent'tekiyle tutmuyor",
                    action: "Ödemeyi baştan başlatın"
                ),
                ErrorInfo(code: "INTEGRATION_ERROR", meaning: "Üye işyeri ya da Paywall tanımında sorun var", action: "Genel bir mesaj gösterin, Paywall'a bildirin"),
                ErrorInfo(code: "ACCOUNT_NOT_FOUND", meaning: "Masterpass hesabı yok", action: "Hesap açma akışını sunun"),
                ErrorInfo(code: "ACCOUNT_NOT_LINKED", meaning: "Hesap üye işyerine bağlı değil", action: "link() çağırın"),
                ErrorInfo(code: "ACCOUNT_UNAVAILABLE", meaning: "Hesap bloke, silinmiş ya da güvenlik nedeniyle kapalı", action: "Masterpass dışı bir ödeme yöntemi önerin"),
                ErrorInfo(code: "ACCOUNT_IN_USE", meaning: "Kullanıcı kimliği başka bir hesaba bağlı", action: "Mesaj gösterin"),
                ErrorInfo(
                    code: "ACCOUNT_LINKED_TO_OTHER_USER",
                    meaning: "Telefonun Masterpass hesabı sitede başka bir üyeliğe bağlı",
                    action: "Mesaj gösterin"
                ),
                ErrorInfo(code: "PHONE_NUMBER_CHANGED", meaning: "Hesaptaki telefon numarası güncel değil", action: "Mesaj gösterin"),
                ErrorInfo(code: "CARD_NOT_FOUND", meaning: "Kart bulunamadı", action: "Kart listesini getAccount() ile yenileyin"),
                ErrorInfo(code: "CARD_ALREADY_EXISTS", meaning: "Kart hesapta zaten kayıtlı", action: "Mesaj gösterin"),
                ErrorInfo(code: "CARD_ALIAS_IN_USE", meaning: "Kart adı başka bir kartta kullanılıyor (SDK da kontrol eder)", action: "Başka bir kart adı isteyin"),
                ErrorInfo(code: "INVALID_CARD_ALIAS", meaning: "Kart adı kart numarası içeriyor", action: "Başka bir kart adı isteyin"),
                ErrorInfo(
                    code: "MAX_NUMBER_OF_CARDS_REACHED",
                    meaning: "Hesap en fazla kart sayısında",
                    action: "Bir kartı sildirin ya da kaydetmeden ödemeyi önerin"
                ),
                ErrorInfo(code: "INVALID_CARD_NUMBER", meaning: "Kart numarası geçersiz", action: "Kart bilgisini yeniden girdirin"),
                ErrorInfo(code: "INVALID_CVV", meaning: "CVV geçersiz", action: "Kart bilgisini yeniden girdirin"),
                ErrorInfo(code: "CARD_NOT_SUPPORTED", meaning: "Kart, kart türü ya da banka bu işlemi desteklemiyor", action: "Başka bir kart isteyin"),
                ErrorInfo(code: "VERIFICATION_FAILED", meaning: "Doğrulama (kod, 3D, RTA) başarısız", action: "Ödemeyi yeniden deneyin"),
                ErrorInfo(code: "CODE_LOCKED", meaning: "Kod kapandı ve yeniden gönderme hakkı kalmadı", action: "Ödemeyi baştan başlatın"),
                ErrorInfo(code: "TOO_MANY_CODE_REQUESTS", meaning: "Kısa sürede çok fazla kod istendi", action: "Ödeyiciye biraz beklemesini söyleyin"),
                ErrorInfo(code: "BANK_UNAVAILABLE", meaning: "Bankaya ya da sanal POS'a ulaşılamadı", action: "Yeniden deneyin"),
                ErrorInfo(
                    code: "MASTERPASS_ERROR",
                    meaning: "Listede olmayan bir ret; banka retleri (örneğin yetersiz bakiye) dahil. message Masterpass'in açıklamasıdır",
                    action: "Mesajı gösterin"
                ),
            ]
        ),
    ]

    /// The entry for `code`, preferring the group of `origin` (`SESSION_EXPIRED` is in all three).
    static func error(_ code: String, _ origin: ErrorOrigin) -> ErrorInfo? {
        if let info = errorGroups.first(where: { $0.origin == origin })?.codes.first(where: { $0.code == code }) {
            return info
        }
        for group in errorGroups {
            if let info = group.codes.first(where: { $0.code == code }) { return info }
        }
        return nil
    }
}
