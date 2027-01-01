// ============================================================
// lib/services/meet_push_handler.dart
// (.txt olarak verildi. Projeye eklerken adını meet_push_handler.dart yapın.)
//
// OneSignal bildirimine tıklama ve bildirim düğmeleri (Cevapla / Reddet).
// main.dart içinde OneSignal başlatıldıktan sonra registerMeetPushHandlers() çağrılır.
// ============================================================

import 'package:onesignal_flutter/onesignal_flutter.dart';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/profile.dart';
import '../pages/chat_room_page.dart';
import 'chat_lock_service.dart';
import 'meet_log.dart';
import 'supabase_service.dart';
import 'chat_cache.dart';
import 'meet_service.dart';

void registerMeetPushHandlers() {
  OneSignal.Notifications.addClickListener((event) {
    final data = event.notification.additionalData ?? {};
    if (data['type'] == 'chat_message') {
      final convId = data['conversationId']?.toString();
      if (convId == null) return;
      // "Okundu olarak işaretle" düğmesi: sohbeti açmadan okundu yap
      if (event.result.actionId == 'read') {
        SupabaseService().markConversationRead(convId);
        return;
      }
      // "Yanıtla" ya da gövdeye dokunma: sohbeti aç
      _openChatFromPush(convId);
      return;
    }
    if (data['type'] != 'meet_invite') return;

    final callId = data['callId']?.toString();
    if (callId == null || callId.isEmpty) return;

    // actionId: bildirim düğmesine basıldıysa "accept" / "decline", gövdeye basıldıysa null
    final action = event.result.actionId;
    MeetLog.add('N', 'push tıklandı: callId=$callId action=$action');
    MeetService.instance.onPushAction(callId, action);
  });
}

/// Sohbet bildirimine dokunulunca ilgili sohbeti açar.
Future<void> _openChatFromPush(String convId) async {
  try {
    final sb = Supabase.instance.client;
    final me = sb.auth.currentUser?.id;
    if (me == null) return;
    final nav = appNavigatorKey.currentState;
    if (nav == null) return;

    // 1) Önbellekteki sohbet listesinden anında aç (ağ beklenmez)
    Map<String, dynamic>? cached;
    final list = await LocalCache.loadChatList(me);
    for (final c in list) {
      if (c['conversation_id'].toString() == convId) {
        cached = c;
        break;
      }
    }

    bool isGroup;
    String? groupName;
    String? createdBy;
    Profile other;
    if (cached != null) {
      isGroup = cached['is_group'] == true;
      groupName = cached['group_name'] as String?;
      createdBy = cached['created_by'] as String?;
      final ou = cached['other_user'];
      other = ou is Map
          ? Profile.fromJson(Map<String, dynamic>.from(ou))
          : Profile(id: '', username: groupName ?? 'Grup');
    } else {
      // 2) Önbellekte yoksa sunucudan al
      final conv = await sb
          .from('conversations')
          .select('type, name, created_by')
          .eq('id', convId)
          .maybeSingle();
      if (conv == null) return;
      isGroup = conv['type'] == 'group';
      groupName = conv['name'] as String?;
      createdBy = conv['created_by'] as String?;
      other = Profile(id: '', username: groupName ?? 'Grup');
      if (!isGroup) {
        final row = await sb
            .from('conversation_members')
            .select('user_id, profiles(*)')
            .eq('conversation_id', convId)
            .neq('user_id', me)
            .limit(1)
            .maybeSingle();
        final p = row?['profiles'];
        if (p == null) return;
        other = Profile.fromJson(Map<String, dynamic>.from(p as Map));
      }
    }

    if (!nav.mounted) return;
    final unlocked = await ChatLock.instance.ensureUnlocked(nav.context, convId);
    if (!unlocked || !nav.mounted) return;
    nav.push(MaterialPageRoute(
      builder: (_) => ChatRoomPage(
        conversationId: convId,
        otherUser: other,
        isGroup: isGroup,
        groupName: groupName,
        groupCreatedBy: createdBy,
      ),
    ));
  } catch (e) {
    MeetLog.add('N', 'sohbet açılamadı: $e');
  }
}
