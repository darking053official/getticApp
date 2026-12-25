// ============================================================
// lib/pages/audio_settings_page.dart
// (.txt olarak verildi. Projeye eklerken adını audio_settings_page.dart yapın.)
// Ayarlar > Ses ayarları: bildirim sesleri, titreşim ve görüşme sesi tercihleri.
// Tercihler AppSettings.app_prefs içinde saklanır ve hesapla senkron olur.
// ============================================================

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../core/app_settings.dart';
import '../core/design_tokens.dart';
import '../core/theme.dart';

class AudioSettingsPage extends StatefulWidget {
  const AudioSettingsPage({super.key});

  @override
  State<AudioSettingsPage> createState() => _AudioSettingsPageState();
}

class _AudioSettingsPageState extends State<AudioSettingsPage> {
  AppSettings get _s => AppSettings.instance;

  // ---- Mikrofon testi ----
  MediaStream? _micStream;
  RTCPeerConnection? _micPc;   // gönderen
  RTCPeerConnection? _micPcRx; // alan (aynı uygulama içinde bağlı)
  final List<RTCIceCandidate> _pendA = [];
  final List<RTCIceCandidate> _pendB = [];
  bool _aRemote = false;
  bool _bRemote = false;
  Timer? _micTimer;
  bool _testing = false;
  double _level = 0;
  String? _micError;

  @override
  void dispose() {
    _stopMicTest();
    super.dispose();
  }

  /// Mikrofonu açar; iki yerel bağlantı kurup alıcı tarafın ses seviyesini okur
  Future<void> _startMicTest() async {
    setState(() => _micError = null);
    try {
      _micStream = await navigator.mediaDevices.getUserMedia({
        'audio': {
          'noiseSuppression': _s.callNoiseSuppression,
          'echoCancellation': true,
          'autoGainControl': true,
        },
        'video': false,
      });
      final cfg = {'iceServers': <Map<String, dynamic>>[]};
      _micPc = await createPeerConnection(cfg);
      _micPcRx = await createPeerConnection(cfg);
      _aRemote = false;
      _bRemote = false;
      _pendA.clear();
      _pendB.clear();

      _micPc!.onIceCandidate = (c) {
        if (c.candidate == null) return;
        if (_bRemote) {
          _micPcRx?.addCandidate(c);
        } else {
          _pendB.add(c);
        }
      };
      _micPcRx!.onIceCandidate = (c) {
        if (c.candidate == null) return;
        if (_aRemote) {
          _micPc?.addCandidate(c);
        } else {
          _pendA.add(c);
        }
      };

      for (final t in _micStream!.getAudioTracks()) {
        await _micPc!.addTrack(t, _micStream!);
      }
      final offer = await _micPc!.createOffer({});
      await _micPc!.setLocalDescription(offer);
      await _micPcRx!.setRemoteDescription(offer);
      _bRemote = true;
      for (final c in _pendB) {
        await _micPcRx!.addCandidate(c);
      }
      _pendB.clear();

      final answer = await _micPcRx!.createAnswer({});
      await _micPcRx!.setLocalDescription(answer);
      await _micPc!.setRemoteDescription(answer);
      _aRemote = true;
      for (final c in _pendA) {
        await _micPc!.addCandidate(c);
      }
      _pendA.clear();

      _micTimer = Timer.periodic(const Duration(milliseconds: 120), (_) => _readMicLevel());
      if (mounted) setState(() => _testing = true);
    } catch (e) {
      await _stopMicTest();
      if (mounted) setState(() => _micError = 'Mikrofon açılamadı. İzinleri kontrol edin.');
    }
  }

  /// Alıcı tarafın gelen ses seviyesini okur
  Future<void> _readMicLevel() async {
    final pc = _micPcRx;
    if (pc == null) return;
    try {
      final reports = await pc.getStats();
      var lv = 0.0;
      for (final r in reports) {
        if (r.type == 'inbound-rtp' && r.values['kind'] == 'audio') {
          final v = (r.values['audioLevel'] as num?)?.toDouble() ?? 0;
          if (v > lv) lv = v;
        }
      }
      if (mounted) setState(() => _level = lv);
    } catch (_) {}
  }

