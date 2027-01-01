// ============================================================
// lib/pages/group_call_page.dart
// (.txt olarak verildi. Projeye eklerken adını group_call_page.dart yapın.)
// Gettic Meet grup araması: mesh (her katılımcı diğerleriyle ayrı bağlantı), en fazla 8 kişi.
//  - Sinyalleşme: meet_signals tablosu, call_id = group_id, alıcı = tek bir katılımcı.
//  - Bağlantı yönü: kimliği küçük olan taraf teklif (offer) gönderir (çakışmayı önler).
//  - Her katılımcı açılışta "join" sinyali gönderir; karşı taraf bağlantıyı kurar.
// ============================================================

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_settings.dart';
import '../core/design_tokens.dart';
import '../core/data_providers.dart';
import '../core/theme.dart';
import '../services/meet_service.dart';
import '../widgets/app_loader.dart';
import '../widgets/app_toast.dart';
import '../widgets/floating_audio_controls.dart';

const int kGroupMaxParticipants = 8;

class GroupCallPage extends ConsumerStatefulWidget {
  final String groupId;
  final List<String> members; // arayan dahil tüm katılımcılar
  final bool video;
  final bool isCaller;

  const GroupCallPage({
    super.key,
    required this.groupId,
    required this.members,
    required this.video,
    required this.isCaller,
  });

  @override
  ConsumerState<GroupCallPage> createState() => _GroupCallPageState();
}

class _Peer {
  final String id;
  RTCPeerConnection? pc;
  final RTCVideoRenderer renderer = RTCVideoRenderer();
  final RTCVideoRenderer screenRenderer = RTCVideoRenderer();
  final List<RTCIceCandidate> pendingIce = [];
  bool remoteSet = false;
  bool offered = false;
  _Peer(this.id);
}

/// Katılımcı başına bağlantı ve yayın istatistikleri
class _PeerStats {
  double? rttMs;
  double jitterMs = 0;
  double lossPct = 0;
  double kbps = 0;
  int? width;
  int? height;
  double? fps;
  int? prevBytes;
  int? prevTs;
}

class _GroupCallPageState extends ConsumerState<GroupCallPage> {
  SupabaseClient get _sb => Supabase.instance.client;
  String? get _me => _sb.auth.currentUser?.id;

