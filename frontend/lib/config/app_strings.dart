import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:eye_lens/ui/settings/language_provider.dart';

class AppStrings {
  final bool isIndonesian;

  const AppStrings({required this.isIndonesian});

  static AppStrings of(BuildContext context, {bool listen = true}) {
    try {
      final languageProvider = listen
          ? Provider.of<LanguageProvider>(context, listen: true)
          : Provider.of<LanguageProvider>(context, listen: false);
      return AppStrings(isIndonesian: languageProvider.isIndonesian);
    } catch (_) {
      final languageProvider = Provider.of<LanguageProvider>(
        context,
        listen: false,
      );
      return AppStrings(isIndonesian: languageProvider.isIndonesian);
    }
  }

  // --- Common & Navigation ---
  String get back => isIndonesian ? 'Kembali' : 'Back';
  String get cancel => isIndonesian ? 'Batal' : 'Cancel';
  String get update => isIndonesian ? 'Perbarui' : 'Update';
  String get save => isIndonesian ? 'Simpan' : 'Save';
  String get next => isIndonesian ? 'Lanjut' : 'Next';
  String get start => isIndonesian ? 'Mulai' : 'Start';
  String get skip => isIndonesian ? 'Lewati' : 'Skip';

  // --- Onboarding ---
  String get onbTitle1 =>
      isIndonesian ? 'Membaca jadi lebih mudah.' : 'Reading made easier.';
  String get onbSub1 => isIndonesian
      ? 'EyeLens membantu Anda melihat dan memahami teks yang terlalu kecil atau sulit dibaca.'
      : 'EyeLens helps you see and understand text that may be too small or difficult to read.';

  String get onbTitle2 => isIndonesian
      ? 'Lihat teks kecil\nlebih jelas.'
      : 'See small text\nmore clearly.';
  String get onbSub2 => isIndonesian
      ? 'Arahkan kamera ke teks dan EyeLens akan membuatnya lebih mudah dibaca.'
      : 'Point your camera at a text and EyeLens will make it easier to read.';

  String get onbTitle3 =>
      isIndonesian ? 'Atau cukup\ndengarkan.' : 'Or simply\nlisten.';
  String get onbSub3 => isIndonesian
      ? 'Biarkan EyeLens membacakan teks dengan suara saat membaca terasa sulit.'
      : 'Let EyeLens read the text aloud when reading feels difficult.';

  // --- Auth ---
  String get email => 'Email';
  String get password => isIndonesian ? 'Kata Sandi' : 'Password';
  String get confirmPassword =>
      isIndonesian ? 'Konfirmasi Kata Sandi' : 'Confirm Password';
  String get login => isIndonesian ? 'Masuk' : 'Login';
  String get register => isIndonesian ? 'Daftar' : 'Register';
  String get haventRegistered =>
      isIndonesian ? 'Belum punya akun?' : 'haven`t register yet?';
  String get alreadyHaveAccount =>
      isIndonesian ? 'Sudah punya akun?' : 'Do you have an account?';
  String get registerSuccess => isIndonesian
      ? 'Pendaftaran berhasil! Silakan masuk.'
      : 'Registration successful! Please login.';
  String get forgotPasswordQuestion =>
      isIndonesian ? 'Lupa password?' : 'Forgot password?';
  String get forgotPasswordTitle =>
      isIndonesian ? 'Lupa Kata Sandi' : 'Forgot Password';
  String get createNewPassword =>
      isIndonesian ? 'Buat Kata Sandi Baru' : 'Create New Password';
  String get confirmNewPassword =>
      isIndonesian ? 'Konfirmasi Kata Sandi Baru' : 'Confirm New Password';
  String get codeSentTo =>
      isIndonesian ? 'Kode telah dikirim ke' : 'Code has been sent to';
  String get forgotPasswordStep1Desc => isIndonesian
      ? 'Masukkan alamat email akun Anda. Kami akan mengirimkan 6 digit kode verifikasi.'
      : 'Enter your account email. We will send a 6-digit verification code.';
  String get forgotPasswordStep2Desc => isIndonesian
      ? 'Masukkan 6 digit kode verifikasi yang dikirim ke'
      : 'Enter the 6-digit verification code sent to';
  String get forgotPasswordStep3Desc => isIndonesian
      ? 'Buat kata sandi baru untuk akun Anda.'
      : 'Create a new password for your account.';
  String get sendCode => isIndonesian ? 'Kirim Kode' : 'Send Code';
  String get verifyCode => isIndonesian ? 'Verifikasi' : 'Verify';
  String get codeExpiresNotice => isIndonesian
      ? 'Kode verifikasi berlaku selama 5 menit dan hanya dapat digunakan satu kali'
      : 'Verification code is valid for 5 minutes and can only be used once';
  String resendInSeconds(int s) =>
      isIndonesian ? 'Kirim ulang dalam $s detik' : 'Resend in $s seconds';
  String get resendCode => isIndonesian ? 'Kirim Ulang Kode' : 'Resend Code';
  String get passwordComplexityRequirements => isIndonesian
      ? 'Kata sandi minimal 8 karakter, kombinasi huruf besar, kecil, angka, dan simbol'
      : 'Password must be at least 8 characters, combination of uppercase, lowercase, numbers, and symbols';
  String get saveNewPassword =>
      isIndonesian ? 'Simpan Kata Sandi' : 'Save Password';
  String get passwordResetSuccessMessage => isIndonesian
      ? 'Kata sandi berhasil diperbarui! Silakan masuk kembali.'
      : 'Password successfully updated! Please login again.';
  String get passwordResetSuccessTitle =>
      isIndonesian ? 'Kata Sandi Diperbarui' : 'Password Updated';
  String get backToLogin => isIndonesian ? 'Kembali ke Login' : 'Back to Login';
  String get passwordStrengthLabel =>
      isIndonesian ? 'Kekuatan sandi' : 'Password strength';
  String get passwordStrengthWeak => isIndonesian ? 'Lemah' : 'Weak';
  String get passwordStrengthMedium => isIndonesian ? 'Sedang' : 'Medium';
  String get passwordStrengthStrong => isIndonesian ? 'Kuat' : 'Strong';

