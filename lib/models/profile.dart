// lib/models/profile.dart
// (.txt olarak verildi. Projeye eklerken adını profile.dart yapın.)
// status: çevrimiçi bilgisi (online/offline). mode: kullanıcının seçtiği durum modu.

class Profile {
  final String id;
  final String username;
  final String? fullName; // Bio/Hakkımda
  final String? avatarUrl;
  final String status; // presence: "online" | "offline" | "away" | "busy"
  final String? statusText; // kullanıcının yazdığı durum metni (status_text)
  final int? shortId; // kısa numara: <@12> biçiminde paylaşılır
  final String mode; // "active" | "idle" | "dnd"
  final String role; // "user" | "admin"
  final bool banned;
  final bool showOnlineStatus;
  final bool showLastSeen;
  final DateTime? lastSeenAt;
  final DateTime? createdAt;
  final String? gameName; // elle belirlenen oyun adı (game_name)
  final DateTime? gameStartedAt; // oyuna başlama zamanı (game_started_at)
  final bool showActivity; // oyun etkinliğini göster (show_activity)

  /// "Oynuyor: X · 20 dk" metni; gösterilmemeli ya da oyun yoksa null
  String? get activityText {
    final name = gameName;
    if (!showActivity || name == null || name.isEmpty) return null;
    final started = gameStartedAt;
    if (started == null) return 'Oynuyor: $name';
    final mins = DateTime.now().toUtc().difference(started.toUtc()).inMinutes;
    final dur = mins < 60 ? '$mins dk' : '${mins ~/ 60} sa ${mins % 60} dk';
    return 'Oynuyor: $name · $dur';
  }

  Profile({
    required this.id,
    required this.username,
    this.fullName,
    this.avatarUrl,
    this.status = 'offline',
    this.statusText,
    this.shortId,
    this.mode = 'active',
    this.role = 'user',
    this.banned = false,
    this.showOnlineStatus = true,
    this.showLastSeen = true,
    this.lastSeenAt,
    this.createdAt,
    this.gameName,
    this.gameStartedAt,
    this.showActivity = true,
  });

  factory Profile.fromJson(Map<String, dynamic> json) {
    return Profile(
      id: json['id']?.toString() ?? '',
      username: (json['username'] as String?) ?? 'Kullanıcı',
      fullName: json['full_name'] as String?,
      avatarUrl: json['avatar_url'] as String?,
      statusText: json['status_text'] as String?,
      shortId: (json['short_id'] as num?)?.toInt(),
      status: (json['status'] as String?)?.isNotEmpty == true
          ? json['status'] as String
          : 'offline',
      mode: (json['mode'] as String?)?.isNotEmpty == true
          ? json['mode'] as String
          : 'active',
      role: (json['role'] as String?) ?? 'user',
      banned: json['banned'] == true,
      showOnlineStatus:
          _parseBool(json['show_online_status'], defaultValue: true),
      showLastSeen: _parseBool(json['show_last_seen'], defaultValue: true),
      lastSeenAt: json['last_seen_at'] != null
          ? DateTime.tryParse(json['last_seen_at'].toString())
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
      gameName: json['game_name'] as String?,
      gameStartedAt: json['game_started_at'] != null
          ? DateTime.tryParse(json['game_started_at'].toString())
          : null,
      showActivity: json['show_activity'] != false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'username': username,
      'full_name': fullName,
      'avatar_url': avatarUrl,
      'status': status,
      'mode': mode,
      'show_online_status': showOnlineStatus,
      'show_last_seen': showLastSeen,
      'last_seen_at': lastSeenAt?.toIso8601String(),
      'created_at': createdAt?.toIso8601String(),
    };
  }

  Profile copyWith({
    String? id,
    String? username,
    String? fullName,
    String? avatarUrl,
    String? status,
    String? mode,
    bool? showOnlineStatus,
    bool? showLastSeen,
    DateTime? lastSeenAt,
    DateTime? createdAt,
  }) {
    return Profile(
      id: id ?? this.id,
      username: username ?? this.username,
      fullName: fullName ?? this.fullName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      status: status ?? this.status,
      mode: mode ?? this.mode,
      showOnlineStatus: showOnlineStatus ?? this.showOnlineStatus,
      showLastSeen: showLastSeen ?? this.showLastSeen,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  /// Çevrimiçi: durum 'online' ve son 90 saniye içinde kalp atışı var
  bool get isOnline {
    if (status != 'online' || lastSeenAt == null) return false;
    return DateTime.now().toUtc().difference(lastSeenAt!.toUtc()) < const Duration(seconds: 90);
  }

  String get initial =>
      username.isNotEmpty ? username[0].toUpperCase() : '?';

  /// Durum modunun Türkçe adı.
  String get modeLabel {
    switch (mode) {
      case 'idle':
        return 'Boşta';
      case 'dnd':
        return 'Rahatsız etmeyin';
      default:
        return 'Aktif';
    }
  }

  static bool _parseBool(dynamic value, {bool defaultValue = true}) {
    if (value == null) return defaultValue;
    if (value is bool) return value;
    if (value is int) return value == 1;
    if (value is String) {
      return value.toLowerCase() == 'true' || value == '1';
    }
    return defaultValue;
  }
}