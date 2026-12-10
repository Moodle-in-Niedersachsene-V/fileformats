import 'dart:convert';
import 'dart:typed_data';

import 'package:packet_tracer/packet_tracer.dart';
import 'package:xml/xml.dart';

import 'fixtures.dart';

/// The test file [name] with [change] applied to its XML tree and packed
/// again, for tests that need a file with exactly one known difference.
Uint8List alteredFixture(String name, void Function(XmlDocument xml) change) {
  final xml = switch (decodePacketTracer(readFixture(name))) {
    DecodedXml(:final bytes) => utf8.decode(bytes),
    DecodeRejected(:final reason) => throw StateError('$reason'),
  };
  final document = XmlDocument.parse(xml);
  change(document);
  return encodePacketTracer(
    Uint8List.fromList(utf8.encode(document.toXmlString())),
  );
}

/// The topology of the Packet Tracer file with the [bytes].
PacketTracerTopology topologyOf(Uint8List bytes) =>
    switch (readPacketTracer(bytes)) {
      PacketTracerFile() && final file => PacketTracerTopology.fromFile(file),
      ReadRejected(:final reason) => throw StateError('$reason'),
    };

/// The `DEVICE` elements in file order.
List<XmlElement> deviceElements(XmlDocument xml) => xml.rootElement
    .getElement('NETWORK')!
    .getElement('DEVICES')!
    .findElements('DEVICE')
    .toList();

/// The `ENGINE` element of the device at [position] (from 1).
XmlElement engineElement(XmlDocument xml, int position) =>
    deviceElements(xml)[position - 1].getElement('ENGINE')!;

/// Removes the device at [position] (from 1) and its cables.
void removeDevice(XmlDocument xml, int position) {
  final device = deviceElements(xml)[position - 1];
  final reference = device
      .getElement('ENGINE')!
      .getElement('SAVE_REF_ID')!
      .innerText;
  removeCablesOf(xml, reference);
  device.remove();
}

/// Removes every cable that ends at the device with the `SAVE_REF_ID`
/// [reference].
void removeCablesOf(XmlDocument xml, String reference) {
  for (final link in xml.findAllElements('LINK').toList()) {
    if (link.findAllElements('FROM').first.innerText == reference ||
        link.findAllElements('TO').first.innerText == reference) {
      link.remove();
    }
  }
}

/// Puts the devices in reverse order.
void reverseDevices(XmlDocument xml) {
  final devices = deviceElements(xml);
  final parent = devices.first.parent!;
  for (final device in devices) {
    device.remove();
  }
  parent.children.addAll(devices.reversed);
}

/// Sets the name of the device at [position] (from 1).
void renameDevice(XmlDocument xml, int position, String name) {
  engineElement(xml, position).getElement('NAME')!.innerText = name;
}
