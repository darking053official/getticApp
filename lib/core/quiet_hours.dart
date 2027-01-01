// ------------------------------------------------------------
// GELİŞTİRİCİ İBARESİ: Bu dosya anbu141 <anbu141@disroot.org> tarafından
// Gettic projesi için geliştirilmiştir (Ocak 2027).
// LİSANS BİLDİRİSİ: Bu dosya, Gettic uygulamasının parçası olarak GNU Genel
// Kamu Lisansı v3.0 kapsamında dağıtılır; ayrıntılar için kök dizindeki
// LICENSE dosyasına bakın.
// ------------------------------------------------------------

// ============================================================
// lib/core/quiet_hours.dart
// Sessiz saatler: bu saat aralığında yeni mesaj bildirimleri gösterilmez.
// Gelen arama ve cevapsız arama bildirimleri zaman kritik olduğu için etkilenmez.
// Saf Dart; AppSettings'de üç alan olarak saklanır (enabled, start, end).
// ============================================================

class QuietHours {
  static const int minutesPerDay = 24 * 60;

  static const int defaultStart = 22 * 60; // 22:00
  static const int defaultEnd = 8 * 60; // 08:00

  final bool enabled;

  /// Gece yarısından dakika cinsinden başlangıç (0..1439).
  final int startMinute;

  /// Gece yarısından dakika cinsinden bitiş (0..1439). Başlangıçtan küçükse
  /// aralık gece yarısını aşar (ör. 22:00 – 08:00).
  final int endMinute;

  const QuietHours({
    this.enabled = false,
    this.startMinute = defaultStart,
    this.endMinute = defaultEnd,
  });

  static const QuietHours defaults = QuietHours();

  /// Aralık gece yarısını aşıyor mu? (ör. 22:00 – 08:00)
  bool get crossesMidnight => startMinute > endMinute;

  /// Başlangıç ve bitiş aynıysa aralık yoktur; hiçbir zaman etkin olmaz.
  bool get isEmpty => startMinute == endMinute;

  bool get isNotEmpty => !isEmpty;

  /// [t] anı sessiz saatlerin içinde mi? Başlangıç dahil, bitiş hariç.
  bool isActiveAt(DateTime t) {
    if (!enabled || isEmpty) return false;
    final m = t.hour * 60 + t.minute;
    if (crossesMidnight) return m >= startMinute || m < endMinute;
    return m >= startMinute && m < endMinute;
  }

  /// Dakikayı "HH:MM" yazar. Negatif veya günü aşan değerler gün içine indirilir.
  static String formatMinute(int minute) {
    final m = ((minute % minutesPerDay) + minutesPerDay) % minutesPerDay;
    final h = (m ~/ 60).toString().padLeft(2, '0');
    final mm = (m % 60).toString().padLeft(2, '0');
    return '$h:$mm';
  }

  /// "22:00 – 08:00"
  String get label => '${formatMinute(startMinute)} – ${formatMinute(endMinute)}';

  QuietHours copyWith({bool? enabled, int? startMinute, int? endMinute}) => QuietHours(
        enabled: enabled ?? this.enabled,
        startMinute: startMinute ?? this.startMinute,
        endMinute: endMinute ?? this.endMinute,
      );

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'start': startMinute,
        'end': endMinute,
      };

  /// JSON'u okur. Alan eksik ya da aralık dışıysa [fallback] değerini kullanır.
  factory QuietHours.fromJson(Object? raw, {QuietHours fallback = defaults}) {
    if (raw is! Map) return fallback;
    int minute(Object? v, int dflt) =>
        v is num && v >= 0 && v < minutesPerDay && v == v.round() ? v.toInt() : dflt;
    return QuietHours(
      enabled: raw['enabled'] is bool ? raw['enabled'] as bool : fallback.enabled,
      startMinute: minute(raw['start'], fallback.startMinute),
      endMinute: minute(raw['end'], fallback.endMinute),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is QuietHours &&
      other.enabled == enabled &&
      other.startMinute == startMinute &&
      other.endMinute == endMinute;

  @override
  int get hashCode => Object.hash(enabled, startMinute, endMinute);

  @override
  String toString() => 'QuietHours(${enabled ? 'on' : 'off'}, $label)';
}
