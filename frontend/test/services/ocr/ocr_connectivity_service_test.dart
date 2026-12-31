import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/services/ocr/ocr_connectivity_service.dart';

class _FakeConnectivity implements Connectivity {
  _FakeConnectivity(this.result);

  final ConnectivityResult result;

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => [result];

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      const Stream.empty();
}

/// Menghitung ping: tiap ping membuka satu HttpClient, yang di sini digagalkan.
Future<(bool, int)> _canReadOnline(
  ConnectivityResult network, {
  required bool lastKnownOnline,
}) async {
  var pings = 0;
  final service = OcrConnectivityService(
    connectivity: _FakeConnectivity(network),
  );
  final online = await HttpOverrides.runZoned(
    () => service.canReadOnline(lastKnownOnline: lastKnownOnline),
    createHttpClient: (_) {
      pings++;
      throw const SocketException('tanpa jaringan di tes');
    },
  );
  return (online, pings);
}

void main() {
  test('terakhir online: jepret tidak menunggu ping', () async {
    final result = await _canReadOnline(
      ConnectivityResult.mobile,
      lastKnownOnline: true,
    );

    expect(result, (true, 0));
  });

  test('jaringan sudah mati: langsung offline tanpa ping', () async {
    for (final lastKnownOnline in [true, false]) {
      final result = await _canReadOnline(
        ConnectivityResult.none,
        lastKnownOnline: lastKnownOnline,
      );

      expect(result, (false, 0));
    }
  });

  test('terakhir offline atau belum dicek: tetap diping', () async {
    final result = await _canReadOnline(
      ConnectivityResult.wifi,
      lastKnownOnline: false,
    );

    expect(result, (false, 1));
  });
}
