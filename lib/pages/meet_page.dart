// ============================================================
// lib/pages/meet_page.dart
// (.txt olarak verildi. Projeye eklerken adını meet_page.dart yapın.)
//
// 1:1 P2P görüşme (flutter_webrtc). Sinyalleşme: Supabase Realtime
// "call:<id>" kanalı (yalnızca çağrı tarafları bilir).
// ICE sunucuları: STUN + TURN, turn-credentials Edge Function'dan alınır.
// TURN, simetrik NAT ve kurumsal ağlar gibi doğrudan bağlantının
// kurulamadığı durumlarda medyayı aktarır.
// ============================================================

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:just_audio/just_audio.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/theme.dart';
import '../core/app_settings.dart';
import '../services/call_tone.dart';
import '../services/meet_log.dart';
import '../services/meet_service.dart';
import '../services/screen_share_native.dart';
import '../core/design_tokens.dart';

class _CallMuteIntent extends Intent {
  const _CallMuteIntent();
}

class _CallCameraIntent extends Intent {
  const _CallCameraIntent();
}

class _CallShareIntent extends Intent {
  const _CallShareIntent();
}

class _CallHangUpIntent extends Intent {
  const _CallHangUpIntent();
}

class MeetCallPage extends StatefulWidget {
  final String callId;
  final String remoteId;
  final String remoteName;
  final bool isCaller;
  final bool video;

  const MeetCallPage({
    super.key,
    required this.callId,
    required this.remoteId,
    required this.remoteName,
    required this.isCaller,
    required this.video,
  });

  @override
  State<MeetCallPage> createState() => _MeetCallPageState();
}

class _MeetCallPageState extends State<MeetCallPage> {
  final RTCVideoRenderer _localView = RTCVideoRenderer();
  final RTCVideoRenderer _remoteView = RTCVideoRenderer();
  final RTCVideoRenderer _screenView = RTCVideoRenderer();
  MediaStream? _screenStream;
  RTCRtpSender? _screenSender;
  bool _sharing = false;
  bool _remoteSharing = false;

  MediaStream? _localStream;
  RTCPeerConnection? _pc;
  RealtimeChannel? _signal;
  RealtimeChannel? _inviteWatch;
  Timer? _joinTimer;
  Timer? _ringTimeout;
  Timer? _durationTimer;
  Timer? _iceTimer;
  Timer? _offerRetry;
  Timer? _watchdog;
  Map<String, dynamic>? _lastOffer;
  DateTime? _connectedAt;
  bool _connected = false;
  bool _logOpen = true;
  bool _hasRelay = false;
  Timer? _statsTimer; // TURN (relay) adayı üretildi mi
  AudioPlayer? _ringback;
  String? _iceError; // TURN bilgisi alınamadıysa sebebi
  bool _speakerOn = true;

  final List<RTCIceCandidate> _pendingIce = [];
  bool _remoteSet = false;
  bool _offerMade = false;
  bool _muted = false;
  bool _cameraOff = false;
  bool _ended = false;
  String _status = 'Hazırlanıyor...';

  SupabaseClient get _sb => Supabase.instance.client;

