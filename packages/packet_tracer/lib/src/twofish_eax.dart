import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// Twofish in EAX mode with a 128-bit key and a 128-bit tag, on bytes.
///
/// Twofish and EAX come from `pointycastle`. Using that package has four
/// pitfalls, which this class avoids:
///
/// * `EAX.process` decrypts without checking the tag. Decryption therefore
///   uses only `processBytes` followed by `doFinal`; the tag is checked only
///   when `doFinal` returns. With a wrong tag it throws a [StateError]; the
///   plaintext produced up to then is discarded and never handed out.
/// * Without [AEADParameters] the tag is only half a block long (8 bytes).
///   The 16 bytes of the format are available only through
///   `AEADParameters(…, 128, …)`.
/// * The EAX mode of the package handles only 128-bit keys, although
///   `TwofishEngine` also supports 192 and 256 bits: `CMac.init` creates a
///   zero IV of key length, which the CBC mode accepts with 16-byte blocks
///   only at 16 bytes. Any other key is therefore rejected up front.
/// * Ciphertext and tag go into a single `processBytes` call. The package
///   keeps the last 16 bytes in a ring buffer that `doFinal` reads from the
///   write pointer without wrapping; after several calls `doFinal` usually
///   fails with a `RangeError` instead of checking the tag.
///
/// The tests recompute the reference vectors of Twofish and EAX, so a new
/// version of the package is adopted only if it still passes.
///
/// Measurement: decrypting (Twofish, CTR and CMAC together) runs at about
/// 40 MiB/s in the Dart VM and about 35 MiB/s in an executable built with
/// `dart compile exe`; a 5 MiB file takes about 0.15 s, a 20 MiB file about
/// 0.6 s.
final class TwofishEax {
  /// Key length in bytes; the EAX of the package supports no longer key.
  static const keyLength = 16;

  /// Length in bytes of the tag appended to the ciphertext.
  static const tagLength = 16;

  final Uint8List _key;

  /// Throws an [ArgumentError] if [key] is not exactly [keyLength] bytes long.
  TwofishEax(Uint8List key) : _key = Uint8List.fromList(key) {
    if (key.length != keyLength) {
      throw ArgumentError.value(
        key.length,
        'key',
        'The key must be exactly $keyLength bytes long',
      );
    }
  }

  /// Returns the ciphertext with the tag ([tagLength] bytes) appended.
  Uint8List encrypt({
    required Uint8List nonce,
    required Uint8List plaintext,
    Uint8List? header,
  }) {
    final eax = _eax(true, nonce, header);
    final output = Uint8List(eax.getOutputSize(plaintext.length));
    final written = eax.processBytes(plaintext, 0, plaintext.length, output, 0);
    eax.doFinal(output, written);
    return output;
  }

  /// Decrypts [ciphertextWithTag] and returns the plaintext only if the tag
  /// matches key, [nonce], [header] and ciphertext; otherwise [EaxRejected].
  EaxResult decrypt({
    required Uint8List nonce,
    required Uint8List ciphertextWithTag,
    Uint8List? header,
  }) {
    if (ciphertextWithTag.length < tagLength) {
      return const EaxRejected(EaxRejection.tooShort);
    }
    final eax = _eax(false, nonce, header);
    final output = Uint8List(eax.getOutputSize(ciphertextWithTag.length));
    try {
      eax.processBytes(
        ciphertextWithTag,
        0,
        ciphertextWithTag.length,
        output,
        0,
      );
      eax.doFinal(output, 0);
    } on StateError {
      // After the length check above, the package throws a StateError only
      // when the tag does not match.
      output.fillRange(0, output.length, 0);
      return const EaxRejected(EaxRejection.tagMismatch);
    }
    return EaxPlaintext(output);
  }

  EAX _eax(bool forEncryption, Uint8List nonce, Uint8List? header) {
    return EAX(TwofishEngine())..init(
      forEncryption,
      AEADParameters(
        KeyParameter(_key),
        tagLength * 8,
        nonce,
        header ?? Uint8List(0),
      ),
    );
  }
}

/// Outcome of [TwofishEax.decrypt]: either checked plaintext or a rejection
/// without any plaintext.
sealed class EaxResult {
  const EaxResult();
}

/// The tag matched; [bytes] is the plaintext.
final class EaxPlaintext extends EaxResult {
  final Uint8List bytes;

  const EaxPlaintext(this.bytes);
}

/// There is no plaintext because the check failed.
final class EaxRejected extends EaxResult {
  final EaxRejection reason;

  const EaxRejected(this.reason);
}

enum EaxRejection {
  /// The input is shorter than the tag.
  tooShort,

  /// The tag does not match key, nonce, header and ciphertext: the data was
  /// modified, or key, nonce or header are wrong.
  tagMismatch,
}