  // --- Camera & Scanner ---
  String get cameraInitializing =>
      isIndonesian ? 'Menyiapkan kamera...' : 'Initializing camera...';
  String get cameraInitError => isIndonesian
      ? 'Kamera gagal diinisialisasi. Pastikan izin kamera aktif.'
      : 'Camera failed to initialize. Please check permissions.';
  String get retry => isIndonesian ? 'Coba Lagi' : 'Retry';
  String get galleryLatestSemantics => isIndonesian
      ? 'Buka galeri, foto terakhir'
      : 'Open gallery, latest photo';
  String get shutterSemantics => isIndonesian
      ? 'Ambil foto untuk pindai teks'
      : 'Take a photo to scan text';
  String zoomLevelSemantics(String label) =>
      isIndonesian ? 'Perbesar $label' : 'Zoom $label';
  String zoomPresetLabel(double zoom) {
    final isWhole = (zoom - zoom.round()).abs() < 0.01;
    final text = isWhole
        ? '${zoom.round()}'
        : zoom.toStringAsFixed(1).replaceAll('.', isIndonesian ? ',' : '.');
    return '$text×';
  }

  String get noTextFoundAlert => isIndonesian
      ? 'Teks tidak ditemukan. Arahkan kamera ke teks dan coba lagi.'
      : 'No text found. Point the camera at text and try again.';
  String get noTextFoundTitle =>
      isIndonesian ? 'Teks tidak ditemukan' : 'No text found';
  String get noTextFoundInstruction => isIndonesian
      ? 'Arahkan kamera ke teks dan coba lagi.'
      : 'Point the camera at text and try again.';
  String get ocrFailedTitle =>
      isIndonesian ? 'Gagal memproses gambar' : 'Could not process image';
  String get ocrFailedAlert => isIndonesian
      ? 'Gagal memproses gambar. Coba lagi.'
      : 'Could not process the image. Please try again.';
  String get ocrFailedInstruction => isIndonesian ? 'Coba lagi.' : 'Try again.';
  String get close => isIndonesian ? 'Tutup' : 'Close';
  String get feedback => isIndonesian ? 'Masukan' : 'Feedback';
  String get feedbackTitle => isIndonesian ? 'Kirim Masukan' : 'Send Feedback';
  String get feedbackDescription => isIndonesian
      ? 'Bagikan saran atau kendala anda untuk membantu kami.'
      : 'Share your suggestions or issues to help us.';
  String get feedbackHint =>
      isIndonesian ? 'Tuliskan masukan anda...' : 'Write your feedback...';
  String get send => isIndonesian ? 'Kirim' : 'Send';
  String get feedbackSent => isIndonesian
      ? 'Terima kasih atas masukan Anda!'
      : 'Thank you for your feedback!';
  String get feedbackEmpty => isIndonesian
      ? 'Tulis masukan terlebih dahulu.'
      : 'Please write your feedback first.';
  String get feedbackFailed => isIndonesian
      ? 'Masukan gagal dikirim. Silakan coba lagi.'
      : 'Failed to send feedback. Please try again.';
  String get feedbackOffline => isIndonesian
      ? 'Tidak ada koneksi internet. Masukan belum terkirim.'
      : 'No internet connection. Your feedback was not sent.';
  String get feedbackTimeout => isIndonesian
      ? 'Permintaan timeout. Silakan coba lagi.'
      : 'The request timed out. Please try again.';
  String get feedbackSessionExpired => isIndonesian
      ? 'Sesi Anda telah berakhir. Silakan masuk kembali.'
      : 'Your session has ended. Please log in again.';
  String get textSize => isIndonesian ? 'Ukuran Teks' : 'Text Size';

