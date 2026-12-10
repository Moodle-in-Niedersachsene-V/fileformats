import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:packet_tracer/packet_tracer.dart';
import 'package:test/test.dart';

import 'support/broken_files.dart';
import 'support/fixtures.dart';

/// Builds a file from [xml]; [declaredLength] and [zlibInstead] as in
/// [buildFile].
Uint8List file(String xml, {int? declaredLength, Uint8List? zlibInstead}) =>
    buildFile(
      Uint8List.fromList(utf8.encode(xml)),
      declaredLength: declaredLength,
      zlibInstead: zlibInstead,
    );

DecodeRejection? reasonOf(DecodeResult result) => switch (result) {
  DecodeRejected(:final reason) => reason,
  DecodedXml() => null,
};

String? xmlTextOf(DecodeResult result) => switch (result) {
  DecodedXml(:final bytes) => utf8.decode(bytes, allowMalformed: true),
  DecodeRejected() => null,
};

void main() {
  const xml =
      '<PACKETTRACER5>\n<VERSION>8.2.2.0400</VERSION>\n'
      '<LINE>banner motd \x03Erika Mustermann\x03</LINE>\n</PACKETTRACER5>\n';

  group('built file', () {
    test('decodes to the unchanged XML, also with control characters', () {
      expect(xmlTextOf(decodePacketTracer(file(xml))), xml);
    });

    test('a modified byte is rejected', () {
      final length = file(xml).length;
      for (final position in [0, length ~/ 2, length - 1]) {
        final bytes = file(xml);
        bytes[position] ^= 0x01;
        expect(
          reasonOf(decodePacketTracer(bytes)),
          DecodeRejection.tagMismatch,
          reason: 'byte $position',
        );
      }
    });

    test('empty, short and foreign files are rejected', () {
      for (final bytes in [
        Uint8List(0),
        Uint8List(15),
        Uint8List.fromList(utf8.encode('<PACKETTRACER5></PACKETTRACER5>')),
        Uint8List.fromList(List.generate(5000, (i) => i * 7)),
      ]) {
        expect(
          reasonOf(decodePacketTracer(bytes)),
          DecodeRejection.tagMismatch,
        );
      }
    });

    test('a wrong declared length is rejected', () {
      final length = utf8.encode(xml).length;
      for (final declared in [length - 1, length + 1, 0]) {
        expect(
          reasonOf(decodePacketTracer(file(xml, declaredLength: declared))),
          DecodeRejection.decompressionFailed,
          reason: 'declared $declared',
        );
      }
    });

    test('a broken or truncated zlib stream is rejected', () {
      final zlib = const ZLibEncoder().encodeBytes(utf8.encode(xml));
      final wrongChecksum = Uint8List.fromList(zlib)..last ^= 0x01;
      for (final packed in [
        Uint8List(0),
        Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]),
        Uint8List.sublistView(zlib, 0, zlib.length - 6),
        wrongChecksum,
      ]) {
        expect(
          reasonOf(decodePacketTracer(file(xml, zlibInstead: packed))),
          DecodeRejection.decompressionFailed,
        );
      }
    });
  });

  group('size', () {
    final length = utf8.encode(xml).length;
    const mib = 1024 * 1024;

    test('a file above the limit is rejected without decrypting', () {
      final bytes = file(xml);
      expect(
        reasonOf(decodePacketTracer(bytes, maxFileBytes: bytes.length)),
        isNull,
        reason: 'exactly at the limit',
      );
      expect(
        reasonOf(decodePacketTracer(bytes, maxFileBytes: bytes.length - 1)),
        DecodeRejection.tooLarge,
      );
      // With a wrong tag the reason would be tagMismatch if it were decrypted.
      final modified = file(xml)..[0] ^= 0x01;
      expect(
        reasonOf(decodePacketTracer(modified, maxFileBytes: bytes.length - 1)),
        DecodeRejection.tooLarge,
      );
    });

    test('the default file limit is 32 MiB', () {
      expect(defaultMaxFileBytes, 32 * mib);
      expect(
        reasonOf(decodePacketTracer(Uint8List(defaultMaxFileBytes + 1))),
        DecodeRejection.tooLarge,
      );
    });

    test('a declared length above the limit is rejected without '
        'unpacking', () {
      // The stream is not a zlib stream: had it been unpacked, the reason
      // would be decompressionFailed.
      final nonsense = Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]);
      for (final declared in [
        defaultMaxDecodedBytes + 1,
        0x7FFFFFFF,
        0xFFFFFFFF,
      ]) {
        for (final packed in [null, nonsense]) {
          expect(
            reasonOf(
              decodePacketTracer(
                file(xml, declaredLength: declared, zlibInstead: packed),
              ),
            ),
            DecodeRejection.tooLarge,
            reason: 'declared $declared',
          );
        }
      }
    });

    test('a declared length at the limit is unpacked, above it is not', () {
      expect(
        xmlTextOf(decodePacketTracer(file(xml), maxDecodedBytes: length)),
        xml,
      );
      expect(
        reasonOf(decodePacketTracer(file(xml), maxDecodedBytes: length - 1)),
        DecodeRejection.tooLarge,
      );
    });

    test('the default decoded limit is 64 MiB', () {
      expect(defaultMaxDecodedBytes, 64 * mib);
      final bytes = file(xml, declaredLength: defaultMaxDecodedBytes);
      expect(
        reasonOf(decodePacketTracer(bytes)),
        DecodeRejection.decompressionFailed,
        reason: 'at the limit it is unpacked; the length then does not match',
      );
    });

    group('zlib bomb', () {
      // Zeros pack to about a thousandth: a stream of a few KB unpacks to many
      // MiB.
      Uint8List zeros(int mebibytes) =>
          const ZLibEncoder().encodeBytes(Uint8List(mebibytes * mib));

      test('a stream that unpacks beyond its declaration is rejected', () {
        final bomb = zeros(16);
        expect(bomb.length, lessThan(64 * 1024));
        for (final declared in [1 * mib, 1000, 0]) {
          final bytes = file(xml, declaredLength: declared, zlibInstead: bomb);
          expect(
            reasonOf(decodePacketTracer(bytes, maxDecodedBytes: 1 * mib)),
            DecodeRejection.decompressionFailed,
            reason: 'declared $declared',
          );
        }
      });

      test('a stream far beyond the limit requests no more memory than the '
          'limit', () {
        // 512 MiB of zeros as a zlib stream of about 0.5 MB, without ever
        // allocating the 512 MiB. Without the limit while unpacking, memory
        // would grow by at least those 512 MiB; the peak of the process is
        // measured, and the threshold is far above what other tests allocate
        // alongside.
        final packed = BytesBuilder(copy: false);
        final sink = ZLibCodec().encoder.startChunkedConversion(
          ByteConversionSink.withCallback(packed.add),
        );
        final chunk = Uint8List(1 * mib);
        for (var i = 0; i < 512; i++) {
          sink.add(chunk);
        }
        sink.close();
        final bytes = file(
          xml,
          declaredLength: 1 * mib,
          zlibInstead: packed.takeBytes(),
        );

        final before = ProcessInfo.maxRss;
        final result = decodePacketTracer(bytes, maxDecodedBytes: 1 * mib);
        final growth = ProcessInfo.maxRss - before;

        expect(reasonOf(result), DecodeRejection.decompressionFailed);
        expect(growth, lessThan(128 * mib));
      });

      test('a stream above the default limit is rejected', () {
        final bomb = zeros(defaultMaxDecodedBytes ~/ mib + 6);
        final bytes = file(
          xml,
          declaredLength: defaultMaxDecodedBytes,
          zlibInstead: bomb,
        );
        expect(
          reasonOf(decodePacketTracer(bytes)),
          DecodeRejection.decompressionFailed,
        );
      });

      test('a stream exactly at its declaration is unpacked', () {
        final bytes = buildFile(Uint8List(1 * mib));
        expect(switch (decodePacketTracer(bytes, maxDecodedBytes: 1 * mib)) {
          DecodedXml(:final bytes) => bytes.length,
          DecodeRejected() => -1,
        }, 1 * mib);
      });
    });
  });

  group('test files', () {
    for (final MapEntry(key: name, value: version) in fixtureVersions.entries) {
      String xmlOfFixture() =>
          xmlTextOf(decodePacketTracer(readFixture(name)))!;

      test('$name decodes to XML of version $version', () {
        final text = xmlOfFixture();
        expect(text.startsWith('<PACKETTRACER5>'), isTrue);
        expect(
          RegExp(r'<VERSION>([^<]*)</VERSION>').firstMatch(text)?[1],
          version,
        );
      });

      test('$name carries the invented name in three places', () {
        final text = xmlOfFixture();
        expect(text, contains('\nErika Mustermann</TEXT>'));
        expect(text, contains('<NAME translate="true">PC-ErikaM</NAME>'));
        expect(
          text,
          contains('<LINE> description Anschluss Erika Mustermann</LINE>'),
        );
        final recent = RegExp(r'<FILE>([^<]*)</FILE>')
            .allMatches(text)
            .map((m) => m[1]);
        expect(recent, everyElement(startsWith(r'C:\Users\erika.mustermann\')));
      });
    }
  });
}
