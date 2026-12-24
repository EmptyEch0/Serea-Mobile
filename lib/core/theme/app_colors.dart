/// App color constants for the Serea AI design system.
///
/// Ultra-modern, premium palette inspired by Apple macOS Sonoma × Windows 11 Fluent × Vercel.
import 'package:flutter/material.dart';

abstract final class AppColors {
  // ── Primary Palette ──────────────────────────────────────────────
  static const Color background = Color(0xFFF8FAFC); // Slate 50
  static const Color secondaryBackground = Color(0xFFF1F5F9); // Slate 100
  static const Color card = Colors.white;
  static const Color accent = Color(0xFF6366F1); // Indigo 500
  static const Color accentGradientStart = Color(0xFF6366F1);
  static const Color accentGradientEnd = Color(0xFF4F46E5); // Indigo 600
  static const Color secondaryAccent = Color(0xFF818CF8); // Indigo 400
  static const Color divider = Color(0xFFE2E8F0); // Slate 200
  static const Color surface = Color(0xFFF1F5F9);

  // ── Text Colors ──────────────────────────────────────────────────
  static const Color textPrimary = Color(0xFF0F172A); // Slate 900
  static const Color textSecondary = Color(0xFF475569); // Slate 600
  static const Color textTertiary = Color(0xFF94A3B8); // Slate 400
  static const Color textOnAccent = Colors.white;

  // ── Semantic Colors ──────────────────────────────────────────────
  static const Color success = Color(0xFF10B981); // Emerald 500
  static const Color error = Color(0xFFEF4444); // Red 500
  static const Color warning = Color(0xFFF59E0B); // Amber 500
  static const Color info = Color(0xFF3B82F6); // Blue 500

  // ── Icon Colors ──────────────────────────────────────────────────
  static const Color iconPrimary = Color(0xFF334155); // Slate 700
  static const Color iconSecondary = Color(0xFF64748B); // Slate 500
  static const Color iconAccent = accent;

  // ── Shadows ──────────────────────────────────────────────────────
  static const Color shadowLight = Color(0x080F172A);
  static const Color shadowMedium = Color(0x140F172A);
  static const Color shadowGlow = Color(0x356366F1);

  // ── Document Type Colors ─────────────────────────────────────────
  static const Color pdfColor = Color(0xFFEF4444);
  static const Color docxColor = Color(0xFF2563EB);
  static const Color txtColor = Color(0xFF0D9488);
  static const Color rtfColor = Color(0xFF8B5CF6);
  static const Color odtColor = Color(0xFF10B981);

  /// Returns a color associated with the given file extension.
  static Color colorForExtension(String ext) {
    switch (ext.toLowerCase()) {
      case '.pdf':
        return pdfColor;
      case '.docx':
      case '.doc':
        return docxColor;
      case '.txt':
        return txtColor;
      case '.rtf':
        return rtfColor;
      case '.odt':
        return odtColor;
      default:
        return secondaryAccent;
    }
  }
}