  // --- Speech & Text View ---
  String get speechLanguage =>
      isIndonesian ? 'Bahasa Suara' : 'Speech Language';
  String get fullImage => isIndonesian ? 'Seluruh gambar' : 'Full image';
  String get googleLensFrame => isIndonesian
      ? 'Bingkai seleksi teks Google Lens. Seret satu jari di dalam bingkai untuk memindahkan posisi, atau seret titik pegangan untuk mengubah ukuran.'
      : 'Google Lens text selection frame. Drag with one finger inside frame to move position, or drag handles to resize.';

  // --- History ---
  String get history => isIndonesian ? 'Riwayat' : 'History';
  String get clearAll => isIndonesian ? 'Hapus Semua' : 'Clear All';
  String get syncNow => isIndonesian ? 'Sinkronkan sekarang' : 'Sync now';
  String get syncFailed => isIndonesian
      ? 'Sinkronisasi gagal. Periksa koneksi internet.'
      : 'Sync failed. Check your internet connection.';
  String get loadingHistory =>
      isIndonesian ? 'Memuat riwayat...' : 'Loading history...';
  String get pullToRefresh => isIndonesian
      ? 'Tarik ke bawah untuk menyegarkan'
      : 'Pull down to refresh';
  String get historyLoadFailed =>
      isIndonesian ? 'Riwayat gagal dimuat' : 'Could not load history';
  String get historyLoadFailedSubtitle => isIndonesian
      ? 'Periksa penyimpanan perangkat, lalu coba lagi.'
      : 'Check your device storage, then try again.';
  String get historyDeleteFailed => isIndonesian
      ? 'Riwayat gagal dihapus. Coba lagi.'
      : 'Could not delete the history item. Try again.';
  String get historyClearFailed => isIndonesian
      ? 'Riwayat gagal dihapus semua. Coba lagi.'
      : 'Could not clear history. Try again.';
  String get synced => isIndonesian ? 'Tersinkron' : 'Synced';
  String get notSynced => isIndonesian ? 'Belum tersinkron' : 'Not synced';
  String get historyPhotoLabel =>
      isIndonesian ? 'Foto riwayat' : 'History photo';
  String get historyListViewLabel =>
      isIndonesian ? 'Daftar riwayat' : 'History list';
  String get viewPhotoMode => isIndonesian ? 'Tampilan foto' : 'Photo view';
  String get viewListMode => isIndonesian ? 'Tampilan daftar' : 'List view';
  String get thisMonth => isIndonesian ? 'Bulan ini' : 'This month';
  String get moreOptions => isIndonesian ? 'Opsi lainnya' : 'More options';
  String get openAndRead => isIndonesian ? 'Buka & Bacakan' : 'Open & Read';
  String todayAt(String time) =>
      isIndonesian ? 'Hari ini, $time' : 'Today, $time';
  String yesterdayAt(String time) =>
      isIndonesian ? 'Kemarin, $time' : 'Yesterday, $time';
  String wordCount(int count) {
    if (isIndonesian) return '$count kata';
    return count == 1 ? '1 word' : '$count words';
  }

