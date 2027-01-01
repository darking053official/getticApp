// ============================================================
// lib/widgets/floating_audio_controls.dart
// (.txt olarak verildi. Projeye eklerken adını floating_audio_controls.dart yapın.)
// Yüzen ses kontrolü: sürüklenebilir kart; sessize alma ve uzak ses seviyesi.
// ============================================================

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/design_tokens.dart';
import '../core/theme.dart';

class FloatingAudioControls extends StatefulWidget {
  final bool muted;
  final VoidCallback onToggleMute;
  final double volume; // 0.0 - 1.5
  final ValueChanged<double> onVolume;
  final VoidCallback onHide;

  const FloatingAudioControls({
    super.key,
    required this.muted,
    required this.onToggleMute,
    required this.volume,
    required this.onVolume,
    required this.onHide,
  });

  @override
  State<FloatingAudioControls> createState() => _FloatingAudioControlsState();
}

class _FloatingAudioControlsState extends State<FloatingAudioControls> {
  Offset _drag = Offset.zero;
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Transform.translate(
      offset: _drag,
      child: GestureDetector(
        onPanUpdate: (d) => setState(() => _drag += d.delta),
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s8, vertical: AppSpace.s6),
            decoration: BoxDecoration(
              color: c.surface.withOpacity(0.95),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: c.border),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.35), blurRadius: 16, offset: const Offset(0, 6)),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(AppIcons.gripVertical, size: 16, color: c.textHint),
                    const SizedBox(width: AppSpace.s4),
                    IconButton(
                      tooltip: widget.muted ? 'Sesi aç' : 'Sessize al',
                      visualDensity: VisualDensity.compact,
                      onPressed: widget.onToggleMute,
                      icon: Icon(widget.muted ? AppIcons.micOff : AppIcons.mic,
                          color: widget.muted ? c.danger : c.textPrimary),
                    ),
                    IconButton(
                      tooltip: _expanded ? 'Daralt' : 'Genişlet',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _expanded = !_expanded),
                      icon: Icon(_expanded ? AppIcons.chevronDown : AppIcons.volume2, color: c.textSecondary),
                    ),
                    IconButton(
                      tooltip: 'Gizle',
                      visualDensity: VisualDensity.compact,
                      onPressed: widget.onHide,
                      icon: Icon(AppIcons.x, size: 18, color: c.textSecondary),
                    ),
                  ],
                ),
                if (_expanded)
                  SizedBox(
                    width: 200,
                    child: Row(
                      children: [
                        Icon(AppIcons.volume1, size: 18, color: c.textSecondary),
                        Expanded(
                          child: Slider(
                            value: widget.volume.clamp(0.0, 1.5),
                            min: 0,
                            max: 1.5,
                            onChanged: widget.onVolume,
                          ),
                        ),
                        Text('${(widget.volume * 100).round()}%',
                            style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}