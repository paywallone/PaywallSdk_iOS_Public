# Paywall iOS SDK

Paywall iOS SDK'nın üye işyerlerine dağıtılan paketi, dokümanı ve test uygulaması. SDK, iOS uygulamanıza Masterpass ile ödeme, kart yönetimi ve ön provizyon eklemek için kullanılır.

**Sürüm:** `2.0.0` · Sürümler arasındaki değişiklikler: [CHANGELOG.md](CHANGELOG.md)

| Klasör | İçerik |
|---|---|
| [`public-sdk/`](public-sdk/) | SDK'nın dağıtım paketi: yerel Swift paketi (`Package.swift`, `PaywallSDK.xcframework`, `Masterpass.xcframework`). Bu klasörü projenize kopyalayıp Xcode'a eklersiniz; ayrıntılar aşağıdaki [Kurulum](#kurulum) bölümünde |
| [`paywall-sdk-test/`](paywall-sdk-test/) | SDK'nın bütün fonksiyonlarını simülatörde ya da cihazda deneyen test uygulaması. Her çağrıda merchant kodunu, giden istekleri ve SDK'nın döndüğü sonucu gösterir. Kurulum ve kullanım: [`paywall-sdk-test/README.md`](paywall-sdk-test/README.md) |

## Hızlı başlangıç

```swift
// Xcode: File > Add Package Dependencies… > Add Local… > public-sdk
import PaywallSDK

let sdk = try await PaywallSdk.create(environment: .prod, token: tempToken)
let account = try await sdk.masterpass.getAccount()
```

Test uygulamasını çalıştırmak için:

```bash
cd paywall-sdk-test
./run.sh
```

Bu sayfanın geri kalanı SDK'nın tam dokümanıdır.

---

# Paywall iOS SDK 2.0 — Masterpass

iOS uygulamanıza Masterpass ile ödeme, kart yönetimi ve ön provizyon eklemek için kullanılan SDK. Talimatlı ödeme (recurring) şimdilik desteklenmez.

2.0'da tutar, taksit ve sipariş kodu uygulamadan gelmez. Sunucunuz ödeme anında Paywall'da bir **intent** açar. Uygulamadaki SDK yalnızca kartı seçtirir ve doğrulamayı (SMS kodu, 3D) yaptırır. Doğrulama bitince SDK size commit için gereken değerleri verir; parayı sunucunuz bu değerlerle verdiği **commit** emriyle çeker. Uygulamayı kurcalayan biri tutarı değiştiremez; siparişiniz yalnızca sunucunuzun aldığı commit cevabıyla onaylanır.

Davranış, adımlar, hata kodları ve mesajlar Paywall JavaScript ve Android SDK 2.0 ile aynıdır. iOS'a özgü farklar ilgili bölümlerde belirtilmiştir.

> Paywall servislerinin alan ayrıntıları [developer.paywall.one](https://developer.paywall.one) servis sayfalarındadır. Sürümler arasındaki değişiklikler [CHANGELOG.md](CHANGELOG.md) dosyasındadır.

## İçindekiler

- [Nasıl çalışır](#nasıl-çalışır)
- [Ön koşullar](#ön-koşullar)
- [Kurulum](#kurulum)
- [Güvenli giriş alanları](#güvenli-giriş-alanları)
- [Adım 1: Temp token alın (sunucu)](#adım-1-temp-token-alın-sunucu)
- [Adım 2: SDK'yı başlatın ve hesap durumunu okuyun](#adım-2-sdkyı-başlatın-ve-hesap-durumunu-okuyun)
- [Adım 3: Intent açın (sunucu)](#adım-3-intent-açın-sunucu)
- [Adım 4: Ödemeyi başlatın ve adımları yönetin](#adım-4-ödemeyi-başlatın-ve-adımları-yönetin)
- [Adım 5: Commit edin (sunucu)](#adım-5-commit-edin-sunucu)
- [3D'li ödeme](#3dli-ödeme)
- [Hesap ve kart işlemleri](#hesap-ve-kart-işlemleri)
- [Yeni kartı kaydederek ödeme](#yeni-kartı-kaydederek-ödeme)
- [Ön provizyonlu ödeme](#ön-provizyonlu-ödeme)
- [API referansı](#api-referansı)
- [Hatalar](#hatalar)
- [Hata ve kenar durumları](#hata-ve-kenar-durumları)
- [Güvenlik](#güvenlik)
- [1.x sürümünden geçiş](#1x-sürümünden-geçiş)
- [Yayın öncesi kontrol listesi](#yayın-öncesi-kontrol-listesi)

## Nasıl çalışır

| # | Nerede | Ne olur |
|---|---|---|
| 1 | Sunucu | Ödeme ekranı açılırken Paywall'dan temp token alırsınız |
| 2 | Uygulama | SDK temp token ile başlar, ödeyicinin Masterpass hesabını ve kartlarını okur |
| 3 | Sunucu | Ödeyici "Öde"ye basınca tutarı kendi kaydınızdan okuyup intent açarsınız |
| 4 | Uygulama | `pay` ödemeyi başlatır; SDK gerekirse kod ister ya da 3D adresini verir. Doğrulama bitince adım `.readyToCommit` olur |
| 5 | Sunucu | SDK'nın verdiği `sessionId` ve `masterpassPaymentId` ile commit edersiniz. Para bu çağrıyla çekilir; ödemeyi siparişe karşı doğrulayıp onaylarsınız |

Yazmanız gereken parçalar:

| Parça | Nerede | Ne yapar |
|---|---|---|
| Ödeme ekranı | Uygulama | SDK'yı başlatır, kartları gösterir, `pay` çağırır, dönen adıma göre ekranı yönetir |
| Temp token | Sunucu | Ödeme ekranı açılırken `temptoken/sdk` çağırır, token'ı uygulamaya verir |
| Intent uç noktası | Sunucu | "Öde"ye basılınca tutarı kendi kaydından okur, intent açar |
| Onay uç noktası | Sunucu | Commit eder, siparişi onaylar |
| 3D dönüş adresi | Sunucu | Onay uç noktasıyla aynı fonksiyonu çağırır, ödeyiciyi uygulamaya geri gönderir |

Masterpass'e ve Paywall'un SDK servislerine giden çağrıları SDK yapar. Kart bilgisi yalnızca Masterpass'e gider; uygulamanıza, sunucunuza ve Paywall'a uğramaz.

## Ön koşullar

- **Masterpass ödeme geçidi:** Üye işyerinizde tanımlı olmalıdır. APM tarafında Masterpass bağlantısı olması yetmez.
- **Anahtarlar:** Temp token Public anahtarla; intent ve commit Private anahtarla çağrılır. Private anahtarı uygulamaya koymayın. Başlıklar için [yetkilendirme dokümanına](https://developer.paywall.one/client-side-servisler/2.-yetkilendirme-sdk) bakın.
- **Ödeyici bilgisi:** Ödeyicinin sizdeki tekil kimliği (`UserId`) ve doğrulanmış telefon numarası (`UserPhone`).
- **Dönüş adresi:** 3D doğrulamasından sonra ödeyicinin döneceği bir sayfa ve ödeyiciyi oradan uygulamanıza geri getirecek bir bağlantı ([3D'li ödeme](#3dli-ödeme)).

## Kurulum

### SDK'yı projenize ekleme

SDK, `public-sdk` klasörü olarak dağıtılır. Klasörü projenizin içine koyarsınız; internetten bir şey çekilmez. Klasör bir Swift paketidir; derlenmiş SDK'yı ve Masterpass iOS SDK'yı içerir.

1. `public-sdk` klasörünü projenizin kök klasörüne, `.xcodeproj` dosyasının yanına kopyalayın:

   ```
   MerchantApp/
   ├── MerchantApp/
   ├── MerchantApp.xcodeproj
   └── public-sdk/
       ├── Package.swift
       ├── PaywallSDK.xcframework
       └── Masterpass.xcframework
   ```

2. Xcode'da **File > Add Package Dependencies…** penceresini açın, sol alttaki **Add Local…** butonuyla `public-sdk` klasörünü seçin ve **Add Package** deyin.

3. Açılan listede `PaywallSDK` ürününü uygulama hedefinize (target) bağlayın.

Projeniz `Package.swift` ile yönetiliyorsa aynı şey şöyledir:

```swift
dependencies: [
    .package(path: "public-sdk"),
],
targets: [
    .target(name: "MyApp", dependencies: [.product(name: "PaywallSDK", package: "public-sdk")]),
]
```

- **Klasörün tamamını kopyalayın.** `xcframework` dosyalarını tek tek projeye sürüklemeyin. `Package.swift`, iki framework'ü birlikte ve doğru ayarlarla bağlar.
- **Masterpass'i ayrıca eklemeyin.** SDK'nın içinde gelir. İkinci kez eklenirse derleme hata verir.
- **Yeni sürüm geldiğinde** `public-sdk` klasörünü yenisiyle değiştirin. Xcode paketi kendiliğinden yeniden okur; okumazsa **File > Packages > Reset Package Caches** yapın.

### Gereksinimler

| | |
|---|---|
| iOS | 13.0+ |
| Xcode | 26.2+ |
| Swift | 5.10+ (fonksiyonlar `async`; `await` ile çağrılır) |
| SwiftUI | İsteğe bağlı; yalnızca SwiftUI bileşenleri kullanılacaksa |

`Info.plist`'e bir şey eklemeniz gerekmez. SDK'nın gizlilik bildirimi (`PrivacyInfo.xcprivacy`) framework'lerin içinde gelir.

### Çağırma şekli

Bütün fonksiyonlar `async`'tir ve ana thread'den güvenle çağrılabilir:

```swift
import PaywallSDK

Task {
    let sdk = try await PaywallSdk.create(environment: .prod, token: tempToken)
}
```

### Ortamlar

| `PaywallEnvironment` | Paywall API | Masterpass |
|---|---|---|
| `.prod` | `https://payment-api.paywall.com.tr` | Canlı |
| `.test` | `https://test-payment-api.itspaywall.com` | Test |
| `.dev` | `https://dev-payment-api.itspaywall.com` | Test |

Sunucu çağrılarınızda da aynı ortamın Paywall adresini kullanın. Temp token'daki Masterpass oturumu farklı bir Masterpass ortamı belirtiyorsa SDK onu kullanır.

## Güvenli giriş alanları

Kart numarası, CVV ve doğrulama kodu yalnızca Paywall'ın güvenli alanlarıyla alınır. Değerler Masterpass'in güvenli alanında kalır: uygulamanız, SDK ve Paywall bunları **okuyamaz**; Masterpass şifreleyip gönderir. Fonksiyonlara alanın değeri değil, alanın `input` nesnesi verilir.

| Alan | UIKit | SwiftUI | Fonksiyona verilen |
|---|---|---|---|
| Kart numarası | `PaywallCardNumberField` | `PaywallCardNumberState` + `PaywallCardNumberFieldView` | `input` (`CardNumberInput`) |
| CVV | `PaywallCvvField` | `PaywallSecureTextState(kind: .cvv)` + `PaywallSecureTextFieldView` | UIKit: `input`, SwiftUI: `cvvInput` (`CvvInput`) |
| Kod (banka, Masterpass) | `PaywallOtpField` | `PaywallSecureTextState(kind: .otp)` + `PaywallSecureTextFieldView` | UIKit: `input`, SwiftUI: `otpInput` (`OtpInput`) |
| RTA kodu | `PaywallRtaField` | `PaywallSecureTextState(kind: .rta)` + `PaywallSecureTextFieldView` | UIKit: `input`, SwiftUI: `otpInput` (`OtpInput`) |
| Masterpass koşul onayı | `PaywallTermsCheckBox` | `PaywallTermsState` + `PaywallTermsCheckBoxView` | `input` (`TermsConsentInput`) |

Alanlardan okunabilenler: kart alanında `bin` (ilk 8 hane; 8 haneden azsa `nil`), metin alanlarında `digitCount` ve `isValid`, koşul kutusunda `isChecked`. Değerin kendisi okunamaz. Alanı boşaltmak için `clear()`.

### UIKit

```swift
let cardNumberField = PaywallCardNumberField()
cardNumberField.placeholder = "Kart numarası"
cardNumberField.font = .systemFont(ofSize: 17)
cardNumberField.borderStyle = .roundedRect
cardNumberField.onBinChanged = { bin in /* ilk 8 hane ya da nil: kart tipi, taksit seçenekleri için */ }
cardNumberField.onInputChanged = { /* ör. cardNumberField.digitCount ile buton aktifliği */ }

let cvvField = PaywallCvvField()
let otpField = PaywallOtpField()     // SMS'ten otomatik doldurmayı destekler
let rtaField = PaywallRtaField()
let termsCheckBox = PaywallTermsCheckBox()
termsCheckBox.titleText = "Masterpass kullanım koşullarını kabul ediyorum"
```

### SwiftUI

```swift
struct CardForm: View {
    @StateObject private var cardNumber = PaywallCardNumberState()
    @StateObject private var cvv = PaywallSecureTextState(kind: .cvv)
    @StateObject private var terms = PaywallTermsState(titleText: "Masterpass kullanım koşullarını kabul ediyorum")

    var body: some View {
        VStack {
            PaywallCardNumberFieldView(state: cardNumber, placeholder: "Kart numarası") { field in
                field.font = .systemFont(ofSize: 17)
                field.borderStyle = .roundedRect
            }
            .frame(height: 44)
            Text("BIN: \(cardNumber.bin ?? "-") · \(cardNumber.digitCount) hane")
            PaywallSecureTextFieldView(state: cvv, placeholder: "CVV").frame(height: 44)
            PaywallTermsCheckBoxView(state: terms)
        }
    }
}
// SDK'ya: cardNumber.input, cvv.cvvInput!, terms.input (kod: otp.otpInput!)
```

### Stil

- Stil özellikleri: `placeholder`, `attributedPlaceholder`, `font`, `textColor`, `textAlignment`, `borderStyle`, `fieldBackgroundColor`, `keyboardAppearance`, `returnKeyType`, `fieldInputAccessoryView`, `leftView` / `leftViewMode`, `rightView` / `rightViewMode`.
- Alanın içindeki metne erişim yoktur; kopyala / kes / yapıştır menüsü ve sürükleme kapalıdır.
- Koşul kutusu yalnızca ödeyicinin dokunuşuyla işaretlenir; programla işaretlenemez.

## Adım 1: Temp token alın (sunucu)

Ödeme ekranı açılırken sunucunuz Paywall'dan bir temp token alır. Bu, 1.x'teki servisin aynısıdır.

**İstek:** `POST /api/paywall/temptoken/sdk` — Public anahtar

```json
{
  "ClientCardSave": true,
  "ThreeDSession": false,
  "ClientSdk": true,
  "ScopeBased": false,
  "Scope": 0,
  "ExpiryMin": 1440,
  "IncludeMasterpassSession": true,
  "MasterpassSession": {
    "ReferenceCode": "b0a6c1f4-3f0e-4a3b-9f0d-0a7c2f1d5e11",
    "UserId": "uye-12345",
    "UserPhone": "905xxxxxxxxx",
    "Force3D": false,
    "PhoneVerifiedByMerchant": true
  }
}
```

**Cevap:**

```json
{
  "ErrorCode": 0,
  "Result": true,
  "Body": {
    "Token": "eyJhbGciOi...",
    "ExpiryDateTime": "2026-11-06T19:00:00"
  }
}
```

- `Body.Token`'ı uygulamaya verin. Başka bir alanı uygulamaya taşımanız gerekmez; SDK oturum bilgisini bu token ile kendisi okur.
- `UserPhone`, ödeyicinin Masterpass hesabını bulmak için kullanılır. `UserId` ve `UserPhone` SDK fonksiyonlarına parametre olarak verilmez; her zaman bu oturumdan okunur.
- `Force3D: true` gönderirseniz bu oturumdaki bütün ödemeler 3D ile doğrulanır. Ödeme bazında değiştirilemez.
- `IncludeMasterpassSession: true` zorunludur. Masterpass oturumu olmayan token ile SDK başlamaz (`MASTERPASS_SESSION_MISSING`).

## Adım 2: SDK'yı başlatın ve hesap durumunu okuyun

```swift
let sdk = try await PaywallSdk.create(environment: .prod, token: tempToken)
let account = try await sdk.masterpass.getAccount()
```

`create` temp token'ı doğrular ve SDK'yı tek çağrıda hazır hale getirir. Yeni bir temp token aldığınızda `create` ile yeni bir örnek oluşturun.

`getAccount()` cevabı (`Account`):

```swift
Account(
    state: .linked,
    cards: [
        MasterpassCard(
            alias: "Maaş kartım",
            maskedNumber: "540061******1616",
            bin: "540061",
            type: "Credit",
            isDefault: true,
            isExpired: false
        ),
    ]
)
```

| `state` | Anlamı | Ekranda ne gösterilir |
|---|---|---|
| `.noAccount` | Ödeyicinin Masterpass hesabı yok | Yeni kart formu. Ödeyici isterse kartını kaydederek öder; hesap o anda oluşur |
| `.notLinked` | Hesabı var ama bu üye işyerine bağlı değil | "Masterpass kartlarımı kullan" seçeneği. [`link()`](#hesabı-bağlama-link) çağrılır |
| `.linked` | Hesap bağlı | `account.cards` listesi. Ödeyici kart seçer, kart ekleyebilir ya da silebilir |

`cards` yalnızca `.linked` durumda doludur. `state.wireValue` web SDK'daki metni verir (`NO_ACCOUNT`, `NOT_LINKED`, `LINKED`).

## Adım 3: Intent açın (sunucu)

Ödeyici "Öde"ye basınca uygulama sunucunuza yalnızca siparişi ve seçilen taksiti söyler. Tutarı sunucunuz kendi kaydından okur ve Paywall'da intent açar.

**İstek:** `POST /api/paywall/masterpass/v2/intent` — Private anahtar

```json
{
  "HalfPayment": false,
  "PaymentDetail": {
    "Amount": 1000.0,
    "MerchantUniqueCode": "siparis-123",
    "TrackingCode": "takip-123",
    "CurrencyId": 1,
    "Installment": 1
  },
  "UserPhone": "905xxxxxxxxx"
}
```

| Alan | Zorunlu | Anlamı |
|---|---|---|
| `PaymentDetail.Amount` | Evet | Çekilecek tutar, sıfırdan büyük |
| `PaymentDetail.MerchantUniqueCode` | Evet | Sipariş kodu, en fazla 250 karakter. Sorgulama, iptal, iade ve provizyon işlemleri sonradan bu kodla yapılır |
| `PaymentDetail.TrackingCode` | Hayır | Takip kodu, en fazla 250 karakter |
| `PaymentDetail.CurrencyId`, `Installment` | Evet | Para birimi ve taksit sayısı |
| `HalfPayment` | Hayır | `true` ise ödeme ön provizyon olarak alınır; bu durumda `Installment` 1 olmalıdır. Varsayılan `false` |
| `UserPhone` | Evet | Ödeyicinin telefonu, en fazla 15 karakter. Temp token alırken verdiğiniz `MasterpassSession.UserPhone` ile aynı olmalıdır |

**Cevap:**

```json
{
  "ErrorCode": 0,
  "Result": true,
  "Body": {
    "MasterpassIntentId": "0f0e8a52-6f6f-4c0e-9b56-5d1c2a7e9d11",
    "ExpiryDateTime": "2026-11-05T19:15:00"
  }
}
```

**Hata cevabı** (örneğin sipariş kodu daha önce kullanıldıysa):

```json
{
  "ErrorCode": 4,
  "Result": false,
  "Message": "Merchant Unique Code Already Exist",
  "Body": { "MasterpassIntentId": "00000000-0000-0000-0000-000000000000", "ExpiryDateTime": "0001-01-01T00:00:00" }
}
```

Hata cevabında da `Body` doludur. Sonuca `Body`'ye bakarak değil, yalnızca `Result`'a bakarak karar verin.

Örnek sunucu kodu (Node.js; sunucunuz hangi dilde olursa olsun aynı istek atılır). Dönüş adreslerini ve ürün listesini de sunucunuz hazırlar ve uygulamaya intent ID ile birlikte verir; uygulama bunları kendisi oluşturmaz:

```js
app.post('/orders/:id/intent', async (req, res) => {
  const order = await orders.get(req.params.id);
  const installment = allowedInstallment(order, req.body.installment); // taksiti sunucuda doğrulayın
  const r = await paywall.post('/api/paywall/masterpass/v2/intent', {
    HalfPayment: false,
    PaymentDetail: {
      Amount: order.total,
      MerchantUniqueCode: order.code,
      CurrencyId: 1,
      Installment: installment,
    },
    UserPhone: order.customerPhone,
  }, PRIVATE_KEYS);
  if (!r.Result) return res.status(400).json({ message: r.Message });
  await orders.update(order.id, { intentId: r.Body.MasterpassIntentId });
  res.json({
    intentId: r.Body.MasterpassIntentId,
    successUrl: `${SITE}/orders/${order.id}/return`,
    failUrl: `${SITE}/orders/${order.id}/return`,
    products: order.items.map((item) => ({
      productId: item.sku, productName: item.name, productAmount: item.total,
    })),
  });
});
```

- **Tutar:** Uygulamadan gelen tutarı kullanmayın. Taksit uygulamadan gelir, ama sunucuda doğrulanmalıdır.
- **Intent ID'yi siparişin yanına yazın:** Hangi denemenin hangi intent ile yapıldığını izlersiniz. Commit ise intent ID ile değil, SDK'nın verdiği değerlerle yapılır ([Adım 5](#adım-5-commit-edin-sunucu)).
- **Zamanlama:** Intent'i "Öde"ye basılınca açın, ödeme ekranı açılırken değil. Intent 15 dakika geçerlidir.
- **Her deneme yeni intent:** Bir intent ile yalnızca bir kez ödeme başlatılabilir. Ödeyici yeniden denerse (başarısız deneme, süresi dolan intent, değişen sepet ya da taksit) sunucunuz yeni intent açar. Adım 4'teki örnek bunu zaten yapar: "Öde"ye her basışta önce intent açılır.
- **Sipariş kodu:** Aynı `MerchantUniqueCode` ile yeni intent açtığınızda o kodun açık intent'i iptal edilir ve yenisi açılır. Aynı gün o kodla intent'siz (1.x) bir ödeme ya da başarılı veya bloke edilmiş bir 2.0 ödemesi varsa intent açılmaz (`ErrorCode: 4`, `Merchant Unique Code Already Exist`).

## Adım 4: Ödemeyi başlatın ve adımları yönetin

```swift
func onPayTapped(source: PaymentSource) async throws {
    // Intent ID, dönüş adresleri ve ürünler sunucunuzdan gelir (Adım 3)
    let order = try await backend.openIntent(orderId: orderId, installment: installment)
    var step = await sdk.masterpass.pay(PayParams(
        intentId: order.intentId,
        source: source,
        successUrl: order.successUrl,
        failUrl: order.failUrl,
        products: order.products
    ))

    while case let .otpRequired(otp) = step {
        let input = try await askCode(otp) // ödeyici kodu girer ya da "tekrar gönder" der
        step = input.resend ? await otp.resend() : await otp.submit(input.code)
    }

    switch step {
    case let .failed(failure):
        showError(failure.message, retry: failure.retryable)
    case let .redirect3d(threeD):
        // Banka ödeyiciyi uygulamaya değil, dönüş adresine gönderir: commit değerlerini önce sunucunuza kaydedin
        try await backend.saveCommitParams(orderId: orderId, commit: threeD.commit)
        await threeD.redirect(from: viewController)
    case let .readyToCommit(ready):
        showResult(try await backend.confirm(orderId: orderId, commit: ready.commit))
    case .otpRequired:
        break // döngü bunu bitirdi
    }
}
```

`backend`, kendi sunucunuza giden kodunuzdur. `askCode`, kod ekranınızı gösteren kendi fonksiyonunuzdur; ödeyicinin girdiği kodu `PaywallOtpField`'ın (RTA'da `PaywallRtaField`'ın) `input` nesnesi olarak döndürür.

`pay` tutar, taksit ve sipariş kodu almaz; bunlar intent'ten gelir. Ödeme başlatılırken Paywall'a gidecek sipariş bilgilerini ise `PayParams` taşır:

| Parametre | Zorunlu | Anlamı |
|---|---|---|
| `intentId` | Evet | Sunucunuzun açtığı intent'in ID'si |
| `source` | Evet | Ödemenin yapılacağı kart (aşağıda) |
| `successUrl`, `failUrl` | Evet | 3D sonrası ödeyicinin döneceği adresler; `http` ya da `https` ile başlayan tam adres |
| `products` | Evet | En az bir `Product`: `productId`, `productName`, `productAmount` (`Decimal`, 0'dan büyük); isteğe bağlı `productCategory`, `productDescription`. Tutarların toplamı intent tutarına eşit olmalıdır, yoksa Paywall ödemeyi başlatmaz |
| `customer` | Hayır | `Customer`: `fullName`, `phone`, `email`, `country`, `city`, `address`, `identityNumber`, `taxNumber`. Gönderilmeyen alanları Paywall `-` ile doldurur; telefon gönderilmezse Paywall rastgele bir numara üretir |

`customer.identityNumber` ya dolu (ödeyicinin kimlik numarası) ya da `nil` gönderilmelidir. `-`, `0` gibi yer tutucu değerler göndermeyin: Masterpass kartı kaydetmeden yapılan ödemede kimlik numarasının en az 5 karakter olmasını ister ve yer tutucuyla gelen ödemeyi reddeder.

Bu bilgileri uygulamada oluşturmayın; sunucunuzdan alın. Uygulamaya ödeyici müdahale edebilir: tutar intent'te sabit olduğu için değişmez, ama dönüş adresi ya da ürün ve müşteri bilgileri değişebilir. SDK bu değerleri doğrular (adres biçimi, ürünlerin dolu olması, tutarın 0'dan büyük olması); geçersizse ağ çağrısı yapmadan `INVALID_PARAMETER` ile `.failed` döner.

Hangi Masterpass servisinin çağrılacağını SDK `source` değerinden kendisi seçer:

| Durum | `source` |
|---|---|
| Kayıtlı kart | `.saved(alias: "Maaş kartım")` |
| Yeni kart, kaydetmeden | `.new(card: card)` |
| Yeni kart, kaydederek | `.new(card: card, save: CardSave(alias: "Kart adı", termsConsent: termsCheckBox.input))` |

Kayıtlı kartla ödemede SDK kartın BIN'ini ve maskeli numarasını `getAccount()`'un okuduğu listeden alır. Uygulama listeyi okumadıysa SDK bir kez kendisi okur. Hesapta o adla kart yoksa `pay` `CARD_NOT_FOUND` ile `.failed` döner. Paywall'a BIN olarak kartın ilk 8 hanesi gider; kayıtlı kartta Masterpass 8 haneden azını verirse verdiği kadarı gider.

Kartı kaydederek ödeme [Yeni kartı kaydederek ödeme](#yeni-kartı-kaydederek-ödeme) bölümündedir. Kart kaydedilirken ödeyicinin Masterpass koşullarını onaylaması gerekir; `termsCheckBox` bir `PaywallTermsCheckBox`'tır.

`card` nesnesi `pay` ve `addCard` için aynıdır:

```swift
let card = NewCard(
    number: cardNumberField.input, // PaywallCardNumberField
    expMonth: 12,                  // 1-12
    expYear: 2028,                 // 2 ya da 4 hane
    cvv: cvvField.input,           // PaywallCvvField
    holderName: "Ada Lovelace"
)
```

SDK kartı Masterpass'e göndermeden önce kontrol eder (kart numarası, son kullanma tarihi, CVV, isim). Geçersizse ağ çağrısı yapmadan `.failed` döner.

### Adımlar

Akış başlatan her fonksiyon bir **adım** döner. Ekranınız Masterpass kodlarını bilmek zorunda kalmaz; yalnızca adımın durumuna (`switch`) ve `step.success`'e bakar. Adımlar `enum`'dur; `switch` ile bütün durumları kaçırmadan karşılarsınız.

Her adımda `success` alanı vardır. Yalnızca `.failed`'da `false`'tur; kod istenmesi ya da 3D yönlendirmesi hata değildir, bu adımlarda `true`'dur. Hata olup olmadığını `success`, sırada ne yapılacağını adımın durumu söyler.

> **`success == true` paranın çekildiği anlamına gelmez.** Para yalnızca sunucunuzun commit çağrısıyla çekilir; siparişi yalnızca commit cevabı `Result: true` ise onaylayın.

| Adım (`status.wireValue`) | `success` | Anlamı | İçerik | Ekran ne yapar |
|---|---|---|---|---|
| `.otpRequired(OtpRequiredStep)` (`otp_required`) | `true` | Ödeyiciden bir kod bekleniyor | `kind`, `canResend`, `remainingResends`, `lastError`; `submit(_:)`, `resend()` | Kodu ister; `submit` ya da `resend` çağırır, dönen yeni adıma bakar |
| `.redirect3d(Redirect3dStep)` (`redirect_3d`) | `true` | Ödeyici bankanın 3D sayfasına gidecek | `url`, `commit`; `redirect(from:)` | `commit`'i sunucusuna kaydeder, sonra `redirect(from:)` çağırır. Akışı dönüş adresinde sunucunuz sürdürür |
| `.readyToCommit(ReadyToCommitStep)` (`ready_to_commit`) | `true` | Doğrulama bitti, Paywall işlem bilgisini aldı. **Para çekilmedi** | `commit` | `commit`'i sunucusuna gönderip "onayla" der |
| `.completed(result)` (`completed`) | `true` | Para hareketi olmayan işlem bitti (kart ekleme, kart silme, hesap bağlama) | `result` | Ekranı günceller |
| `.failed(FailedStep)` (`failed`) | `false` | İşlem ilerleyemedi | `code`, `message`, `origin`, `retryable` | Mesaj gösterir; `retryable` ve `code`'a göre davranır |

- `.readyToCommit`, `.completed` ve `.failed` son durumlardır. `pay` `PaymentStep`, hesap işlemleri `AccountStep<Sonuç>` döner.
- `commit` alanı bir `CommitParams(sessionId:masterpassPaymentId:paymentId:uniqueCode:merchantUniqueCode:)` taşır. Sunucunuz commit'i `sessionId` ve `masterpassPaymentId` ile yapar. `paymentId` Paywall'daki ödemenin numarası, `uniqueCode` Paywall'daki ödemenin benzersiz kodu, `merchantUniqueCode` intent'teki sipariş kodunuzdur; bu üçü commit isteğine eklenmez. Bunlar yalnızca uygulamada vardır: ödeme kimlikleri ödeme başlatılırken üretilir, oturum da o sırada yenilenebilir.
- `pay` için "başarılı" anlamına gelen bir durum yoktur. Ödemenin son durumu `.readyToCommit`'tir; para commit ile çekilir.
- **Bir adım tek bir sonraki adıma götürür.** `submit` ve `resend` yeni bir adım döner; eskisini bırakın. Aynı adımda yalnızca ilk çağrı çalışır; sonraki çağrılar (örneğin çift dokunma, aynı anda gelenler dahil) aynı sonraki adımı döner.
- Akış başlatan fonksiyonlar hata fırlatmaz; her durumda bir adım döner.

### Kod adımı (`.otpRequired`)

`kind`, ödeyiciden ne isteneceğini söyler:

| `kind` | Ödeyiciden istenen | Giriş alanı | Tekrar gönderilebilir mi |
|---|---|---|---|
| `.bank` | Bankasının telefonuna gönderdiği kod | `PaywallOtpField` | Evet |
| `.masterpass` | Masterpass'in telefonuna gönderdiği kod (telefon doğrulaması) | `PaywallOtpField` | Evet |
| `.rta` | RTA doğrulama kodu | `PaywallRtaField` | Hayır |
| `.cvv` | Kartın güvenlik kodu | — | Hayır |

- "Kodu tekrar gönder" seçeneğini `otp.canResend` doğruysa gösterin. Bir doğrulamada en çok üç kez yeniden gönderilebilir; kalan hak `otp.remainingResends` alanındadır.
- Bir doğrulamadan sonra bir başkası gelebilir (örneğin önce Masterpass kodu, sonra banka kodu; ya da koddan sonra 3D). `submit` her seferinde yeni bir adım döndüğü için yukarıdaki döngü bunu kendiliğinden karşılar.
- Eksik girilmiş bir kod Masterpass'e gönderilmez; adım `lastError == .invalidCode` ile döner.
- **iOS:** Masterpass iOS SDK güvenlik kodu (`.cvv`) doğrulamasını desteklemez. Masterpass bunu isterse adım `.failed` (`UNSUPPORTED_VERIFICATION`) olur.
- **iOS:** Masterpass iOS SDK, beklenen kodun doğrulamasını kendi içinde tek bir yerde tutar. Bir kod adımı açıkken başka bir Masterpass işlemi (ödeme, kart ekleme, hesap bağlama) başlatırsanız önceki adımın kodu artık gönderilemez; o adımı bırakın.

Dönen adımda `lastError` doluysa, adım reddedilen bir `submit` ya da `resend` sonucunda gelmiştir. Boşsa (`nil`) yeni bir doğrulama ya da yeni gönderilmiş bir koddur:

| `lastError` | Anlamı | Ekran ne yapar |
|---|---|---|
| `.invalidCode` | Kod yanlış girildi | Kodu yeniden ister |
| `.codeLocked` | Kod üç kez yanlış girildi ve kapandı; doğru kod da artık kabul edilmez | `resend()` ile yeni kod ister |
| `.tooSoon` | Yeniden gönderme çok erken istendi | Mesaj gösterir; ödeyici elindeki kodu girebilir |
| `.limitReached` | Yeniden gönderme hakkı doldu | Mesaj gösterir; ödeyici elindeki kodu girebilir |

Kod kapandıysa ve yeniden gönderme hakkı da bittiyse adım `.failed` (`CODE_LOCKED`) olur; ödemeyi baştan başlatın.

### Başarısız adım (`.failed`)

| Alan | Anlamı |
|---|---|
| `code` | Ekranın dallanacağı sabit kod. Tam liste: [Hatalar](#hatalar) |
| `message` | Ödeyiciye gösterilebilecek açıklama |
| `origin` | Hatayı kimin ürettiği: `.sdk`, `.paywall` ya da `.masterpass` |
| `retryable` | Ödemenin (yeni bir intent ile) yeniden denenip denenemeyeceği |
| `cause` | Hata ayıklama içindir. `UNEXPECTED_ERROR`'da altındaki asıl hatayı; Masterpass ve Paywall hatalarında asıl cevabı taşıyan bir `ErrorCause`'u (`code`, `message`, `httpStatus`) taşır. `description`, `print`, `dump` çıktısında ve hata ayıklayıcıda görünmez; ödeyiciye göstermeyin. `PaywallSdkError.cause` da aynıdır |

Bir intent ile yalnızca bir kez ödeme başlatılabilir. Bu yüzden her yeniden deneme, sunucunuzdan **yeni bir intent** alıp `pay`'i yeniden çağırmaktır. `retryable` bunun anlamlı olup olmadığını söyler; başarıyı garanti etmez.

- `true`: Ödeyiciye "tekrar dene" sunun. Tekrar denerken önce yeni intent açın; ödeyici başka bir kart da seçebilir.
- `false`: Yeniden denemek işe yaramaz. Ne yapacağınızı `code` söyler:

| `code` | Anlamı | Ekran ne yapar |
|---|---|---|
| `INTENT_PAID` | Sipariş zaten ödenmiş ya da aynı gün o sipariş koduyla ödeme yapılmış | Ödemeyi yeniden başlatmaz; siparişin durumunu sunucusundan okur |
| `PAYMENT_IN_PROGRESS` | Bu sipariş için devam eden bir ödeme var | Siparişin durumunu sunucusundan okur |
| `INTENT_USER_MISMATCH` | Intent başka bir ödeyicinin telefonuyla açılmış | Intent'i temp token'daki telefonla açtığınızı kontrol eder |
| `INTEGRATION_ERROR` | Üye işyeri ya da Paywall tanımında sorun var | Genel bir mesaj gösterir, Paywall'a bildirir |
| `SESSION_EXPIRED` | Temp token'ın ya da Masterpass oturumunun süresi doldu | Yeni temp token alır, `PaywallSdk.create` ile SDK'yı yeniden başlatır |

```swift
if case let .failed(failure) = step {
    if failure.code == "SESSION_EXPIRED" {
        // yeni temp token ile PaywallSdk.create
    } else if failure.retryable {
        showError(failure.message, retry: true) // "tekrar dene": yeni intent alıp pay'i yeniden çağırın
    } else {
        showError(failure.message, retry: false) // siparişin durumunu sunucudan okuyun
    }
}
```

`pay` sırasında zaman aşımı ya da bağlantı hatası olursa (`TIMEOUT`, `NETWORK_ERROR`) para çekilmemiştir; para yalnızca commit ile çekilir. Yeni intent ile yeniden denemek güvenlidir.

## Adım 5: Commit edin (sunucu)

Uygulama `.readyToCommit` adımını aldığında adımın `commit` alanını (`sessionId`, `masterpassPaymentId`, `paymentId`, `uniqueCode`, `merchantUniqueCode`) sunucunuza gönderir. Sunucunuz `sessionId` ve `masterpassPaymentId` ile commit eder. `paymentId` (Paywall'daki ödemenin numarası), `uniqueCode` (Paywall'daki ödemenin benzersiz kodu) ve `merchantUniqueCode` (intent'teki sipariş kodunuz) commit isteğinde yoktur; ödemeyi Paywall tarafında bulabilmek için siparişinizle birlikte saklayın. Tutar ve taksit intent'ten gelir; commit isteğinde yoktur.

**İstek:** `POST /api/paywall/masterpass/payment/commit` — Private anahtar

```json
{
  "SessionId": "e90d151a-3174-453d-8c77-90429fbf5621",
  "MasterpassPaymentId": "5063bc94-9532-420f-bacd-d24ac8a1cd37"
}
```

**Cevap:** 1.x commit cevabıyla aynıdır. `Result: true` ise para çekilmiş (ön provizyonda bloke edilmiş), `Result: false` ise çekilmemiştir.

**Ödemenin bu siparişe ait olduğunu doğrulayın.** Commit değerleri uygulamadan gelir. Ödeyici, ucuz bir siparişte aldığı değerleri pahalı bir siparişin onay isteğine koyabilir; commit başarılı olur, ama çekilen para ucuz siparişindir. Bu yüzden siparişi commit cevabına bakarak hemen onaylamayın: `private/query/v2` ile siparişinizin `MerchantUniqueCode`'unu sorgulayın ve ödemenin bu kodla, beklediğiniz tutarla alındığını kontrol edin.

```js
// .redirect3d adımında uygulama, bankaya gitmeden önce commit değerlerini buraya kaydeder
app.post('/orders/:id/commit-params', async (req, res) => {
  const { sessionId, masterpassPaymentId, paymentId, uniqueCode, merchantUniqueCode } = req.body;
  await orders.update(req.params.id, { sessionId, masterpassPaymentId, paymentId, uniqueCode, merchantUniqueCode });
  res.json({ ok: true });
});

// .readyToCommit adımında uygulama buraya gelir
app.post('/orders/:id/confirm', async (req, res) => {
  const { sessionId, masterpassPaymentId, paymentId, uniqueCode, merchantUniqueCode } = req.body;
  await orders.update(req.params.id, { sessionId, masterpassPaymentId, paymentId, uniqueCode, merchantUniqueCode });
  res.json(await confirm(await orders.get(req.params.id)));
});

// Hem onay uç noktası hem 3D dönüş adresi bu fonksiyonu çağırır
async function confirm(order) {
  const r = await paywall.post('/api/paywall/masterpass/payment/commit',
    { SessionId: order.sessionId, MasterpassPaymentId: order.masterpassPaymentId }, PRIVATE_KEYS);
  if (!r.Result) return orders.markFailed(order.id, r.Message); // para çekilmedi

  // Değerler uygulamadan geldi: ödemenin bu siparişe ait olduğunu doğrulayın
  const payment = await queryPayment(order.code);              // private/query/v2, MerchantUniqueCode ile
  if (!payment || payment.amount !== order.total) return orders.markForReview(order.id);
  return orders.markPaid(order.id);
}
```

| Durum | `Result` | Para | Ne yaparsınız |
|---|---|---|---|
| Satış başarılı | `true` | Çekildi | Ödemeyi siparişe karşı doğrular, siparişi onaylarsınız |
| Ön provizyon başarılı | `true` | Bloke edildi | Doğrular, onaylarsınız; sonra provizyonu kapatır ya da iptal edersiniz |
| Doğrulanmış deneme yok ya da Masterpass reddetti (banka reddi, başarısız 3D) | `false` | Hareket yok | Onaylamazsınız. Ödeyici yeni intent ile yeniden deneyebilir |
| Cevap gelmedi (zaman aşımı) | — | Bilinmiyor | Tekrar commit etmeden önce `private/query/v2` ile durumu sorgularsınız |

- **Tek doğru kaynak:** Siparişi yalnızca commit `Result: true` döndükten ve ödeme siparişe karşı doğrulandıktan sonra onaylayın. Uygulamadan gelen "başarılı" bilgisine göre onaylamayın.
- **Gecikme:** Uygulama "onayla" der demez commit edin; bekletmeyin.
- **Aynı ödeme iki kez commit edilemez.** Zaman aşımında ya da şüphede önce durumu sorgulayın.

## 3D'li ödeme

Ödeme `.redirect3d` döndüğünde uygulama önce `commit`'i sunucusuna kaydeder, sonra ödeyiciyi bankasının 3D sayfasına gönderir. SDK sayfayı kendiliğinden açmaz; açmak sizin elinizdedir:

- **`threeD.redirect(from: viewController)`:** Adresi uygulamanın içinde açılan bir Safari ekranında (`SFSafariViewController`) açar. Gerçek bir tarayıcı olduğu için bankalar sorunsuz çalışır ve ödeyici adresi görür. Önerilen yol budur.
- **`threeD.url`:** Adresi kendi `WKWebView`'ınızda ya da istediğiniz şekilde açabilirsiniz.

Banka doğrulamasından sonra Paywall 3D sonucunu alır, para çekmez ve ödeyiciyi `pay`'e verdiğiniz `successUrl` ya da `failUrl` adresine yönlendirir. Akış buradan sonra sunucunuzda, kaydettiğiniz commit değerleriyle sürer:

```js
// 3D dönüş adresi
app.all('/orders/:id/return', async (req, res) => {
  const order = await orders.get(req.params.id); // ya da dönüşteki MerchantUniqueCode ile bulun
  await confirm(order);                          // Adım 5'teki aynı fonksiyon; kaydedilen commit değerleriyle
  res.redirect(`myapp://odeme-sonuc?order=${order.id}`); // ödeyiciyi uygulamaya geri gönderin
});
```

Ödeyiciyi uygulamanıza geri getirmek için dönüş sayfanız uygulamanıza açılan bir bağlantıya yönlendirir. Xcode'da hedefinizin **Info > URL Types** bölümüne bir şema ekleyin (ör. `myapp`); bir [Universal Link](https://developer.apple.com/documentation/xcode/supporting-universal-links-in-your-app) kullanmak daha güvenlidir. Bağlantı açılınca Safari ekranını kapatın:

```swift
// SceneDelegate
func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    guard let url = URLContexts.first?.url, url.host == "odeme-sonuc" else { return }
    window?.rootViewController?.presentedViewController?.dismiss(animated: true)
    showOrderResult(from: url) // sonucu kendi sunucunuzdan okuyun
}
```

- Uygulama açılınca siparişin sonucunu **kendi sunucunuzdan** okuyun. Bağlantıdaki parametrelere bakarak siparişi başarılı saymayın.
- 3D'li ve 3D'siz ödeme sunucuda aynı `confirm` ile sonuçlanır.
- Başarılı ve başarısız dönüş adresi aynı olabilir. Hangisine dönülürse dönülsün commit çağrılır; sonucu commit söyler.
- 3D başarısızsa commit `Result: false` döner.
- Ödeyici dönmezse commit çağrılmaz, para çekilmez. Ödeyici uygulamaya kendisi geri dönerse siparişin durumunu sunucunuzdan okuyun.
- SDK 3D adresini yalnızca `https` ise verir; değilse adım `.failed` (`INVALID_3D_URL`) olur.
- Kaydetmeden yeni kartla ödemede Masterpass 3D ister. Yeni kart kabul ediyorsanız `pay`'e her zaman dönüş adresi verin ve 3D dönüşünü karşılayın.

## Hesap ve kart işlemleri

Bu işlemler de `pay` gibi bir adım döner ve `.completed` ile biter. Aynı döngüyle yönetilir:

```swift
func runAccountStep<T>(_ first: AccountStep<T>) async throws -> AccountStep<T> {
    var step = first
    while case let .otpRequired(otp) = step {
        let input = try await askCode(otp)
        step = input.resend ? await otp.resend() : await otp.submit(input.code)
    }
    return step
}
```

### Hesabı bağlama (`link`)

`.notLinked` durumdaki ödeyicinin Masterpass hesabını üye işyerinize bağlar. Masterpass telefona kod gönderir (`kind == .masterpass`).

Masterpass hesabın zaten bağlı olduğunu söylerse SDK hesabı bir kez okur:

- Hesap bu ödeyiciye bağlıysa `link` `.completed` döner.
- Telefonun Masterpass hesabı sitenizde başka bir üyeliğe bağlıysa `link` `ACCOUNT_LINKED_TO_OTHER_USER` ile `.failed` döner. Bu durum, aynı telefonla iki üyelik açmış bir ödeyicinin ikinci üyeliğinde görülür.
- Ödeyicinin kullanıcı kimliği başka bir Masterpass hesabına bağlıysa `link` `ACCOUNT_IN_USE` ile `.failed` döner.

```swift
let step = try await runAccountStep(await sdk.masterpass.link())
if case .completed = step {
    let account = try await sdk.masterpass.getAccount() // artık .linked; kartlar geldi
}
```

### Kart ekleme (`addCard`)

```swift
let step = try await runAccountStep(
    await sdk.masterpass.addCard(AddCardParams(card: card, alias: "Maaş kartım", termsConsent: termsCheckBox.input))
)
if case let .completed(added) = step {
    print(added) // AddedCard(alias: "Maaş kartım", maskedNumber: "555555******4444")
}
```

Masterpass kart eklemede banka kodu ister (`kind == .bank`). Masterpass iOS SDK, kart eklerken ödeyicinin Masterpass koşullarını onaylamasını ister; bu yüzden `AddCardParams` bir `termsConsent` (`PaywallTermsCheckBox`) alır. Kutu işaretli değilse adım `.failed` (`INVALID_PARAMETER`) olur. Kart numarası uygulamada okunamadığından maskeli numara kart listesinden alınır; liste okunamazsa yalnızca ilk 6 hane gösterilir (`555555**********`).

Hesapta aynı adla bir kart varsa `addCard` Masterpass'e gitmeden `CARD_ALIAS_IN_USE` ile `.failed` döner. Büyük/küçük harf farkı aynı ad sayılır. Masterpass böyle bir kartı hata vermeden başka bir adla kaydettiği için bu kontrol SDK'dadır; aksi halde o adla yapılan ödeme diğer karttan çekilirdi. SDK kontrol için `getAccount()`'un okuduğu listeyi kullanır; liste okunmamışsa ya da son kart işleminden sonra okunmadıysa bir kez kendisi okur.

### Kart silme (`removeCard`)

```swift
let step = await sdk.masterpass.removeCard(RemoveCardParams(alias: "Maaş kartım"))
if case .completed = step {
    // kart listesini yenileyin
}
```

Kart silme doğrulama istemez.

## Yeni kartı kaydederek ödeme

Yeni kartla ödeyen ödeyici kartını Masterpass'e kaydedebilir. Bunu `pay` çağrısındaki `.new(card:save:)` ile istersiniz; ayrı bir fonksiyon yoktur. `CardSave` kart adını ve ödeyicinin Masterpass koşullarını onayını (`termsConsent`) taşır. SDK ödemeyi Masterpass'in "kaydet ve öde" (registerAndPurchase) akışıyla başlatır; kart yalnızca ödeme başarıyla tamamlanınca kaydedilir.

- **Doğrulama:** Ödeyici bankasının kodunu ekranda girer (`.otpRequired`). Force3D açık oturumda 3D istenir.
- **Ödeme başarısız olursa** kart kaydedilmez.
- **Kart hesapta zaten kayıtlıysa** ödeme alınır, kart yeniden eklenmez.
- **Hesap azami kart sayısındaysa** `pay` ilk adımda `.failed` (`MAX_NUMBER_OF_CARDS_REACHED`) döner; para çekilmez.
- **Hesapta aynı adla bir kart varsa** `pay` ödemeyi başlatmadan `CARD_ALIAS_IN_USE` ile `.failed` döner (`addCard`'daki kontrolün aynısı). Kart listesi okunamazsa ödeme kontrolsüz devam eder.
- **Koşul kutusu işaretli değilse** `pay` Masterpass'e gitmeden `.failed` (`INVALID_PARAMETER`) döner.
- SDK'nın son adımı yine `.readyToCommit`'tir; kayıt için ayrı bir çağrı yoktur.

```swift
let step = await sdk.masterpass.pay(PayParams(
    intentId: order.intentId,            // Adım 4'teki gibi sunucunuzdan
    source: .new(card: card, save: CardSave(alias: "Yeni kartım", termsConsent: termsCheckBox.input)),
    successUrl: order.successUrl,
    failUrl: order.failUrl,
    products: order.products
))
```

## Ön provizyonlu ödeme

Tutar önce bloke edilir; sonradan kesinleşen tutarı çekersiniz ya da blokeyi kaldırırsınız. Uygulama kodu ve commit çağrısı aynıdır. İki fark vardır:

1. Intent'i `HalfPayment: true` ile açarsınız.
2. Commit `Result: true` döndükten sonra tutar blokededir, çekilmemiştir. Sonradan kapatır ya da iptal edersiniz:

```jsonc
// Kapat: POST /api/paywall/payment/provision/v2
{ "Date": "2026-11-06", "MerchantUniqueCode": "siparis-123", "ProvisionAmount": 800.0 }

// İptal: POST /api/paywall/payment/provision/cancel/v2
{ "Date": "2026-11-06", "MerchantUniqueCode": "siparis-123" }
```

- **Tutar:** `ProvisionAmount` bloke tutardan düşük ya da ona eşit olabilir; boş gönderilirse bloke tutarın tamamı çekilir. Bloke tutardan fazlası çekilemez.
- **Tek kapatma:** Provizyon bir kez kapatılır. Düşük tutarla kapatılırsa kalan tutar sonradan çekilemez.
- **Taksit yok:** Ön provizyonlu ödeme tek çekim alınır; `Installment > 1` ile intent açılamaz.
- **Unutmayın:** Açık provizyon ödeyicinin kartında blokedir. İş bitince kapatın, vazgeçilirse iptal edin.

## API referansı

### `PaywallSdk.create(environment:token:language:)`

| Parametre | Tip | Açıklama |
|---|---|---|
| `environment` | `PaywallEnvironment` (`.prod`, `.test`, `.dev`) | [Ortamlar](#ortamlar) |
| `token` | `String` | Sunucunuzun aldığı temp token |
| `language` | `PaywallLanguage` (`.tr`, `.en`) | SDK mesajlarının ve Masterpass açıklamalarının dili. Varsayılan `.tr` |

`PaywallSdkInstance` döner. Hata durumunda `PaywallSdkError` fırlatır.

### `sdk.masterpass`

| Fonksiyon | Parametre | Döndürdüğü | Ara durumlar | Başarılı son durum |
|---|---|---|---|---|
| `getAccount()` | — | `Account` | — | — |
| `link()` | — | `AccountStep<Void>` | `.otpRequired` | `.completed` |
| `addCard(AddCardParams(card:alias:termsConsent:))` | Yeni kart, karta verilecek ad, koşul onayı | `AccountStep<AddedCard>` | `.otpRequired` | `.completed`; sonuç eklenen kartı taşır |
| `removeCard(RemoveCardParams(alias:))` | Silinecek kart | `AccountStep<Void>` | — | `.completed` |
| `pay(PayParams(intentId:source:successUrl:failUrl:products:customer:))` | Intent ID, ödeme kaynağı, sipariş bilgileri ([Adım 4](#adım-4-ödemeyi-başlatın-ve-adımları-yönetin)) | `PaymentStep` | `.otpRequired`, `.redirect3d` | `.readyToCommit` |

- Her adım fonksiyonu `.failed` dönebilir ve hiçbir zaman hata fırlatmaz.
- `create` ve `getAccount` veri döner. Hata durumunda `code`, `message`, `origin` ve `retryable` alanlarını taşıyan bir `PaywallSdkError` fırlatırlar.
- Hiçbir fonksiyon tutar, taksit, sipariş kodu, telefon numarası, kullanıcı kimliği ya da oturum numarası almaz. Dönüş adreslerini ve ürünleri yalnızca `pay` alır.
- SDK'da commit fonksiyonu yoktur; commit sunucunuzdan yapılır.

```swift
do {
    let account = try await sdk.masterpass.getAccount()
} catch let error as PaywallSdkError where error.code == "SESSION_EXPIRED" {
    // yeni temp token ile PaywallSdk.create
}
```

### Tipler

`PaywallSDK` modülü şu tipleri sunar: `PaywallSdk`, `PaywallSdkInstance`, `MasterpassApi`, `PaywallEnvironment`, `PaywallLanguage`, `Account`, `AccountState`, `MasterpassCard`, `NewCard`, `PaymentSource`, `CardSave`, `PayParams`, `Product`, `Customer`, `CommitParams`, `AddCardParams`, `AddedCard`, `RemoveCardParams`, `StepStatus`, `PaymentStep`, `AccountStep`, `OtpRequiredStep`, `OtpKind`, `OtpError`, `Redirect3dStep`, `ReadyToCommitStep`, `FailedStep`, `ErrorOrigin`, `ErrorCause`, `PaywallSdkError`. Güvenli alanlar (`PaywallCardNumberField`, `PaywallCvvField`, `PaywallOtpField`, `PaywallRtaField`, `PaywallTermsCheckBox` ve SwiftUI karşılıkları) ile `CardNumberInput`, `CvvInput`, `OtpInput`, `TermsConsentInput` de aynı modüldedir. Bütün public tipler `Sendable`'dır.

Adımlar `enum` olduğu için `switch` bütün durumları kaçırmadan karşılar:

```swift
func describe(_ step: PaymentStep) -> String {
    switch step {
    case let .otpRequired(otp): return "\(otp.kind.wireValue) kodu bekleniyor, \(otp.remainingResends) gönderim hakkı var"
    case let .redirect3d(threeD): return "3D: \(threeD.url)"
    case let .readyToCommit(ready): return "Sunucuya onay gönderilebilir: \(ready.commit.masterpassPaymentId)"
    case let .failed(failure): return "\(failure.origin.wireValue)/\(failure.code): \(failure.message)"
    }
}
```

`step.status.wireValue` web SDK'daki `status` metnini verir (`otp_required`, `redirect_3d`, `ready_to_commit`, `completed`, `failed`).

## Hatalar

`code` değeri sabit bir listeden gelir; ekranınız Masterpass'in ya da Paywall'ın iç kodlarını bilmek zorunda kalmaz. `origin` hatayı kimin ürettiğini söyler.

### SDK kodları

SDK'nın kendi ürettiği kodlar:

| `code` | Ne zaman |
|---|---|
| `INVALID_OPTIONS` | `create` parametreleri geçersiz (örneğin boş token) |
| `INVALID_PARAMETER` | Fonksiyon parametresi eksik ya da geçersiz (örneğin boş `intentId`, geçersiz dönüş adresi, boş ürün listesi), ya da Masterpass koşul kutusu işaretli değil |
| `INVALID_CARD_NUMBER`, `INVALID_EXPIRY_DATE`, `INVALID_CVV`, `INVALID_CARD_HOLDER_NAME` | Kart bilgisi geçersiz; Masterpass'e gidilmez |
| `INVALID_CARD_ALIAS` | Kart adı boş ya da kart numarası içeriyor |
| `CARD_NOT_FOUND` | Kayıtlı kartla ödemede hesapta o adla kart yok |
| `NETWORK_ERROR`, `TIMEOUT` | Paywall ya da Masterpass'e ulaşılamadı ya da cevap gelmedi |
| `INVALID_RESPONSE` | Sunucudan beklenmeyen cevap geldi |
| `SESSION_EXPIRED` | Temp token ya da Masterpass oturumu süresi doldu (`retryable: false`) |
| `MASTERPASS_SESSION_MISSING` | Temp token Masterpass oturumu taşımıyor |
| `MARK_FAILED` | Doğrulama bitti ama bildirim Paywall'a ulaştırılamadı. Yeni intent ile tekrar deneyin |
| `INVALID_3D_URL` | Masterpass'in döndüğü 3D adresi güvenli (https) değil |
| `UNSUPPORTED_VERIFICATION` | Hesap işleminde (kart ekleme, hesap bağlama) Masterpass 3D istedi; ya da Masterpass güvenlik kodu (CVV) doğrulaması istedi (iOS'ta desteklenmez) |
| `CODE_LOCKED` | Kod kapandı ve yeniden gönderme hakkı kalmadı |
| `UNEXPECTED_ERROR` | Beklenmeyen bir hata, örneğin Masterpass'in desteklemediği jailbreak'li bir cihaz. Asıl hata `cause` alanındadır |

### Paywall kodları (`origin == .paywall`)

| `code` | Anlamı | Ekran ne yapar |
|---|---|---|
| `INTENT_NOT_FOUND` (100) | Intent bulunamadı | Yeni intent ile yeniden dener |
| `INTENT_EXPIRED` (101) | Intent'in 15 dakikası doldu | Yeni intent ile yeniden dener |
| `INTENT_CLOSED` (102) | Aynı sipariş koduyla yeni intent açıldığı için bu intent iptal edildi | Güncel intent'i kullanır |
| `INTENT_PAID` (103; ödeme başlatmada 4) | Sipariş ödenmiş ya da aynı gün o kodla ödeme yapılmış | Siparişin durumunu sunucusundan okur |
| `INTENT_ALREADY_USED` (105) | Bu intent ile ödeme zaten başlatılmış (örneğin başka bir cihazda) | Yeni intent ile yeniden dener |
| `INTENT_USER_MISMATCH` (108) | Intent başka bir telefonla açılmış | Intent'i temp token'daki telefonla açar |
| `PAYMENT_IN_PROGRESS` (98, 99) | Bu sipariş için devam eden bir ödeme var | Siparişin durumunu sunucusundan okur |
| `INTEGRATION_ERROR` (66) | Masterpass ödeme geçidi tanımlı değil | Geçit tanımını tamamlar |
| `SESSION_EXPIRED` | Temp token'ın süresi doldu | Yeni temp token ile SDK'yı yeniden başlatır |
| `PAYWALL_ERROR` | Paywall'ın diğer bütün hataları | Mesajı gösterir; `retryable` ise yeniden dener |

`message` her zaman SDK'nın Türkçe ya da İngilizce mesajıdır; Paywall'ın kendi mesajı ödeyiciye gösterilmez. Paywall'ın asıl kodu ve mesajı `cause` alanında, hata ayıklama için durur.

### Masterpass kodları (`origin == .masterpass`)

Masterpass'in hata kodları aşağıdaki kodlara indirgenir. Her kodun Türkçe ve İngilizce mesajı SDK'dadır. Masterpass'in asıl kodu ve açıklaması `cause` alanında, hata ayıklama için durur.

| `code` | Anlamı | Ekran ne yapar |
|---|---|---|
| `SESSION_EXPIRED` | Masterpass oturumunun süresi doldu ya da oturum token'ının istek hakkı bitti | Yeni temp token ile SDK'yı yeniden başlatır |
| `AUTHENTICATION_FAILED` | Ödeme denemesinin Masterpass token'ı kullanıldı (token başına en çok üç istek) | Yeni intent ile `pay`'i tekrarlar; yeni deneme yeni token alır |
| `PAYMENT_MISMATCH` | İstekteki tutar, taksit, işlem türü, sipariş numarası ya da para birimi intent'tekiyle tutmuyor | Ödemeyi baştan başlatır |
| `INTEGRATION_ERROR` | Üye işyeri ya da Paywall tanımında sorun var; ödeyicinin çözebileceği bir şey değil | Genel bir mesaj gösterir, Paywall'a bildirir |
| `ACCOUNT_NOT_FOUND` | Masterpass hesabı yok | Hesap açma akışını sunar |
| `ACCOUNT_NOT_LINKED` | Hesap üye işyerine bağlı değil | `link()` çağırır |
| `ACCOUNT_UNAVAILABLE` | Hesap bloke, silinmiş ya da güvenlik nedeniyle kapalı | Masterpass dışı bir ödeme yöntemi önerir |
| `ACCOUNT_IN_USE` | Kullanıcı kimliği başka bir hesaba bağlı | Mesaj gösterir |
| `ACCOUNT_LINKED_TO_OTHER_USER` | Telefonun Masterpass hesabı sitenizde başka bir üyeliğe bağlı | Mesaj gösterir; ödeyici Masterpass'i diğer üyeliğinde kullanır ya da kaydetmeden öder |
| `PHONE_NUMBER_CHANGED` | Hesaptaki telefon numarası güncel değil | Mesaj gösterir |
| `CARD_NOT_FOUND` | Kart bulunamadı | Kart listesini `getAccount()` ile yeniler |
| `CARD_ALREADY_EXISTS` | Kart hesapta zaten kayıtlı | Mesaj gösterir |
| `CARD_ALIAS_IN_USE` | Kart adı başka bir kartta kullanılıyor (`addCard` ve kaydederek ödemede SDK kendisi de kontrol eder) | Başka bir kart adı ister |
| `INVALID_CARD_ALIAS` | Kart adı kart numarası içeriyor | Başka bir kart adı ister |
| `MAX_NUMBER_OF_CARDS_REACHED` | Hesap en fazla kart sayısında | Bir kartı sildirir ya da kaydetmeden ödemeyi önerir |
| `INVALID_CARD_NUMBER`, `INVALID_CVV` | Kart numarası ya da CVV geçersiz | Kart bilgisini yeniden girdirir |
| `CARD_NOT_SUPPORTED` | Kart, kart türü ya da banka bu işlemi desteklemiyor | Başka bir kart ister |
| `VERIFICATION_FAILED` | Doğrulama (kod, 3D, RTA) başarısız | Ödemeyi yeniden dener |
| `CODE_LOCKED` | Kod kapandı ve yeniden gönderme hakkı kalmadı | Ödemeyi baştan başlatır |
| `TOO_MANY_CODE_REQUESTS` | Kısa sürede çok fazla kod istendi | Ödeyiciye biraz beklemesini söyler |
| `BANK_UNAVAILABLE` | Bankaya ya da sanal POS'a ulaşılamadı | Yeniden dener |
| `MASTERPASS_ERROR` | Listede olmayan bir ret; banka retleri (örneğin yetersiz bakiye) dahil. `message` Masterpass'in açıklamasıdır | Mesajı gösterir |

`retryable` yalnızca `INTENT_PAID`, `PAYMENT_IN_PROGRESS`, `INTENT_USER_MISMATCH`, `INTEGRATION_ERROR` ve `SESSION_EXPIRED` kodlarında `false`'tur. Ödemeyi yeniden denemek her zaman yeni bir intent ile yapılır.

## Hata ve kenar durumları

| Durum | Ne olur | Ne yaparsınız |
|---|---|---|
| Ödeyici doğrulamayı yarıda bırakıp ekranı kapattı | Commit çağrılmaz, para çekilmez | Bir şey yapmazsınız. Ödeyici dönerse yeni intent açılır |
| Uygulama arka planda kapandı (sistem uygulamayı sonlandırdı) | Bekleyen kod adımı kaybolur | Ödeyici dönünce yeni intent alıp `pay`'i yeniden çağırırsınız |
| Kod adımı açıkken başka bir Masterpass işlemi başlatıldı | Önceki adımın kodu artık gönderilemez | O adımı bırakır, işlemi baştan başlatırsınız |
| Kod yanlış girildi | Adım `lastError == .invalidCode` ile yeniden `.otpRequired` döner | Kodu yeniden istersiniz |
| Kod üç kez yanlış girildi | Adım `lastError == .codeLocked` ile döner; yeniden gönderme hakkı da bittiyse `.failed` | `resend()` ile yeni kod istersiniz; `.failed` ise ödemeyi baştan başlatırsınız |
| Kod gelmedi ya da süresi doldu | Ödeyici yeni kod ister | `resend()` çağırır, dönen yeni adımı kullanırsınız |
| Yeniden gönderme reddedildi | Adım `lastError == .tooSoon` ya da `.limitReached` ile `.otpRequired` kalır | Mesaj gösterirsiniz; ödeyici elindeki kodu girer ya da baştan başlar |
| Kısa sürede art arda kod istendi (ödeyici kod ekranını bırakıp yeniden başladı) | `pay` ya da `addCard` `.failed` döner (`TOO_MANY_CODE_REQUESTS`, `retryable: true`) | Ödeyiciye biraz beklemesini söylersiniz; sonra `addCard`'ı tekrarlar, `pay`'i yeni intent ile çağırırsınız |
| Hesap azami kart sayısındayken kartı kaydederek ödeme | `pay` `.failed` döner (`MAX_NUMBER_OF_CARDS_REACHED`); para çekilmez | Kartı kaydetmeden ödemeyi önerir ya da bir kartı sildirirsiniz |
| `pay` `.failed` döndü, `retryable: true` | Deneme kapandı | Sunucudan yeni intent alıp `pay`'i yeniden çağırırsınız |
| Intent süresi doldu | `pay` `.failed` döner: `INTENT_EXPIRED` | Yeni intent alıp yeniden denersiniz |
| Aynı intent ile ikinci kez ödeme başlatıldı (başka cihaz, çift dokunma) | `pay` `.failed` döner: `INTENT_ALREADY_USED` | Yeni intent alıp yeniden denersiniz |
| Sepet ya da taksit değişti | Eski intent'teki değerler geçersiz | Yeni intent açarsınız |
| Commit zaman aşımına uğradı | Para çekilmiş olabilir | Tekrar commit etmeden önce `private/query/v2` ile durumu sorgularsınız |
| Commit `Result: false` döndü | Para çekilmedi | Siparişi onaylamazsınız; ödeyici yeniden deneyebilir |
| Ödeyici art arda iki kez bastı, iki onay isteği geldi | Aynı ödeme ikinci kez commit edilemez; ikinci istek hata döner | Siparişin durumunu sorgulayıp ona göre davranırsınız |
| Ödeyici 3D'den dönmedi | Commit çağrılmaz, para çekilmez | Sipariş ödenmemiş kalır |
| Ödeyici uygulamayı kurcalayıp tutarı değiştirdi | Masterpass isteği reddeder, `pay` `.failed` döner | Mesaj gösterirsiniz; para çekilmez |
| Ödeme ekranında 15 dakikadan uzun kalındı | Ödeme çalışır. Kart ekleme gibi hesap işlemleri `SESSION_EXPIRED` ile `.failed` dönebilir | Yeni temp token alıp SDK'yı yeniden başlatırsınız |
| Jailbreak'li cihaz | Masterpass çalışmaz; işlemler `UNEXPECTED_ERROR` döner | Masterpass dışı bir ödeme yöntemi önerirsiniz |
| Masterpass ödeme geçidi tanımlı değil | Temp token isteği `Masterpass payment gateway not found` döner | Geçit tanımını tamamlarsınız |
| Ön provizyon unutuldu | Tutar blokede kalır | Kapatır ya da iptal edersiniz |

## Güvenlik

- Kart numarası, CVV ve doğrulama kodları uygulamanıza, SDK'ya ve Paywall'a hiç girmez; Masterpass güvenli alanında kalır ve Masterpass şifreleyerek gönderir. Paywall'a yalnızca BIN, maskeli numara ve kart üzerindeki isim gider. Yeni kartta güvenli alan son dört haneyi vermediği için ödeme başlatılırken maskeli numara yalnızca ilk altı haneyi taşır (`555555**********`); Masterpass'in cevabı kartın maskeli numarasını getirdiğinde SDK bunu ödeme bildirimiyle Paywall'a gönderir ve ödemedeki kart numarası son dört haneyle güncellenir (`555555******4444`).
- Güvenli alanlarda kopyalama, kesme, yapıştırma ve sürükleme kapalıdır; erişilebilirlik servisleri değeri değil yalnızca alanın adını okur. CVV alanı gizli girişlidir.
- **Ödeme ekranlarında** ekran kaydını izleyin (`UIScreen.capturedDidChangeNotification`) ve uygulama arka plana geçerken kart formunu gizleyin (uygulama değiştiricideki önizlemeye karşı).
- SDK, Masterpass'in döndüğü 3D adresini yalnızca `https` ise verir.
- Paywall ve Masterpass çağrılarında zaman aşımı vardır; ulaşılamayan bir sunucu ödeyiciyi bekletmez.
- Token ve oturum yalnızca bellekte tutulur, diske yazılmaz ve loglanmaz.
- `PaywallSdk.setNetworkListener(_:)` SDK'nın HTTP trafiğini hata ayıklama için dinler ve yalnızca simülatörde ya da Xcode'dan kurulan geliştirme build'inde çalışır; App Store ve TestFlight build'inde kurulmaz (`false` döner).

## 1.x sürümünden geçiş

2.0, 1.x'in public API'sini kaldırır; uygulamanızdaki 1.x çağrılarını aşağıdaki karşılıklarıyla değiştirin. Güvenli giriş alanları aynen kalır. Paywall'ın 1.x servisleri çalışmaya devam eder.

| Konu | 1.x | 2.0 |
|---|---|---|
| Başlatma | `PaywallSdk.initPaywallSdk(...)`, sonra `providers.masterpass.initialize()` | `PaywallSdk.create(environment:token:language:)` |
| Hesap ve kartlar | `providers.masterpass.getCardList(...)` | `sdk.masterpass.getAccount()` |
| Ödeme başlatma | `payment.initPayment`, `payment.initWithRegisteredCard`, `payment.registerAndPurchase`; tutar uygulamadan | `sdk.masterpass.pay(PayParams(...))`; tutar intent'te |
| Doğrulama | `SdkResponse` durumuna göre ayrı dallar, `providers.masterpass.verifyOtp(...)` | Adımın durumu, `otp.submit(code)` |
| Kodu yeniden gönderme | `providers.masterpass.resendOtp()` | `otp.resend()` |
| Hesap bağlama, kart ekleme, kart silme | `linkMerchant`, `addCard`, `deleteCard` | `link()`, `addCard(AddCardParams(...))`, `removeCard(RemoveCardParams(...))` |
| Hesap bilgisi parametreleri | `accountKey`, `userId`, `requestReferenceNumber` fonksiyonlara verilirdi | Verilmez; temp token'daki oturumdan okunur |
| Kart bilgisi Paywall'a | `PaymentInitCard` (BIN, maskeli numara) uygulamadan | SDK kendisi gönderir |
| Commit | `masterpass/payment/commit` (`SessionId`, `MasterpassPaymentId`) ya da AutoCommit | Aynı servis ve gövde; değerler `.readyToCommit` adımının `commit`'inden gelir. AutoCommit yok |
| Ön provizyon | Yok | Intent'te `HalfPayment` |
| Yeni kartı kaydetme | `payment.registerAndPurchase` | `pay` içinde `.new(card:save:)` |
| 3D | `WKWebView`'da `redirectUrl` | `.redirect3d`: `redirect(from:)` ya da `url` |
| Hata modeli | `SdkResponse` (`status`, `errorCode`, `providerMeta`) | Adım (`.failed`: `code`, `retryable`) ya da `PaywallSdkError` |
| Log seviyesi | `initPaywallSdk(logLevel:)` | Kaldırıldı |

Sunucunuzda yeni iş: intent uç noktası, 3D öncesi commit değerlerini kaydeden uç nokta ve commit'ten sonra ödemenin siparişe karşı doğrulanması.

## Yayın öncesi kontrol listesi

- [ ] Tutar ve taksit sunucuda belirleniyor; uygulamadan gelen tutar kullanılmıyor.
- [ ] Dönüş adresleri ve ürünler sunucudan geliyor; uygulamada oluşturulmuyor.
- [ ] Private anahtar yalnızca sunucuda; uygulamada yok.
- [ ] Sipariş yalnızca commit cevabı `Result: true` ise onaylanıyor.
- [ ] Commit'ten sonra ödeme `private/query/v2` ile siparişe karşı doğrulanıyor (sipariş kodu ve tutar).
- [ ] Onay uç noktası ile 3D dönüş adresi aynı fonksiyonu çağırıyor.
- [ ] 3D'den önce `commit` sunucuya kaydediliyor; 3D dönüş adresi bu değerlerle commit ediyor.
- [ ] 3D dönüş sayfası ödeyiciyi uygulamaya geri getiriyor; uygulama sonucu sunucudan okuyor.
- [ ] Commit zaman aşımında, tekrar commit etmeden önce durum sorgulanıyor.
- [ ] `.failed` adımında `retryable` değerine göre yeniden deneme sunuluyor; her yeniden deneme yeni intent ile yapılıyor.
- [ ] Kart eklerken ve kartı kaydederek öderken Masterpass koşul kutusu gösteriliyor.
- [ ] Ödeme ekranları arka plana geçerken gizleniyor.
- [ ] Ön provizyon kullanılıyorsa her provizyon kapatılıyor ya da iptal ediliyor.
