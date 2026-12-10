/// The topology of a Packet Tracer file: devices, cabling, network cards,
/// VLANs, configurations and notes, read from the XML tree of a
/// [PacketTracerFile].
///
/// The model reports what the file says and does not judge it: every string is
/// the text of the element or attribute exactly as written (no trimming, no
/// case folding), and a value is `null` when its element or attribute is absent
/// or cannot be read (a number that is not a number, a truth value that is
/// neither `true` nor `false`). Nothing is validated against sets of known
/// values (device types, models, cable media, address formats); the caller
/// decides what it accepts. An empty element is an empty string, not `null`.
///
/// ## Elements read
///
/// Paths start at the root element `PACKETTRACER5`, `//` stands for any number
/// of levels in between and `@` for an attribute. Measured with the three test
/// files (8.2.2.0400 and 9.0.1.0858, 16 devices each).
///
/// * `NETWORK/DEVICES/DEVICE/ENGINE`: one device per `DEVICE`, in file order.
///   A `DEVICE` without `ENGINE` is still a device (its position counts), with
///   every value `null`.
///   * `TYPE` (device type) and `TYPE@model` (model). `TYPE@customModel` is the
///     name of a template created by the user and is not read.
///   * `NAME` (the displayed name, free text), `POWER` (`true`, only `true`
///     measured).
///   * `SAVE_REF_ID`: `save-ref-id:` and digits. Packet Tracer assigns it anew
///     at every save (measured: all 16 differ between task and solution of
///     the same topology), so it identifies a device only inside one file. It
///     resolves the cable ends and is not part of the model.
///   * `GATEWAY`: default gateway of the device (an address or empty).
///   * `MODULE//PORT`: the network cards, all `PORT` elements below the
///     `MODULE` elements of the device in file order, numbered from 1. Per card
///     `TYPE`, `IP`, `SUBNET`, `PORT_GATEWAY`, `PORT_DNS`, `PORT_DHCP_ENABLE`
///     (`true` or `false`) and `DHCP_SERVER_IP` (`0.0.0.0`: none). Routers and
///     switches have such elements too; their addresses are mostly empty.
///   * `VLANS/VLAN@number`, `VLANS/VLAN@name`: the VLAN table of the device.
///     The table under `FILE_MANAGER` is a copy and is not read.
///   * `RUNNINGCONFIG/LINE`, `STARTUPCONFIG/LINE`: the lines of the two
///     configurations. They differ in the test files (the startup
///     configuration is what was saved).
/// * `NETWORK/LINKS/LINK`: one cable per `LINK`.
///   * `TYPE`: the medium (`eCopper`, `eSerial` measured).
///   * `CABLE/TYPE`: the cable type (`eStraightThrough`, `eCrossOver` measured;
///     absent at serial cables).
///   * `CABLE/FROM`, `CABLE/TO`: `SAVE_REF_ID` of the devices at both ends.
///   * `CABLE/PORT`: the first element is the port at the first end, the second
///     the port at the second end.
///   * `CABLE/DCEDEV`, `CABLE/DCEPORT`: device and port of the DCE side of a
///     serial cable (measured only at serial cables).
/// * `PHYSICALWORKSPACE/NOTES/NOTE/TEXT`: the notes. Their text can contain
///   markup with embedded images.
library;

import 'package:xml/xml.dart';

import 'pkt_read.dart';

/// The medium written for a serial cable in `LINK/TYPE`.
const _serialMedium = 'eSerial';

/// The devices, cables and notes of a Packet Tracer file.
final class PacketTracerTopology {
  /// In the order of `NETWORK/DEVICES`; `devices[i].position == i + 1`.
  final List<PacketTracerDevice> devices;

  /// In the order of `NETWORK/LINKS`.
  final List<PacketTracerCable> cables;

  /// The texts of the notes in file order, without empty ones (a text that
  /// consists only of whitespace counts as empty), otherwise unchanged.
  final List<String> notes;

  const PacketTracerTopology({
    required this.devices,
    required this.cables,
    required this.notes,
  });

  /// The topology of the [file].
  factory PacketTracerTopology.fromFile(PacketTracerFile file) =>
      PacketTracerTopology.fromRoot(file.root);

