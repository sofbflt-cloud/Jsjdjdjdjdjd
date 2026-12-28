import 'package:flutter_test/flutter_test.dart';

import 'package:awan/features/quran_tafseer/presentation/screens/quran_pdf_reader_screen.dart';

void main() {
  group('Warsh Mushaf download progress', () {
    const int expectedBytes = 153106439;

    test('uses the pinned file size when the server omits Content-Length', () {
      const int received = 32 * 1024 * 1024;

      final double progress = mushafDownloadProgress(
        receivedBytes: received,
        reportedTotalBytes: 0,
        expectedBytes: expectedBytes,
      );

      expect(progress, greaterThan(0));
      expect(progress, closeTo(received / expectedBytes, 0.000001));
    });

    test('uses the response length when it is available', () {
      final double progress = mushafDownloadProgress(
        receivedBytes: 25,
        reportedTotalBytes: 100,
        expectedBytes: expectedBytes,
      );

      expect(progress, 0.25);
    });

    test('does not report a negative or greater-than-100% progress', () {
      expect(
        mushafDownloadProgress(
          receivedBytes: -10,
          reportedTotalBytes: 100,
          expectedBytes: expectedBytes,
        ),
        0,
      );
      expect(
        mushafDownloadProgress(
          receivedBytes: 200,
          reportedTotalBytes: 100,
          expectedBytes: expectedBytes,
        ),
        1,
      );
    });
  });
}
