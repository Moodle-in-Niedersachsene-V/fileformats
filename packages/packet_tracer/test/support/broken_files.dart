import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:packet_tracer/src/pkt_encode.dart';

/// Builds a `.pkt` file from [xml] like `encodePacketTracer`, but lets a test
/// break it: [declaredLength] replaces the length field before the zlib
/// stream, [zlibInstead] the zlib stream itself.
Uint8List buildFile(
  Uint8List xml, {
  int? declaredLength,
  Uint8List? zlibInstead,
}) {
  final zlib = zlibInstead ?? const ZLibEncoder().encodeBytes(xml);
  final payload = Uint8List(4 + zlib.length);
  ByteData.sublistView(payload)
      .setUint32(0, declaredLength ?? xml.length, Endian.big);
  payload.setAll(4, zlib);
  return encryptPayload(payload);
}
