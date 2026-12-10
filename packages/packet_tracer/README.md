# packet_tracer

Reads and writes the XML inside Cisco Packet Tracer `.pkt` files, in pure Dart, for developers who need the contents of such files in their own software.

## Description

A `.pkt` file is XML behind obfuscation, encryption and compression. This package turns the bytes of a file into its XML document, rejecting anything it does not fully understand, and packs an XML document back into `.pkt` bytes. It does not interpret the XML (devices, configuration, cabling), and it does no file I/O: it takes and returns bytes.

Tested with files of Packet Tracer 8.2.2.0400 and 9.0.1.0858. `.pka` files (activities) are not covered. The package is not published to pub.dev for now.

## License

MIT, see [LICENSE](LICENSE).

Dependencies, all MIT or BSD:

| Package | License |
|---|---|
| `pointycastle` (Twofish and EAX) | MIT |
| `archive` (zlib) | MIT |
| `xml` | MIT |

Their own dependencies are MIT or BSD 3-Clause; `pubspec.yaml` lists them.

## Usage example

```dart
import 'dart:io';

import 'package:packet_tracer/packet_tracer.dart';

void main() {
  final bytes = File('network.pkt').readAsBytesSync();
  switch (readPacketTracer(bytes)) {
    case PacketTracerFile(:final version, :final root):
      print('Packet Tracer $version, ${root.findAllElements('DEVICE').length} devices');
    case ReadRejected(:final reason):
      print('Not read: $reason');
  }
}
```

## Quickstart

1. Add the package as a dependency (from a local path or a workspace).
2. Read the bytes of a `.pkt` file yourself (the package does no file I/O).
3. Call `readPacketTracer(bytes)` for a parsed tree, or `decodePacketTracer(bytes)` for the XML bytes.
4. Switch over the sealed result: a file, or a rejection with a reason.

# Guide

## Functions

- `decodePacketTracer(bytes)` returns `DecodedXml` (the XML as UTF-8 bytes, not checked for well-formedness) or `DecodeRejected` with a `DecodeRejection`: `tooLarge`, `tagMismatch` (not a `.pkt` file of the encrypted format, too short or modified) or `decompressionFailed` (incomplete stream, wrong length or checksum).
- `readPacketTracer(bytes)` decodes, parses the XML and checks the root element and the version element. It returns `PacketTracerFile` (the `version` text and the `root` element as `XmlElement` from `package:xml`) or `ReadRejected` with a `ReadRejection`: the reasons of decoding plus `xmlNotReadable` (invalid UTF-8, malformed XML, anything but whitespace beside the root element), `wrongRoot` (root element is not `PACKETTRACER5`) and `versionMissing` (element absent, repeated or not exactly one text node).
- `encodePacketTracer(xml)` returns `.pkt` bytes: the exact inverse of decoding. It only packs the given XML; it does not create or edit content and does not check that the XML is well-formed.

## Versions

The package reports the Packet Tracer version (the text of `PACKETTRACER5/VERSION`) and does not check it against a list. Only the versions named in the description are tested. Whether another version is acceptable is for the caller to decide, because newer versions write elements that have not been inventoried.

## Limits

A file larger than `defaultMaxFileBytes` (32 MiB) or declaring more than `defaultMaxDecodedBytes` (64 MiB) of XML is rejected with `tooLarge` before the expensive work starts; the key of the format is public, so anyone can build a file that would otherwise request a lot of memory. Both limits can be passed as `maxFileBytes` and `maxDecodedBytes`. The reasoning and measurements are in the comments of `lib/src/pkt_decode.dart`.

## Reading the tree

- Raw control characters in text and attributes arrive in the tree unchanged.
- Read the text of an element with `innerText`: an `XmlText` node alone misses CDATA sections.
- The XML can carry data about its creator and environment and free text written by a person; the inventory of the elements is in the comments of `lib/src/pkt_decode.dart`. Filtering that data is the caller's job.

# Developer notes

## Package structure

- `lib/packet_tracer.dart`: the public API.
- `lib/src/pkt_decode.dart`: decoding, limits and the format description, including the inventory of the XML contents.
- `lib/src/pkt_read.dart`: parsing and the checks of root and version.
- `lib/src/pkt_encode.dart`: encoding.
- `lib/src/pkt_cipher.dart`: key, nonce and the two obfuscation steps.
- `lib/src/twofish_eax.dart`: Twofish in EAX mode on top of `pointycastle`.
- `test/`: tests; `test/fixtures/` holds the three `.pkt` test files and the Twofish test vectors (`ECB_TBL.TXT`); `test/support/` holds helpers that build broken files.

## Further documentation

- [Glossary](GLOSSARY.md)
- [Decisions](docs/adr/)
- [Changelog](CHANGELOG.md)