  /// The topology of the XML below [root], the element `PACKETTRACER5`. What
  /// is missing is empty: a file without devices has no devices.
  factory PacketTracerTopology.fromRoot(XmlElement root) {
    final network = root.getElement('NETWORK');
    final engines = [
      for (final device
          in network?.getElement('DEVICES')?.findElements('DEVICE') ??
              const <XmlElement>[])
        device.getElement('ENGINE'),
    ];
    final positions = _positionsOfReferences(engines);
    return PacketTracerTopology(
      devices: [
        for (final (i, engine) in engines.indexed) _device(i + 1, engine),
      ],
      cables: [
        for (final link
            in network?.getElement('LINKS')?.findElements('LINK') ??
                const <XmlElement>[])
          _cable(link, positions),
      ],
      notes: [
        for (final note
            in root
                    .getElement('PHYSICALWORKSPACE')
                    ?.getElement('NOTES')
                    ?.findElements('NOTE') ??
                const <XmlElement>[])
          if (note.getElement('TEXT')?.innerText case final text?
              when text.trim().isNotEmpty)
            text,
      ],
    );
  }

  /// The device at [position] (from 1), or `null`.
  PacketTracerDevice? device(int position) =>
      position >= 1 && position <= devices.length
      ? devices[position - 1]
      : null;
}

/// A device. All strings are as written in the file, see the library comment.
final class PacketTracerDevice {
  /// The place in `NETWORK/DEVICES`, from 1.
  final int position;

  /// The device type (`ENGINE/TYPE`).
  final String? type;

  /// The model (`ENGINE/TYPE@model`).
  final String? model;

  /// The displayed name (`ENGINE/NAME`).
  final String? name;

  /// Whether the device is powered on (`ENGINE/POWER`).
  final bool? poweredOn;

  /// The default gateway of the device (`ENGINE/GATEWAY`).
  final String? gateway;

  /// All network cards in file order, numbered from 1; empty if the device has
  /// none.
  final List<PacketTracerNetworkCard> networkCards;

  /// The VLAN table; `null` if the device has none.
  final List<PacketTracerVlan>? vlans;

  /// The lines of the running configuration exactly as in the file; `null` if
  /// the device has none.
  final List<String>? runningConfig;

  /// The lines of the startup configuration exactly as in the file; `null` if
  /// the device has none.
  final List<String>? startupConfig;

  const PacketTracerDevice({
    required this.position,
    this.type,
    this.model,
    this.name,
    this.poweredOn,
    this.gateway,
    this.networkCards = const [],
    this.vlans,
    this.runningConfig,
    this.startupConfig,
  });
}

/// A network card of a device. Every value is the text in the file; `null`
/// means the element is absent.
final class PacketTracerNetworkCard {
  /// The place among the cards of the device, from 1.
  final int number;

  /// The card type (`TYPE`).
  final String? type;

  /// The IPv4 address (`IP`).
  final String? ipAddress;

  /// The subnet mask (`SUBNET`).
  final String? subnetMask;

  /// The gateway of the card (`PORT_GATEWAY`).
  final String? gateway;

  /// The DNS server (`PORT_DNS`).
  final String? dns;

  /// Whether the address comes from DHCP (`PORT_DHCP_ENABLE`).
  final bool? dhcp;

  /// The DHCP server the address came from (`DHCP_SERVER_IP`).
  final String? dhcpServer;

  const PacketTracerNetworkCard({
    required this.number,
    this.type,
    this.ipAddress,
    this.subnetMask,
    this.gateway,
    this.dns,
    this.dhcp,
    this.dhcpServer,
  });
}

/// An entry of the VLAN table of a device.
final class PacketTracerVlan {
  /// The number (`@number`); `null` if absent or not an integer.
  final int? number;

  /// The name (`@name`).
  final String? name;

  const PacketTracerVlan({this.number, this.name});
}

/// A cable between two devices.
final class PacketTracerCable {
  /// The end at `CABLE/FROM` with the first `CABLE/PORT`.
  final PacketTracerCableEnd from;

  /// The end at `CABLE/TO` with the second `CABLE/PORT`.
  final PacketTracerCableEnd to;

  /// The medium (`LINK/TYPE`), for example `eCopper` or `eSerial`.
  final String? medium;

  /// The cable type (`CABLE/TYPE`), for example `eStraightThrough`; absent at
  /// serial cables.
  final String? cableType;

  /// At a serial cable: the DCE side matches neither end, matches both, or is
  /// missing or incomplete; neither end has [PacketTracerCableEnd.isDce] set
  /// then. A cable counts as serial if its medium is `eSerial` or if it names
  /// a DCE device or port.
  final bool dceUnassignable;

  const PacketTracerCable({
    required this.from,
    required this.to,
    this.medium,
    this.cableType,
    this.dceUnassignable = false,
  });
}

/// One end of a cable.
final class PacketTracerCableEnd {
  /// The position of the device, or `null` if the cable names no device or
  /// none (or several) of the devices carries that reference.
  final int? device;

