/// Reads a Packet Tracer file (`.pkt`) to an XML tree: [readPacketTracer].
///
/// Only what passes the checks of [decodePacketTracer], is readable as XML,
/// has the root element `PACKETTRACER5` and carries exactly one text node in
/// `PACKETTRACER5/VERSION` is read. Everything else is rejected; there is no
/// partial success, because nothing is known about a half-understood file. The
/// version is reported as it is written; whether a version is acceptable is
/// for the caller to decide, because newer versions write elements that were
/// not inventoried (9.0.1 writes additional paths compared to 8.2.2).
///
/// ## Reading the XML
///
/// With `package:xml` (MIT; its dependency `petitparser` is MIT too, the
/// others BSD 3-Clause, see `pubspec.yaml`). A parser of our own is not
/// needed: the package copes with what occurs in the files and is fast enough
/// (see "Measurement").
///
/// Raw control characters: Cisco banners are delimited by, for example, the
/// character 0x03, so the XML must be read tolerantly. `package:xml` does not
/// check the character set of XML 1.0; measured with version 7.1.0, all
/// characters from 0x00 to 0x1F and 0x7F are read in text and attribute values,
/// also as numeric references (`&#3;`), and arrive in the tree **unchanged**.
/// Nothing is removed, replaced or moved, and a carriage return (0x0D) stays as
/// it is: this step changes no character and no position in the text. The
/// package is also more lenient than XML 1.0 in other respects (a single `&` or
/// `]]>` in text, duplicate attributes, a `<` in an attribute value, a
/// reference like `&#xZZ;`); it reads what is there and changes nothing.
///
/// In contrast, [ReadRejection.xmlNotReadable] is returned where tolerance
/// could alter or hide content or the file is not fully understood:
///
/// * Invalid UTF-8. Replacing it (U+FFFD in place of the invalid byte) would
///   alter text written in Latin-1, such as "Müller", without any trace.
/// * Unclosed or wrongly nested elements, a `<` in text, several root
///   elements, empty content.
/// * At the top level anything but the root element and whitespace: text,
///   declaration, DOCTYPE, comments, processing instructions. The measured
///   files have none of it (no XML declaration).
///
/// Entities: the five predefined ones and numeric references are resolved; an
/// unknown `&name;` stays as text, and entities of a DOCTYPE declaration are
/// never resolved (no blow-up through nested entities). A numeric reference to
/// an invalid character (such as `&#xD800;`) yields U+FFFD.
///
/// Nesting is not limited; even with 100 000 levels the parser does not
/// overflow (measured). Memory is the limit, and the size of the unpacked XML
/// is already limited by [decodePacketTracer] (section "Limits" there, with the
/// memory need of the tree as yardstick).
///
/// Whoever reads the text of an element uses `innerText`: an `XmlText` node
/// alone misses CDATA sections, and the test files have them (six to seven per
/// file, in `OPTIONS/SCRIPT_MODULE_MANAGER/.../DATA_STORE/CONTENT`).
///
/// ## Version
///
/// The version is the text in `PACKETTRACER5/VERSION`, returned unchanged,
/// without trimming. If the element is missing, occurs more than once or does
/// not consist of exactly one text node, the version counts as missing
/// ([ReadRejection.versionMissing]).
///
/// ## Measurement
///
/// In the Dart VM (JIT), decrypting, UTF-8 decoding, parsing and checking
/// together take about 0.2 s for the three test files (83 to 96 KB, unpacked
/// 1.1 to 1.2 MB of XML, about 75 000 nodes) on the very first call (JIT
/// warm-up), and 0.05 to 0.08 s per file afterwards; parsing accounts for most
/// of it.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import 'pkt_decode.dart';

const _rootElement = 'PACKETTRACER5';
const _versionElement = 'VERSION';

/// Reads the Packet Tracer file with the [bytes] to a tree.
///
/// [maxFileBytes] and [maxDecodedBytes] are the limits of
/// [decodePacketTracer].
ReadResult readPacketTracer(
  Uint8List bytes, {
  int maxFileBytes = defaultMaxFileBytes,
  int maxDecodedBytes = defaultMaxDecodedBytes,
}) {
  final decoded = decodePacketTracer(
    bytes,
    maxFileBytes: maxFileBytes,
    maxDecodedBytes: maxDecodedBytes,
  );
  return switch (decoded) {
    DecodeRejected(:final reason) => ReadRejected(_taken(reason)),
    DecodedXml(bytes: final xml) => _readXml(xml),
  };
}

ReadResult _readXml(Uint8List xml) {
  final String text;
  try {
    text = utf8.decode(xml);
  } on FormatException {
    return const ReadRejected(ReadRejection.xmlNotReadable);
  }
  final XmlDocument document;
  try {
    document = XmlDocument.parse(text);
  } on XmlException {
    return const ReadRejected(ReadRejection.xmlNotReadable);
  }
  final root = document.rootElement;
  final onlyRootAndWhitespace = document.children.every(
    (node) =>
        identical(node, root) || (node is XmlText && node.value.trim().isEmpty),
  );
  if (!onlyRootAndWhitespace) {
    return const ReadRejected(ReadRejection.xmlNotReadable);
  }
  if (root.name.qualified != _rootElement) {
    return const ReadRejected(ReadRejection.wrongRoot);
  }
  final version = _version(root);
  if (version == null) {
    return const ReadRejected(ReadRejection.versionMissing);
  }
  return PacketTracerFile(version, root);
}

/// The text of `VERSION` under [root]; `null` if the element is missing,
/// occurs more than once or does not consist of exactly one text node.
String? _version(XmlElement root) {
  final elements = root.findElements(_versionElement).toList();
  if (elements.length != 1) return null;
  final children = elements.single.children;
  if (children.length != 1) return null;
  final child = children.single;
  return child is XmlText ? child.value : null;
}

ReadRejection _taken(DecodeRejection reason) => switch (reason) {
  DecodeRejection.tagMismatch => ReadRejection.tagMismatch,
  DecodeRejection.decompressionFailed => ReadRejection.decompressionFailed,
  DecodeRejection.tooLarge => ReadRejection.tooLarge,
};

/// Outcome of [readPacketTracer]: a tree or a reason without content.
sealed class ReadResult {
  const ReadResult();
}

/// A file that was read: [version] is the text of `PACKETTRACER5/VERSION`,
/// [root] the root element `PACKETTRACER5`.
final class PacketTracerFile extends ReadResult {
  final String version;
  final XmlElement root;

  const PacketTracerFile(this.version, this.root);
}

/// The file is not read. Nothing comes out of it.
final class ReadRejected extends ReadResult {
  final ReadRejection reason;

  const ReadRejected(this.reason);
}

enum ReadRejection {
  /// The tag does not match: the file is not a Packet Tracer file of the
  /// encrypted format (5.3.3 and later), is too short, or was modified.
  tagMismatch,

  /// The decrypted content does not unpack completely, or its length or
  /// checksum do not match.
  decompressionFailed,

  /// The file is larger than the file limit, or its unpacked content would be
  /// larger than the decoded limit (see "Limits" in [decodePacketTracer]).
  tooLarge,

  /// The content is not readable XML (see "Reading the XML" in the library
  /// comment of this file).
  xmlNotReadable,

  /// The root element of the XML is not `PACKETTRACER5`.
  wrongRoot,

  /// The version element is missing, occurs more than once or does not consist
  /// of exactly one text node.
  versionMissing,
}
