// ============================================================
// lib/pages/legal_pages.dart
// (.txt olarak verildi. Projeye eklerken adını legal_pages.dart yapın.)
// Kullanım Şartları ve Gizlilik Politikası ekranları (uygulama içi metin).
// Bu metinler bir hukuk danışmanı tarafından gözden geçirilmelidir.
// ============================================================

import 'package:flutter/material.dart';

import '../core/theme.dart';

const String kLegalUpdated = '6 Aralık 2026';
const String kSupportMail = 'support@gettic.com.tr';

class LegalSection {
  final String title;
  final List<String> paragraphs;
  const LegalSection(this.title, this.paragraphs);
}

class LegalPage extends StatelessWidget {
  final String title;
  final List<LegalSection> sections;
  const LegalPage({super.key, required this.title, required this.sections});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Text(title),
        backgroundColor: c.background,
        elevation: 0,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Text('Son güncelleme: $kLegalUpdated',
                  style: TextStyle(color: c.textSecondary, fontSize: 12)),
              const SizedBox(height: 16),
              for (final s in sections) ...[
                Text(s.title,
                    style: TextStyle(color: c.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                for (final p in s.paragraphs)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(p,
                        style: TextStyle(color: c.textSecondary, fontSize: 14, height: 1.5)),
                  ),
                const SizedBox(height: 14),
              ],
              Text('Sorularınız için: $kSupportMail',
                  style: TextStyle(color: c.primary, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

class TermsPage extends StatelessWidget {
  const TermsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const LegalPage(
      title: 'Kullanım Şartları',
      sections: [
        LegalSection('1. Hizmet', [
          'Gettic; birebir ve grup mesajlaşması, medya paylaşımı, sesli ve görüntülü arama, Durum (hikaye) paylaşımı, şifre kasası ve notlar sunan bir uygulamadır.',
          'Hizmeti kullanarak bu şartları kabul etmiş olursunuz. Kabul etmiyorsanız hizmeti kullanmayın.',
        ]),
        LegalSection('2. Hesap', [
          'Hesap oluştururken doğru ve güncel bilgi vermelisiniz. Hesabınızın ve parolanızın güvenliğinden siz sorumlusunuz.',
          'Hesabınızın izinsiz kullanıldığını fark ederseniz derhal bize bildirin.',
        ]),
        LegalSection('3. Kabul edilemez kullanım', [
          'Taciz, tehdit, nefret söylemi, yasa dışı içerik, dolandırıcılık, istenmeyen toplu mesaj (spam), başkasını taklit etme ve zararlı yazılım paylaşımı yasaktır.',
          'Uygulamanın güvenliğini test etmek, açıkları istismar etmek, otomatik araçlarla kötüye kullanmak ve engelleme ya da şikayet özelliklerini kötüye kullanmak yasaktır.',
        ]),
        LegalSection('4. İçerik ve telif', [
          'Gönderdiğiniz mesaj, fotoğraf, video ve diğer içeriklerden siz sorumlusunuz. Paylaştığınız içerik üzerinde gerekli haklara sahip olmalısınız.',
          'Durum paylaşımlarında müzik kullanırken telif haklarına uymak sizin sorumluluğunuzdadır. Uygulamada yalnızca ticari kullanıma açık lisanslı parçalar listelenir.',
        ]),
        LegalSection('5. Engelleme, şikayet ve yaptırım', [
          'Kullanıcılar birbirini engelleyebilir ve şikayet edebilir. Bu şartları ihlal eden hesaplar uyarılabilir, kısıtlanabilir veya kapatılabilir.',
        ]),
        LegalSection('6. Hizmetin değişmesi', [
          'Hizmeti geliştirmek için özellikleri değiştirebilir, ekleyebilir ya da kaldırabiliriz. Önemli değişiklikleri uygulama içinden duyururuz.',
          'Hizmet her zaman kesintisiz ya da hatasız olmayabilir.',
        ]),
        LegalSection('7. Sorumluluk sınırı', [
          'Hizmet "olduğu gibi" sunulur. Yasaların izin verdiği ölçüde, dolaylı zararlardan ve kullanıcıların birbirine verdiği zararlardan sorumlu değiliz.',
        ]),
        LegalSection('8. Hesabın kapatılması', [
          'Hesabınızı istediğiniz zaman kapatabilirsiniz. Bu şartların ihlali durumunda hesabınızı kapatma hakkımız saklıdır.',
        ]),
        LegalSection('9. Uygulanacak hukuk', [
          'Bu şartlar Türkiye Cumhuriyeti hukukuna tabidir. Uyuşmazlıklarda İstanbul mahkemeleri ve icra daireleri yetkilidir.',
        ]),
      ],
    );
  }
}

class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const LegalPage(
      title: 'Gizlilik Politikası',
      sections: [
        LegalSection('1. Topladığımız bilgiler', [
          'Hesap bilgileri: e-posta adresi, kullanıcı adı, isteğe bağlı ad ve profil fotoğrafı, durum metni.',
          'Uçtan uca şifreli veriler: mesaj içerikleri, medya ve notlar. Bunlar cihazınızda şifrelenir. Sunucumuz bu içerikleri okuyamaz.',
          'Üst veriler: kimin kime, ne zaman mesaj gönderdiği, mesaj türü ve dosya boyutu. Bu bilgiler sunucuda tutulur.',
          'Arama kayıtları: kimin kimi aradığı, zamanı ve süresi. Görüşme içeriği kaydedilmez.',
          'Teknik bilgiler: bildirim belirteci, uygulama sürümü ve hata kayıtları.',
        ]),
        LegalSection('2. Şifreleme ve anahtarlar', [
          'Cihaz anahtarlarınız cihazınızda üretilir ve güvenli depoda tutulur. Özel anahtarlarınız sunucuya gönderilmez.',
          'Anahtar yedeği yalnızca sizin belirlediğiniz yedek parolasıyla şifrelenir. Yedek parolanızı biz saklamayız. Parolanızı unutursanız yedeğinizi kurtaramayız.',
        ]),
        LegalSection('3. Kullanım amaçları', [
          'Hizmeti sağlamak, bildirim göndermek, hesabınızı güvenli tutmak, kötüye kullanımı ve dolandırıcılığı önlemek, şikayetleri incelemek ve yasal yükümlülüklerimizi yerine getirmek için kişisel veri kullanırız.',
        ]),
        LegalSection('4. Üçüncü taraf hizmetler', [
          'Supabase: veritabanı, kimlik doğrulama ve dosya depolama altyapısı.',
          'OneSignal: uygulama bildirimleri.',
          'Cloudflare Turnstile: giriş ve kayıtta bot koruması.',
          'KLIPY: GIF arama hizmeti.',
          'Audius: Durum paylaşımında seçtiğiniz müziklerin akışı. Bu hizmete aktarılan veri, müziği çalmak için gereken sınırlı bilgilerdir.',
          'Bu hizmetler kendi gizlilik politikalarına tabidir. Verileriniz yalnızca hizmetin çalışması için gerekli ölçüde paylaşılır.',
        ]),
        LegalSection('5. Saklama süreleri', [
          'Hesabınız açık olduğu sürece hesap bilgileriniz saklanır.',
          'Durum paylaşımları 24 saat sonra kullanıcılara gösterilmez ve kaldırılır.',
          'Kaybolan mesajlar, belirlediğiniz süre dolunca silinir.',
          'Şikayet kayıtları, inceleme ve yasal yükümlülükler için makul süre saklanır.',
        ]),
        LegalSection('6. Haklarınız', [
          'Kişisel verilerinize erişme, düzeltilmesini isteme, silinmesini isteme ve işlenmesine itiraz etme hakkına sahipsiniz (6698 sayılı Kişisel Verilerin Korunması Kanunu kapsamında).',
          'Taleplerinizi $kSupportMail adresine iletebilirsiniz.',
        ]),
        LegalSection('7. Çocuklar', [
          'Gettic, 13 yaş altındaki çocuklara yönelik değildir. Bu yaştaki bir çocuğun verisini fark edersek hesabı kaldırırız.',
        ]),
        LegalSection('8. Politika değişiklikleri', [
          'Bu politikayı güncelleyebiliriz. Önemli değişiklikleri uygulama içinden duyururuz.',
        ]),
      ],
    );
  }
}