// ------------------------------------------------------------
// GELİŞTİRİCİ İBARESİ: Bu dosya anbu141 <anbu141@disroot.org> tarafından
// Gettic projesi için geliştirilmiştir (Ocak 2027).
// LİSANS BİLDİRİSİ: Bu dosya, Gettic uygulamasının parçası olarak GNU Genel
// Kamu Lisansı v3.0 kapsamında dağıtılır; ayrıntılar için kök dizindeki
// LICENSE dosyasına bakın.
// ------------------------------------------------------------

// ============================================================
// lib/core/developers.dart
// Hakkında ekranında gösterilen geliştirici listesi.
// Tek kaynak: Ayarlar > Hakkında satırı ve Hakkında sayfası buradan okur.
// ============================================================

/// Bir geliştirici: görünen ad (kullanıcı adı) ve e-posta adresi.
class Developer {
  final String name;
  final String email;

  const Developer({required this.name, required this.email});

  /// Varsayılan mail uygulamasında yeni mesaj açan URI.
  Uri get mailto => Uri(scheme: 'mailto', path: email);

  /// Kartlarda gösterilen baş harf: "anbu141" -> "A".
  String get initials {
    final n = name.trim();
    return n.isEmpty ? '?' : n[0].toUpperCase();
  }

  /// Basit adres doğrulaması: boşluk yok, tek @, alan adında en az bir nokta.
  bool get hasValidEmail => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email);

  @override
  bool operator ==(Object other) =>
      other is Developer && other.name == name && other.email == email;

  @override
  int get hashCode => Object.hash(name, email);

  @override
  String toString() => 'Developer($name <$email>)';
}

/// Gettic'i geliştirenler. Sıra, ekranda görünen sıradır.
const List<Developer> kDevelopers = <Developer>[
  Developer(name: 'anbu141', email: 'anbu141@disroot.org'),
  Developer(name: 'darking053', email: 'darking053@protonmail.com'),
];

/// Ayarlar satırı alt yazısı için kısa özet: "anbu141, darking053".
String developerNamesSummary([List<Developer> developers = kDevelopers]) =>
    developers.map((d) => d.name).where((n) => n.trim().isNotEmpty).join(', ');
