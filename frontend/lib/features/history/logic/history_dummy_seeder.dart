import 'package:flutter/foundation.dart';

import 'package:eye_lens/core/services/database_helper.dart';

/// Pengisi data contoh riwayat untuk pengujian UI (khusus debug).
///
/// Data dibuat dengan campuran status sinkronisasi agar filter Sumber, Waktu,
/// dan Status Sinkronisasi bisa diuji tanpa menunggu hasil pemindaian asli.
/// Semua baris memakai prefix `dummy-riwayat-` sehingga bisa diganti ulang
/// tanpa menyentuh riwayat pengguna yang asli.
class HistoryDummySeeder {
  HistoryDummySeeder._();

  static const String uuidPrefix = 'dummy-riwayat-';
  static const int sampleCount = 12;

  static const List<
    ({Duration age, String sumber, bool synced, String judul, String isiTeks})
  >
  _samples = [
    (
      age: Duration(hours: 2),
      sumber: 'kamera',
      synced: true,
      judul: 'Struk Belanja Bulanan',
      isiTeks:
          'SUPERMARKET SEJAHTERA\nSusu UHT 1 liter Rp 18.500\nTelur ayam 1 kg '
          'Rp 32.000\nBeras premium 5 kg Rp 78.000\nSabun mandi Rp 12.500\n'
          'Total Rp 141.000\nTunai Rp 150.000\nKembali Rp 9.000',
    ),
    (
      age: Duration(hours: 5),
      sumber: 'galeri',
      synced: false,
      judul: 'Resep Obat Hipertensi',
      isiTeks:
          'RESEP OBAT\nAmlodipine 5 mg, diminum 1 kali sehari pada pagi hari.\n'
          'Hydrochlorothiazide 25 mg, diminum 1 kali sehari setelah sarapan.\n'
          'Kontrol kembali ke dokter setelah 7 hari.',
    ),
    (
      age: Duration(days: 1),
      sumber: 'kamera',
      synced: true,
      judul: 'Jadwal Kereta ke Bandung',
      isiTeks:
          'JADWAL KEBERANGKATAN\nArgo Parahyangan\nStasiun Gambir 08.15\n'
          'Stasiun Bandung 11.30\nGerbong 4, kursi 12A dan 12B.\n'
          'Harap tiba 30 menit sebelum keberangkatan.',
    ),
    (
      age: Duration(days: 3),
      sumber: 'galeri',
      synced: false,
      judul: 'Label Vitamin D',
      isiTeks:
          'VITAMIN D3 1000 IU\nDiminum 1 kapsul setiap hari setelah makan.\n'
          'Simpan di tempat sejuk dan kering.\n'
          'Kadaluarsa 31 Desember 2027.',
    ),
    (
      age: Duration(days: 5),
      sumber: 'kamera',
      synced: true,
      judul: 'Nomor Darurat Keluarga',
      isiTeks:
          'NOMOR PENTING\nRumah sakit: 119\nPolisi: 110\nPemadam kebakaran: '
          '113\nAni: 0812 3456 7890\nBudi: 0813 9876 5432',
    ),
    (
      age: Duration(days: 7),
      sumber: 'galeri',
      synced: true,
      judul: 'Nota Servis Motor',
      isiTeks:
          'BENGKEL MOTOR MAJU\nServis rutin dan ganti oli mesin.\n'
          'Oli mesin 1 liter Rp 65.000\nJasa servis Rp 35.000\n'
          'Total Rp 100.000\nServis berikutnya pada 14 Januari 2027.',
    ),
    (
      age: Duration(days: 10),
      sumber: 'kamera',
      synced: false,
      judul: 'Undangan Pernikahan Rina',
      isiTeks:
          'UNDANGAN PERNIKAHAN\nRina dan Dimas akan melangsungkan pernikahan '
          'pada Sabtu, 20 Desember 2026 pukul 10.00 WIB.\n'
          'Bertempat di Gedung Serba Guna Melati, Jalan Anggrek nomor 8.',
    ),
    (
      age: Duration(days: 20),
      sumber: 'galeri',
      synced: true,
      judul: 'Daftar Belanja Pasar',
      isiTeks:
          'DAFTAR BELANJA\nBayam 2 ikat\nTomat 1 kg\nBawang merah 250 gram\n'
          'Cabai merah 100 gram\nIkan kembung 1 kg\nTahu dan tempe 2 bungkus',
    ),
    (
      age: Duration(days: 29),
      sumber: 'kamera',
      synced: false,
      judul: 'Petunjuk Pemakaian Masker',
      isiTeks:
          'PETUNJUK PEMAKAIAN MASKER\nCuci tangan sebelum memakai masker.\n'
          'Pastikan sisi berwarna menghadap ke luar.\n'
          'Tutupi hidung, mulut, dan dagu.\nGanti masker apabila sudah lembap.',
    ),
    (
      age: Duration(days: 35),
      sumber: 'galeri',
      synced: true,
      judul: 'Alamat Pengiriman Paket',
      isiTeks:
          'ALAMAT PENERIMA\nRivo Nyawan\nJalan Merpati nomor 45, RT 03 RW 06\n'
          'Kelurahan Sukamaju, Kecamatan Cilodong\nKota Depok, Jawa Barat '
          '16415\nNomor telepon 0812 3456 7890',
    ),
    (
      age: Duration(days: 60),
      sumber: 'kamera',
      synced: false,
      judul: 'Resep Kue Nastar',
      isiTeks:
          'RESEP KUE NASTAR\n500 gram tepung terigu\n250 gram mentega\n'
          '4 kuning telur\n100 gram gula halus\nSelai nanas secukupnya\n'
          'Panggang selama 25 menit pada suhu 160 derajat Celsius.',
    ),
    (
      age: Duration(days: 90),
      sumber: 'galeri',
      synced: false,
      judul: 'Catatan Kuliah Sejarah',
      isiTeks:
          'CATATAN KULIAH\nProklamasi Kemerdekaan Indonesia dibacakan pada '
          '17 Agustus 1945 oleh Soekarno dan Mohammad Hatta.\n'
          'Teks proklamasi disusun di rumah Laksamana Maeda.',
    ),
  ];

