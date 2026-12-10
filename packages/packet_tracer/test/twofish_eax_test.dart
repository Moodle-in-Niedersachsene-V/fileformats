import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:packet_tracer/src/twofish_eax.dart';
import 'package:pointycastle/export.dart';
import 'package:test/test.dart';

Uint8List hex(String text) => Uint8List.fromList([
  for (var i = 0; i < text.length; i += 2)
    int.parse(text.substring(i, i + 2), radix: 16),
]);

// The Twofish reference vectors are in `test/fixtures/twofish/ECB_TBL.TXT`
// unchanged, the "Tables Known Answer Test" file from the known-answer tests of
// the Twofish authors (Bruce Schneier et al.): for each key length of 128, 192
// and 256 bits there are 49 consecutive encryptions in which key and plaintext
// arise from the ciphertexts of the previous steps.
// The file is included unchanged: according to the Twofish page of the authors
// it is free of copyright, so distributing it under MIT is safe.
// https://www.schneier.com/academic/twofish/ ->
// https://www.schneier.com/wp-content/uploads/2015/12/twofish-kat.zip

/// One step of the table: key, plaintext and ciphertext of one block, each in
/// hexadecimal.
typedef TwofishVector = ({
  int keyBits,
  int number,
  String key,
  String plaintext,
  String ciphertext,
});

/// Reads the file `ECB_TBL.TXT` unchanged.
List<TwofishVector> leseTwofishVectoren() {
  final lines = const LineSplitter().convert(
    File('test/fixtures/twofish/ECB_TBL.TXT').readAsStringSync(),
  );
  final vectors = <TwofishVector>[];
  var keyBits = 0;
  var number = 0;
  String? key;
  String? plaintext;
  for (final line in lines.map((z) => z.trim())) {
    final parts = line.split('=');
    if (parts.length != 2) continue;
    final (name, value) = (parts[0], parts[1]);
    switch (name) {
      case 'KEYSIZE':
        keyBits = int.parse(value);
      case 'I':
        number = int.parse(value);
      case 'KEY':
        key = value;
      case 'PT':
        plaintext = value;
      case 'CT':
        vectors.add((
          keyBits: keyBits,
          number: number,
          key: key!,
          plaintext: plaintext!,
          ciphertext: value,
        ));
    }
  }
  return vectors;
}

Uint8List twofishBlock(bool encrypt, Uint8List key, Uint8List input) {
  final engine = TwofishEngine()..init(encrypt, KeyParameter(key));
  final out = Uint8List(input.length);
  engine.processBlock(input, 0, out, 0);
  return out;
}

/// EAX with AES-128 through the package, with the same call order as
/// `TwofishEax`: `processBytes` in one call, then `doFinal`. When decrypting,
/// `doFinal` throws a [StateError] on a wrong tag.
Uint8List eaxAes(
  bool encrypt, {
  required Uint8List key,
  required Uint8List nonce,
  required Uint8List header,
  required Uint8List input,
}) {
  final eax = EAX(AESEngine())
    ..init(encrypt, AEADParameters(KeyParameter(key), 128, nonce, header));
  final output = Uint8List(eax.getOutputSize(input.length));
  final written = eax.processBytes(input, 0, input.length, output, 0);
  eax.doFinal(output, written);
  return output;
}

typedef EaxVector = ({
  String key,
  String nonce,
  String header,
  String plaintext,
  String ciphertextWithTag,
});

