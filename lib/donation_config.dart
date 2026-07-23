// =====================================================================
// DONATION_CONFIG.DART
// Holds the (remote) URL for the QRIS donation image and the developer
// feedback email. The QRIS image itself is NOT bundled in the APK -
// only this URL is. The actual image lives in the PUBLIC release repo
// on GitHub, so updating the image there updates what users see
// without needing a new APK build.
// =====================================================================

class DonationConfig {
  static const String qrisImageUrl =
      'https://raw.githubusercontent.com/princeryan87/saham-screener-releases/main/20260622_182238.png';

  // Email yang dituju saat user tekan tombol "Kritik & Saran".
  static const String feedbackEmail = 'musliminjuni87@gmail.com';
}
