# Değişiklik Kaydı

Bu dosya Paywall iOS SDK'nın her sürümünde neyin değiştiğini listeler. Sürüm numaraları [Semantic Versioning](https://semver.org/lang/tr/) kurallarına uyar:

- **Major** (2.0.0 → 3.0.0): Entegrasyonunuzu kıran değişiklik. Kodunuzu güncellemeniz gerekir.
- **Minor** (2.0.0 → 2.1.0): Geriye uyumlu yeni özellik. Kodunuz olduğu gibi çalışır.
- **Patch** (2.0.0 → 2.0.1): Hata düzeltmesi.

Alpha, beta ve rc sürümler deneme içindir. Bunlarda kırıcı değişiklik olabilir ve bu değişiklikler kararlı sürümün kaydında toplanır.

## [2.0.0] - 2026-12-11

Talimatlı ödeme (recurring) şimdilik desteklenmez.

### Kıran değişiklikler

- **Tutar uygulamadan gelmiyor.** Tutar, taksit ve sipariş kodu artık SDK'ya verilmiyor. Sunucunuz ödeme anında Paywall'da bir intent açar; SDK'ya intent ID'sini, dönüş adreslerini ve ürün listesini verirsiniz.
- **Para sunucunuzdan çekiliyor.** `pay` doğrulama bitince `.readyToCommit` adımıyla biter. Adımın `commit` alanı (`CommitParams`: `sessionId`, `masterpassPaymentId`, `paymentId`, `uniqueCode`, `merchantUniqueCode`) sunucunuza gönderilir; sunucunuz ödemeyi `masterpass/payment/commit` çağrısıyla `sessionId` ve `masterpassPaymentId` ile tamamlar. `paymentId` Paywall'daki ödemenin numarası, `uniqueCode` ödemenin benzersiz kodu, `merchantUniqueCode` intent'teki sipariş kodudur; ödemeyi Paywall tarafında bulmak için saklanır. AutoCommit kaldırıldı.
- **Bir intent ile bir ödeme denemesi.** Her yeniden deneme yeni bir intent ile yapılır; aynı intent ile ikinci `pay` `INTENT_ALREADY_USED` döner.
- **Başlatma tek çağrı:** `PaywallSdk.initPaywallSdk(...)` ve `providers.masterpass.initialize()` yerine `PaywallSdk.create(environment:token:language:)`.
- **Fonksiyonlar `sdk.masterpass` altında toplandı:**

  | 1.x | 2.0 |
  |---|---|
  | `providers.masterpass.getCardList(_:)` | `getAccount()` |
  | `payment.initPayment`, `payment.initWithRegisteredCard`, `payment.registerAndPurchase` | `pay(PayParams(intentId:source:successUrl:failUrl:products:))` |
  | `payment.registerAndPurchase` | `pay` içinde `.new(card:save: CardSave(alias:termsConsent:))` |
  | `providers.masterpass.verifyOtp(_:)` | `otp.submit(code)` |
  | `providers.masterpass.resendOtp()` | `otp.resend()` |
  | `providers.masterpass.linkMerchant(_:)` | `link()` |
  | `providers.masterpass.addCard(_:)` | `addCard(AddCardParams(card:alias:termsConsent:))` |
  | `providers.masterpass.deleteCard(_:)` | `removeCard(RemoveCardParams(alias:))` |

- **Hesap bilgisi parametreleri kalktı.** `accountKey`, `userId` ve `requestReferenceNumber` artık verilmez; temp token'daki oturumdan okunur.
- **Hata modeli değişti.** `SdkResponse` (`status`, `errorCode`, `providerMeta`) yerine adım fonksiyonları `.failed` adımı döner (`code`, `message`, `origin`, `retryable`) ve hiç hata fırlatmaz. Veri dönen fonksiyonlar (`create`, `getAccount`) `PaywallSdkError` fırlatır.
- **Kaldırılan tipler:** `SdkResponse`, `ProviderMeta`, `SdkStatus`, `SdkSource`, `SdkActionType`, `SdkErrorCodes`, `PaywallLogLevel`, `InitPaywallSdkResult`, `PaywallJSON` ve 1.x'in parametre ve sonuç tipleri.

### Eklendi

