/// Leksikon stopwords, kontraksi, dan skor morfologi offline untuk deteksi bahasa.
///
/// Alur Baca Suara (TTS):
/// 1. [TtsSegmentPlanner] / [TtsService] mengirim teks ke [TextLanguageDetector].
/// 2. [TextLanguageDetector] menilai setiap kata menggunakan [TextLanguageLexicon]
///    untuk membedakan Bahasa Indonesia (`id-ID`) dan Bahasa Inggris (`en-US`).
class TextLanguageLexicon {
  static const Set<String> indonesianStopwords = {
    'yang', 'dan', 'di', 'ke', 'dari', 'untuk', 'dengan', 'pada', 'tidak',
    'bukan', 'ini', 'itu', 'atau', 'adalah', 'akan', 'juga', 'bisa', 'dapat',
    'oleh', 'sebagai', 'dalam', 'karena', 'jika', 'bila', 'saat', 'agar',
    'supaya', 'seperti', 'hanya', 'lebih', 'sangat', 'telah', 'sudah',
    'belum', 'masih', 'sedang', 'harus', 'wajib', 'jangan', 'mohon', 'harap',
    'silakan', 'terima', 'kasih', 'simpan', 'jauhkan', 'anak', 'minum',
    'sebelum', 'sesudah', 'setelah', 'makan', 'hari', 'kali', 'sehari',
    'dewasa', 'aturan', 'pakai', 'dosis', 'komposisi', 'indikasi',
    'peringatan', 'perhatian', 'efek', 'samping', 'tanggal', 'kadaluarsa',
    'kedaluwarsa', 'harga', 'jumlah', 'bayar', 'kembali', 'tunai',
    'kembalian', 'kami', 'anda', 'kita', 'mereka', 'saya', 'aku', 'kamu',
    'dia', 'lagi', 'baru', 'lain', 'semua', 'setiap', 'tiap', 'tanpa',
    'antara', 'atas', 'bawah', 'luar', 'ruang', 'tempat', 'sejuk', 'kering',
    'matahari', 'langsung', 'terlindung', 'cahaya', 'suhu', 'dokter',
    'resep', 'obat', 'kapsul', 'sirup', 'botol', 'sendok', 'takar', 'kocok',
    'dahulu', 'hubungi', 'apabila', 'keluhan', 'berlanjut', 'baca',
    'petunjuk', 'penggunaan', 'baik', 'digunakan', 'diproduksi', 'nomor',
    'izin', 'edar', 'halo', 'selamat', 'pagi', 'siang', 'sore', 'malam',
    'buka', 'tutup', 'dorong', 'tarik', 'masuk', 'keluar', 'dunia', 'segera',
    'waktu', 'jam', 'menit', 'bulan', 'tahun', 'orang', 'rumah', 'jalan',
    'kota', 'negara', 'bahasa', 'teks', 'suara', 'gambar', 'layar', 'tombol',
    'halaman', 'pengaturan', 'riwayat', 'bantuan', 'tentang',
    // Kata domain umum Indonesia (mencegah false positive pada judul/struk/label)
    'apotek', 'klinik', 'kantor', 'daftar', 'belanja', 'struk', 'kasir',
    'antrean', 'alamat', 'telepon', 'sakit', 'puskesmas', 'sekolah',
    'kampus', 'ujian', 'jadwal', 'laporan', 'tugas', 'kuliah', 'kerja',
    'karyawan', 'perusahaan', 'pelanggan', 'layanan', 'panduan', 'syarat',
    'ketentuan', 'kebijakan', 'privasi', 'akun', 'profil', 'kata', 'sandi',
    'hapus', 'ubah', 'kirim', 'batal', 'lanjut', 'selesai', 'pengembangan',
    'perangkat', 'lunak', 'spesialis', 'stasiun', 'pos', 'studi', 'resmi',
    'umum', 'utama', 'pusat', 'cabang', 'daerah', 'wilayah', 'provinsi',
    'kabupaten', 'kecamatan', 'kelurahan', 'desa', 'kode', 'biaya', 'diskon',
    'potongan', 'pajak', 'ongkir', 'pengiriman', 'pembayaran', 'pemesanan',
    'pesanan', 'barang', 'produk', 'stok', 'tersedia', 'habis', 'pesan',
    'beli', 'jual', 'sewa', 'gratis', 'perlu', 'ingin', 'selalu', 'sering',
    'depan', 'belakang', 'pasar', 'toko', 'warung', 'gedung', 'lantai',
  };

