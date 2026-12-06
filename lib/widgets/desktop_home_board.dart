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
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/theme.dart';
import '../models/profile.dart';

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
  static const all = [clock, reminders, notes];
  static const names = {
    clock: 'Saat ve tarih',
    reminders: 'Hatırlatıcılar',
    notes: 'Hızlı not',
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
      padding: const EdgeInsets.all(24),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('Pano',
                    style: TextStyle(color: c.textPrimary, fontSize: 22, fontWeight: FontWeight.w800)),
                const Spacer(),
                IconButton(
                  tooltip: 'Widget ekle / kaldır',
                  onPressed: _openPicker,
                  icon: Icon(Icons.widgets_outlined, color: c.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text('Bir sohbet seçin ya da panoyu kullanın.',
                style: TextStyle(color: c.textSecondary, fontSize: 13)),
            const SizedBox(height: 18),
            if (ordered.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Center(
                  child: Text('Panoda widget yok. Sağ üstteki simgeyle ekleyebilirsiniz.',
                      style: TextStyle(color: c.textSecondary)),
                ),
              ),
            Wrap(
              spacing: 16,
              runSpacing: 16,
              children: ordered.map((id) {
                switch (id) {
                  case _WidgetIds.clock:
                    return const _BoardCard(width: 300, child: _ClockWidget());
                  case _WidgetIds.reminders:
                    return const _BoardCard(width: 340, child: _RemindersWidget());
                  case _WidgetIds.notes:
                    return const _BoardCard(width: 300, child: _NotesWidget());
                  default:
                    return const SizedBox.shrink();
                }
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pano kartı: ortak çerçeve
class _BoardCard extends StatelessWidget {
  final double width;
  final Widget child;
  const _BoardCard({required this.width, required this.child});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Container(
      width: width,
      padding: const EdgeInsets.all(16),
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
        Text('SAAT', style: TextStyle(color: c.textSecondary, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
        const SizedBox(height: 8),
        Text(DateFormat('HH:mm:ss').format(_now),
            style: TextStyle(color: c.textPrimary, fontSize: 44, fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()])),
        const SizedBox(height: 6),
        Text(DateFormat('d MMMM yyyy, EEEE', 'tr_TR').format(_now),
            style: TextStyle(color: c.textSecondary, fontSize: 14)),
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
  static const _key = 'board_reminders';
  List<Map<String, dynamic>> _items = [];
  Timer? _check;

  @override
  void initState() {
    super.initState();
    _load();
    _check = Timer.periodic(const Duration(seconds: 20), (_) => _fireDue());
  }

  @override
  void dispose() {
    _check?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    final list = raw == null
        ? <Map<String, dynamic>>[]
        : (jsonDecode(raw) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    if (!mounted) return;
    setState(() => _items = list);
    _fireDue();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(_items));
  }

  /// Zamanı gelen hatırlatıcıları gösterir ve listeden çıkarır
  void _fireDue() {
    if (!mounted) return;
    final now = DateTime.now();
    final due = _items.where((e) => DateTime.parse(e['at'] as String).isBefore(now)).toList();
    if (due.isEmpty) return;
    setState(() => _items.removeWhere((e) => due.contains(e)));
    _save();
    for (final d in due) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Hatırlatıcı: ${d['title']}'), duration: const Duration(seconds: 8)),
      );
    }
  }

  Future<void> _add() async {
    final c = context.appColors;
    final ctl = TextEditingController();
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 730)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: now.hour, minute: (now.minute + 5) % 60),
    );
    if (time == null || !mounted) return;
    final at = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (!at.isAfter(DateTime.now())) return;

    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text('Hatırlatıcı', style: TextStyle(color: c.textPrimary)),
        content: TextField(
          controller: ctl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Ne hatırlatılsın?'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctl.text.trim()),
            child: const Text('Ekle'),
          ),
        ],
      ),
    );
    if (title == null || title.isEmpty || !mounted) return;
    setState(() {
      _items.add({'title': title, 'at': at.toIso8601String()});
      _items.sort((a, b) => a['at'].toString().compareTo(b['at'].toString()));
    });
    _save();
  }

  void _remove(Map<String, dynamic> item) {
    setState(() => _items.remove(item));
    _save();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final fmt = DateFormat('d MMM HH:mm', 'tr_TR');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('HATIRLATICILAR',
                style: TextStyle(color: c.textSecondary, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
            const Spacer(),
            IconButton(
              tooltip: 'Hatırlatıcı ekle',
              visualDensity: VisualDensity.compact,
              onPressed: _add,
              icon: Icon(Icons.add_circle_outline, color: c.primary),
            ),
          ],
        ),
        if (_items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text('Yaklaşan hatırlatıcı yok.', style: TextStyle(color: c.textSecondary, fontSize: 13)),
          ),
        ..._items.map((e) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: c.surfaceVariant,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.alarm, color: c.primary, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(e['title'].toString(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600)),
                        Text(fmt.format(DateTime.parse(e['at'] as String).toLocal()),
                            style: TextStyle(color: c.textSecondary, fontSize: 12)),
                      ],
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _remove(e),
                    icon: Icon(Icons.close, color: c.textSecondary, size: 18),
                  ),
                ],
              ),
            )),
      ],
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
            style: TextStyle(color: c.textSecondary, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
        const SizedBox(height: 8),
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