  static const Map<String, dynamic> _config = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
    ],
  };

  @override
  void initState() {
    super.initState();
    MeetService.instance.setInCall(true);
    _dbg('cihaz: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}');
    _start();
  }

  @override
  void dispose() {
    MeetService.instance.setInCall(false);
    _cleanup();
    super.dispose();
  }

  // ----------------------------------------------------------
  // Başlatma
  // ----------------------------------------------------------
  Future<void> _start() async {
    _dbg('rol: ${widget.isCaller ? 'arayan' : 'alıcı'} callId=${widget.callId} video=${widget.video}');
    await _localView.initialize();
    await _remoteView.initialize();
    await _screenView.initialize();

    try {
      _localStream = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': widget.video ? {'facingMode': 'user'} : false,
      });
    } catch (_) {
      _fail('Mikrofon veya kamera açılamadı. İzinleri kontrol edin.');
      return;
    }
    _localView.srcObject = _localStream;
    _dbg('Kamera/mikrofon hazır');

    _pc = await createPeerConnection(await _fetchIceConfig());
    final pc = _pc!;
    for (final track in _localStream!.getTracks()) {
      await pc.addTrack(track, _localStream!);
      _dbg('yerel track eklendi: ${track.kind} ${track.id}');
    }

    pc.onTrack = (event) {
      _dbg('uzak track: ${event.track.kind} stream=${event.streams.isEmpty ? '-' : event.streams.first.id}');
      if (event.streams.isEmpty || !mounted) return;
      final stream = event.streams.first;
      // Karşı taraf ekran paylaşıyorsa ve bu, mevcut kamera akışından farklıysa ekran akışıdır
      final isScreen = _remoteSharing &&
          _remoteView.srcObject != null &&
          _remoteView.srcObject!.id != stream.id;
      setState(() {
        if (isScreen) {
          _screenView.srcObject = stream;
        } else {
          _remoteView.srcObject = stream;
        }
      });
    };

    pc.onIceCandidate = (c) {
      final typ = RegExp(r'typ (\w+)').firstMatch(c.candidate ?? '')?.group(1) ?? '?';
      _dbg('aday: $typ');
      _dbg('aday tam: ${c.candidate}');
      if ((c.candidate ?? '').contains('typ relay')) _hasRelay = true;
      _send({
        'type': 'ice',
        'candidate': c.candidate,
        'sdpMid': c.sdpMid,
        'sdpMLineIndex': c.sdpMLineIndex,
      });
    };

    pc.onIceGatheringState = (s) => _dbg('ICE toplama: $s');
    pc.onSignalingState = (s) => _dbg('Sinyal durumu: $s');
    pc.onIceConnectionState = (state) {
      _dbg('ICE durum: $state');
      if (!mounted || _ended || _connected) return;
      // ICE bağlandıysa görüşme kurulmuş demektir (onConnectionState gecikebilir)
      if (state == RTCIceConnectionState.RTCIceConnectionStateConnected ||
          state == RTCIceConnectionState.RTCIceConnectionStateCompleted) {
        _onConnected();
        return;
      }
      final text = switch (state) {
        RTCIceConnectionState.RTCIceConnectionStateChecking => 'Bağlantı deneniyor...',
        RTCIceConnectionState.RTCIceConnectionStateConnected => 'Bağlanıyor...',
        RTCIceConnectionState.RTCIceConnectionStateFailed => 'Ağ bağlantısı kurulamadı',
        _ => null,
      };
      if (text != null) setState(() => _status = text);
    };

    pc.onConnectionState = (state) {
      _dbg('Bağlantı durum: $state');
      if (!mounted || _ended) return;
      switch (state) {
        case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
          _onConnected();
          break;
        case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
          setState(() => _status = 'Bağlantı zayıfladı, yeniden deneniyor...');
          // Arayan taraf 5 sn içinde toparlanmazsa ICE'ı yeniden kurar
          _iceTimer?.cancel();
          _iceTimer = Timer(const Duration(seconds: 5), () {
            if (!_connected && widget.isCaller && !_ended) {
              _renegotiate(iceRestart: true);
            }
          });
          break;
        case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
          _fail('Bağlantı kurulamadı (ağ engeli olabilir)');
          break;
        default:
          break;
      }
    };

    final me = _sb.auth.currentUser?.id ?? '';
    _signal = _sb
        .channel('sig-${widget.callId}-$me')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'meet_signals',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'to_id',
            value: me,
          ),
          callback: (payload) {
            final r = payload.newRecord;
            if (r['call_id']?.toString() != widget.callId) return;
            final body = r['body'];
            if (body is! Map) return;
            _onSignal(Map<String, dynamic>.from(body));
          },
        )
        .subscribe((status, error) {
      _dbg('sinyal kanalı: $status ${error ?? ''}');
      if (status == RealtimeSubscribeStatus.subscribed) _onSubscribed();
    });

    // Arayan tarafta davet durumu izlenir (alıcı reddederse kapat)
    _inviteWatch = _sb
        .channel('invite-${widget.callId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'meet_invites',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: widget.callId,
          ),
          callback: (payload) {
            final st = payload.newRecord['status'];
            if (st == 'declined' || st == 'cancelled') {
              _fail('Arama reddedildi');
            }
          },
        )
        .subscribe();

    // Arayan: alıcı belli bir süre içinde açmazsa çağrıyı iptal et
    if (widget.isCaller) {
      _ringTimeout = Timer(MeetService.ringDuration, () {
        if (!_connected && !_ended) {
          MeetService.instance.markStatus(widget.callId, 'cancelled');
          _fail('Yanıt yok');
        }
      });
    }

    _statsTimer = Timer.periodic(const Duration(seconds: 3), (_) => _dumpStats());
    if (widget.isCaller) _startRingback();

    if (mounted) setState(() => _status = widget.isCaller ? 'Aranıyor...' : 'Bağlanılıyor...');
  }

  /// Arayan taraf: karşı taraf açana kadar "çalıyor" sesi (assets/ringback.ogg).
  Future<void> _startRingback() async {
    if (_ringback != null || _connected || _ended) return;
    final player = await CallTone.loop(CallTone.ringback);
    if (_connected || _ended) {
      await CallTone.stop(player);
      return;
    }
    _ringback = player;
  }

  Future<void> _stopRingback() async {
    final p = _ringback;
    _ringback = null;
    await CallTone.stop(p);
  }

  /// 25 sn bağlantı zaman aşımı. Yalnızca teklif/cevap aşamasında başlar,
  /// böylece alıcının açması beklenirken arama kesilmez.
  void _startWatchdog() {
    if (_watchdog != null || _connected) return;
    _watchdog = Timer(const Duration(seconds: 25), () {
      if (!_connected && !_ended) {
        _dbg('Zaman aşımı (25 sn)');
        _fail(_hasRelay
            ? 'Bağlanamadı. TURN adayı var ama karşı taraf bağlantıyı kuramadı (karşı tarafın ağı engelliyor olabilir).'
            : (_iceError != null
                ? 'Bağlanamadı. TURN bilgisi alınamadı: $_iceError'
                : 'Bağlanamadı. TURN bilgisi alındı ama relay adayı oluşmadı. ExpressTURN kullanıcı adı/şifresi yanlış ya da 3478 portu ağda engelli olabilir.'));
      }
    });
  }

  void _onSubscribed() {
    _dbg('Sinyal kanalı hazır (${widget.isCaller ? 'arayan' : 'alıcı'})');
    if (widget.isCaller) {
      // Arayan, alıcının "join" mesajını bekler
      _send({'type': 'caller-ready'});
    } else {
      // Alıcı, arayan hazır olana kadar "join" göndermeye devam eder
      _joinTimer = Timer.periodic(const Duration(milliseconds: 1500), (_) {
        if (!_offerMade) _send({'type': 'join'});
      });
      _send({'type': 'join'});
    }
  }

  // ----------------------------------------------------------
  // Sinyalleşme
  // ----------------------------------------------------------
  void _send(Map<String, dynamic> payload) {
    _dbg('gönder: ${payload['type']}');
    final me = _sb.auth.currentUser?.id;
    if (me == null) return;
    _sb.from('meet_signals').insert({
      'call_id': widget.callId,
      'from_id': me,
      'to_id': widget.remoteId,
      'body': payload,
    }).then((_) {}, onError: (e) => _dbg('sinyal yazılamadı: $e'));
  }

  /// Realtime mesajı {type:'broadcast', event, payload:{...}} biçiminde sarar.
  /// Asıl mesaj payload içindedir; sarmalayıcıyı açıyoruz.
  Map<String, dynamic> _unwrap(Map<String, dynamic> p) {
    var cur = p;
    for (var i = 0; i < 6; i++) {
      // Gerçek uygulama mesajı: "type" alanı var ve "broadcast" değil
      if (cur['type'] != null && cur['type'] != 'broadcast') return cur;
      Map<String, dynamic>? next;
      // Önce "payload" alanına bak, yoksa tipli herhangi bir iç harita
      final inner = cur['payload'];
      if (inner is Map) next = Map<String, dynamic>.from(inner);
      if (next == null) {
        for (final v in cur.values) {
          if (v is Map && v.containsKey('type')) {
            next = Map<String, dynamic>.from(v);
            break;
          }
        }
      }
      if (next == null) return cur;
      cur = next;
    }
    return cur;
  }

  Future<void> _onSignal(Map<String, dynamic> p) async {
    if (_ended) return;
    final type = p['type'];
    _dbg('al: $type');

    if (type == 'join' || type == 'caller-ready') {
      if (widget.isCaller && !_offerMade) await _makeOffer();
    } else if (type == 'offer') {
      _joinTimer?.cancel();
      await _handleOffer(p);
    } else if (type == 'answer') {
      _offerRetry?.cancel();
      await _pc?.setRemoteDescription(
          RTCSessionDescription(p['sdp'] as String, p['sdpType'] as String));
      await _markRemoteSet();
    } else if (type == 'ice') {
      final c = RTCIceCandidate(
        p['candidate'] as String?,
        p['sdpMid'] as String?,
        p['sdpMLineIndex'] as int?,
      );
      if (_remoteSet) {
        _dbg('uzak aday ekleniyor');
        try {
          await _pc?.addCandidate(c);
        } catch (e) {
          _dbg('aday hata: $e');
        }
      } else {
        _pendingIce.add(c);
        _dbg('uzak aday kuyrukta (${_pendingIce.length})');
      }
    } else if (type == 'screen-on') {
      if (mounted) setState(() => _remoteSharing = true);
    } else if (type == 'screen-off') {
      if (mounted) {
        setState(() {
          _remoteSharing = false;
          _screenView.srcObject = null;
        });
      }
    } else if (type == 'renego-offer') {
      await _handleRenegoOffer(p);
    } else if (type == 'renego-answer') {
      await _pc?.setRemoteDescription(
          RTCSessionDescription(p['sdp'] as String, p['sdpType'] as String));
    } else if (type == 'bye') {
      _fail('Görüşme sonlandırıldı');
    }
  }

  Future<void> _makeOffer() async {
    _offerMade = true;
    final pc = _pc;
    if (pc == null) return;
    _startWatchdog();
    final offer = await pc.createOffer({});
    await pc.setLocalDescription(offer);
    _lastOffer = {'type': 'offer', 'sdp': offer.sdp, 'sdpType': offer.type};
    _dbg('teklif: ${offer.sdp?.length ?? 0} bayt, m-satırı=${RegExp(r'^m=', multiLine: true).allMatches(offer.sdp ?? '').length}');
    _send(_lastOffer!);
    // Cevap gelene kadar her 3 saniyede bir tekrar gönder
    _offerRetry?.cancel();
    _offerRetry = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!_remoteSet && !_connected && !_ended && _lastOffer != null) {
        _send(_lastOffer!);
      }
    });
  }

  Future<void> _handleOffer(Map<String, dynamic> p) async {
    final pc = _pc;
    if (pc == null) return;
    _startWatchdog();
    await pc.setRemoteDescription(
        RTCSessionDescription(p['sdp'] as String, p['sdpType'] as String));
    await _markRemoteSet();
    final answer = await pc.createAnswer({});
    await pc.setLocalDescription(answer);
    _dbg('cevap: ${answer.sdp?.length ?? 0} bayt, m-satırı=${RegExp(r'^m=', multiLine: true).allMatches(answer.sdp ?? '').length}');
    _send({'type': 'answer', 'sdp': answer.sdp, 'sdpType': answer.type});
  }

  Future<void> _markRemoteSet() async {
    _remoteSet = true;
    for (final c in _pendingIce) {
      await _pc?.addCandidate(c);
    }
    _pendingIce.clear();
  }

  // ----------------------------------------------------------
  // Kontroller
  // ----------------------------------------------------------
  void _toggleMute() {
    setState(() => _muted = !_muted);
    for (final t in _localStream?.getAudioTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = !_muted;
    }
  }

  void _toggleCamera() {
    setState(() => _cameraOff = !_cameraOff);
    for (final t in _localStream?.getVideoTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = !_cameraOff;
    }
  }

  bool get _screenShareSupported =>
      Platform.isWindows || Platform.isMacOS || Platform.isAndroid;

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _toggleScreenShare() async {
    if (_sharing) {
      await _stopScreenShare();
    } else {
      await _startScreenShare();
    }
  }

  Future<void> _startScreenShare() async {
    final pc = _pc;
    if (pc == null) return;
    if (_remoteSharing) {
      _snack('Karşı taraf zaten ekran paylaşıyor');
      return;
    }
    try {
      // Android: ekran yakalamadan önce foreground service çalışmalı
      await ScreenShareNative.start();
      final stream = await navigator.mediaDevices
          .getDisplayMedia({'video': true, 'audio': false});
      _screenStream = stream;
      final track = stream.getVideoTracks().first;
      track.onEnded = () => _stopScreenShare();
      _screenSender = await pc.addTrack(track, stream);
      _sharing = true;
      _send({'type': 'screen-on'});
      await _renegotiate();
      if (mounted) setState(() {});
    } catch (_) {
      await _cleanupScreen();
      await _stopNativeSafely();
      _snack('Ekran paylaşımı başlatılamadı. Sistem izinlerini kontrol edin.');
    }
  }

  Future<void> _stopScreenShare() async {
    if (!_sharing) return;
    _sharing = false;
    final pc = _pc;
    final sender = _screenSender;
    if (pc != null && sender != null) {
      try {
        await pc.removeTrack(sender);
      } catch (_) {}
    }
    await _cleanupScreen();
    await _stopNativeSafely();
    _send({'type': 'screen-off'});
    await _renegotiate();
    if (mounted) setState(() {});
  }

  Future<void> _cleanupScreen() async {
    for (final t in _screenStream?.getTracks() ?? <MediaStreamTrack>[]) {
      t.stop();
    }
    await _screenStream?.dispose();
    _screenStream = null;
    _screenSender = null;
  }

  Future<void> _stopNativeSafely() async {
    try {
      await ScreenShareNative.stop();
    } catch (_) {}
  }

  /// ICE sunucularını (STUN + TURN) Edge Function'dan alır. Olmazsa yalnızca STUN.
  Future<Map<String, dynamic>> _fetchIceConfig() async {
    try {
      final res = await _sb.functions.invoke('turn-credentials');
      final data = res.data;
      if (data is Map && data['iceServers'] is List) {
        _dbg('TURN: ${(data['iceServers'] as List).length} sunucu grubu alındı');
        for (final e in (data['iceServers'] as List)) {
          _dbg('ICE sunucu: ${e['urls']}');
        }
        return {'iceServers': data['iceServers']};
      }
      _iceError = 'Yanıt beklenen biçimde değil: $data';
      _dbg('TURN hata: $_iceError');
    } catch (e) {
      _iceError = e.toString();
      _dbg('TURN hata: $_iceError');
    }
    return _config;
  }

  void _dbg(String m) {
    MeetLog.add('P', m);
    if (mounted) setState(() {});
  }

  Widget _logOverlay() {
    return Container(
      padding: const EdgeInsets.all(AppSpace.s6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.72),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('LOG',
                  style: TextStyle(
                      color: Colors.white70,
                      fontSize: AppFont.f11,
                      fontWeight: FontWeight.bold)),
              const Spacer(),
              IconButton(
                tooltip: 'Kopyala',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                icon: const Icon(AppIcons.copy, size: 16, color: Colors.white),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: MeetLog.text));
                  _snack('Log kopyalandı');
                },
              ),
              const SizedBox(width: AppSpace.s12),
              GestureDetector(
                onTap: () => setState(() => _logOpen = !_logOpen),
                child: Icon(_logOpen ? AppIcons.chevronUp : AppIcons.chevronDown,
                    size: 18, color: Colors.white),
              ),
            ],
          ),
          if (_logOpen)
            SizedBox(
              height: 280,
              child: SingleChildScrollView(
                reverse: true,
                child: SelectableText(
                  MeetLog.text,
                  style: const TextStyle(
                      color: Colors.white, fontSize: AppFont.f10, fontFamily: 'monospace'),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Bağlantı çiftlerinin durumunu loga yazar (hangi adaylar denendi, hangisi seçildi).
  Future<void> _dumpStats() async {
    final pc = _pc;
    if (pc == null || _connected || _ended) return;
    try {
      final reports = await pc.getStats();
      final byId = {for (final r in reports) r.id: r};
      var pairs = 0;
      for (final r in reports) {
        if (r.type == 'candidate-pair') {
          pairs++;
          final v = r.values;
          final local = byId[v['localCandidateId']]?.values['candidateType'];
          final remote = byId[v['remoteCandidateId']]?.values['candidateType'];
          _dbg('çift: ${v['state']} secildi=${v['nominated']} yerel=$local uzak=$remote');
        }
      }
      if (pairs == 0) _dbg('istatistik: henüz aday çifti yok (toplam rapor: ${reports.length})');
    } catch (e) {
      _dbg('istatistik hata: $e');
    }
  }

  void _onConnected() {
    _connected = true;
    _stopRingback();
    _statsTimer?.cancel();
    _dbg('BAĞLANDI');
    _watchdog?.cancel();
    _offerRetry?.cancel();
    _ringTimeout?.cancel();
    _iceTimer?.cancel();
    _connectedAt ??= DateTime.now();
    _durationTimer?.cancel();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    if (mounted) setState(() {});
  }

  String get _statusText {
    if (!_connected) return _status;
    final d = DateTime.now().difference(_connectedAt ?? DateTime.now());
    final mm = d.inMinutes.toString().padLeft(2, '0');
    final ss = (d.inSeconds % 60).toString().padLeft(2, '0');
    return 'Bağlandı · $mm:$ss';
  }

  Future<void> _toggleSpeaker() async {
    _speakerOn = !_speakerOn;
    try {
      await Helper.setSpeakerphoneOn(_speakerOn);
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _switchCamera() async {
    final tracks = _localStream?.getVideoTracks() ?? <MediaStreamTrack>[];
    if (tracks.isEmpty) return;
    try {
      await Helper.switchCamera(tracks.first);
    } catch (_) {}
  }

  Future<void> _renegotiate({bool iceRestart = false}) async {
    final pc = _pc;
    if (pc == null) return;
    final offer = await pc.createOffer({'iceRestart': iceRestart});
    await pc.setLocalDescription(offer);
    _send({'type': 'renego-offer', 'sdp': offer.sdp, 'sdpType': offer.type});
  }

  Future<void> _handleRenegoOffer(Map<String, dynamic> p) async {
    final pc = _pc;
    if (pc == null) return;
    await pc.setRemoteDescription(
        RTCSessionDescription(p['sdp'] as String, p['sdpType'] as String));
    final answer = await pc.createAnswer({});
    await pc.setLocalDescription(answer);
    _send({'type': 'renego-answer', 'sdp': answer.sdp, 'sdpType': answer.type});
  }

  void _hangUp() {
    if (_ended) return;
    _send({'type': 'bye'});
    _sb.from('meet_invites').update({'status': 'ended'}).eq('id', widget.callId).then((_) {}, onError: (_) {});
    _finish();
  }

  void _fail(String message) {
    if (_ended) return;
    if (mounted) {
      final c = context.appColors;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message), backgroundColor: c.danger));
    }
    _finish();
  }

  void _finish() {
    if (_ended) return;
    _ended = true;
    _stopRingback();
    if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  Future<void> _cleanup() async {
    _ended = true;
    await _stopRingback();
    _statsTimer?.cancel();
    _offerRetry?.cancel();
    _watchdog?.cancel();
    _joinTimer?.cancel();
    _ringTimeout?.cancel();
    _durationTimer?.cancel();
    _iceTimer?.cancel();
    final sig = _signal;
    if (sig != null) await _sb.removeChannel(sig);
    final inv = _inviteWatch;
    if (inv != null) await _sb.removeChannel(inv);
    for (final t in _localStream?.getTracks() ?? <MediaStreamTrack>[]) {
      t.stop();
    }
    await _localStream?.dispose();
    await _pc?.close();
    await _localView.dispose();
    await _remoteView.dispose();
    await _screenView.dispose();
    await _cleanupScreen();
    if (_sharing) await _stopNativeSafely();
  }

  // ----------------------------------------------------------
  // Görünüm
  // ----------------------------------------------------------
  /// Geri tuşu: ekran paylaşımı sürerken görüşmeyi kapatmaz.
  void _onBack(bool didPop) {
    if (didPop) return;
    if (_sharing) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Ekran paylaşımı sürüyor. Görüşmeyi bitirmek için kapat düğmesini kullanın.'),
        behavior: SnackBarBehavior.floating,
      ));
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  /// Arama kısayolları: Ctrl+Alt+M mikrofon, Ctrl+Alt+V kamera, Ctrl+Alt+S ekran, Ctrl+Alt+W bitir
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.keyM, alt: true): _CallMuteIntent(),
        SingleActivator(LogicalKeyboardKey.keyV, alt: true): _CallCameraIntent(),
        SingleActivator(LogicalKeyboardKey.keyY, alt: true): _CallShareIntent(),
        SingleActivator(LogicalKeyboardKey.keyW, alt: true): _CallHangUpIntent(),
      },
      child: Actions(
        actions: {
          _CallMuteIntent: CallbackAction<_CallMuteIntent>(onInvoke: (_) {
            _toggleMute();
            return null;
          }),
          _CallCameraIntent: CallbackAction<_CallCameraIntent>(onInvoke: (_) {
            _toggleCamera();
            return null;
          }),
          _CallShareIntent: CallbackAction<_CallShareIntent>(onInvoke: (_) {
            if (_screenShareSupported) _toggleScreenShare();
            return null;
          }),
          _CallHangUpIntent: CallbackAction<_CallHangUpIntent>(onInvoke: (_) {
            _hangUp();
            return null;
          }),
        },
        child: _buildCall(context),
      ),
    );
  }

  Widget _buildCall(BuildContext context) {
    final c = context.appColors;
    final hasRemote = _remoteView.srcObject != null || _screenView.srcObject != null;

    return PopScope(
      canPop: false,
      onPopInvoked: _onBack,
      child: Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: hasRemote
                  ? RTCVideoView(_screenView.srcObject != null ? _screenView : _remoteView,
                      objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)
                  : Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleAvatar(
                            radius: 44,
                            backgroundColor: c.primary,
                            child: Text(
                              widget.remoteName.isNotEmpty
                                  ? widget.remoteName[0].toUpperCase()
                                  : '?',
                              style: const TextStyle(
                                  fontSize: 32, color: Colors.white),
                            ),
                          ),
                          const SizedBox(height: AppSpace.s16),
                          Text(widget.remoteName,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: AppFont.f18)),
                          const SizedBox(height: AppSpace.s6),
                          Text(_statusText,
                              style: const TextStyle(color: Colors.white70)),
                        ],
                      ),
                    ),
            ),
            if (widget.video)
              Positioned(
                top: AppSpace.s12,
                right: AppSpace.s12,
                width: 110,
                height: 150,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: RTCVideoView(_localView,
                      mirror: true,
                      objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover),
                ),
              ),
            if (AppSettings.instance.detailedLog)
              Positioned(
                top: AppSpace.s8,
                left: AppSpace.s8,
                width: 300,
                child: _logOverlay(),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: AppSpace.s24,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _circle(
                    icon: _muted ? AppIcons.micOff : AppIcons.mic,
                    onTap: _toggleMute,
                    color: _muted ? Colors.white24 : Colors.white12,
                  ),
                  const SizedBox(width: AppSpace.s18),
                  if (widget.video)
                    _circle(
                      icon: _cameraOff ? AppIcons.videoOff : AppIcons.video,
                      onTap: _toggleCamera,
                      color: _cameraOff ? Colors.white24 : Colors.white12,
                    ),
                  const SizedBox(width: AppSpace.s18),
                  if (Platform.isAndroid) ...[
                    _circle(
                      icon: _speakerOn ? AppIcons.volume2 : AppIcons.ear,
                      onTap: _toggleSpeaker,
                      color: Colors.white12,
                    ),
                    const SizedBox(width: AppSpace.s18),
                  ],
                  if (widget.video && Platform.isAndroid) ...[
                    _circle(
                      icon: AppIcons.switchCamera,
                      onTap: _switchCamera,
                      color: Colors.white12,
                    ),
                    const SizedBox(width: AppSpace.s18),
                  ],
                  if (_screenShareSupported) ...[
                    _circle(
                      icon: _sharing ? AppIcons.screenShareOff : AppIcons.screenShare,
                      onTap: _toggleScreenShare,
                      color: _sharing ? c.primary : Colors.white12,
                    ),
                    const SizedBox(width: AppSpace.s18),
                  ],
                  _circle(
                    icon: AppIcons.phoneOff,
                    onTap: _hangUp,
                    color: c.danger,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ));
  }

  Widget _circle({required IconData icon, required VoidCallback onTap, required Color color}) {
    return Material(
      color: color,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 60,
          height: 60,
          child: Icon(icon, color: Colors.white),
        ),
      ),
    );
  }
}