  Future<void> _stopMicTest() async {
    _micTimer?.cancel();
    _micTimer = null;
    try {
      for (final t in _micStream?.getTracks() ?? const <MediaStreamTrack>[]) {
        await t.stop();
      }
      await _micStream?.dispose();
      await _micPc?.close();
      await _micPcRx?.close();
    } catch (_) {}
    _micStream = null;
    _micPc = null;
    _micPcRx = null;
    if (mounted) {
      setState(() {
        _testing = false;
        _level = 0;
      });
    }
  }

  Widget _micTest(AppColors c) {
    final pct = (_level * 100).clamp(0, 100).round();
    return Padding(
      padding: const EdgeInsets.all(AppSpace.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Mikrofon testi',
                    style: TextStyle(color: c.textPrimary, fontSize: AppFont.f15, fontWeight: FontWeight.w600)),
              ),
              TextButton(
                onPressed: _testing ? _stopMicTest : _startMicTest,
                child: Text(_testing ? 'Durdur' : 'Başlat',
                    style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: _testing ? _level.clamp(0.0, 1.0) : 0,
              minHeight: 10,
              backgroundColor: c.surfaceVariant,
              color: _level > 0.7 ? c.danger : c.online,
            ),
          ),
          const SizedBox(height: AppSpace.s6),
          Text(
            _micError ??
                (_testing
                    ? 'Konuşun, çubuk hareket etmeli. Ses seviyesi: %$pct'
                    : 'Mikrofonunuzun çalışıp çalışmadığını buradan kontrol edin.'),
            style: TextStyle(
              color: _micError != null ? c.danger : c.textSecondary,
              fontSize: AppFont.f12,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _set(void Function() change) async {
    await _s.update(change);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: const Text('Ses ayarları'),
        backgroundColor: c.background,
        elevation: 0,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(AppSpace.s16),
            children: [
              _header(c, 'Bildirim sesleri'),
              _card(c, [
                _switch(c, 'Mesaj sesi', 'Yeni mesajda ses çal',
                    _s.notifMessageSound, (v) => _s.notifMessageSound = v),
                _divider(c),
                _switch(c, 'Mesaj titreşimi', 'Yeni mesajda titret',
                    _s.notifMessageVibrate, (v) => _s.notifMessageVibrate = v),
                _divider(c),
                _switch(c, 'Arama zil sesi', 'Gelen aramada zil çal',
                    _s.notifCallSound, (v) => _s.notifCallSound = v),
                _divider(c),
                _switch(c, 'Arama titreşimi', 'Gelen aramada titret',
                    _s.notifCallVibrate, (v) => _s.notifCallVibrate = v),
              ]),
              const SizedBox(height: AppSpace.s24),
              _header(c, 'Mikrofon'),
              _card(c, [_micTest(c)]),
              const SizedBox(height: AppSpace.s24),
              _header(c, 'Görüşme'),
              _card(c, [
                _switch(c, 'Gürültü engelleme', 'Görüşmeler gürültü engellemeyle başlar',
                    _s.callNoiseSuppression, (v) => _s.callNoiseSuppression = v),
              ]),
              const SizedBox(height: AppSpace.s16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.s8),
                child: Text(
                  'Görüşme sırasında gürültü engelleme düğmesiyle istediğiniz zaman açıp kapatabilirsiniz. '
                  'Buradaki ayar yalnızca yeni görüşmelerin başlangıç durumunu belirler.',
                  style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12, height: 1.4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(AppColors c, String text) => Padding(
        padding: const EdgeInsets.only(left: AppSpace.s4, bottom: AppSpace.s8),
        child: Text(
          text.toUpperCase(),
          style: TextStyle(
            color: c.textSecondary,
            fontSize: AppFont.f11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.1,
          ),
        ),
      );

  Widget _card(AppColors c, List<Widget> children) => Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: AppR.r16,
          border: Border.all(color: c.border.withOpacity(0.6)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(children: children),
      );

  Widget _divider(AppColors c) =>
      Divider(color: c.border.withOpacity(0.6), height: 1, indent: 16, endIndent: 16);

  Widget _switch(AppColors c, String title, String subtitle, bool value, void Function(bool) set) {
    return SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.s16, vertical: 2),
      title: Text(title, style: TextStyle(color: c.textPrimary, fontSize: AppFont.f15, fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12)),
      value: value,
      onChanged: (v) => _set(() => set(v)),
    );
  }
}