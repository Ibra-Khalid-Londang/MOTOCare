import 'package:flutter/material.dart';

/// Palet MotoCare. Nama lama dipertahankan untuk kompatibilitas layar.
abstract class AppColors {
  // Warna merek dan permukaan
  /// Oranye terang untuk aksen dan ilustrasi
  static const Color coral = Color(0xFFFF974F);
  static const Color headerCoral = Color(0xFFFF974F);

  /// Action (#BA4509) - Tombol utama, aksi aktif, aksen darurat
  static const Color action = Color(0xFFBA4509);
  static const Color actionPrimary = Color(0xFFBA4509);

  /// Arang (#212831) - Tipografi utama, kartu gelap Motor Saya & Ruang Montir
  static const Color deepTeal = Color(0xFF212831);
  static const Color darkTeal = Color(0xFF212831);

  /// Off-white (#FAFAF9) - Background scaffold bersih
  static const Color offWhite = Color(0xFFFAFAF9);

  /// Soft Categorical Tints:
  /// Peach (#FFE9DA) - Hero card "Ada kendala di jalan?", category chips
  static const Color softPeach = Color(0xFFFFE9DA);
  static const Color cardPeach = Color(0xFFFFE9DA);

  /// Mint (#E2F1ED) - Kartu motor utama, badge sukses/terverifikasi
  static const Color softMint = Color(0xFFE2F1ED);
  static const Color cardMint = Color(0xFFE2F1ED);

  /// Butter (#FFF4D4) - Badge riwayat, pengingat, pending tag
  static const Color softButter = Color(0xFFFFF4D4);
  static const Color cardButter = Color(0xFFFFF4D4);

  /// Teal Muted (#56616D) - Teks sekunder elegan
  static const Color tealMuted = Color(0xFF56616D);

  // --- PALET DASAR ---
  /// Latar dasar: Off-white (#FAFAF9)
  static const Color background = Color(0xFFFAFAF9);
  static const Color creamPaper = Color(0xFFFAFAF9);

  /// Permukaan sekunder / kartu: Putih bersih (#FFFFFF) & Off-white
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surfaceBright = Color(0xFFFFFFFF);
  static const Color cream = Color(0xFFFFF4EA);

  /// Putih hangat untuk panel bersih & plat nomor (#FFFFFF)
  static const Color warmWhite = Color(0xFFFFFFFF);

  /// Sorotan lembut / chip: Peach tint (#FFE9DA)
  static const Color peach = Color(0xFFFFE9DA);
  static const Color peachTint = Color(0xFFFFE9DA);

  /// Mint & Butter aliases
  static const Color mint = Color(0xFFE2F1ED);
  static const Color butter = Color(0xFFFFF4D4);

  /// Border garis & pemisah (#DFE2E5)
  static const Color border = Color(0xFFDFE2E5);
  static const Color navBorder = Color(0xFFDFE2E5);

  // --- AKSI & UTAMA ---
  /// Tombol primer & elemen aktif: Action (#BA4509)
  static const Color primary = Color(0xFFBA4509);
  static const Color terracotta = Color(0xFFBA4509);

  /// Action saat tombol ditekan (#913408)
  static const Color primaryPressed = Color(0xFF913408);

  /// Teks aksi (#BA4509)
  static const Color primaryText = Color(0xFFBA4509);

  /// Label dan ikon di atas primary (#FFFFFF)
  static const Color onPrimary = Color(0xFFFFFFFF);

  /// Aksen oranye halus (#FF974F)
  static const Color orangeSoft = Color(0xFFFF974F);

  // --- TEAL & CHARCOAL ---
  /// Arang otomotif & teks tegas (#212831)
  static const Color charcoal = Color(0xFF212831);
  static const Color charcoalGreen = Color(0xFF212831);
  static const Color charcoalDark = Color(0xFF0F2726);
  static const Color deepSlate = Color(0xFF212831);

  // --- AKSEN DEKORATIF & AMBER ---
  static const Color headlightAmber = Color(0xFFF4B63F);
  static const Color amber = Color(0xFFF4B63F);

  // --- TIPOGRAFI & TEKS ---
  /// Teks utama: Arang (#212831)
  static const Color textPrimary = Color(0xFF212831);

  /// Teks sekunder: Teal Muted (#56616D)
  static const Color textSecondary = Color(0xFF56616D);

  // --- NAVIGASI ---
  static const Color navIndicator = Color(0xFFFFE9DA);
  static const Color navInactive = Color(0xFF606B77);

  // --- STATUS SISTEM ---
  static const Color success = Color(0xFF2E7D5B);
  static const Color error = Color(0xFFB3261E);
  static const Color warning = Color(0xFF8A5A00);
  static const Color emerald = Color(0xFF2E7D5B);
  static const Color skyBlue = Color(0xFF1D6F93);

  // --- GRADIEN TERPUSAT ---
  static const LinearGradient darkHeaderGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[
      Color(0xFF212831),
      Color(0xFF0F2726),
    ],
  );

  static const LinearGradient heroRescueGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[
      Color(0xFFBA4509),
      Color(0xFF913408),
    ],
  );

  static const LinearGradient headerGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[
      Color(0xFFFF974F),
      Color(0xFFFF8B7A),
    ],
  );

  static const LinearGradient vehicleCardGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[
      Color(0xFF212831),
      Color(0xFF133231),
    ],
  );

  static const LinearGradient heroCareGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[
      Color(0xFFFFE9DA),
      Color(0xFFFFEFE9),
    ],
  );

  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[
      Color(0xFFBA4509),
      Color(0xFF913408),
    ],
  );
}