  MediaStream? _localStream;
  final RTCVideoRenderer _localView = RTCVideoRenderer();
  final Map<String, _Peer> _peers = {};
  RealtimeChannel? _channel;
  Map<String, dynamic> _iceConfig = const {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
    ],
  };

  bool _ready = false;
  bool _ended = false;
  final Stopwatch _clock = Stopwatch();
  Timer? _tick;
  // Kontroller sağlayıcıda (data_providers.dart); aşağıdakiler ona köprü
  bool get _muted => ref.read(groupCallControlsProvider).muted;
  set _muted(bool v) => ref.read(groupCallControlsProvider.notifier).setMuted(v);
  bool get _cameraOff => ref.read(groupCallControlsProvider).cameraOff;
  set _cameraOff(bool v) => ref.read(groupCallControlsProvider.notifier).setCameraOff(v);
  bool get _noiseSuppression => ref.read(groupCallControlsProvider).noiseSuppression;
  set _noiseSuppression(bool v) => ref.read(groupCallControlsProvider.notifier).setNoiseSuppression(v);
  bool get _floatingVisible => ref.read(groupCallControlsProvider).floatingVisible;
  set _floatingVisible(bool v) => ref.read(groupCallControlsProvider.notifier).setFloatingVisible(v);
  double get _volume => ref.read(groupCallControlsProvider).volume;
  set _volume(double v) => ref.read(groupCallControlsProvider.notifier).setVolume(v);

  Timer? _levelTimer;
  MediaStream? _screenStream;
  final RTCVideoRenderer _screenView = RTCVideoRenderer();
  // Konuşan kişiler ve ms: callLiveProvider'da (data_providers.dart)
  Set<String> get _speaking => ref.read(callLiveProvider).speaking;
  bool get _localSpeaking => ref.read(callLiveProvider).localSpeaking;
  int? get _pingMs => ref.read(callLiveProvider).pingMs;
  final Map<String, _PeerStats> _stats = {};

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    ref.read(groupCallControlsProvider.notifier).reset();
    ref.read(callLiveProvider.notifier).reset();
    final me = _me;
    if (me == null || widget.members.length > kGroupMaxParticipants) {
      _fail('Grup araması başlatılamadı');
      return;
    }
    await _localView.initialize();
    await _screenView.initialize();
    try {
      _localStream = await navigator.mediaDevices.getUserMedia({
        'audio': {'noiseSuppression': _noiseSuppression, 'echoCancellation': true, 'autoGainControl': true},
        'video': widget.video ? {'facingMode': 'user'} : false,
      });
    } catch (_) {
      _fail('Mikrofon veya kamera açılamadı. İzinleri kontrol edin.');
      return;
    }
    _localView.srcObject = _localStream;
    _iceConfig = await _fetchIceConfig();

    MeetService.instance.setInCall(true);
    _clock.start();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });

    _channel = _sb
        .channel('grp-${widget.groupId}-$me')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'meet_signals',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'to_id',
            value: me,
          ),
          callback: (payload) => _onSignal(payload.newRecord),
        )
        .subscribe((status, error) {
      if (status == RealtimeSubscribeStatus.subscribed) {
        // Abonelik açıldıktan sonra katılım bildir (kaçan sinyaller için)
        _announce();
      }
    });

    _levelTimer = Timer.periodic(const Duration(milliseconds: 350), (_) => _pollLevels());
    if (mounted) setState(() => _ready = true);
  }

  Future<Map<String, dynamic>> _fetchIceConfig() async {
    try {
      final res = await _sb.functions.invoke('turn-credentials');
      final data = res.data;
      if (data is Map && data['iceServers'] is List) {
        return {'iceServers': data['iceServers']};
      }
    } catch (_) {}
    return _iceConfig;
  }

  // ---------- Sinyalleşme ----------

  Future<void> _send(String to, Map<String, dynamic> body) async {
    final me = _me;
    if (me == null || _ended) return;
    try {
      await _sb.from('meet_signals').insert({
        'call_id': widget.groupId,
        'from_id': me,
        'to_id': to,
        'body': body,
      });
    } catch (_) {}
  }

  void _announce() {
    final me = _me;
    if (me == null) return;
    for (final m in widget.members) {
      if (m == me) continue;
      _connectTo(m);
      _send(m, {'type': 'join'});
    }
  }

  Future<void> _onSignal(Map<String, dynamic> rec) async {
    if (_ended) return;
    if (rec['call_id']?.toString() != widget.groupId) return;
    final from = rec['from_id']?.toString();
    final body = rec['body'];
    if (from == null || body is! Map || from == _me) return;
    if (!widget.members.contains(from)) return;

    final type = body['type']?.toString();
    switch (type) {
      case 'join':
        await _connectTo(from);
        break;
      case 'offer':
        await _handleOffer(from, body);
        break;
      case 'answer':
        final p = _peers[from];
        if (p?.pc == null) return;
        await p!.pc!.setRemoteDescription(
          RTCSessionDescription(body['sdp']?.toString(), body['sdpType']?.toString() ?? 'answer'),
        );
        await _markRemoteSet(p);
        break;
      case 'ice':
        final p = _peers[from];
        final c = body['candidate'];
        if (p == null || c is! Map) return;
        final cand = RTCIceCandidate(
          c['candidate']?.toString(),
          c['sdpMid']?.toString(),
          (c['sdpMLineIndex'] as num?)?.toInt(),
        );
        if (p.remoteSet && p.pc != null) {
          await p.pc!.addCandidate(cand);
        } else {
          p.pendingIce.add(cand);
        }
        break;
      case 'leave':
        await _removePeer(from);
        break;
      case 'screen':
        final ps = _peers[from];
        if (ps != null && body['on'] != true) {
          ps.screenRenderer.srcObject = null;
          if (mounted) setState(() {});
        }
        break;
    }
  }

  // ---------- Eş bağlantıları ----------

  /// Eş yoksa oluşturur. Kimliği küçük olan taraf teklif gönderir.
  Future<void> _connectTo(String id) async {
    final me = _me;
    if (me == null || id == me || _ended) return;
    final p = _peers[id] ?? await _createPeer(id);
    if (p.pc == null || p.offered) return;
    if (me.compareTo(id) < 0) {
      p.offered = true;
      final offer = await p.pc!.createOffer({});
      await p.pc!.setLocalDescription(offer);
      await _send(id, {'type': 'offer', 'sdp': offer.sdp, 'sdpType': offer.type});
    }
  }

  Future<_Peer> _createPeer(String id) async {
    final p = _Peer(id);
    _peers[id] = p;
    await p.renderer.initialize();
    final pc = await createPeerConnection(_iceConfig);
    p.pc = pc;
    for (final track in _localStream?.getTracks() ?? const <MediaStreamTrack>[]) {
      await pc.addTrack(track, _localStream!);
    }
    final shareStream = _screenStream;
    if (shareStream != null) {
      for (final t in shareStream.getVideoTracks()) {
        await pc.addTrack(t, shareStream);
      }
    }
    pc.onTrack = (event) {
      if (event.streams.isEmpty) return;
      final st = event.streams.first;
      // Kamera ile ekran farklı akışlarda gelir
      if (p.renderer.srcObject == null || p.renderer.srcObject!.id == st.id) {
        p.renderer.srcObject = st;
      } else {
        p.screenRenderer.srcObject = st;
      }
      if (mounted) setState(() {});
    };
    pc.onIceCandidate = (c) {
      if (c.candidate == null) return;
      _send(id, {
        'type': 'ice',
        'candidate': {
          'candidate': c.candidate,
          'sdpMid': c.sdpMid,
          'sdpMLineIndex': c.sdpMLineIndex,
        },
      });
    };
    if (mounted) setState(() {});
    return p;
  }

  Future<void> _handleOffer(String from, Map body) async {
    final p = _peers[from] ?? await _createPeer(from);
    final pc = p.pc;
    if (pc == null) return;
    await pc.setRemoteDescription(
      RTCSessionDescription(body['sdp']?.toString(), body['sdpType']?.toString() ?? 'offer'),
    );
    await _markRemoteSet(p);
    final answer = await pc.createAnswer({});
    await pc.setLocalDescription(answer);
    await _send(from, {'type': 'answer', 'sdp': answer.sdp, 'sdpType': answer.type});
  }

  Future<void> _markRemoteSet(_Peer p) async {
    p.remoteSet = true;
    for (final c in p.pendingIce) {
      await p.pc?.addCandidate(c);
    }
    p.pendingIce.clear();
  }

  Future<void> _removePeer(String id) async {
    final p = _peers.remove(id);
    if (p == null) return;
    try {
      p.renderer.srcObject = null;
      await p.renderer.dispose();
      p.screenRenderer.srcObject = null;
      await p.screenRenderer.dispose();
    } catch (_) {}
    try {
      await p.pc?.close();
    } catch (_) {}
    if (mounted) setState(() {});
  }

  /// Gecikme, jitter, paket kaybı, bit hızı ve video bilgisini toplar
  void _updateStats(_Peer p, List<StatsReport> reports) {
    final st = _stats.putIfAbsent(p.id, () => _PeerStats());
    final now = DateTime.now().millisecondsSinceEpoch;
    var totalBytes = 0;
    var hasBytes = false;
    for (final r in reports) {
      final v = r.values;
      if (r.type == 'candidate-pair' && (v['nominated'] == true || v['state'] == 'succeeded')) {
        final rtt = (v['currentRoundTripTime'] as num?)?.toDouble();
        if (rtt != null) st.rttMs = rtt * 1000;
      }
      if (r.type == 'inbound-rtp') {
        final kind = v['kind'];
        final bytes = (v['bytesReceived'] as num?)?.toInt();
        if (bytes != null) {
          totalBytes += bytes;
          hasBytes = true;
        }
        if (kind == 'audio') {
          final jitter = (v['jitter'] as num?)?.toDouble();
          if (jitter != null) st.jitterMs = jitter * 1000;
          final lost = (v['packetsLost'] as num?)?.toDouble() ?? 0;
          final recv = (v['packetsReceived'] as num?)?.toDouble() ?? 0;
          st.lossPct = (lost + recv) > 0 ? lost / (lost + recv) * 100 : 0;
        }
        if (kind == 'video') {
          st.width = (v['frameWidth'] as num?)?.toInt();
          st.height = (v['frameHeight'] as num?)?.toInt();
          st.fps = (v['framesPerSecond'] as num?)?.toDouble();
        }
      }
    }
    if (hasBytes) {
      if (st.prevBytes != null && st.prevTs != null && now > st.prevTs!) {
        final seconds = (now - st.prevTs!) / 1000;
        st.kbps = (totalBytes - st.prevBytes!) * 8 / seconds / 1000;
      }
      st.prevBytes = totalBytes;
      st.prevTs = now;
    }
  }

  /// WebRTC istatistiklerinden konuşanları bulur (Discord'daki yeşil halka için)
  Future<void> _pollLevels() async {
    if (_ended || !mounted) return;
    final speaking = <String>{};
    var localLevel = 0.0;
    int? pingMax;
    for (final p in _peers.values) {
      try {
        final pc = p.pc;
        if (pc == null) continue;
        final reports = await pc.getStats();
        _updateStats(p, reports);
        for (final r in reports) {
          if (r.type == 'candidate-pair' &&
              (r.values['nominated'] == true || r.values['state'] == 'succeeded')) {
            final rtt = (r.values['currentRoundTripTime'] as num?)?.toDouble();
            if (rtt != null) {
              final ms = (rtt * 1000).round();
              pingMax = pingMax == null || ms > pingMax ? ms : pingMax;
            }
          }
          final kind = r.values['kind'];
          final level = (r.values['audioLevel'] as num?)?.toDouble() ?? 0;
          if (r.type == 'inbound-rtp' && kind == 'audio' && level > 0.02) {
            speaking.add(p.id);
          }
          if (r.type == 'media-source' && kind == 'audio') {
            localLevel = level > localLevel ? level : localLevel;
          }
        }
      } catch (_) {}
    }
    final localSpeak = !_muted && localLevel > 0.02;
    if (!mounted) return;
    // Değer değişmediyse sağlayıcı güncellenmez
    ref.read(callLiveProvider.notifier).update(
          speaking: speaking,
          localSpeaking: localSpeak,
          pingMs: pingMax,
        );
  }

  /// Sesli aramada sonradan kamera açar ve karşı tarafla yeniden anlaşır
  Future<void> _enableCamera() async {
    try {
      final cam = await navigator.mediaDevices.getUserMedia({
        'audio': false,
        'video': {'facingMode': 'user'},
      });
      final track = cam.getVideoTracks().first;
      await _localStream?.addTrack(track);
      for (final p in _peers.values) {
        await p.pc?.addTrack(track, _localStream!);
        await _renegotiate(p);
      }
      _localView.srcObject = _localStream;
      if (mounted) setState(() => _cameraOff = false);
    } catch (_) {
      if (mounted) AppToast.show(context, 'Kamera açılamadı', isError: true);
    }
  }

  /// Ekran paylaşımını başlatır/durdurur
  Future<void> _toggleScreen() async {
    if (_screenStream != null) {
      await _stopScreen();
      return;
    }
    try {
      final s = await navigator.mediaDevices.getDisplayMedia({'video': true, 'audio': false});
      _screenStream = s;
      _screenView.srcObject = s;
      final track = s.getVideoTracks().first;
      track.onEnded = () => _stopScreen();
      for (final p in _peers.values) {
        await p.pc?.addTrack(track, s);
        await _renegotiate(p);
      }
      await _broadcast({'type': 'screen', 'on': true});
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) AppToast.show(context, 'Ekran paylaşımı başlatılamadı', isError: true);
    }
  }

  Future<void> _stopScreen() async {
    final s = _screenStream;
    if (s == null) return;
    final ids = s.getVideoTracks().map((t) => t.id).toSet();
    for (final p in _peers.values) {
      final senders = await (p.pc?.getSenders() ?? Future.value(<RTCRtpSender>[]));
      for (final snd in senders) {
        final tid = snd.track?.id;
        if (tid != null && ids.contains(tid)) {
          await p.pc?.removeTrack(snd);
        }
      }
      await _renegotiate(p);
    }
    for (final t in s.getTracks()) {
      await t.stop();
    }
    await s.dispose();
    _screenStream = null;
    _screenView.srcObject = null;
    await _broadcast({'type': 'screen', 'on': false});
    if (mounted) setState(() {});
  }

  /// Yeni bir track eklenince karşı tarafa yeni teklif gönderir
  Future<void> _renegotiate(_Peer p) async {
    final pc = p.pc;
    if (pc == null) return;
    final offer = await pc.createOffer({});
    await pc.setLocalDescription(offer);
    await _send(p.id, {'type': 'offer', 'sdp': offer.sdp, 'sdpType': offer.type});
  }

  Future<void> _broadcast(Map<String, dynamic> body) async {
    for (final id in _peers.keys.toList()) {
      await _send(id, body);
    }
  }

  /// Gürültü engelleme açık/kapalı: mikrofon izini yeniden alır ve eşlerde değiştirir
  Future<void> _toggleNoise() async {
    final next = !_noiseSuppression;
    try {
      final mic = await navigator.mediaDevices.getUserMedia({
        'audio': {'noiseSuppression': next, 'echoCancellation': true, 'autoGainControl': true},
        'video': false,
      });
      final track = mic.getAudioTracks().first;
      track.enabled = !_muted;
      final old = List<MediaStreamTrack>.from(_localStream?.getAudioTracks() ?? const <MediaStreamTrack>[]);
      for (final o in old) {
        await _localStream?.removeTrack(o);
      }
      await _localStream?.addTrack(track);
      for (final p in _peers.values) {
        final senders = await (p.pc?.getSenders() ?? Future.value(<RTCRtpSender>[]));
        for (final snd in senders) {
          if (snd.track?.kind == 'audio') {
            await snd.replaceTrack(track);
          }
        }
      }
      for (final o in old) {
        await o.stop();
      }
      if (mounted) {
        setState(() => _noiseSuppression = next);
        AppToast.show(context, next ? 'Gürültü engelleme açık' : 'Gürültü engelleme kapalı');
      }
    } catch (_) {
      if (mounted) AppToast.show(context, 'Mikrofon ayarı değiştirilemedi', isError: true);
    }
  }

  void _showStats() {
    final c = context.appColors;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      isScrollControlled: true,
      builder: (_) => _StatsSheet(
        read: () => _stats,
        names: () => _peers.keys.toList(),
        ping: () => _pingMs,
      ),
    );
  }

  /// Tüm uzak katılımcıların ses seviyesini ayarlar (yüzen kontrol)
  Future<void> _setVolume(double v) async {
    setState(() => _volume = v);
    for (final p in _peers.values) {
      for (final t in p.renderer.srcObject?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
        try {
          await Helper.setVolume(v, t);
        } catch (_) {}
      }
    }
  }

  // ---------- Kontroller ----------

  void _toggleMute() {
    setState(() => _muted = !_muted);
    for (final t in _localStream?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      t.enabled = !_muted;
    }
  }

  Future<void> _toggleCamera() async {
    final hasCam = (_localStream?.getVideoTracks() ?? const <MediaStreamTrack>[]).isNotEmpty;
    if (!hasCam) {
      await _enableCamera();
      return;
    }
    setState(() => _cameraOff = !_cameraOff);
    for (final t in _localStream?.getVideoTracks() ?? const <MediaStreamTrack>[]) {
      t.enabled = !_cameraOff;
    }
  }

  Future<void> _hangUp() async {
    if (_ended) return;
    _ended = true;
    final me = _me;
    if (me != null) {
      for (final id in _peers.keys.toList()) {
        await _send(id, {'type': 'leave'});
      }
    }
    // Arayan bitirirse, henüz yanıtlanmamış davetler kapanır
    if (widget.isCaller && me != null) {
      try {
        await _sb
            .from('meet_invites')
            .update({'status': 'ended'})
            .eq('group_id', widget.groupId)
            .eq('from_id', me);
      } catch (_) {}
    }
    await _cleanup();
    MeetService.instance.setInCall(false);
    if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  void _fail(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    Navigator.of(context).maybePop();
    MeetService.instance.setInCall(false);
  }

  Future<void> _cleanup() async {
    _tick?.cancel();
    _levelTimer?.cancel();
    final ch = _channel;
    _channel = null;
    if (ch != null) {
      try {
        await _sb.removeChannel(ch);
      } catch (_) {}
    }
    for (final id in _peers.keys.toList()) {
      await _removePeer(id);
    }
    try {
      for (final t in _screenStream?.getTracks() ?? const <MediaStreamTrack>[]) {
        await t.stop();
      }
      await _screenStream?.dispose();
      _screenStream = null;
      _screenView.srcObject = null;
      await _screenView.dispose();
    } catch (_) {}
    try {
      for (final t in _localStream?.getTracks() ?? const <MediaStreamTrack>[]) {
        await t.stop();
      }
      await _localStream?.dispose();
    } catch (_) {}
    _localStream = null;
    try {
      _localView.srcObject = null;
      await _localView.dispose();
    } catch (_) {}
  }

  // ---------- Arayüz ----------

  bool get _cameraOn => (_localStream?.getVideoTracks() ?? const <MediaStreamTrack>[]).isNotEmpty;

  Color _pingColor(AppColors c) {
    final ms = _pingMs;
    if (ms == null) return c.textSecondary;
    if (ms < 120) return c.online;
    if (ms < 250) return const Color(0xFFF59E0B);
    return c.danger;
  }

  String _elapsed() {
    final s = _clock.elapsed.inSeconds;
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final sec = (s % 60).toString().padLeft(2, '0');
    return '$m:$sec';
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(callLiveProvider); // konuşma ve ms değişince ekranı yenile
    ref.watch(groupCallControlsProvider); // kontroller değişince ekranı yenile
    final c = context.appColors;
    final tiles = <Widget>[
      _tile(c, _localView, 'Sen', mirror: true, muted: _muted, cameraOff: _cameraOff, speaking: _localSpeaking),
      for (final p in _peers.values)
        _tile(c, p.renderer, p.id.substring(0, 6), muted: false, speaking: _speaking.contains(p.id)),
      if (_screenStream != null) _tile(c, _screenView, 'Ekranın', speaking: false),
      for (final p in _peers.values)
        if (p.screenRenderer.srcObject != null)
          _tile(c, p.screenRenderer, 'Ekran · ${p.id.substring(0, 6)}', speaking: false),
    ];
    final cols = tiles.length <= 1 ? 1 : (tiles.length <= 4 ? 2 : 3);

    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) {
        if (!didPop) _hangUp();
      },
      child: Scaffold(
        backgroundColor: c.background,
        body: Stack(
          children: [
          SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(AppSpace.s16),
                child: Row(
                  children: [
                    Text('Grup araması',
                        style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w800, fontSize: AppFont.f16)),
                    const Spacer(),
                    Text(
                      '${_pingMs == null ? '-- ms' : '$_pingMs ms'}  ·  ',
                      style: TextStyle(color: _pingColor(c), fontSize: AppFont.f13, fontWeight: FontWeight.w700),
                    ),
                    Text('${_peers.length + 1}/${widget.members.length} · ${_elapsed()}',
                        style: TextStyle(color: c.textSecondary, fontSize: AppFont.f13)),
                  ],
                ),
              ),
              Expanded(
                child: !_ready
                    ? Center(child: AppLoader())
                    : Padding(
                        padding: const EdgeInsets.symmetric(horizontal: AppSpace.s12),
                        child: GridView.count(
                          crossAxisCount: cols,
                          crossAxisSpacing: AppSpace.s8,
                          mainAxisSpacing: AppSpace.s8,
                          childAspectRatio: 4 / 3,
                          children: tiles,
                        ),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.s16, 0, AppSpace.s16, AppSpace.s20),
                child: Row(
                  children: [
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _ctrl(c, _muted ? AppIcons.micOff : AppIcons.mic, _toggleMute, active: _muted),
                          const SizedBox(width: AppSpace.s12),
                          _ctrl(c, AppIcons.audioWaveform, _toggleNoise, active: _noiseSuppression),
                          const SizedBox(width: AppSpace.s12),
                          _ctrl(c, AppIcons.chartNoAxesCombined, _showStats),
                          const SizedBox(width: AppSpace.s12),
                          _ctrl(c, AppIcons.slidersHorizontal, () => setState(() => _floatingVisible = !_floatingVisible),
                              active: _floatingVisible),
                          const SizedBox(width: AppSpace.s12),
                          _ctrl(
                            c,
                            _cameraOn ? (_cameraOff ? AppIcons.videoOff : AppIcons.video) : AppIcons.video,
                            _toggleCamera,
                            active: _cameraOn && _cameraOff,
                          ),
                          const SizedBox(width: AppSpace.s12),
                          _ctrl(
                            c,
                            _screenStream != null ? AppIcons.screenShareOff : AppIcons.screenShare,
                            _toggleScreen,
                            active: _screenStream != null,
                          ),
                          const SizedBox(width: AppSpace.s12),
                          _ctrl(c, AppIcons.phoneOff, _hangUp, danger: true),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
          if (_ready && _floatingVisible)
            Positioned(
              right: 12,
              bottom: 110,
              child: FloatingAudioControls(
                muted: _muted,
                onToggleMute: _toggleMute,
                volume: _volume,
                onVolume: _setVolume,
                onHide: () => setState(() => _floatingVisible = false),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(AppColors c, RTCVideoRenderer r, String label,
      {bool mirror = false, bool muted = false, bool cameraOff = false, bool speaking = false}) {
    final hasVideo = r.srcObject != null && r.srcObject!.getVideoTracks().isNotEmpty && !cameraOff;
    final initial = label.isNotEmpty ? label[0].toUpperCase() : '?';
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        color: const Color(0xFF111214),
        borderRadius: BorderRadius.circular(18),
        // Konuşan kişi: yeşil halka (Discord benzeri)
        border: Border.all(
          color: speaking ? c.online : Colors.transparent,
          width: 3,
        ),
        boxShadow: speaking
            ? [BoxShadow(color: c.online.withOpacity(0.35), blurRadius: 14)]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (hasVideo)
            RTCVideoView(r, mirror: mirror, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)
          else
            Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: speaking ? c.online : Colors.transparent,
                    width: 3,
                  ),
                ),
                child: CircleAvatar(
                  radius: 40,
                  backgroundColor: c.surfaceVariant,
                  child: Text(
                    initial,
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: AppFont.f24,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 10,
            bottom: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (muted)
                    const Icon(AppIcons.micOff, size: 12, color: Colors.white),
                  if (muted) const SizedBox(width: 4),
                  Text(label, style: const TextStyle(color: Colors.white, fontSize: 12)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _ctrl(AppColors c, IconData icon, VoidCallback onTap, {bool active = false, bool danger = false}) {
    final bg = danger ? c.danger : (active ? c.textSecondary : c.surfaceVariant);
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
        child: Icon(icon, color: danger || active ? Colors.white : c.textPrimary),
      ),
    );
  }
}

/// Bağlantı ve yayın istatistikleri paneli (saniyede bir yenilenir)
class _StatsSheet extends StatefulWidget {
  final Map<String, _PeerStats> Function() read;
  final List<String> Function() names;
  final int? Function() ping;
  const _StatsSheet({required this.read, required this.names, required this.ping});

  @override
  State<_StatsSheet> createState() => _StatsSheetState();
}

class _StatsSheetState extends State<_StatsSheet> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  String _f(double? v, {int digits = 0, String unit = ''}) {
    if (v == null) return '-';
    return '${v.toStringAsFixed(digits)}$unit';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final stats = widget.read();
    final ids = widget.names();
    final ping = widget.ping();

    Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(child: Text(label, style: TextStyle(color: c.textSecondary, fontSize: AppFont.f13))),
              Text(value, style: TextStyle(color: c.textPrimary, fontSize: AppFont.f13, fontWeight: FontWeight.w600)),
            ],
          ),
        );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.s20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Bağlantı ve yayın',
                  style: TextStyle(color: c.textPrimary, fontSize: AppFont.f16, fontWeight: FontWeight.w800)),
              const SizedBox(height: AppSpace.s12),
              row('Senin gecikmen (en yüksek)', ping == null ? '-' : '$ping ms'),
              if (ids.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text('Henüz bağlı katılımcı yok',
                      style: TextStyle(color: c.textSecondary, fontSize: AppFont.f13)),
                ),
              for (final id in ids) ...[
                const Divider(height: 24),
                Text(id.substring(0, 6),
                    style: TextStyle(color: c.primary, fontSize: AppFont.f14, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                row('Gecikme (RTT)', _f(stats[id]?.rttMs, unit: ' ms')),
                row('Jitter', _f(stats[id]?.jitterMs, digits: 1, unit: ' ms')),
                row('Paket kaybı', _f(stats[id]?.lossPct, digits: 1, unit: ' %')),
                row('Gelen bit hızı', _f(stats[id]?.kbps, unit: ' kb/s')),
                row(
                  'Video',
                  stats[id]?.width == null
                      ? '-'
                      : '${stats[id]!.width}×${stats[id]!.height} · ${_f(stats[id]!.fps)} kare/s',
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}