  // --- History Filters ---
  String get filter => isIndonesian ? 'Filter' : 'Filter';
  String filterWithCount(int count) => '$filter ($count)';
  String get filterTitle => isIndonesian ? 'Filter Riwayat' : 'Filter History';
  String get filterSource => isIndonesian ? 'Sumber' : 'Source';
  String get filterDate => isIndonesian ? 'Waktu' : 'Time';
  String get filterSyncStatus =>
      isIndonesian ? 'Status Sinkronisasi' : 'Sync Status';
  String get filterAllSources => isIndonesian ? 'Semua sumber' : 'All sources';
  String get filterAllDates => isIndonesian ? 'Semua waktu' : 'All time';
  String get filterAllSyncStatuses =>
      isIndonesian ? 'Semua status' : 'All statuses';
  String get filterSourceCamera => isIndonesian ? 'Kamera' : 'Camera';
  String get filterSourceGallery => isIndonesian ? 'Galeri' : 'Gallery';
  String get filterToday => isIndonesian ? 'Hari ini' : 'Today';
  String get filterThisWeek => isIndonesian ? 'Minggu ini' : 'This week';
  String get filterThisMonth => isIndonesian ? 'Bulan ini' : 'This month';
  String get filterAll => isIndonesian ? 'Semua' : 'All';
  String get filterLast7Days =>
      isIndonesian ? '7 hari terakhir' : 'Last 7 days';
  String get filterLast30Days =>
      isIndonesian ? '30 hari terakhir' : 'Last 30 days';
  String get filterReset => isIndonesian ? 'Reset' : 'Reset';
  String get filterResetTooltip =>
      isIndonesian ? 'Reset filter' : 'Reset filters';
  String get filterApply => isIndonesian ? 'Terapkan' : 'Apply';
  String filterResults(int filtered, int total) {
    if (isIndonesian) {
      return 'Menampilkan $filtered dari $total riwayat';
    }
    return 'Showing $filtered of $total history items';
  }

  String historyCount(int count) {
    if (isIndonesian) return '$count riwayat';
    return count == 1 ? '1 history item' : '$count history items';
  }

  String get filterNoResultsTitle =>
      isIndonesian ? 'Tidak ada riwayat yang cocok' : 'No matching history';
  String get filterNoResultsSubtitle => isIndonesian
      ? 'Coba pilih periode waktu lain atau tampilkan semua riwayat.'
      : 'Try another time period or show all history.';
  String get filterShowAll => isIndonesian ? 'Lihat semua' : 'Show all';

  // --- Debug helpers ---
  String get seedDummyTitle =>
      isIndonesian ? 'Isi data dummy' : 'Seed dummy data';
  String seedDummySuccess(int count) {
    if (isIndonesian) {
      return '$count data dummy berhasil ditambahkan';
    }
    return count == 1 ? '1 dummy item added' : '$count dummy items added';
  }

  String get deleteConfirmTitle =>
      isIndonesian ? 'Hapus Riwayat' : 'Delete History';
  String get deleteConfirmMessage => isIndonesian
      ? 'Apakah Anda yakin ingin menghapus item riwayat ini?'
      : 'Are you sure you want to delete this history item?';
  String get clearAllConfirmMessage => isIndonesian
      ? 'Apakah Anda yakin ingin menghapus seluruh riwayat?'
      : 'Are you sure you want to delete all history items?';
  String get delete => isIndonesian ? 'Hapus' : 'Delete';
  String get noHistoryTitle =>
      isIndonesian ? 'Belum Ada Riwayat' : 'No Scan History Yet';
  String get noHistorySubtitle => isIndonesian
      ? 'Teks hasil pemindaian kamera akan muncul di sini.'
      : 'Scanned documents and text will appear here.';

  // --- Auth & Form Validations ---
  String get emailInvalid => isIndonesian
      ? 'Masukkan alamat email yang valid'
      : 'Please enter a valid email address';
  String get passwordTooShort => isIndonesian
      ? 'Kata sandi minimal 6 karakter'
      : 'Password must be at least 6 characters';
  String get passwordRequired =>
      isIndonesian ? 'Kata sandi tidak boleh kosong' : 'Password is required';
  String get currentPasswordRequired => isIndonesian
      ? 'Kata sandi saat ini harus diisi'
      : 'Current password is required';
  String get newPasswordSameAsOld => isIndonesian
      ? 'Kata sandi baru tidak boleh sama dengan kata sandi saat ini'
      : 'New password cannot be the same as current password';
  String get ok => 'OK';

