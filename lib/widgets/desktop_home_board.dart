// ============================================================
// lib/widgets/desktop_home_board.dart
// (.txt olarak verildi. Projeye eklerken adını desktop_home_board.dart yapın.)
//
// PC (geniş ekran) düzeni için:
//  - DesktopSelection: sol listede seçilen sohbeti sağ panelde açar
//  - DesktopHomeBoard: hiçbir sohbet seçili değilken sağ panelde widget panosu
//    Widget'lar: Saat, Hatırlatıcılar, Hızlı not. Hangileri görüneceği seçilebilir.
// Hatırlatıcılar uygulama açıkken kontrol edilir (masaüstünde zamanlanmış bildirim
// tüm platformlarda desteklenmediği için).
// ============================================================

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/theme.dart';
import '../models/profile.dart';
import '../services/friend_service.dart';
import '../services/reminder_service.dart';
import 'app_toast.dart';
import 'group_avatar.dart';
import '../core/design_tokens.dart';

/// Geniş ekran (PC) mı?
bool isWideLayout(BuildContext context) => MediaQuery.of(context).size.width > 900;

/// Sağ panelde açılacak sohbet
class DesktopChat {
  final String conversationId;
  final Profile otherUser;
  final bool isGroup;
  final String? groupName;
  final String? groupCreatedBy;
  const DesktopChat({
    required this.conversationId,
    required this.otherUser,
    this.isGroup = false,
    this.groupName,
    this.groupCreatedBy,
  });
}

class DesktopSelection {
  DesktopSelection._();
  static final ValueNotifier<DesktopChat?> current = ValueNotifier<DesktopChat?>(null);
  static void open(DesktopChat chat) => current.value = chat;
  static void clear() => current.value = null;
}

class _WidgetIds {
  static const clock = 'clock';
  static const reminders = 'reminders';
  static const notes = 'notes';
  static const todo = 'todo';
  static const recent = 'recent';
  static const requests = 'requests';
  static const stories = 'stories';
  static const all = [clock, reminders, notes, todo, recent, requests, stories];
  static const names = {
    clock: 'Saat ve tarih',
    reminders: 'Hatırlatıcılar',
    notes: 'Hızlı not',
    todo: 'Yapılacaklar',
    recent: 'Son sohbetler',
    requests: 'Arkadaş istekleri',
    stories: 'Durum',
  };
}

class DesktopHomeBoard extends StatefulWidget {
  const DesktopHomeBoard({super.key});

  @override
  State<DesktopHomeBoard> createState() => _DesktopHomeBoardState();
}

class _DesktopHomeBoardState extends State<DesktopHomeBoard> {
  static const _prefsKey = 'board_widgets';
  List<String> _enabled = List<String>.from(_WidgetIds.all);

  @override
  void initState() {
    super.initState();
    _loadEnabled();
  }

  Future<void> _loadEnabled() async {
    final p = await SharedPreferences.getInstance();
    final saved = p.getStringList(_prefsKey);
    if (mounted && saved != null) setState(() => _enabled = saved);
  }