  /// Mengganti seluruh data dummy pengguna aktif dengan 12 contoh baru.
  ///
  /// Mengembalikan jumlah baris yang dimasukkan, atau 0 saat bukan debug.
  static Future<int> seed({DateTime? now}) async {
    if (!kDebugMode) return 0;

    final dbHelper = DatabaseHelper.instance;
    final userId = dbHelper.currentUserId;
    final db = await dbHelper.database;
    final base = now ?? DateTime.now();
    final rows = _buildRows(base: base, userId: userId);

    return db.transaction((txn) async {
      await txn.delete(
        'tbl_riwayat',
        where: 'user_id = ? AND client_uuid LIKE ?',
        whereArgs: [userId, '$uuidPrefix%'],
      );

      for (final row in rows) {
        await txn.insert('tbl_riwayat', row);
      }
      return rows.length;
    });
  }

  static List<Map<String, Object>> _buildRows({
    required DateTime base,
    required int userId,
  }) {
    return [
      for (var index = 0; index < _samples.length; index++)
        _rowFromSample(
          sample: _samples[index],
          uuid: '$uuidPrefix$userId-${(index + 1).toString().padLeft(2, '0')}',
          base: base,
          userId: userId,
        ),
    ];
  }

  static Map<String, Object> _rowFromSample({
    required ({
      Duration age,
      String sumber,
      bool synced,
      String judul,
      String isiTeks,
    })
    sample,
    required String uuid,
    required DateTime base,
    required int userId,
  }) {
    final waktu = base.subtract(sample.age).toIso8601String();
    return {
      'user_id': userId,
      'client_uuid': uuid,
      'judul': sample.judul,
      'isi_teks': sample.isiTeks,
      'jumlah_kata': _wordCount(sample.isiTeks),
      'sumber': sample.sumber,
      'waktu': waktu,
      'is_synch': sample.synced ? 1 : 0,
      'updated_at': sample.synced ? waktu : base.toIso8601String(),
    };
  }

  static int _wordCount(String text) {
    return text.split(RegExp(r'\s+')).where((word) => word.isNotEmpty).length;
  }
}
