import 'package:flutter/material.dart';

// App color constants - Enterprise Professional Theme (Indigo & Slate)
class AppColors {
  AppColors._(); // Private constructor

  // --- Light Theme Colors ---
  // Accent Color (Controlled Primary)
  static const primary = Color(0xFF4338CA); // Deep Indigo
  static const onPrimary = Color(0xFFF8FAFC); // Off-white
  static const primaryContainer = Color(0xFFE0E7FF); // Soft Indigo
  static const onPrimaryContainer = Color(0xFF312E81); // Dark Indigo

  // Secondary
  static const secondary = Color(0xFF475569); // Slate 600
  static const onSecondary = Color(0xFFF8FAFC);
  static const secondaryContainer = Color(0xFFF1F5F9); // Slate 100
  static const onSecondaryContainer = Color(0xFF1E293B); // Slate 800

  // Accents & Highlights
  static const tertiary = Color(0xFF6366F1); // Indigo 500
  static const onTertiary = Color(0xFFF8FAFC); // Off-white
  static const tertiaryContainer = Color(0xFFC7D2FE); // Indigo 200
  static const onTertiaryContainer = Color(0xFF3730A3); // Indigo 800

  // Semantic
  static const error = Color(0xFFDC2626); // Crimson 600
  static const onError = Color(0xFFF8FAFC);
  static const errorContainer = Color(0xFFFEE2E2); // Crimson 100
  static const onErrorContainer = Color(0xFF991B1B); // Crimson 800

  // Status Colors (Muted but clear)
  static const success = Color(0xFF059669); // Emerald 600
  static const warning = Color(0xFFD97706); // Amber 600
  static const info = Color(0xFF2563EB); // Blue 600
  static const successContainer = Color(0xFFD1FAE5); // Emerald 100
  static const warningContainer = Color(0xFFFEF3C7); // Amber 100
  static const infoContainer = Color(0xFFDBEAFE); // Blue 100
  
  // Layered Surfaces (No Pure White #FFFFFF)
  static const background = Color(0xFFF1F5F9); // Level 0: The Canvas
  static const onBackground = Color(0xFF0F172A); // Main Slate 900 text
  static const surface = Color(0xFFF8FAFC); // Level 1: Standard Cards
  static const onSurface = Color(0xFF0F172A); 
  static const surfaceVariant = Color(0xFFFCFDFE); // Level 2: Elevated Sheets/Modals
  static const onSurfaceVariant = Color(0xFF475569); // Secondary Slate 600 text

  // Outlines (Used sparingly, largely replaced by shadows)
  static const outline = Color(0xFFCBD5E1); // Slate 300
  static const outlineVariant = Color(0xFFE2E8F0); // Slate 200

  static const textDisabled = Color(0xFF94A3B8); // Slate 400
  static const primaryLight = Color(0xFF6366F1);

  // Reusable Subtle Shadow (Eliminating harsh borders)
  static final subtleShadow = [
    BoxShadow(
      color: const Color(0xFF0F172A).withValues(alpha: 0.04), // 4% Slate 900
      blurRadius: 16,
      offset: const Offset(0, 4),
    ),
    BoxShadow(
      color: const Color(0xFF0F172A).withValues(alpha: 0.02),
      blurRadius: 4,
      offset: const Offset(0, 2),
    ),
  ];

  static final elevatedShadow = [
    BoxShadow(
      color: const Color(0xFF0F172A).withValues(alpha: 0.08),
      blurRadius: 24,
      offset: const Offset(0, 8),
    ),
    BoxShadow(
      color: const Color(0xFF0F172A).withValues(alpha: 0.04),
      blurRadius: 8,
      offset: const Offset(0, 4),
    ),
  ];

  // --- Dark Theme Colors (Maintained from previous, slight Indigo twist) ---
  static const primaryDark = Color(0xFF818CF8); // Indigo 400
  static const onPrimaryDark = Color(0xFF020617); // Slate 950
  static const primaryContainerDark = Color(0xFF312E81); // Dark Indigo
  static const onPrimaryContainerDark = Color(0xFFE0E7FF);

  static const secondaryDark = Color(0xFF94A3B8); // Slate 400
  static const onSecondaryDark = Color(0xFF020617);
  static const secondaryContainerDark = Color(0xFF0F172A); // Slate 900
  static const onSecondaryContainerDark = Color(0xFFF1F5F9);

  static const tertiaryDark = Color(0xFFA5B4FC); // Indigo 300
  static const onTertiaryDark = Color(0xFF020617);
  static const tertiaryContainerDark = Color(0xFF3730A3); 
  static const onTertiaryContainerDark = Color(0xFFE0E7FF);

  static const errorDark = Color(0xFFF87171); // Red 400
  static const onErrorDark = Color(0xFF450A0A); 
  static const errorContainerDark = Color(0xFF7F1D1D); 
  static const onErrorContainerDark = Color(0xFFFECACA); 

  // Backgrounds & Surfaces Dark
  static const backgroundDark = Color(0xFF0E1116);
  static const onBackgroundDark = Color(0xFFF8FAFC);
  static const surfaceDark = Color(0xFF161B22); 
  static const onSurfaceDark = Color(0xFFF8FAFC);
  static const surfaceVariantDark = Color(0xFF1C2128); 
  static const onSurfaceVariantDark = Color(0xFF8B949E); 

  static const outlineDark = Color(0xFF64748B); 
  static const outlineVariantDark = Color(0xFF30363D); 

  static final subtleShadowDark = [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.3),
      blurRadius: 16,
      offset: const Offset(0, 4),
    ),
  ];

  // Status Colors
  static const statusActive = success; // Emerald 600
  static const statusPending = warning; // Amber 600
  static const statusRejected = error; // Crimson 600
  static const statusInactive = Color(0xFF94A3B8); // Slate 400

  // Direct access mappings
  static const textPrimary = onSurface;
  static const textSecondary = onSurfaceVariant;
  static const textOnPrimary = onPrimary;

  static const border = outlineVariant;
  static const divider = outlineVariant;
}
