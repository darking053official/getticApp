// ============================================================
// lib/pages/image_edit_page.dart
// (.txt olarak verildi. Projeye eklerken adını image_edit_page.dart yapın.)
// Hikaye fotoğrafı düzenleme: döndür, yatay çevir, siyah-beyaz, parlaklık, kontrast.
// Sonuç geçici bir dosya olarak döner. Video düzenleme bu sayfada yok.
// Paket: image
// ============================================================

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import '../core/theme.dart';
import '../core/design_tokens.dart';

class ImageEditPage extends StatefulWidget {
  final File source;
  const ImageEditPage({super.key, required this.source});

  @override
  State<ImageEditPage> createState() => _ImageEditPageState();
}

class _ImageEditPageState extends State<ImageEditPage> {
  int _quarterTurns = 0; // 0..3, her biri 90 derece
  bool _flip = false;
  bool _gray = false;
  double _brightness = 0; // -0.5..0.5
  double _contrast = 1; // 0.5..1.5
  bool _saving = false;

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final bytes = await widget.source.readAsBytes();
      final out = await _apply(bytes);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/edit_${DateTime.now().millisecondsSinceEpoch}.jpg');
      await file.writeAsBytes(out);
      if (mounted) Navigator.pop(context, file);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Kaydedilemedi: $e')));
        setState(() => _saving = false);
      }
    }
  }

  /// Değişiklikleri uygular ve JPEG bayt dizisi döndürür
  Future<Uint8List> _apply(Uint8List bytes) async {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) throw Exception('Görsel okunamadı');
    var im = decoded;
    if (_quarterTurns != 0) im = img.copyRotate(im, angle: _quarterTurns * 90);
    if (_flip) im = img.flipHorizontal(im);
    if (_gray) im = img.grayscale(im);
    if (_brightness != 0 || _contrast != 1) {
      im = img.adjustColor(im, brightness: 1 + _brightness, contrast: _contrast);
    }
    return Uint8List.fromList(img.encodeJpg(im, quality: 90));
  }

  Widget _tool(AppColors c, IconData icon, String label, VoidCallback onTap, {bool active = false}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.s12, vertical: AppSpace.s10),
        decoration: BoxDecoration(
          color: active ? c.primary.withOpacity(0.2) : c.surfaceVariant,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: active ? c.primary : c.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: active ? c.primary : c.textSecondary, size: 22),
            const SizedBox(height: AppSpace.s4),
            Text(label, style: TextStyle(color: c.textSecondary, fontSize: AppFont.f11)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('Düzenle'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : Text('Bitti', style: TextStyle(color: c.primary, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: ColorFiltered(
                colorFilter: ColorFilter.matrix(_colorMatrix()),
                child: RotatedBox(
                  quarterTurns: _quarterTurns,
                  child: Transform.flip(
                    flipX: _flip,
                    child: Image.file(widget.source, fit: BoxFit.contain),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _tool(c, AppIcons.rotateCw, 'Döndür', () => setState(() => _quarterTurns = (_quarterTurns + 1) % 4)),
                    _tool(c, AppIcons.flipHorizontal, 'Çevir', () => setState(() => _flip = !_flip), active: _flip),
                    _tool(c, Icons.filter_b_and_w, 'Siyah-beyaz', () => setState(() => _gray = !_gray), active: _gray),
                    _tool(c, AppIcons.rotateCcw, 'Sıfırla', () => setState(() {
                          _quarterTurns = 0;
                          _flip = false;
                          _gray = false;
                          _brightness = 0;
                          _contrast = 1;
                        })),
                  ],
                ),
                const SizedBox(height: AppSpace.s8),
                Row(children: [
                  Text('Parlaklık', style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12)),
                  Expanded(
                    child: Slider(
                      value: _brightness,
                      min: -0.5,
                      max: 0.5,
                      activeColor: c.primary,
                      onChanged: (v) => setState(() => _brightness = v),
                    ),
                  ),
                ]),
                Row(children: [
                  Text('Kontrast', style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12)),
                  Expanded(
                    child: Slider(
                      value: _contrast,
                      min: 0.5,
                      max: 1.5,
                      activeColor: c.primary,
                      onChanged: (v) => setState(() => _contrast = v),
                    ),
                  ),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Önizleme için renk matrisi (parlaklık, kontrast, siyah-beyaz)
  List<double> _colorMatrix() {
    final b = _brightness * 255;
    final k = _contrast;
    final t = (1 - k) * 128;
    List<double> row(double r, double g, double bb) => [
          (r * k), (g * k), (bb * k), 0, t + b,
        ];
    if (_gray) {
      const r = 0.2126, g = 0.7152, bl = 0.0722;
      return [
        ...row(r, g, bl).map((e) => e),
        ...row(r, g, bl).map((e) => e),
        ...row(r, g, bl).map((e) => e),
        0, 0, 0, 1, 0,
      ];
    }
    return [
      k, 0, 0, 0, t + b,
      0, k, 0, 0, t + b,
      0, 0, k, 0, t + b,
      0, 0, 0, 1, 0,
    ];
  }
}