  // --- Settings ---
  String get settings => isIndonesian ? 'Pengaturan' : 'Settings';
  String get changePassword =>
      isIndonesian ? 'Ubah Kata Sandi' : 'Change Password';
  String get appearance => isIndonesian ? 'Tampilan' : 'Appearance';
  String get sectionAccount => isIndonesian ? 'Akun' : 'Account';
  String get sectionSound => isIndonesian ? 'Suara' : 'Sound';
  String get sectionOther => isIndonesian ? 'Lainnya' : 'Other';
  String get autoPlayAudio =>
      isIndonesian ? 'Putar otomatis suara' : 'Auto-play audio';
  String get autoPlayAudioSubtitle => isIndonesian
      ? 'Baca teks otomatis setelah foto dan saat mengetuk teks lain'
      : 'Read text automatically after a photo and when tapping other text';
  String autoPlayAudioSemantics(bool isEnabled) => isIndonesian
      ? 'Putar otomatis suara, status ${isEnabled ? "aktif" : "mati"}'
      : 'Auto-play audio, status ${isEnabled ? "enabled" : "disabled"}';
  String get languageApp => isIndonesian ? 'Bahasa Aplikasi' : 'Language App';
  String get indonesian => 'Indonesian';
  String get english => 'English';
  String get sectionReadingText =>
      isIndonesian ? 'Pembacaan Teks' : 'Text Reading';
  String get ocrMode => isIndonesian ? 'Mode OCR' : 'OCR Mode';
  String get ocrModeAutomatic => isIndonesian ? 'Otomatis' : 'Automatic';
  String get ocrModeOffline => 'Offline';
  String get ocrEngineOnline => 'Online';
  String get ocrEngineOffline => 'Offline';
  String get ocrModeOfflineSubtitle => isIndonesian
      ? 'Menggunakan OCR lokal tanpa internet'
      : 'Uses local OCR without internet';
  String get ocrModeAutomaticSubtitle => isIndonesian
      ? 'Menggunakan OCR online dengan fallback offline'
      : 'Uses online OCR with offline fallback';
  String get faq => 'FAQ';
  String get about => isIndonesian ? 'Tentang' : 'About';
  String get logOut => isIndonesian ? 'Keluar' : 'Log Out';
  String get logOutConfirmTitle => isIndonesian ? 'Keluar Akun' : 'Log Out';
  String get logOutConfirmMessage => isIndonesian
      ? 'Apakah Anda yakin ingin keluar dari EyeLens?'
      : 'Are you sure you want to log out of EyeLens?';
  String get logOutOfflineMessage => isIndonesian
      ? 'Logout butuh koneksi internet'
      : 'Logging out requires an internet connection';

  // --- Appearance ---
  String get theme => isIndonesian ? 'Tema' : 'Theme';
  String get themeLight => isIndonesian ? 'Terang' : 'Light';
  String get themeDark => isIndonesian ? 'Gelap' : 'Dark';
  String get themeSystem => isIndonesian ? 'Sistem' : 'System';
  String get highContrast => isIndonesian ? 'Kontras Tinggi' : 'High Contrast';
  String get cursorColor => isIndonesian ? 'Warna Kursor' : 'Cursor Color';

  // --- Change Password ---
  String get currentPassword =>
      isIndonesian ? 'Kata Sandi Saat Ini' : 'Current Password';
  String get newPassword => isIndonesian ? 'Kata Sandi Baru' : 'New Password';
  String get passwordsDoNotMatch => isIndonesian
      ? 'Kata sandi baru tidak cocok'
      : 'New passwords do not match';
  String get passwordUpdatedSuccess => isIndonesian
      ? 'Kata sandi berhasil diperbarui!'
      : 'Password updated successfully!';