- **Adım modeli:** Her işlem sıradaki adımı döner: `.otpRequired`, `.redirect3d`, `.readyToCommit`, `.completed`, `.failed`. Adımlar `enum` olduğu için `switch` bütün durumları karşılar; `step.status.wireValue` web SDK'daki `status` metnini verir.
- **`success` alanı:** Her adımda bulunur; yalnızca `.failed`'da `false`'tur. Kod istenmesi ve 3D yönlendirmesi hata sayılmaz. `true` paranın çekildiği anlamına gelmez; para sunucunun commit çağrısıyla çekilir.
- **Sipariş bilgileri:** `PayParams` dönüş adreslerini (`successUrl`, `failUrl`), ürünleri (`Product`) ve isteğe bağlı müşteri (`Customer`) bilgisini taşır. Ürün tutarı 0'dan büyük olmalıdır. SDK bunları doğrular; geçersizse ağ çağrısı yapmadan `INVALID_PARAMETER` döner.
- **Commit değerleri:** `ReadyToCommitStep.commit` ve `Redirect3dStep.commit` (`CommitParams`). 3D'de uygulama bu değerleri bankaya gitmeden önce sunucuya kaydeder.
- **Kod adımı:** `OtpRequiredStep` kodun türünü (`kind`), yeniden gönderme hakkını (`canResend`, `remainingResends`) ve son hatayı (`lastError`: `.invalidCode`, `.codeLocked`, `.tooSoon`, `.limitReached`) taşır. Bir adımın `submit` ya da `resend` fonksiyonu art arda ya da aynı anda çağrılırsa (çift dokunma) istek tek bir kez gider ve aynı sonraki adım döner. RTA kodu desteklenir.
- **RTA alanı:** `PaywallRtaField` (UIKit) ve `PaywallSecureTextState(kind: .rta)` (SwiftUI).
- **3D:** `Redirect3dStep.url` ve isteğe bağlı `redirect(from:)`; adresi uygulama içinde Safari ekranında (`SFSafariViewController`) açar.
- **Hesap ve kart işlemleri:** `getAccount`, `link`, `addCard`, `removeCard`.
- **Kayıtlı kartla ödeme:** SDK kartın BIN'ini ve maskeli numarasını `getAccount`'un okuduğu listeden alır; liste okunmadıysa bir kez kendisi okur. Hesapta o adla kart yoksa `CARD_NOT_FOUND` döner. Masterpass'in son iki haneyle maskelediği 15 haneli kartlar (Amex) da desteklenir.
- **Kart BIN'i:** Paywall'a BIN olarak kartın uzunluğundan bağımsız olarak ilk 8 hanesi gider (önceden 16 haneden kısa kartlarda 6 hane gidiyordu). Kayıtlı kartta Masterpass 8 haneden azını verirse verdiği kadarı gider.
- **Kart adı kontrolü:** `addCard` ve kartı kaydederek ödeme, hesapta aynı adla (büyük/küçük harf farkı gözetmeden) bir kart varsa Masterpass'e gitmeden `CARD_ALIAS_IN_USE` döner. Masterpass böyle bir kartı sessizce başka bir adla kaydettiği için, o adla yapılan ödeme diğer karttan çekilebiliyordu.
- **Kartı kaydederek ödeme:** `.new(card:save: CardSave(alias:termsConsent:))`; Masterpass kartı ödeme tamamlanınca kaydeder.
- **Ön provizyonlu ödeme:** Intent `HalfPayment: true` ile açılır; tutar commit'ten sonra blokede kalır.
- **Dil seçimi:** `create(environment:token:language: .en)` ile SDK mesajları ve Masterpass açıklamaları İngilizce olur.
- **`retryable` alanı:** Ödemenin yeni bir intent ile yeniden denenip denenemeyeceğini söyler. Yalnızca `INTENT_PAID`, `PAYMENT_IN_PROGRESS`, `INTENT_USER_MISMATCH`, `INTEGRATION_ERROR` ve `SESSION_EXPIRED` kodlarında `false`'tur.
- **`cause` alanı:** Beklenmeyen bir hatada asıl hata, Masterpass ve Paywall hatalarında asıl cevap (`ErrorCause`: `code`, `message`, `httpStatus`) `FailedStep.cause` ve `PaywallSdkError.cause` ile okunabilir. Ödeyiciye gösterilen mesajda, `description`, `print` ve `dump` çıktısında ve hata ayıklayıcıda yer almaz.
- **Masterpass hata kataloğu:** Masterpass'in yaklaşık 100 hata kodu, ekranın dallanacağı 22 koda indirgendi (`CARD_NOT_SUPPORTED`, `ACCOUNT_NOT_LINKED`, `PAYMENT_MISMATCH`, `AUTHENTICATION_FAILED`, `BANK_UNAVAILABLE` gibi); her birinin Türkçe ve İngilizce mesajı var. Listede olmayan retler, banka retleri dahil, `MASTERPASS_ERROR` ile ve Masterpass'in açıklamasıyla döner. Paywall'a giden bildirimde Masterpass'in asıl kodu gönderilir.
- **Paywall kodları:** Paywall'ın sayısal hata kodları `INTENT_NOT_FOUND` (100), `INTENT_EXPIRED` (101), `INTENT_CLOSED` (102), `INTENT_PAID` (103; ödeme başlatmada 4), `INTENT_ALREADY_USED` (105), `INTENT_USER_MISMATCH` (108), `PAYMENT_IN_PROGRESS` (98, 99) ve `INTEGRATION_ERROR` (66) olarak döner; diğerleri `PAYWALL_ERROR`. `message` her zaman SDK'nın Türkçe ya da İngilizce mesajıdır; Paywall'ın kodu ve geliştiriciye yönelik mesajı `cause` alanında durur.
- **Yeni hata kodları:** `MARK_FAILED`, `INVALID_3D_URL`, `UNSUPPORTED_VERIFICATION`, `CODE_LOCKED`, `MASTERPASS_SESSION_MISSING`, `AUTHENTICATION_FAILED`, `CARD_NOT_FOUND`, `ACCOUNT_LINKED_TO_OTHER_USER`. Tam liste README'nin Hatalar bölümünde.
- **Paywall'a ödeme bildirimi:** SDK her Masterpass cevabından sonra Paywall'a durum bildirir (Masterpass'in referans numarası, işlem token'ı, 3D adresi, hata kodu, kartın maskeli numarası ve cevabın kendisi). Bildirimler sırayla gider. Doğrulama bitince gönderilen bildirim Paywall onaylayana kadar beklenir ve ağ hatasında ya da 5xx'te en çok 3 kez denenir; denemenin ilk kodu istendiğinde gönderilen "başladı" bildirimi ve başarısızlık bildirimi beklenmez. 3D'de bildirim en çok 2 saniye beklenir, tekrar denenmez ve ulaşmasa da 3D adresi verilir. Masterpass'e ulaşılamadığında ya da zamanında cevap vermediğinde de başarısızlık `NETWORK_ERROR` ile bildirilir.
- **Zaten bağlı hesap:** Masterpass hesabın zaten bağlı olduğunu söylerse `link()` hesabı bir kez okur. Hesap bu ödeyiciye bağlıysa `.completed` döner. Telefonun hesabı sitede başka bir üyeliğe bağlıysa `ACCOUNT_LINKED_TO_OTHER_USER`, ödeyicinin kullanıcı kimliği başka bir hesaba bağlıysa `ACCOUNT_IN_USE` ile `.failed` döner.

