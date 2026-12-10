import 'dart:convert';
import 'dart:typed_data';

import 'package:packet_tracer/packet_tracer.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

Uint8List xmlOf(Uint8List file) => switch (decodePacketTracer(file)) {
  DecodedXml(:final bytes) => bytes,
  DecodeRejected(:final reason) => throw TestFailure('rejected: $reason'),
};

void main() {
  test('the output decodes to the given XML', () {
    final xml = Uint8List.fromList(
      utf8.encode('<PACKETTRACER5><VERSION>1</VERSION>\x03</PACKETTRACER5>'),
    );
    expect(xmlOf(encodePacketTracer(xml)), xml);
  });

  test('empty XML round-trips, since encoding does not check content', () {
    expect(xmlOf(encodePacketTracer(Uint8List(0))), isEmpty);
  });

  test('the input is not changed', () {
    final xml = Uint8List.fromList(utf8.encode('<A/>'));
    final copy = Uint8List.fromList(xml);
    encodePacketTracer(xml);
    expect(xml, copy);
  });

  for (final name in fixtureVersions.keys) {
    test('$name survives decode, encode and read with the same XML', () {
      final original = readFixture(name);
      final xml = xmlOf(original);
      final again = encodePacketTracer(xml);

      expect(xmlOf(again), xml);
      final first = readPacketTracer(original) as PacketTracerFile;
      final second = readPacketTracer(again) as PacketTracerFile;
      expect(second.version, first.version);
      expect(second.root.toXmlString(), first.root.toXmlString());
    });
  }
}
