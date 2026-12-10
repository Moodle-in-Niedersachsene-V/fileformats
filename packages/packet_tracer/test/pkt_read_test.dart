import 'dart:convert';
import 'dart:typed_data';

import 'package:packet_tracer/packet_tracer.dart';
import 'package:test/test.dart';
import 'package:xml/xml.dart';

import 'support/broken_files.dart';
import 'support/fixtures.dart';

const _inventedName = 'Erika Mustermann';

/// The bytes of a Packet Tracer file with the [xml].
Uint8List _file(String xml) =>
    encodePacketTracer(Uint8List.fromList(utf8.encode(xml)));

/// An XML with root element and [version] and the [rest] behind it.
String _xml(String version, [String rest = '']) =>
    '<PACKETTRACER5>\n<VERSION>$version</VERSION>\n$rest</PACKETTRACER5>\n';

/// The test file [name] with [change] applied to its XML and packed again.
/// Fails if [change] changes nothing.
Uint8List _fixtureChanged(String name, String Function(String) change) {
  final original = switch (decodePacketTracer(readFixture(name))) {
    DecodedXml(:final bytes) => utf8.decode(bytes),
    DecodeRejected() => throw StateError('test file not readable'),
  };
  final changed = change(original);
  expect(changed, isNot(original), reason: 'the change changes nothing');
  return encodePacketTracer(Uint8List.fromList(utf8.encode(changed)));
}

ReadRejection? _reason(ReadResult result) => switch (result) {
  ReadRejected(:final reason) => reason,
  PacketTracerFile() => null,
};

PacketTracerFile _read(ReadResult result) => switch (result) {
  PacketTracerFile() => result,
  ReadRejected(:final reason) => throw TestFailure('rejected: $reason'),
};