  /// The port name as written.
  final String? port;

  /// Whether this is the DCE side of a serial cable.
  final bool isDce;

  const PacketTracerCableEnd({this.device, this.port, this.isDce = false});
}

PacketTracerDevice _device(int position, XmlElement? engine) {
  final type = engine?.getElement('TYPE');
  final vlans = engine?.getElement('VLANS');
  return PacketTracerDevice(
    position: position,
    type: type?.innerText,
    model: type?.getAttribute('model'),
    name: engine?.getElement('NAME')?.innerText,
    poweredOn: _truth(engine?.getElement('POWER')),
    gateway: engine?.getElement('GATEWAY')?.innerText,
    networkCards: [
      for (final (i, port) in _cardPorts(engine).indexed) _card(i + 1, port),
    ],
    vlans: vlans == null
        ? null
        : [
            for (final vlan in vlans.findElements('VLAN'))
              PacketTracerVlan(
                number: int.tryParse(vlan.getAttribute('number') ?? ''),
                name: vlan.getAttribute('name'),
              ),
          ],
    runningConfig: _lines(engine?.getElement('RUNNINGCONFIG')),
    startupConfig: _lines(engine?.getElement('STARTUPCONFIG')),
  );
}

Iterable<XmlElement> _cardPorts(XmlElement? engine) => [
  for (final module in engine?.findElements('MODULE') ?? const <XmlElement>[])
    ...module.findAllElements('PORT'),
];

PacketTracerNetworkCard _card(int number, XmlElement port) =>
    PacketTracerNetworkCard(
      number: number,
      type: port.getElement('TYPE')?.innerText,
      ipAddress: port.getElement('IP')?.innerText,
      subnetMask: port.getElement('SUBNET')?.innerText,
      gateway: port.getElement('PORT_GATEWAY')?.innerText,
      dns: port.getElement('PORT_DNS')?.innerText,
      dhcp: _truth(port.getElement('PORT_DHCP_ENABLE')),
      dhcpServer: port.getElement('DHCP_SERVER_IP')?.innerText,
    );

bool? _truth(XmlElement? element) => switch (element?.innerText) {
  'true' => true,
  'false' => false,
  _ => null,
};

List<String>? _lines(XmlElement? configuration) => configuration == null
    ? null
    : [for (final line in configuration.findElements('LINE')) line.innerText];

/// The text of every `ENGINE/SAVE_REF_ID` → position of its device. A
/// reference that occurs more than once or is empty is left out: a cable end
/// with it cannot be assigned to a device with certainty.
Map<String, int> _positionsOfReferences(List<XmlElement?> engines) {
  final positions = <String, int>{};
  final repeated = <String>{};
  for (final (i, engine) in engines.indexed) {
    final reference = engine?.getElement('SAVE_REF_ID')?.innerText;
    if (reference == null || reference.isEmpty) continue;
    if (positions.containsKey(reference)) repeated.add(reference);
    positions[reference] = i + 1;
  }
  return positions..removeWhere((reference, _) => repeated.contains(reference));
}

PacketTracerCable _cable(XmlElement link, Map<String, int> positions) {
  final cable = link.getElement('CABLE');
  int? deviceAt(String element) =>
      positions[cable?.getElement(element)?.innerText];
  final ports = [
    for (final port in cable?.findElements('PORT') ?? const <XmlElement>[])
      port.innerText,
  ];
  String? port(int i) => i < ports.length ? ports[i] : null;

  final medium = link.getElement('TYPE')?.innerText;
  final from = deviceAt('FROM');
  final to = deviceAt('TO');
  var dceFrom = false;
  var dceTo = false;
  var dceUnassignable = false;
  final dceDevice = cable?.getElement('DCEDEV');
  final dcePort = cable?.getElement('DCEPORT')?.innerText;
  if (medium == _serialMedium || dceDevice != null || dcePort != null) {
    final dce = deviceAt('DCEDEV');
    final matchesFrom = dce != null && dce == from && dcePort == port(0);
    final matchesTo = dce != null && dce == to && dcePort == port(1);
    if (dcePort != null && matchesFrom != matchesTo) {
      dceFrom = matchesFrom;
      dceTo = matchesTo;
    } else {
      dceUnassignable = true;
    }
  }
  return PacketTracerCable(
    from: PacketTracerCableEnd(device: from, port: port(0), isDce: dceFrom),
    to: PacketTracerCableEnd(device: to, port: port(1), isDce: dceTo),
    medium: medium,
    cableType: cable?.getElement('TYPE')?.innerText,
    dceUnassignable: dceUnassignable,
  );
}