  Future<void> _saveEnabled(List<String> list) async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_prefsKey, list);
  }

  void _openPicker() {
    final c = context.appColors;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: c.surface,
          title: Text('Pano widget\'ları', style: TextStyle(color: c.textPrimary)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: _WidgetIds.all.map((id) {
              return CheckboxListTile(
                activeColor: c.primary,
                contentPadding: EdgeInsets.zero,
                title: Text(_WidgetIds.names[id]!, style: TextStyle(color: c.textPrimary)),
                value: _enabled.contains(id),
                onChanged: (v) {
                  setD(() {});
                  setState(() {
                    if (v == true) {
                      _enabled = [..._enabled, id];
                    } else {
                      _enabled = _enabled.where((e) => e != id).toList();
                    }
                  });
                  _saveEnabled(_enabled);
                },
              );
            }).toList(),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tamam')),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final ordered = _WidgetIds.all.where(_enabled.contains).toList();

    return Container(
      color: c.background,
      padding: const EdgeInsets.all(AppSpace.s24),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('Pano',
                    style: TextStyle(color: c.textPrimary, fontSize: AppFont.f22, fontWeight: FontWeight.w800)),
                const Spacer(),
                IconButton(
                  tooltip: 'Widget ekle / kaldır',
                  onPressed: _openPicker,
                  icon: Icon(Icons.widgets_outlined, color: c.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s4),
            Text('Bir sohbet seçin ya da panoyu kullanın.',
                style: TextStyle(color: c.textSecondary, fontSize: AppFont.f13)),
            const SizedBox(height: AppSpace.s18),
            if (ordered.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Center(
                  child: Text('Panoda widget yok. Sağ üstteki simgeyle ekleyebilirsiniz.',
                      style: TextStyle(color: c.textSecondary)),
                ),
              ),
            LayoutBuilder(builder: (ctx, cons) {
            final cols = cons.maxWidth > 720 ? 2 : 1;
            return GridView(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                crossAxisSpacing: 16,
                mainAxisSpacing: 16,
                mainAxisExtent: 232,
              ),
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: ordered.map((id) {
                switch (id) {
                  case _WidgetIds.clock:
                    return const _BoardCard(child: _ClockWidget());
                  case _WidgetIds.reminders:
                    return const _BoardCard(child: _RemindersWidget());
                  case _WidgetIds.notes:
                    return const _BoardCard(child: _NotesWidget());
                  case _WidgetIds.todo:
                    return const _BoardCard(child: _TodoWidget());
                  case _WidgetIds.recent:
                    return const _BoardCard(child: _RecentChatsWidget());
                  case _WidgetIds.requests:
                    return const _BoardCard(child: _RequestsWidget());
                  case _WidgetIds.stories:
                    return const _BoardCard(child: _StoriesWidget());
                  default:
                    return const SizedBox.shrink();
                }
              }).toList(),
            );
            }),
          ],
        ),
      ),
    );
  }
}

/// Pano kartı: ortak çerçeve
class _BoardCard extends StatelessWidget {
  final Widget child;
  const _BoardCard({required this.child});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.s16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.border),
      ),
      child: child,
    );
  }
}

// ---------- Saat ----------
class _ClockWidget extends StatefulWidget {
  const _ClockWidget();

  @override
  State<_ClockWidget> createState() => _ClockWidgetState();
}

class _ClockWidgetState extends State<_ClockWidget> {
  Timer? _t;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(width: 28, height: 3, decoration: BoxDecoration(color: c.primary, borderRadius: AppR.r6)),
        const SizedBox(height: AppSpace.s8),
        Text('SAAT', style: TextStyle(color: c.textSecondary, fontSize: AppFont.f11, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
        const SizedBox(height: AppSpace.s8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(DateFormat('HH:mm').format(_now),
                style: TextStyle(color: c.textPrimary, fontSize: AppFont.f44, fontWeight: FontWeight.w800)),
            const SizedBox(width: AppSpace.s4),
            Text(DateFormat('ss').format(_now),
                style: TextStyle(color: c.textSecondary, fontSize: AppFont.f18, fontWeight: FontWeight.w600)),
          ],
        ),
        Text(DateFormat('d MMMM yyyy, EEEE', 'tr_TR').format(_now),
            style: TextStyle(color: c.textSecondary, fontSize: AppFont.f14)),
      ],
    );
  }
}

// ---------- Hatırlatıcılar ----------
class _RemindersWidget extends StatefulWidget {
  const _RemindersWidget();

  @override
  State<_RemindersWidget> createState() => _RemindersWidgetState();
}