  static const Set<String> englishStopwords = {
    'the', 'and', 'of', 'to', 'in', 'is', 'it', 'that', 'for', 'you', 'was',
    'with', 'on', 'are', 'as', 'be', 'at', 'this', 'have', 'from', 'or',
    'by', 'not', 'but', 'what', 'all', 'were', 'we', 'when', 'your', 'can',
    'there', 'use', 'an', 'each', 'which', 'she', 'do', 'how', 'their',
    'if', 'will', 'up', 'other', 'about', 'out', 'many', 'then', 'them',
    'these', 'so', 'some', 'her', 'would', 'make', 'like', 'into', 'has',
    'more', 'write', 'see', 'number', 'way', 'could', 'people', 'my',
    'than', 'first', 'water', 'been', 'called', 'who', 'its', 'now', 'find',
    'long', 'down', 'day', 'did', 'get', 'come', 'made', 'may', 'part',
    'keep', 'reach', 'children', 'store', 'cool', 'dry', 'place', 'away',
    'direct', 'sunlight', 'temperature', 'below', 'above', 'take', 'tablets',
    'capsule', 'capsules', 'daily', 'before', 'after', 'meal', 'meals',
    'dosage', 'directions', 'warning', 'warnings', 'caution', 'ingredients',
    'active', 'inactive', 'adults', 'consult', 'doctor', 'physician',
    'shake', 'well', 'please', 'thank', 'thanks', 'hello', 'welcome',
    'open', 'close', 'push', 'pull', 'exit', 'enter', 'yesterday', 'today',
    'tomorrow', 'only', 'under', 'over', 'between', 'through', 'during',
    'without', 'must', 'should', 'shall', 'does', 'done', 'having', 'being',
    'here', 'where', 'why', 'very', 'also', 'just', 'most', 'such', 'much',
    'both', 'few', 'own', 'same', 'too', 'every', 'any', 'our', 'they',
    'him', 'his', 'because', 'while', 'until', 'unless', 'world', 'read',
    'text', 'voice', 'language', 'settings', 'history', 'help', 'back',
    // Kata domain umum Inggris (judul, teknologi, UI, bisnis, label)
    'software', 'hardware', 'system', 'design', 'cloud', 'network', 'server',
    'client', 'mobile', 'desktop', 'website', 'browser', 'update', 'upgrade',
    'download', 'upload', 'install', 'setup', 'account', 'profile',
    'password', 'username', 'login', 'logout', 'sign', 'register', 'verify',
    'confirm', 'submit', 'cancel', 'delete', 'remove', 'save', 'search',
    'filter', 'share', 'copy', 'paste', 'print', 'send', 'receive', 'reply',
    'forward', 'next', 'previous', 'continue', 'finish', 'skip', 'retry',
    'loading', 'error', 'failed', 'success', 'alert', 'notice', 'terms',
    'privacy', 'policy', 'service', 'services', 'support', 'contact', 'home',
    'dashboard', 'overview', 'report', 'reports', 'summary', 'details',
    'price', 'cost', 'order', 'payment', 'invoice', 'receipt', 'shipping',
    'delivery', 'address', 'phone', 'customer', 'company', 'business',
    'office', 'shop', 'market', 'product', 'products', 'item', 'items',
    'stock', 'available', 'sold', 'free', 'discount', 'sale', 'offer',
    'review', 'rating', 'feedback', 'comment', 'message', 'notification',
    'schedule', 'calendar', 'event', 'meeting', 'project', 'manager', 'team',
    'member', 'user', 'users', 'developer', 'development', 'engineering',
    'engineer', 'science', 'research', 'study', 'course', 'lesson',
    'chapter', 'page', 'book', 'guide', 'tutorial', 'example', 'sample',
    'test', 'result', 'results', 'score', 'level', 'grade', 'class',
    'school', 'college', 'university', 'hospital', 'clinic', 'pharmacy',
    'medicine', 'health', 'safety', 'quality', 'security', 'power',
    'battery', 'charge', 'screen', 'display', 'camera', 'photo', 'image',
    'audio', 'sound', 'volume', 'speed', 'bright', 'dark', 'light', 'theme',
    'size', 'color', 'style', 'font', 'interface', 'computing', 'learning',
  };

