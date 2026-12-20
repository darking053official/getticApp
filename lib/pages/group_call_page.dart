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
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/design_tokens.dart';
import '../core/theme.dart';
import '../services/meet_service.dart';
import '../widgets/app_loader.dart';

const int kGroupMaxParticipants = 8;

class GroupCallPage extends StatefulWidget {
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
  State<GroupCallPage> createState() => _GroupCallPageState();
}

class _Peer {
  final String id;
  RTCPeerConnection? pc;
  final RTCVideoRenderer renderer = RTCVideoRenderer();
  final List<RTCIceCandidate> pendingIce = [];
  bool remoteSet = false;
  bool offered = false;
  _Peer(this.id);
}

class _GroupCallPageState extends State<GroupCallPage> {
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

  bool _muted = false;
  bool _cameraOff = false;
  bool _ready = false;
  bool _ended = false;
  final Stopwatch _clock = Stopwatch();
  Timer? _tick;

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
    final me = _me;
    if (me == null || widget.members.length > kGroupMaxParticipants) {
      _fail('Grup araması başlatılamadı');
      return;
    }
    await _localView.initialize();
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
    pc.onTrack = (event) {
      if (event.streams.isNotEmpty) {
        p.renderer.srcObject = event.streams.first;
        if (mounted) setState(() {});
      }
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
    } catch (_) {}
    try {
      await p.pc?.close();
    } catch (_) {}
    if (mounted) setState(() {});
  }

  // ---------- Kontroller ----------

  void _toggleMute() {
    setState(() => _muted = !_muted);
    for (final t in _localStream?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      t.enabled = !_muted;
    }
  }

  void _toggleCamera() {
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

  String _elapsed() {
    final s = _clock.elapsed.inSeconds;
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final sec = (s % 60).toString().padLeft(2, '0');
    return '$m:$sec';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final tiles = <Widget>[
      _tile(c, _localView, 'Sen', mirror: true, muted: _muted, cameraOff: _cameraOff),
      for (final p in _peers.values) _tile(c, p.renderer, p.id.substring(0, 6), muted: false),
    ];
    final cols = tiles.length <= 1 ? 1 : (tiles.length <= 4 ? 2 : 3);

    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) {
        if (!didPop) _hangUp();
      },
      child: Scaffold(
        backgroundColor: c.background,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(AppSpace.s16),
                child: Row(
                  children: [
                    Text('Grup araması',
                        style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w800, fontSize: AppFont.f16)),
                    const Spacer(),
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
                padding: const EdgeInsets.all(AppSpace.s20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _ctrl(c, _muted ? Icons.mic_off : Icons.mic, _toggleMute, active: _muted),
                    const SizedBox(width: AppSpace.s16),
                    if (widget.video)
                      _ctrl(c, _cameraOff ? Icons.videocam_off : Icons.videocam, _toggleCamera,
                          active: _cameraOff),
                    const SizedBox(width: AppSpace.s16),
                    _ctrl(c, Icons.call_end, _hangUp, danger: true),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tile(AppColors c, RTCVideoRenderer r, String label,
      {bool mirror = false, bool muted = false, bool cameraOff = false}) {
    final hasVideo = r.srcObject != null && (r.srcObject!.getVideoTracks().isNotEmpty) && !cameraOff;
    return ClipRRect(
      borderRadius: AppR.r16,
      child: Container(
        color: c.surface,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (hasVideo)
              RTCVideoView(r, mirror: mirror, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)
            else
              Center(
                child: CircleAvatar(
                  radius: 28,
                  backgroundColor: c.surfaceVariant,
                  child: Text(label.isNotEmpty ? label[0].toUpperCase() : '?',
                      style: TextStyle(color: c.textPrimary, fontSize: AppFont.f22, fontWeight: FontWeight.w700)),
                ),
              ),
            Positioned(
              left: 8,
              bottom: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: Colors.black54, borderRadius: AppR.r8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (muted) const Icon(Icons.mic_off, size: 12, color: Colors.white),
                    if (muted) const SizedBox(width: 4),
                    Text(label, style: const TextStyle(color: Colors.white, fontSize: 12)),
                  ],
                ),
              ),
            ),
          ],
        ),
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