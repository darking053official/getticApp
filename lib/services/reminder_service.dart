// ============================================================
// lib/services/reminder_service.dart
// (.txt olarak verildi. Projeye eklerken adını reminder_service.dart yapın.)
// Hatırlatıcılar: uygulama açıkken, hangi ekranda olunursa olunsun vakti gelince gösterilir.
// Liste SharedPreferences'ta saklanır. Arayüz ValueNotifier ile güncellenir.
// ============================================================

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'meet_service.dart' show appNavigatorKey;
import '../widgets/app_toast.dart';

class ReminderService {
  ReminderService._();
  static final ReminderService instance = ReminderService._();

  static const _key = 'board_reminders';

  /// Mevcut hatırlatıcılar, zamana göre sıralı: {'id', 'title', 'at'}
  final ValueNotifier<List<Map<String, dynamic>>> items =
      ValueNotifier<List<Map<String, dynamic>>>([]);

  Timer? _timer;

  /// Uygulama açılışında bir kez çağrılır
  Future<void> start() async {
    await _load();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => fireDue());
    fireDue();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    final list = raw == null
        ? <Map<String, dynamic>>[]
        : (jsonDecode(raw) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    _sort(list);
    items.value = list;
  }

  Future<void> _save(List<Map<String, dynamic>> list) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(list));
  }

  void _sort(List<Map<String, dynamic>> list) {
    list.sort((a, b) => DateTime.parse(a['at'] as String).compareTo(DateTime.parse(b['at'] as String)));
  }

  /// Yeni hatırlatıcı ekler
  Future<void> add(String title, DateTime at) async {
    final list = List<Map<String, dynamic>>.from(items.value)
      ..add({
        'id': DateTime.now().microsecondsSinceEpoch,
        'title': title,
        'at': at.toIso8601String(),
      });
    _sort(list);
    items.value = list;
    await _save(list);
  }

  /// Hatırlatıcıyı siler
  Future<void> remove(Map<String, dynamic> item) async {
    final list = List<Map<String, dynamic>>.from(items.value)
      ..removeWhere((e) => e['id'] == item['id']);
    items.value = list;
    await _save(list);
  }

  /// Vakti gelenleri gösterir ve listeden çıkarır
  Future<void> fireDue() async {
    final now = DateTime.now();
    final list = items.value;
    final due = list.where((e) => DateTime.parse(e['at'] as String).isBefore(now)).toList();
    if (due.isEmpty) return;

    final remaining = list.where((e) => !due.contains(e)).toList();
    items.value = remaining;
    await _save(remaining);

    final ctx = appNavigatorKey.currentContext;
    if (ctx == null) return;
    for (final d in due) {
      AppToast.show(ctx, 'Hatırlatıcı: ${d['title']}', icon: Icons.alarm);
    }
  }
}