// Test vectors for EAX with AES-128 from appendix G of Mihir Bellare, Phillip
// Rogaway, David Wagner: "The EAX Mode of Operation (A Two-Pass
// Authenticated-Encryption Scheme Optimized for Simplicity and Efficiency)",
// full version of 18 January 2004, p. 43 f. The ciphertext carries the 16-byte
// tag at its end. The values were taken from the text of the paper by script:
// https://web.cs.ucdavis.edu/~rogaway/papers/eax.pdf
const eaxVectors = <EaxVector>[
  // Vector 1
  (
    key: '233952DEE4D5ED5F9B9C6D6FF80FF478',
    nonce: '62EC67F9C3A4A407FCB2A8C49031A8B3',
    header: '6BFB914FD07EAE6B',
    plaintext: '',
    ciphertextWithTag: 'E037830E8389F27B025A2D6527E79D01',
  ),
  // Vector 2
  (
    key: '91945D3F4DCBEE0BF45EF52255F095A4',
    nonce: 'BECAF043B0A23D843194BA972C66DEBD',
    header: 'FA3BFD4806EB53FA',
    plaintext: 'F7FB',
    ciphertextWithTag: '19DD5C4C9331049D0BDAB0277408F67967E5',
  ),
  // Vector 3
  (
    key: '01F74AD64077F2E704C0F60ADA3DD523',
    nonce: '70C3DB4F0D26368400A10ED05D2BFF5E',
    header: '234A3463C1264AC6',
    plaintext: '1A47CB4933',
    ciphertextWithTag: 'D851D5BAE03A59F238A23E39199DC9266626C40F80',
  ),
  // Vector 4
  (
    key: 'D07CF6CBB7F313BDDE66B727AFD3C5E8',
    nonce: '8408DFFF3C1A2B1292DC199E46B7D617',
    header: '33CCE2EABFF5A79D',
    plaintext: '481C9E39B1',
    ciphertextWithTag: '632A9D131AD4C168A4225D8E1FF755939974A7BEDE',
  ),
  // Vector 5
  (
    key: '35B6D0580005BBC12B0587124557D2C2',
    nonce: 'FDB6B06676EEDC5C61D74276E1F8E816',
    header: 'AEB96EAEBE2970E9',
    plaintext: '40D0C07DA5E4',
    ciphertextWithTag: '071DFE16C675CB0677E536F73AFE6A14B74EE49844DD',
  ),
  // Vector 6
  (
    key: 'BD8E6E11475E60B268784C38C62FEB22',
    nonce: '6EAC5C93072D8E8513F750935E46DA1B',
    header: 'D4482D1CA78DCE0F',
    plaintext: '4DE3B35C3FC039245BD1FB7D',
    ciphertextWithTag:
        '835BB4F15D743E350E728414ABB8644FD6CCB86947C5E10590210A4F',
  ),
  // Vector 7
  (
    key: '7C77D6E813BED5AC98BAA417477A2E7D',
    nonce: '1A8C98DCD73D38393B2BF1569DEEFC19',
    header: '65D2017990D62528',
    plaintext: '8B0A79306C9CE7ED99DAE4F87F8DD61636',
    ciphertextWithTag:
        '02083E3979DA014812F59F11D52630DA30137327D10649B0AA6E1C181DB617D7F2',
  ),
  // Vector 8
  (
    key: '5FFF20CAFAB119CA2FC73549E20F5B0D',
    nonce: 'DDE59B97D722156D4D9AFF2BC7559826',
    header: '54B9F04E6A09189A',
    plaintext: '1BDA122BCE8A8DBAF1877D962B8592DD2D56',
    ciphertextWithTag:
        '2EC47B2C4954A489AFC7BA4897EDCDAE8CC33B60450599BD02C96382902AEF7F832A',
  ),
  // Vector 9
  (
    key: 'A4A4782BCFFD3EC5E7EF6D8C34A56123',
    nonce: 'B781FCF2F75FA5A8DE97A9CA48E522EC',
    header: '899A175897561D7E',
    plaintext: '6CF36720872B8513F6EAB1A8A44438D5EF11',
    ciphertextWithTag:
        '0DE18FD0FDD91E7AF19F1D8EE8733938B1E8E7F6D2231618102FDB7FE55FF1991700',
  ),
  // Vector 10
  (
    key: '8395FCF1E95BEBD697BD010BC766AAC3',
    nonce: '22E7ADD93CFC6393C57EC0B3C17D6B44',
    header: '126735FCC320D25A',
    plaintext: 'CA40D7446E545FFAED3BD12A740A659FFBBB3CEAB7',
    ciphertextWithTag: 'CB8920F87A6C75CFF39627B56E3ED197C552D295A7CFC46AFC253B4652B1AF3795B124AB6E',
  ),
];