class _RemindersWidgetState extends State<_RemindersWidget> {
  /// Tarih/saat seçicilerine uygulama renklerini ve Türkçe etiketleri verir
  Widget _pickerTheme(BuildContext ctx, Widget? child) {
    final c = ctx.appColors;
    final base = Theme.of(ctx);
    return Theme(
      data: base.copyWith(
        colorScheme: base.colorScheme.copyWith(
          primary: c.primary,
          onPrimary: Colors.white,
          surface: c.surface,
          onSurface: c.textPrimary,
        ),
        dialogBackgroundColor: c.surface,
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(foregroundColor: c.primary),
        ),
      ),
      child: child ?? const SizedBox.shrink(),
    );
  }

  Future<DateTime?> _pickDate(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    return showDatePicker(
      context: context,
      initialDate: today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 730)),
      locale: const Locale('tr'),
      helpText: 'TARİH SEÇİN',
      cancelText: 'Vazgeç',
      confirmText: 'Tamam',
      builder: _pickerTheme,
    );
  }

  Future<TimeOfDay?> _pickTime(DateTime now) {
    return showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: now.hour, minute: (now.minute + 5) % 60),
      helpText: 'SAAT SEÇİN',
      cancelText: 'Vazgeç',
      confirmText: 'Tamam',
      builder: _pickerTheme,
    );
  }

  Future<String?> _askTitle() async {
    final c = context.appColors;
    final ctl = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text('Hatırlatıcı', style: TextStyle(color: c.textPrimary)),
        content: TextField(
          controller: ctl,
          autofocus: true,
          style: TextStyle(color: c.textPrimary),
          decoration: const InputDecoration(hintText: 'Ne hatırlatılsın?'),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctl.text.trim()),
            child: Text('Ekle', style: TextStyle(color: c.primary)),
          ),
        ],
      ),
    );
    ctl.dispose();
    return result;
  }

  Future<void> _add() async {
    final now = DateTime.now();
    final date = await _pickDate(now);
    if (date == null || !mounted) return;
    final time = await _pickTime(now);
    if (time == null || !mounted) return;

    final at = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (!at.isAfter(DateTime.now())) {
      AppToast.show(context, 'Geçmiş bir zaman seçemezsiniz', isError: true);
      return;
    }
    final title = await _askTitle();
    if (title == null || title.isEmpty || !mounted) return;

    await ReminderService.instance.add(title, at);
    if (!mounted) return;
    AppToast.show(
      context,
      'Hatırlatıcı kuruldu: ${DateFormat('d MMMM, HH:mm', 'tr_TR').format(at)}',
      icon: Icons.alarm_on,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final fmt = DateFormat('d MMMM, HH:mm', 'tr_TR');
    return ValueListenableBuilder<List<Map<String, dynamic>>>(
      valueListenable: ReminderService.instance.items,
      builder: (context, items, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('HATIRLATICILAR',
                    style: TextStyle(
                        color: c.textSecondary,
                        fontSize: AppFont.f11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2)),
                const Spacer(),
                IconButton(
                  tooltip: 'Hatırlatıcı ekle',
                  visualDensity: VisualDensity.compact,
                  onPressed: _add,
                  icon: Icon(Icons.add_circle_outline, color: c.primary),
                ),
              ],
            ),
            if (items.isEmpty)
              _emptyHint(c, Icons.alarm_off_outlined, 'Yaklaşan hatırlatıcı yok'),
            for (final e in items)
              Container(
                margin: const EdgeInsets.only(bottom: AppSpace.s8),
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.s12, vertical: AppSpace.s10),
                decoration: BoxDecoration(
                  color: c.surfaceVariant,
                  borderRadius: AppR.r12,
                ),
                child: Row(
                  children: [
                    Icon(Icons.alarm, color: c.primary, size: 18),
                    const SizedBox(width: AppSpace.s10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(e['title'].toString(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600)),
                          Text(fmt.format(DateTime.parse(e['at'] as String).toLocal()),
                              style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12)),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Sil',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => ReminderService.instance.remove(e),
                      icon: Icon(Icons.close, color: c.textSecondary, size: 18),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

// ---------- Hızlı not ----------
class _NotesWidget extends StatefulWidget {
  const _NotesWidget();

  @override
  State<_NotesWidget> createState() => _NotesWidgetState();
}

class _NotesWidgetState extends State<_NotesWidget> {
  static const _key = 'board_note';
  final _ctl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    _ctl.text = p.getString(_key) ?? '';
  }

  Future<void> _save(String v) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, v);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('HIZLI NOT',
            style: TextStyle(color: c.textSecondary, fontSize: AppFont.f11, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
        const SizedBox(height: AppSpace.s8),
        TextField(
          controller: _ctl,
          maxLines: 8,
          minLines: 5,
          onChanged: _save,
          style: TextStyle(color: c.textPrimary, height: 1.4),
          decoration: InputDecoration(
            hintText: 'Bir şeyler yaz...',
            hintStyle: TextStyle(color: c.textSecondary),
            border: InputBorder.none,
            filled: false,
          ),
        ),
      ],
    );
  }
}

// ---------- Yapılacaklar ----------
class _TodoWidget extends StatefulWidget {
  const _TodoWidget();

  @override
  State<_TodoWidget> createState() => _TodoWidgetState();
}

class _TodoWidgetState extends State<_TodoWidget> {
  static const _key = 'board_todos';
  List<Map<String, dynamic>> _items = [];
  final _ctl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    final list = raw == null
        ? <Map<String, dynamic>>[]
        : (jsonDecode(raw) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    if (mounted) setState(() => _items = list);
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(_items));
  }

  void _add(String text) {
    final t = text.trim();
    if (t.isEmpty) return;
    setState(() => _items.add({'t': t, 'd': false}));
    _ctl.clear();
    _save();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('YAPILACAKLAR',
            style: TextStyle(color: c.textSecondary, fontSize: AppFont.f11, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
        const SizedBox(height: AppSpace.s8),
        TextField(
          controller: _ctl,
          onSubmitted: _add,
          style: TextStyle(color: c.textPrimary),
          decoration: const InputDecoration(hintText: 'Yeni görev, Enter ile ekle', isDense: true),
        ),
        const SizedBox(height: AppSpace.s8),
        ..._items.map((e) => Row(
              children: [
                Checkbox(
                  value: e['d'] == true,
                  activeColor: c.primary,
                  visualDensity: VisualDensity.compact,
                  onChanged: (v) {
                    setState(() => e['d'] = v == true);
                    _save();
                  },
                ),
                Expanded(
                  child: Text(
                    e['t'].toString(),
                    style: TextStyle(
                      color: e['d'] == true ? c.textSecondary : c.textPrimary,
                      decoration: e['d'] == true ? TextDecoration.lineThrough : null,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.close, size: 18, color: c.textSecondary),
                  onPressed: () {
                    setState(() => _items.remove(e));
                    _save();
                  },
                ),
              ],
            )),
        if (_items.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s6),
            child: _emptyHint(c, Icons.inbox_outlined, 'Görev yok.'),
          ),
      ],
    );
  }
}