  static const Set<String> englishContractions = {
    "don't", "can't", "won't", "it's", "you're", "we're", "they're",
    "isn't", "aren't", "doesn't", "didn't", "haven't", "hasn't", "wouldn't",
    "shouldn't", "couldn't", "i'm", "i've", "i'll", "that's", "there's",
    "what's", "let's", "he's", "she's",
  };

  static const List<String> _idStrongPrefixes = ['meng', 'meny', 'peng', 'peny'];
  static const List<String> _idWeakPrefixes = ['ber', 'ter', 'mem', 'men', 'per'];
  static const List<String> _idStrongSuffixes = ['nya', 'kan', 'lah', 'kah'];

  static const List<String> _enStrongSuffixes = [
    'tion', 'sion', 'ment', 'ness', 'able', 'ible', 'less', 'ous', 'ght',
    'ing', 'ware', 'ship', 'ough', 'ould', 'ity', 'ize', 'ise',
  ];
  static const List<String> _enMediumSuffixes = [
    'ed', 'ful', 'ive', 'ic', 'ce', 'ge', 've', 'cy', 'ry', 'ty', 'ly',
  ];
  static const List<String> _enClusters = [
    'th', 'wh', 'sh', 'ch', 'qu', 'ck', 'ph', 'gh', 'kn', 'wr', 'tch', 'dge',
  ];
  static const List<String> _enDoubleEndings = ['ll', 'ss', 'ff', 'zz', 'tt'];
  static const List<String> _enVowelPairs = ['ee', 'oo', 'ea', 'ou'];

  static double scoreIndonesianMorphology(String word) {
    var score = 0.0;

    if (_startsWithAny(word, _idStrongPrefixes)) {
      score += 1.5;
    } else if (_startsWithAny(word, _idWeakPrefixes)) {
      score += 0.8;
    }

    if (_endsWithAny(word, _idStrongSuffixes)) {
      score += 1.5;
    } else if (word.length >= 6 && word.endsWith('tas')) {
      score += 1.2;
    } else if (word.length >= 6 && word.endsWith('si')) {
      score += 1.0;
    } else if (word.length >= 5 &&
        (word.endsWith('ik') || word.endsWith('if'))) {
      score += 1.0;
    } else if (word.length >= 6 &&
        word.endsWith('is') &&
        !word.endsWith('sis')) {
      score += 0.8;
    }

    if (word.contains('ny') || word.contains('kh') || word.contains('sy')) {
      score += 1.0;
    }
    if (word.contains('ng') && !word.endsWith('ing')) {
      score += 0.8;
    }

    return score;
  }

  static double scoreEnglishMorphology(String word) {
    var score = 0.0;

    if (_endsWithAny(word, _enStrongSuffixes)) {
      score += 1.5;
    } else if (word.length >= 5 && _endsWithAny(word, _enMediumSuffixes)) {
      score += 1.0;
    }

    if (_containsAny(word, _enClusters)) {
      score += 1.0;
    }
    if (word.length >= 4 && _endsWithAny(word, _enDoubleEndings)) {
      score += 0.9;
    }
    if (_containsAny(word, _enVowelPairs)) {
      score += 0.6;
    }

    return score;
  }

  static bool _startsWithAny(String word, List<String> prefixes) =>
      prefixes.any(word.startsWith);

  static bool _endsWithAny(String word, List<String> suffixes) =>
      suffixes.any(word.endsWith);

  static bool _containsAny(String word, List<String> parts) =>
      parts.any(word.contains);
}