void main() {
  group('test files', () {
    for (final MapEntry(key: name, value: version) in fixtureVersions.entries) {
      test('$name is read as version $version', () {
        final file = _read(readPacketTracer(readFixture(name)));
        expect(file.version, version);
        expect(file.root.name.qualified, 'PACKETTRACER5');
        expect(file.root.getElement('VERSION')?.innerText, version);
      });

      test('$name: the tree holds the content of the file', () {
        final root = _read(readPacketTracer(readFixture(name))).root;
        expect(root.findAllElements('DEVICE'), isNotEmpty);
        expect(
          root.findAllElements('NAME').map((e) => e.innerText),
          contains('PC-ErikaM'),
        );
        expect(
          root.findAllElements('LINE').map((e) => e.innerText),
          contains(' description Anschluss $_inventedName'),
        );
      });

      test('$name: innerText covers CDATA sections too', () {
        final root = _read(readPacketTracer(readFixture(name))).root;
        final sections = root.descendants.whereType<XmlCDATA>().toList();
        expect(sections, isNotEmpty);
        for (final section in sections) {
          expect(section.parent!.innerText, contains(section.value));
        }
      });
    }
  });

  group('modified and foreign files', () {
    test('a modified byte is rejected', () {
      final length = readFixture('vlan_task_8.2.2.pkt').length;
      for (final position in [0, 20, length ~/ 2, length - 17, length - 1]) {
        final bytes = readFixture('vlan_task_8.2.2.pkt');
        bytes[position] ^= 0x01;
        expect(
          _reason(readPacketTracer(bytes)),
          ReadRejection.tagMismatch,
          reason: 'byte $position',
        );
      }
    });

    test('empty, short, foreign and text files are rejected', () {
      for (final bytes in [
        Uint8List(0),
        Uint8List(15),
        Uint8List.fromList(utf8.encode(_xml('8.2.2.0400'))),
        Uint8List.fromList(List.generate(5000, (i) => i * 7)),
      ]) {
        expect(_reason(readPacketTracer(bytes)), ReadRejection.tagMismatch);
      }
    });

    test('a file above a limit is rejected', () {
      final bytes = readFixture('vlan_task_8.2.2.pkt');
      expect(
        _reason(readPacketTracer(bytes, maxFileBytes: bytes.length - 1)),
        ReadRejection.tooLarge,
      );
      expect(
        _reason(readPacketTracer(bytes, maxDecodedBytes: 1000)),
        ReadRejection.tooLarge,
      );
      expect(
        _reason(readPacketTracer(Uint8List(defaultMaxFileBytes + 1))),
        ReadRejection.tooLarge,
      );
    });

    test('a content that does not unpack is rejected', () {
      final xml = Uint8List.fromList(utf8.encode(_xml('8.2.2.0400')));
      final bytes = buildFile(xml, declaredLength: xml.length + 1);
      expect(
        _reason(readPacketTracer(bytes)),
        ReadRejection.decompressionFailed,
      );
    });
  });

  group('version', () {
    test('the version is reported as written, without a list of versions', () {
      for (final version in [
        '8.2.2.0400',
        '9.0.1.0858',
        '7.0.0.0000',
        '10.0.0.0000',
        'x y',
        ' 8.2.2.0400 ',
        '8.2.2.0400\n',
        '8.2.2.0400​',
        _inventedName,
      ]) {
        expect(
          _read(readPacketTracer(_file(_xml(version)))).version,
          version,
          reason: 'version "$version"',
        );
      }
    });

    test('a version element that is missing, repeated or not exactly one text '
        'node is rejected', () {
      for (final xml in [
        '<PACKETTRACER5>\n</PACKETTRACER5>\n',
        '<PACKETTRACER5><VERSION/></PACKETTRACER5>',
        '<PACKETTRACER5><VERSION></VERSION></PACKETTRACER5>',
        '<PACKETTRACER5><OPTIONS><VERSION>8.2.2.0400</VERSION></OPTIONS>'
            '</PACKETTRACER5>',
        '<PACKETTRACER5><VERSION>8.2.2.0400</VERSION>'
            '<VERSION>8.2.2.0400</VERSION></PACKETTRACER5>',
        '<PACKETTRACER5><VERSION>8.2.2.0400</VERSION>'
            '<VERSION>9.0.1.0858</VERSION></PACKETTRACER5>',
        '<PACKETTRACER5><VERSION><X/>8.2.2.0400</VERSION></PACKETTRACER5>',
        '<PACKETTRACER5><VERSION>8.2.2.0400<X/></VERSION></PACKETTRACER5>',
        '<PACKETTRACER5><VERSION><![CDATA[8.2.2.0400]]></VERSION>'
            '</PACKETTRACER5>',
        '<PACKETTRACER5><VERSION>8.2.2<!--c-->.0400</VERSION></PACKETTRACER5>',
      ]) {
        expect(
          _reason(readPacketTracer(_file(xml))),
          ReadRejection.versionMissing,
          reason: xml,
        );
      }
    });

    test('a test file with another version is read with that version', () {
      final bytes = _fixtureChanged(
        'vlan_task_8.2.2.pkt',
        (xml) => xml.replaceFirst(
          '<VERSION>8.2.2.0400</VERSION>',
          '<VERSION>8.2.2.0401</VERSION>',
        ),
      );
      expect(_read(readPacketTracer(bytes)).version, '8.2.2.0401');
    });
  });

  group('root element', () {
    test('another root element is rejected', () {
      for (final name in [
        'PACKETTRACER4',
        'packettracer5',
        'PACKETTRACER5x',
        'NETWORK',
        'x:PACKETTRACER5 xmlns:x="urn:x"',
      ]) {
        final end = name.split(' ').first;
        final xml = '<$name><VERSION>8.2.2.0400</VERSION></$end>';
        expect(
          _reason(readPacketTracer(_file(xml))),
          ReadRejection.wrongRoot,
          reason: name,
        );
      }
    });
  });

  group('control characters', () {
    final controlCharacters = [
      for (var c = 0; c < 0x20; c++)
        if (c != 0x09 && c != 0x0A && c != 0x0D) c,
      0x7F,
    ];

    test('raw control characters in text are read unchanged', () {
      for (final c in controlCharacters) {
        final char = String.fromCharCode(c);
        final text = 'banner motd ${char}Erika$char Mustermann$char';
        final file = _read(
          readPacketTracer(_file(_xml('8.2.2.0400', '<LINE>$text</LINE>\n'))),
        );
        expect(
          file.root.getElement('LINE')!.innerText,
          text,
          reason: 'character 0x${c.toRadixString(16)}',
        );
      }
    });

    test('raw control characters in attributes and as references are read', () {
      final file = _read(
        readPacketTracer(
          _file(
            _xml('8.2.2.0400', '<LINE n="a\x03b\x1Bc">x&#3;y&#x1B;z</LINE>\n'),
          ),
        ),
      );
      final line = file.root.getElement('LINE')!;
      expect(line.getAttribute('n'), 'a\x03b\x1Bc');
      expect(line.innerText, 'x\x03y\x1Bz');
    });

    test('carriage return and tab stay as they are', () {
      final file = _read(
        readPacketTracer(
          _file(_xml('8.2.2.0400', '<LINE>a\r\nb\rc\td</LINE>\n')),
        ),
      );
      expect(file.root.getElement('LINE')!.innerText, 'a\r\nb\rc\td');
    });

    test('a control character in a test file is kept', () {
      for (final MapEntry(key: name, value: version) in {
        'vlan_task_8.2.2.pkt': '8.2.2.0400',
        'vlan_task_9.0.1.pkt': '9.0.1.0858',
      }.entries) {
        const line = ' description Anschluss $_inventedName';
        final bytes = _fixtureChanged(
          name,
          (xml) => xml.replaceFirst(
            '<LINE>$line</LINE>',
            '<LINE> description Anschluss \x03$_inventedName\x03</LINE>',
          ),
        );
        final file = _read(readPacketTracer(bytes));
        expect(file.version, version);
        expect(
          file.root.findAllElements('LINE').map((e) => e.innerText),
          contains(' description Anschluss \x03$_inventedName\x03'),
        );
      }
    });

    test('whitespace around the root element does not matter', () {
      final file = _read(
        readPacketTracer(_file('\n \t${_xml('8.2.2.0400')}\r\n\n')),
      );
      expect(file.version, '8.2.2.0400');
    });
  });

  group('broken XML', () {
    Uint8List withByte(List<int> before, List<int> after, int byte) =>
        encodePacketTracer(Uint8List.fromList([...before, byte, ...after]));

    test('unreadable XML is rejected', () {
      for (final xml in [
        '<PACKETTRACER5><VERSION>8.2.2.0400</VERSION>',
        '<PACKETTRACER5><VERSION>8.2.2.0400</VERSION></PACKETTRACER5',
        '<PACKETTRACER5><A><VERSION>8.2.2.0400</VERSION></A></PACKETTRACER5>'
            '</A>',
        '<PACKETTRACER5><VERSION>8.2.2.0400</VERSION><A></B></PACKETTRACER5>',
        '<PACKETTRACER5><VERSION>8.2.2.0400</VERSION><L>a < b</L>'
            '</PACKETTRACER5>',
        '<PACKETTRACER5><VERSION>8.2.2.0400</VERSION></PACKETTRACER5>'
            '<PACKETTRACER5><VERSION>8.2.2.0400</VERSION></PACKETTRACER5>',
        'Text without elements',
        '{"json": true}',
      ]) {
        expect(
          _reason(readPacketTracer(_file(xml))),
          ReadRejection.xmlNotReadable,
          reason: xml,
        );
      }
    });

    test('foreign content outside the root element is rejected', () {
      final xml = _xml('8.2.2.0400');
      for (final before in [
        'x',
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<!DOCTYPE PACKETTRACER5>',
        '<!-- $_inventedName -->',
        '<?pi $_inventedName?>',
      ]) {
        expect(
          _reason(readPacketTracer(_file('$before\n$xml'))),
          ReadRejection.xmlNotReadable,
          reason: 'before: $before',
        );
      }
      for (final after in ['x', '<!-- c -->', '<?pi c?>', '<A/>']) {
        expect(
          _reason(readPacketTracer(_file('$xml$after'))),
          ReadRejection.xmlNotReadable,
          reason: 'after: $after',
        );
      }
    });

    test('invalid UTF-8 is rejected instead of replaced', () {
      final before = utf8.encode(
        '${_xml('8.2.2.0400').replaceFirst('</PACKETTRACER5>\n', '')}<L>M',
      );
      final after = utf8.encode('ller</L></PACKETTRACER5>\n');
      // 0xFC is "ü" in Latin-1; 0xC3 alone and 0xFF are never valid.
      for (final byte in [0xFC, 0xC3, 0xFF, 0x80]) {
        expect(
          _reason(readPacketTracer(withByte(before, after, byte))),
          ReadRejection.xmlNotReadable,
          reason: 'byte 0x${byte.toRadixString(16)}',
        );
      }
    });

    test('an unknown entity stays as text', () {
      final file = _read(
        readPacketTracer(
          _file(_xml('8.2.2.0400', '<L>a&e;b &lt;&amp;&gt;</L>\n')),
        ),
      );
      expect(file.root.getElement('L')!.innerText, 'a&e;b <&>');
    });

    test('deeply nested XML is read without crashing', () {
      const depth = 20000;
      final xml = _xml('8.2.2.0400', '${'<A>' * depth}x${'</A>' * depth}\n');
      expect(_read(readPacketTracer(_file(xml))).version, '8.2.2.0400');
    });
  });
}
