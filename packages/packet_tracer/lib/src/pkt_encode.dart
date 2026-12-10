import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'pkt_cipher.dart';

/// Packs [xml] into the bytes of a `.pkt` file, the exact inverse of
/// `decodePacketTracer` (format: see `pkt_decode.dart`): compress like
/// `qCompress` (length big endian, zlib stream), inner obfuscation, Twofish in
/// EAX mode, outer obfuscation.
///
/// It only packs the given XML; it does not create or edit content, and it does
/// not check that [xml] is well-formed.
Uint8List encodePacketTracer(Uint8List xml) {
  final zlib = const ZLibEncoder().encodeBytes(xml);
  final payload = Uint8List(4 + zlib.length);
  ByteData.sublistView(payload).setUint32(0, xml.length, Endian.big);
  payload.setAll(4, zlib);
  return encryptPayload(payload);
}

/// Turns an already framed payload (length field and zlib stream, in any
/// state) into file bytes; it overwrites [payload]. Split from [encodePacketTracer] so that tests can
/// build files with a wrong length field or a broken zlib stream.
Uint8List encryptPayload(Uint8List payload) {
  xorInnerObfuscation(payload);
  final encrypted = packetTracerCipher.encrypt(
    nonce: packetTracerNonce,
    plaintext: payload,
  );
  return applyOuterObfuscation(encrypted);
}