// ---------- Son sohbetler ----------
class _RecentChatsWidget extends StatefulWidget {
  const _RecentChatsWidget();

  @override
  State<_RecentChatsWidget> createState() => _RecentChatsWidgetState();
}

class _RecentChatsWidgetState extends State<_RecentChatsWidget> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await Supabase.instance.client.rpc('chat_list_summary');
      final list = (res as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .take(6)
          .toList();
      if (mounted) setState(() { _items = list; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _open(Map<String, dynamic> it) {
    final isGroup = it['is_group'] == true;
    final other = it['other_user'];
    final name = (it['group_name'] ?? (other is Map ? other['username'] : null) ?? 'Sohbet').toString();
    DesktopSelection.open(DesktopChat(
      conversationId: it['conversation_id'].toString(),
      otherUser: other is Map
          ? Profile.fromJson(Map<String, dynamic>.from(other))
          : Profile(id: '', username: name),
      isGroup: isGroup,
      groupName: isGroup ? name : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('SON SOHBETLER',
            style: TextStyle(color: c.textSecondary, fontSize: AppFont.f11, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
        const SizedBox(height: AppSpace.s8),
        if (_loading)
          const Padding(padding: EdgeInsets.all(AppSpace.s8), child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
        else if (_items.isEmpty)
          _emptyHint(c, Icons.inbox_outlined, 'Henüz sohbet yok.')
        else
          ..._items.map((it) {
            final isGroup = it['is_group'] == true;
            final other = it['other_user'];
            final name = (it['group_name'] ?? (other is Map ? other['username'] : null) ?? 'Sohbet').toString();
            return InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _open(it),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.s6),
                child: Row(
                  children: [
                    isGroup
                        ? GroupAvatar(path: it['group_avatar_url']?.toString(), radius: 16)
                        : _miniAvatar(c, (other is Map ? other['avatar_url'] : null)?.toString()),
                    const SizedBox(width: AppSpace.s10),
                    Expanded(
                      child: Text(name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}

// ---------- Arkadaş istekleri ----------
class _RequestsWidget extends StatefulWidget {
  const _RequestsWidget();

  @override
  State<_RequestsWidget> createState() => _RequestsWidgetState();
}

class _RequestsWidgetState extends State<_RequestsWidget> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await FriendService.instance.incoming();
      if (mounted) setState(() { _items = rows; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _respond(String id, bool accept) async {
    try {
      await FriendService.instance.respond(id, accept);
      _load();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('ARKADAŞ İSTEKLERİ',
            style: TextStyle(color: c.textSecondary, fontSize: AppFont.f11, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
        const SizedBox(height: AppSpace.s8),
        if (_loading)
          const Padding(padding: EdgeInsets.all(AppSpace.s8), child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
        else if (_items.isEmpty)
          _emptyHint(c, Icons.inbox_outlined, 'Bekleyen istek yok.')
        else
          ..._items.take(5).map((r) => Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.s4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text((r['username'] ?? '').toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600)),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Reddet',
                      onPressed: () => _respond(r['request_id'].toString(), false),
                      icon: Icon(Icons.close, color: c.danger, size: 18),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Kabul et',
                      onPressed: () => _respond(r['request_id'].toString(), true),
                      icon: Icon(Icons.check, color: c.online, size: 18),
                    ),
                  ],
                ),
              )),
      ],
    );
  }
}

// ---------- Durum özeti ----------
class _StoriesWidget extends StatefulWidget {
  const _StoriesWidget();

  @override
  State<_StoriesWidget> createState() => _StoriesWidgetState();
}

class _StoriesWidgetState extends State<_StoriesWidget> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await Supabase.instance.client.rpc('feed_stories');
      final list = (res as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (mounted) setState(() { _items = list; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final unseen = _items.where((e) => e['viewed'] != true).toList();
    final names = <String>{for (final e in unseen) (e['username'] ?? '').toString()}.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('DURUM',
            style: TextStyle(color: c.textSecondary, fontSize: AppFont.f11, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
        const SizedBox(height: AppSpace.s8),
        if (_loading)
          const Padding(padding: EdgeInsets.all(AppSpace.s8), child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
        else ...[
          Text('${unseen.length} yeni hikaye',
              style: TextStyle(color: c.textPrimary, fontSize: AppFont.f22, fontWeight: FontWeight.w800)),
          const SizedBox(height: AppSpace.s4),
          Text(
            names.isEmpty ? 'Arkadaşlarından yeni hikaye yok.' : names.take(4).join(', '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: c.textSecondary, fontSize: AppFont.f13),
          ),
        ],
      ],
    );
  }
}

/// Boş durum ipucu: ikon + kısa metin
Widget _emptyHint(AppColors c, IconData icon, String text) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
    child: Row(
      children: [
        Icon(icon, size: 18, color: c.textHint),
        const SizedBox(width: AppSpace.s8),
        Expanded(
          child: Text(text, style: TextStyle(color: c.textSecondary, fontSize: AppFont.f13)),
        ),
      ],
    ),
  );
}

/// Kişi avatarı: fotoğraf varsa onu, yoksa baş harfi gösterir
Widget _miniAvatar(AppColors c, String? url) {
  return CircleAvatar(
    radius: 16,
    backgroundColor: c.primary,
    backgroundImage: (url != null && url.isNotEmpty) ? CachedNetworkImageProvider(url) : null,
    child: (url == null || url.isEmpty)
        ? const Icon(Icons.person, size: 16, color: Colors.white)
        : null,
  );
}