  // --- FAQ Content ---
  List<Map<String, String>> get faqItems => isIndonesian
      ? [
          {
            'q': 'Bagaimana cara memindai teks?',
            'a': 'Arahkan kamera ke teks cetak atau tulisan tangan apa pun, lalu tekan tombol kamera bulat di tengah untuk memindai.',
          },
          {
            'q': 'Bisakah memindai gambar dari galeri?',
            'a': 'Ya, tekan tombol "Galeri" di kiri bawah layar pemindai untuk memilih gambar dari perangkat Anda.',
          },
          {
            'q': 'Bagaimana cara memperbesar teks hasil pemindaian?',
            'a': 'Pada Tampilan Teks, gunakan tombol "+" dan "-" di bar atas untuk menyesuaikan ukuran font sesuai kenyamanan Anda.',
          },
          {
            'q': 'Bahasa apa saja yang didukung untuk Text-to-Speech?',
            'a': 'EyeLens mendukung Bahasa Indonesia dan Bahasa Inggris. Anda dapat beralih bahasa dengan mengetuk ikon bendera pada pemutar suara.',
          },
          {
            'q': 'Bagaimana cara agar aplikasi membaca teks dengan suara?',
            'a': 'Setelah memindai atau memilih dari riwayat, cukup tekan tombol Putar (Play) besar di bagian bawah layar.',
          },
        ]
      : [
          {
            'q': 'How do I scan text?',
            'a': 'Point your camera at any printed or handwritten text and press the center camera button to capture and scan.',
          },
          {
            'q': 'Can I scan an image from my gallery?',
            'a': 'Yes, tap the "Gallery" button on the bottom left of the scanner screen to select an image from your device.',
          },
          {
            'q': 'How can I make the scanned text bigger?',
            'a': 'In Text View, use the "+" and "-" buttons on the top bar to adjust the font size to your comfort.',
          },
          {
            'q': 'Which languages are supported for Text-to-Speech?',
            'a': 'EyeLens currently supports Indonesian and English. You can switch languages by tapping the flag icon on the player.',
          },
          {
            'q': 'How can I make the app read the text aloud?',
            'a': 'After scanning or selecting from history, simply press the big Play button at the bottom of the screen.',
          },
        ];

  // Auto TTS Language & Offline Voice Pack
  String get speechLanguageAuto =>
      isIndonesian ? 'Otomatis (ID / EN)' : 'Auto (ID / EN)';
  String get speechLanguageAutoSubtitle => isIndonesian
      ? 'Deteksi Bahasa Indonesia & Inggris otomatis'
      : 'Automatically detect Indonesian & English';
  String get voicePackMissingBadge => isIndonesian
      ? 'Suara offline belum terpasang'
      : 'Offline voice not installed';
  String get downloadVoicePack =>
      isIndonesian ? 'Unduh Suara' : 'Download Voice';
  String get closeLabel => isIndonesian ? 'Tutup' : 'Close';

  String ttsLanguageDisplayName(String languageCode) {
    final isEn = languageCode.toLowerCase().startsWith('en');
    if (isIndonesian) {
      return isEn ? 'Bahasa Inggris' : 'Bahasa Indonesia';
    }
    return isEn ? 'English' : 'Indonesian';
  }

  String missingVoicePackTitle(String missingCode) {
    final name = ttsLanguageDisplayName(missingCode);
    return isIndonesian
        ? 'Suara $name belum terpasang offline'
        : '$name offline voice not installed';
  }

  String missingVoicePackMessage(String missingCode, String fallbackCode) {
    final fallbackName = ttsLanguageDisplayName(fallbackCode);
    return isIndonesian
        ? 'Sementara dibacakan dengan $fallbackName. Unduh paket suara agar pengucapan tepat.'
        : 'Reading with $fallbackName for now. Download the voice pack for accurate speech.';
  }

  String get voiceDownloadOfflineTitle =>
      isIndonesian ? 'Butuh Internet Sekali' : 'Internet Needed Once';
  String get voiceDownloadOfflineMessage => isIndonesian
      ? 'Mengunduh paket suara membutuhkan internet sekali saja (Wi-Fi atau data seluler). Setelah terunduh, suara dapat dipakai offline selamanya.'
      : 'Downloading a voice pack needs internet once (Wi-Fi or mobile data). Once installed, it works offline forever.';
  String get openSettingsAnyway =>
      isIndonesian ? 'Buka Pengaturan' : 'Open Settings';
  String get voiceDownloadManualTitle =>
      isIndonesian ? 'Unduh Paket Suara Manual' : 'Download Voice Manually';
  String get voiceDownloadManualMessage => isIndonesian
      ? 'Buka Pengaturan HP → Aksesibilitas atau Bahasa → Text-to-Speech, lalu unduh data suara Bahasa Indonesia dan Bahasa Inggris.'
      : 'Open Phone Settings → Accessibility or Language → Text-to-Speech, then download Indonesian and English voice data.';

  // Register OTP
  String get registerEmailStepDesc => isIndonesian
      ? 'Masukkan email Anda untuk menerima kode verifikasi 6 digit sebelum membuat akun.'
      : 'Enter your email to receive a 6-digit verification code before creating an account.';
  String get registerDetailsTitle =>
      isIndonesian ? 'Lengkapi Data Akun' : 'Complete Account Details';
  String get registerDetailsDesc => isIndonesian
      ? 'Email terverifikasi. Silakan buat kata sandi untuk akun Anda.'
      : 'Email verified. Please create a password for your account.';
}