void main() {
  group('Twofish gegen die Referenzvectors von Schneier et al.', () {
    final vectors = leseTwofishVectoren();

    test('the table has 49 steps per key length', () {
      for (final bit in [128, 192, 256]) {
        final steps = vectors.where((v) => v.keyBits == bit);
        expect(steps.map((v) => v.number), [for (var i = 1; i <= 49; i++) i]);
        expect(steps.every((v) => v.key.length == bit ~/ 4), isTrue);
      }
      expect(vectors, hasLength(147));
    });

    for (final bit in [128, 192, 256]) {
      test('$bit-bit key: 49 steps encrypted and decrypted', () {
        for (final v in vectors.where((v) => v.keyBits == bit)) {
          final key = hex(v.key);
          final plaintext = hex(v.plaintext);
          final ciphertext = hex(v.ciphertext);
          expect(
            twofishBlock(true, key, plaintext),
            ciphertext,
            reason: 'encrypt, $bit bits, step ${v.number}',
          );
          expect(
            twofishBlock(false, key, ciphertext),
            plaintext,
            reason: 'decrypt, $bit bits, step ${v.number}',
          );
        }
      });
    }
  });

  group('EAX gegen die Testvectors von Bellare, Rogaway und Wagner', () {
    test('the list has all 10 vectors', () {
      expect(eaxVectors, hasLength(10));
    });

    for (final (number, v) in eaxVectors.indexed) {
      test('vector ${number + 1}: encrypt', () {
        final ergebnis = eaxAes(
          true,
          key: hex(v.key),
          nonce: hex(v.nonce),
          header: hex(v.header),
          input: hex(v.plaintext),
        );
        expect(ergebnis, hex(v.ciphertextWithTag));
      });

      test('vector ${number + 1}: decrypt', () {
        final ergebnis = eaxAes(
          false,
          key: hex(v.key),
          nonce: hex(v.nonce),
          header: hex(v.header),
          input: hex(v.ciphertextWithTag),
        );
        expect(ergebnis, hex(v.plaintext));
      });

      test('vector ${number + 1}: modified tag is rejected', () {
        final ciphertext = hex(v.ciphertextWithTag);
        ciphertext[ciphertext.length - 1] ^= 0x01;
        expect(
          () => eaxAes(
            false,
            key: hex(v.key),
            nonce: hex(v.nonce),
            header: hex(v.header),
            input: ciphertext,
          ),
          throwsStateError,
        );
      });
    }
  });

  group('TwofishEax', () {
    final key = hex('000102030405060708090A0B0C0D0E0F');
    final nonce = hex('F0E0D0C0B0A090807060504030201000');
    final header = hex('4845414445522D44415441');
    final plaintext = Uint8List.fromList(
      utf8.encode('Erika Mustermann, router R1: hostname R1, 3 interfaces.'),
    );
    final eax = TwofishEax(key);

    Uint8List encrypted() =>
        eax.encrypt(nonce: nonce, plaintext: plaintext, header: header);

    test('round trip returns the plaintext', () {
      final ciphertextWithTag = encrypted();
      expect(ciphertextWithTag, hasLength(plaintext.length + 16));
      expect(ciphertextWithTag.sublist(0, plaintext.length), isNot(plaintext));

      final ergebnis = eax.decrypt(
        nonce: nonce,
        ciphertextWithTag: ciphertextWithTag,
        header: header,
      );
      expect(ergebnis, isA<EaxPlaintext>());
      expect((ergebnis as EaxPlaintext).bytes, plaintext);
    });

    test('round trip works without a header and with empty plaintext', () {
      for (final text in [plaintext, Uint8List(0)]) {
        final ciphertextWithTag = eax.encrypt(nonce: nonce, plaintext: text);
        final ergebnis = eax.decrypt(
          nonce: nonce,
          ciphertextWithTag: ciphertextWithTag,
        );
        expect((ergebnis as EaxPlaintext).bytes, text);
      }
    });

    test('round trip holds for all lengths around the block boundaries', () {
      for (var length = 0; length <= 70; length++) {
        final text = Uint8List.fromList([for (var i = 0; i < length; i++) i]);
        final ciphertextWithTag = eax.encrypt(
          nonce: nonce,
          plaintext: text,
          header: header,
        );
        final ergebnis = eax.decrypt(
          nonce: nonce,
          ciphertextWithTag: ciphertextWithTag,
          header: header,
        );
        expect(
          (ergebnis as EaxPlaintext).bytes,
          text,
          reason: 'length $length',
        );
      }
    });

    test('every modified byte of ciphertext or tag is rejected', () {
      final original = encrypted();
      for (var i = 0; i < original.length; i++) {
        final tampered = Uint8List.fromList(original)..[i] ^= 0x80;
        final ergebnis = eax.decrypt(
          nonce: nonce,
          ciphertextWithTag: tampered,
          header: header,
        );
        expect(
          ergebnis,
          isA<EaxRejected>().having(
            (e) => e.reason,
            'reason',
            EaxRejection.tagMismatch,
          ),
          reason: 'byte $i',
        );
      }
    });

    test('wrong nonce, wrong header, missing header and wrong '
        'key are rejected', () {
      final ciphertextWithTag = encrypted();
      final otherNonce = Uint8List.fromList(nonce)..[0] ^= 0x01;
      final otherHeader = Uint8List.fromList(header)..[0] ^= 0x01;
      final otherKey = Uint8List.fromList(key)..[0] ^= 0x01;

      expect(
        eax.decrypt(
          nonce: otherNonce,
          ciphertextWithTag: ciphertextWithTag,
          header: header,
        ),
        isA<EaxRejected>(),
      );
      expect(
        eax.decrypt(
          nonce: nonce,
          ciphertextWithTag: ciphertextWithTag,
          header: otherHeader,
        ),
        isA<EaxRejected>(),
      );
      expect(
        eax.decrypt(nonce: nonce, ciphertextWithTag: ciphertextWithTag),
        isA<EaxRejected>(),
      );
      expect(
        TwofishEax(otherKey).decrypt(
          nonce: nonce,
          ciphertextWithTag: ciphertextWithTag,
          header: header,
        ),
        isA<EaxRejected>(),
      );
    });

    test('input shorter than the tag is rejected', () {
      for (final length in [0, 1, 15]) {
        final ergebnis = eax.decrypt(
          nonce: nonce,
          ciphertextWithTag: Uint8List(length),
        );
        expect(
          ergebnis,
          isA<EaxRejected>().having(
            (e) => e.reason,
            'reason',
            EaxRejection.tooShort,
          ),
        );
      }
    });

    test('a key of 16 bytes works, other lengths are rejected', () {
      expect(() => TwofishEax(Uint8List(16)), returnsNormally);
      for (final length in [0, 15, 17, 24, 32]) {
        expect(
          () => TwofishEax(Uint8List(length)),
          throwsArgumentError,
          reason: '$length bytes',
        );
      }
    });
  });
}
