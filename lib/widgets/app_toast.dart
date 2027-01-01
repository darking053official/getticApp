// ============================================================
// lib/widgets/app_toast.dart
// (.txt olarak verildi. Projeye eklerken adını app_toast.dart yapın.)
// Uygulama genelinde tek tip bildirim (toast): ikon, yuvarlak köşe,
// Gettic renkleri, alttan yüzen, kısa süreli.
// ============================================================

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme.dart';
import '../core/design_tokens.dart';

class AppToast {
  AppToast._();

  static void show(
    BuildContext context,
    String message, {
    bool isError = false,
    IconData? icon,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final c = context.appColors;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final accent = isError ? c.danger : c.primary;

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: c.surface,
          elevation: 6,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          duration: Duration(seconds: actionLabel == null ? 3 : 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: accent.withOpacity(0.4)),
          ),
          content: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: accent.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon ?? (isError ? AppIcons.circleAlert : AppIcons.circleCheck),
                  size: 18,
                  color: accent,
                ),
              ),
              const SizedBox(width: AppSpace.s12),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(color: c.textPrimary, fontSize: AppFont.f14, height: 1.3),
                ),
              ),
            ],
          ),
          action: (actionLabel != null && onAction != null)
              ? SnackBarAction(label: actionLabel, textColor: accent, onPressed: onAction)
              : null,
        ),
      );
  }
}