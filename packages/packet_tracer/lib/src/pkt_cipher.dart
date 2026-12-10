import 'dart:typed_data';

import 'twofish_eax.dart';

/// The key of the format: 16 bytes of `0x89`. It is public knowledge, so the
/// encryption protects against nothing; the tag is the only integrity check.
final packetTracerCipher = TwofishEax(
  Uint8List(TwofishEax.keyLength)..fillRange(0, TwofishEax.keyLength, 0x89),
);

/// The nonce of the format: 16 bytes of `0x10`.
final packetTracerNonce = Uint8List(16)..fillRange(0, 16, 0x10);

/// Applies or removes the inner obfuscation in place: byte `i` of a text of
/// length `m` is combined (XOR) with `(m - i) & 0xFF`. The step is its own
/// inverse.
void xorInnerObfuscation(Uint8List bytes) {
  final m = bytes.length;
  for (var i = 0; i < m; i++) {
    bytes[i] ^= (m - i) & 0xFF;
  }
}

/// Removes the outer obfuscation: byte `i` of the result is byte `n - 1 - i`
/// of [file] XOR `(n * (1 - i)) & 0xFF`, where `n` is the length of the whole
/// file including the tag.
///
/// Writes straight into the result buffer: a list that is copied afterwards
/// takes eight bytes per byte of the file (253 MiB more peak for 31.6 MiB).
Uint8List removeOuterObfuscation(Uint8List file) {
  final n = file.length;
  final result = Uint8List(n);
  for (var i = 0; i < n; i++) {
    result[i] = file[n - 1 - i] ^ ((n * (1 - i)) & 0xFF);
  }
  return result;
}

/// The inverse of [removeOuterObfuscation].
Uint8List applyOuterObfuscation(Uint8List encrypted) {
  final n = encrypted.length;
  final file = Uint8List(n);
  for (var i = 0; i < n; i++) {
    file[n - 1 - i] = encrypted[i] ^ ((n * (1 - i)) & 0xFF);
  }
  return file;
}
