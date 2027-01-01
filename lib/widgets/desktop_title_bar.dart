// ============================================================
// lib/widgets/desktop_title_bar.dart
// (.txt olarak verildi. Projeye eklerken adını desktop_title_bar.dart yapın.)
// Windows ve Linux için uygulamanın renklerinde başlık çubuğu.
// Sistem başlığı gizlenir (main.dart), sürükleme ve pencere düğmeleri burada.
// Paket: window_manager
// ============================================================

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:window_manager/window_manager.dart';

import '../core/theme.dart';
import '../core/design_tokens.dart';

/// Windows ve Linux'ta kendi başlık çubuğumuz kullanılır
bool get isDesktopShell => Platform.isWindows || Platform.isLinux;

class DesktopTitleBar extends StatefulWidget {
  const DesktopTitleBar({super.key});

  @override
  State<DesktopTitleBar> createState() => _DesktopTitleBarState();
}

class _DesktopTitleBarState extends State<DesktopTitleBar> with WindowListener {
  bool _maximized = false;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    _syncMaximized();
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  Future<void> _syncMaximized() async {
    final m = await windowManager.isMaximized();
    if (mounted) setState(() => _maximized = m);
  }

  @override
  void onWindowMaximize() => setState(() => _maximized = true);

  @override
  void onWindowUnmaximize() => setState(() => _maximized = false);

  /// Pencereyi kapatır. Normal kapanmazsa zorla kapatır.
  Future<void> _closeWindow() async {
    try {
      await windowManager.close();
    } catch (_) {}
    try {
      await windowManager.destroy();
    } catch (_) {}
  }

  Future<void> _toggleMaximize() async {
    if (await windowManager.isMaximized()) {
      await windowManager.unmaximize();
    } else {
      await windowManager.maximize();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Container(
      height: 36,
      decoration: BoxDecoration(color: c.background),
      child: Row(
        children: [
          const SizedBox(width: AppSpace.s12),
          Image.asset(
            'assets/logo.png',
            width: 18,
            height: 18,
            errorBuilder: (_, __, ___) => Icon(AppIcons.messageCircle, size: 16, color: c.primary),
          ),
          const SizedBox(width: AppSpace.s8),
          Text(
            'Gettic',
            style: TextStyle(
              color: c.textSecondary,
              fontWeight: FontWeight.w600,
              fontSize: AppFont.f12,
              letterSpacing: 0.3,
            ),
          ),
          // Boş alan: pencereyi sürüklemek ve çift tıklayıp büyütmek için
          Expanded(
            child: DragToMoveArea(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onDoubleTap: _toggleMaximize,
                child: const SizedBox.expand(),
              ),
            ),
          ),
          _WinButton(
            icon: AppIcons.minus,
            tooltip: 'Küçült',
            onTap: () => windowManager.minimize(),
            c: c,
          ),
          _WinButton(
            icon: _maximized ? AppIcons.layers : AppIcons.square,
            tooltip: _maximized ? 'Geri al' : 'Büyüt',
            onTap: _toggleMaximize,
            c: c,
          ),
          _WinButton(
            icon: AppIcons.x,
            tooltip: 'Kapat',
            danger: true,
            onTap: _closeWindow,
            c: c,
          ),
        ],
      ),
    );
  }
}

class _WinButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool danger;
  final VoidCallback onTap;
  final AppColors c;

  const _WinButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    required this.c,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    // Tooltip kaldırıldı: karanlık temada beyaz ipucu kutusu çıkarıyordu
    return Semantics(
      label: tooltip,
      button: true,
      child: InkWell(
        onTap: onTap,
        hoverColor: danger ? AppBrand.cE81123 : c.surfaceVariant,
        child: SizedBox(
          width: 46,
          height: 36,
          child: _HoverIcon(icon: icon, danger: danger, c: c),
        ),
      ),
    );
  }
}

/// Üzerine gelince simge rengi değişir (kapat düğmesinde beyaz)
class _HoverIcon extends StatefulWidget {
  final IconData icon;
  final bool danger;
  final AppColors c;
  const _HoverIcon({required this.icon, required this.danger, required this.c});

  @override
  State<_HoverIcon> createState() => _HoverIconState();
}

class _HoverIconState extends State<_HoverIcon> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final color = _hover && widget.danger
        ? Colors.white
        : (_hover ? widget.c.textPrimary : widget.c.textSecondary);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Center(child: Icon(widget.icon, size: 15, color: color)),
    );
  }
}

/// Çerçevesiz pencerede kenarlardan ve köşelerden boyutlandırma (her masaüstü ortamında pencere yöneticisine devredilir)
class WindowResizeFrame extends StatelessWidget {
  final Widget child;
  const WindowResizeFrame({super.key, required this.child});

  static const double _t = 6; // tutamaç kalınlığı (px)

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(child: child),
        _edge(ResizeEdge.top, SystemMouseCursors.resizeUpDown, top: 0, left: _t, right: _t, height: _t),
        _edge(ResizeEdge.bottom, SystemMouseCursors.resizeUpDown, bottom: 0, left: _t, right: _t, height: _t),
        _edge(ResizeEdge.left, SystemMouseCursors.resizeLeftRight, left: 0, top: _t, bottom: _t, width: _t),
        _edge(ResizeEdge.right, SystemMouseCursors.resizeLeftRight, right: 0, top: _t, bottom: _t, width: _t),
        _edge(ResizeEdge.topLeft, SystemMouseCursors.resizeUpLeftDownRight, top: 0, left: 0, width: _t * 2, height: _t * 2),
        _edge(ResizeEdge.topRight, SystemMouseCursors.resizeUpRightDownLeft, top: 0, right: 0, width: _t * 2, height: _t * 2),
        _edge(ResizeEdge.bottomLeft, SystemMouseCursors.resizeUpRightDownLeft, bottom: 0, left: 0, width: _t * 2, height: _t * 2),
        _edge(ResizeEdge.bottomRight, SystemMouseCursors.resizeUpLeftDownRight, bottom: 0, right: 0, width: _t * 2, height: _t * 2),
      ],
    );
  }

  Widget _edge(
    ResizeEdge edge,
    MouseCursor cursor, {
    double? top,
    double? bottom,
    double? left,
    double? right,
    double? width,
    double? height,
  }) {
    return Positioned(
      top: top,
      bottom: bottom,
      left: left,
      right: right,
      width: width,
      height: height,
      child: MouseRegion(
        cursor: cursor,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onPanStart: (_) => windowManager.startResizing(edge),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}