### iOS'a özgü

- Kart numarası, CVV ve kodlar Masterpass güvenli alanlarından okunur; `NewCard` ve `submit` alanların `input` nesnelerini alır.
- Masterpass iOS SDK kart eklerken ve kartı kaydederek öderken koşul onayı istediği için `AddCardParams` ve `CardSave` bir `termsConsent` alır.
- Masterpass iOS SDK güvenlik kodu (CVV) doğrulamasını desteklemez; Masterpass bunu isterse adım `UNSUPPORTED_VERIFICATION` ile biter.
- Masterpass iOS SDK beklenen kodun doğrulamasını kendi içinde tek bir yerde tutar. Bir kod adımı açıkken başka bir Masterpass işlemi başlatılırsa önceki adımın kodu artık gönderilemez. SDK, Masterpass çağrılarını sırayla yapar.
- Güvenli alan kart numarasının son dört hanesini vermediği için yeni kartla ödeme başlatılırken Paywall'a giden maskeli numara yalnızca ilk altı haneyi taşır (`555555**********`). Masterpass'in cevabı kartın maskeli numarasını getirdiğinde SDK bunu ödeme bildiriminde (`CardMasked`) gönderir; Paywall ödemedeki kart numarasını son dört haneyle günceller.
- Jailbreak'li cihazda Masterpass başlamaz; işlemler `UNEXPECTED_ERROR` ile biter.
- Public tipler `Sendable`'dır; fonksiyonlar `async`'tir.

### Güvenlik

- Kart bilgisi yalnızca Masterpass'e gider; uygulamanıza, sunucunuza ve Paywall'a uğramaz. Paywall'a yalnızca BIN, maskeli numara ve kart üzerindeki isim gider.
- Masterpass'in döndüğü doğrulama adresi yalnızca bir yol (path) olabilir. Kod ve token başka bir sunucuya gönderilemez.
- 3D adresi yalnızca `https` ise verilir.
- Paywall ve Masterpass çağrılarında zaman aşımı var. Ulaşılamayan bir sunucu ödeyiciyi bekletmez.

### Kaldırıldı

- AutoCommit.
- Uygulamadan tutar, taksit, sipariş kodu, telefon numarası, kullanıcı kimliği ve kartın BIN / maskeli numarasını alan parametreler.
- `PaywallLogLevel`, `providerMeta` ve `PaywallSdk.providers` / `PaywallSdk.payment`.
