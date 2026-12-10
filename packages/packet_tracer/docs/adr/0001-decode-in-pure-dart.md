# 0001 Decode in pure Dart from the public format description

## Status

Accepted.

## Context

A `.pkt` file is XML behind obfuscation, encryption (Twofish in EAX mode with a fixed key) and compression. The format is not documented by its vendor. A public description exists in the project `aacanadaa/packet-tracer-pkt-format`, which is licensed under the GPL; this repository is licensed under MIT.

## Decision

The package decodes and encodes `.pkt` files itself, without an installed or running Packet Tracer. The code is written anew from the facts in the public description; no code from that project or any other GPL project is taken or translated.

Twofish and EAX come from `pointycastle`, pinned to exactly 4.0.0 (MIT; its dependencies `collection`, `convert` and `typed_data` are BSD 3-Clause). It is pure Dart without native libraries and passes the Twofish reference vectors of Schneier et al. and the EAX test vectors of Bellare, Rogaway and Wagner; the tests recompute both, so a new version of the package is adopted only if it still passes. It is used only with a 128-bit key, because its EAX mode does not process longer keys; if the format ever needs a longer one, EAX is written on top of the Twofish of the package. Decrypting uses `processBytes` and `doFinal`, never `process`, which does not check the tag; plaintext counts only after `doFinal` has returned. The zlib stream is unpacked by the package `archive` (MIT), so that the code needs no `dart:io`.

The code relies on internals of the EAX implementation of `pointycastle` (see the comment in `lib/src/twofish_eax.dart`), which is why the version is pinned exactly and not with a caret.

## Consequences

- The package runs on every platform Dart runs on, with no setup.
- Decoding is fast: about 10 ms for a file of 100 KB.
- Only the format family from Packet Tracer 5.3.3 on is understood (`.pka` is not covered).
- The package is not published to pub.dev for now: whether the license of Packet Tracer permits reading its format is not settled, and that decision is the developer's.

## Rejected

- **Driving a running Packet Tracer through its IPC interface (for example `pktctl`):** it requires a specific version of Packet Tracer on every machine with a one-time setup, opens every file in the user interface and is slower by orders of magnitude.
- **Embedding finished tools:** `pka2xml` is C++ with native libraries and is verified only for older versions; `ptexplorer` handles only the old format.
- **Writing Twofish and EAX ourselves:** Twofish is extensive and error-prone, and cryptographic code of our own gains nothing a checked package does not already offer.
- **Other packages:** `cipherlib` (BSD 3-Clause) has Twofish but neither EAX nor CMAC; `cryptography` and `encrypt` lack Twofish or EAX; `dart_pg` only wraps `pointycastle`.
- **Supporting `.pka` files (activities):** there is no need and no measurement.
