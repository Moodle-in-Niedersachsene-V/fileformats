import 'package:packet_tracer/packet_tracer.dart';
import 'package:test/test.dart';
import 'package:xml/xml.dart';

import 'support/altered_files.dart';
import 'support/fixtures.dart';

/// The topology of the test file [name].
PacketTracerTopology _topology(String name) => topologyOf(readFixture(name));

/// The topology of a hand-written XML below `PACKETTRACER5`.
PacketTracerTopology _fromXml(String content) => PacketTracerTopology.fromRoot(
  XmlDocument.parse('<PACKETTRACER5>$content</PACKETTRACER5>').rootElement,
);

String _device(String engine) =>
    '<NETWORK><DEVICES><DEVICE><ENGINE>$engine</ENGINE></DEVICE></DEVICES>'
    '</NETWORK>';

void main() {
  for (final name in fixtureVersions.keys) {
    group('test file $name', () {
      final topology = _topology(name);

      test('has 16 devices in file order, positions from 1', () {
        expect(topology.devices, hasLength(16));
        expect(
          [for (final d in topology.devices) d.position],
          [for (var i = 1; i <= 16; i++) i],
        );
        expect(topology.device(1)!.name, 'PC-ErikaM');
        expect(topology.device(0), isNull);
        expect(topology.device(17), isNull);
      });

      test('reads type, model and power as written', () {
        final pc = topology.device(1)!;
        expect((pc.type, pc.model, pc.poweredOn), ('Pc', 'PC-PT', true));
        final router = topology.device(12)!;
        expect((router.type, router.model), ('Router', 'ISR4331'));
        final switch0 = topology.device(8)!;
        expect((switch0.type, switch0.model), ('Switch', '2960-24TT'));
        expect(topology.device(7)!.type, 'Power Distribution Device');
        expect(topology.device(16)!.type, 'Printer');
        expect(topology.device(14)!.type, 'Server');
      });

      test('has 14 cables with ports, medium and cable type', () {
        expect(topology.cables, hasLength(14));
        final first = topology.cables.first;
        expect((first.from.device, first.from.port), (4, 'FastEthernet0'));
        expect((first.to.device, first.to.port), (10, 'FastEthernet0/1'));
        expect(
          (first.medium, first.cableType),
          ('eCopper', 'eStraightThrough'),
        );
        final crossover = topology.cables[11];
        expect(crossover.cableType, 'eCrossOver');
        expect(crossover.from.device, 13);
        expect(crossover.to.device, 14);
      });

      test('assigns the DCE side of the serial cable', () {
        final serial = topology.cables[10];
        expect(serial.medium, 'eSerial');
        expect(serial.cableType, isNull);
        expect((serial.from.device, serial.from.port), (12, 'Serial0/1/0'));
        expect((serial.to.device, serial.to.port), (13, 'Serial0/1/0'));
        expect((serial.from.isDce, serial.to.isDce), (true, false));
        expect(serial.dceUnassignable, isFalse);
        expect(
          topology.cables.where((c) => c.from.isDce || c.to.isDce),
          hasLength(1),
        );
        expect(topology.cables.where((c) => c.dceUnassignable), isEmpty);
      });

      test('numbers the network cards of a device from 1, all of them', () {
        expect(topology.device(7)!.networkCards, isEmpty);
        final switch0 = topology.device(8)!.networkCards;
        expect(switch0, hasLength(26));
        expect(
          [for (final c in switch0) c.number],
          [for (var i = 1; i <= 26; i++) i],
        );
        expect(switch0.first.type, 'eCopperFastEthernet');
        expect(switch0.last.type, 'eCopperGigabitEthernet');
      });

      test('reads the IP configuration of the server', () {
        final server = topology.device(14)!;
        expect(server.gateway, '87.5.13.254');
        final card = server.networkCards.single;
        expect(card.number, 1);
        expect(card.type, 'eCopperFastEthernet');
        expect(card.ipAddress, '87.5.13.1');
        expect(card.subnetMask, '255.255.255.0');
        expect(card.gateway, '87.5.13.254');
        expect(card.dns, '87.5.13.1');
        expect(card.dhcp, isFalse);
        expect(card.dhcpServer, '0.0.0.0');
      });

      test('reads the serial card of a router', () {
        final card = topology.device(13)!.networkCards[3];
        expect(card.number, 4);
        expect(card.type, 'eSmartSerial');
        expect(
          (card.ipAddress, card.subnetMask),
          ('5.5.5.2', '255.255.255.252'),
        );
      });

      test('reads the VLAN table only for devices that have one', () {
        expect(topology.device(1)!.vlans, isNull);
        expect(topology.device(14)!.vlans, isNull);
        final vlans = topology.device(8)!.vlans!;
        expect(vlans.first.number, 1);
        expect(vlans.first.name, 'default');
        expect(vlans.last.number, 1005);
        expect(vlans.last.name, 'trnet-default');
      });

      test('reads running and startup configuration as complete lines', () {
        final switch0 = topology.device(8)!;
        expect(
          switch0.runningConfig,
          contains(' description Anschluss Erika Mustermann'),
        );
        expect(switch0.runningConfig, contains('!'));
        expect(switch0.runningConfig!.first, '!');
        expect(topology.device(1)!.runningConfig, isNull);
        expect(topology.device(1)!.startupConfig, isNull);
        expect(topology.device(14)!.runningConfig, isNull);
        expect(topology.device(12)!.runningConfig, isNotEmpty);
        expect(topology.device(12)!.startupConfig, isNotEmpty);
      });

      test('has 12 notes without empty ones', () {
        expect(topology.notes, hasLength(12));
        expect(topology.notes, contains('Telekom'));
        expect(
          topology.notes.where((n) => n.contains('Erika Mustermann')),
          hasLength(1),
        );
        expect(topology.notes.where((n) => n.trim().isEmpty), isEmpty);
      });
    });
  }

  group('differences between the test files', () {
    test('the solution has the DHCP card and the VLANs of the solution', () {
      final solution = _topology('vlan_solution_8.2.2.pkt');
      final pc = solution.device(1)!;
      expect(pc.gateway, '192.168.10.254');
      expect(pc.networkCards.single.dhcp, isTrue);
      expect(pc.networkCards.single.dhcpServer, '192.168.10.254');
      expect(
        [for (final v in solution.device(8)!.vlans!) v.number],
        [1, 10, 20, 30, 40, 1002, 1003, 1004, 1005],
      );
      final task = _topology('vlan_task_8.2.2.pkt');
      expect(task.device(8)!.startupConfig, isEmpty);
      expect(solution.device(8)!.startupConfig, isNotEmpty);
    });

    test('Packet Tracer 9.0.1 writes the same topology', () {
      final task9 = _topology('vlan_task_9.0.1.pkt');
      final vlans = task9.device(8)!.vlans!;
      expect([for (final v in vlans) v.name], contains('Marketing'));
      expect(task9.cables, hasLength(14));
    });
  });

  group('raw values', () {
    test('absent elements are null, empty ones are empty strings', () {
      final topology = _fromXml(
        _device('<TYPE model="X">T</TYPE><NAME></NAME><GATEWAY></GATEWAY>'),
      );
      final device = topology.devices.single;
      expect(device.type, 'T');
      expect(device.model, 'X');
      expect(device.name, '');
      expect(device.gateway, '');
      expect(device.poweredOn, isNull);
      expect(device.vlans, isNull);
      expect(device.runningConfig, isNull);
      expect(device.startupConfig, isNull);
      expect(device.networkCards, isEmpty);
    });

    test('values outside any known set are passed on unchanged', () {
      final device = _fromXml(
        _device(
          '<TYPE model=" odd ">Fridge</TYPE><NAME> a b </NAME>'
          '<GATEWAY>not an address</GATEWAY>'
          '<MODULE><PORT><TYPE>eAny</TYPE><IP>999.1.1.1</IP></PORT></MODULE>',
        ),
      ).devices.single;
      expect(device.type, 'Fridge');
      expect(device.model, ' odd ');
      expect(device.name, ' a b ');
      expect(device.gateway, 'not an address');
      expect(device.networkCards.single.type, 'eAny');
      expect(device.networkCards.single.ipAddress, '999.1.1.1');
      expect(device.networkCards.single.dns, isNull);
    });

    test('truth values other than true and false are null', () {
      final device = _fromXml(
        _device(
          '<POWER>maybe</POWER>'
          '<MODULE><PORT><PORT_DHCP_ENABLE>1</PORT_DHCP_ENABLE></PORT></MODULE>'
          '<MODULE><PORT><PORT_DHCP_ENABLE>false</PORT_DHCP_ENABLE></PORT></MODULE>',
        ),
      ).devices.single;
      expect(device.poweredOn, isNull);
      expect(device.networkCards[0].dhcp, isNull);
      expect(device.networkCards[1].dhcp, isFalse);
    });

    test('a VLAN number that is not an integer is null, the name stays', () {
      final vlans = _fromXml(
        _device(
          '<VLANS><VLAN number="x" name="A"/><VLAN number="7"/>'
          '<VLAN name=""/></VLANS>',
        ),
      ).devices.single.vlans!;
      expect([for (final v in vlans) v.number], [null, 7, null]);
      expect([for (final v in vlans) v.name], ['A', null, '']);
    });

    test('an empty VLAN table is empty, not null', () {
      expect(_fromXml(_device('<VLANS/>')).devices.single.vlans, isEmpty);
    });

    test('configuration lines are kept exactly, with indentation and blanks', () {
      final device = _fromXml(
        _device(
          '<RUNNINGCONFIG><LINE>interface X </LINE><LINE> description a </LINE>'
          '<LINE></LINE><LINE>!</LINE></RUNNINGCONFIG><STARTUPCONFIG/>',
        ),
      ).devices.single;
      expect(device.runningConfig, [
        'interface X ',
        ' description a ',
        '',
        '!',
      ]);
      expect(device.startupConfig, isEmpty);
    });

    test('a device without ENGINE still counts a position', () {
      final topology = _fromXml(
        '<NETWORK><DEVICES><DEVICE/><DEVICE><ENGINE><NAME>B</NAME></ENGINE>'
        '</DEVICE></DEVICES></NETWORK>',
      );
      expect(topology.devices, hasLength(2));
      expect(topology.devices[0].name, isNull);
      expect(topology.devices[1].position, 2);
      expect(topology.devices[1].name, 'B');
    });

    test('a file without NETWORK has no devices and no cables', () {
      final topology = _fromXml('');
      expect(topology.devices, isEmpty);
      expect(topology.cables, isEmpty);
      expect(topology.notes, isEmpty);
    });

    test('notes keep their text and drop empty ones', () {
      final topology = _fromXml(
        '<PHYSICALWORKSPACE><NOTES>'
        '<NOTE><TEXT>  a\nb </TEXT></NOTE><NOTE><TEXT> \n </TEXT></NOTE>'
        '<NOTE><TEXT></TEXT></NOTE><NOTE/><NOTE><TEXT>c</TEXT></NOTE>'
        '</NOTES></PHYSICALWORKSPACE>',
      );
      expect(topology.notes, ['  a\nb ', 'c']);
    });

    test('text in a CDATA section is read', () {
      final topology = _fromXml(
        '<PHYSICALWORKSPACE><NOTES><NOTE><TEXT><![CDATA[<b>x</b>]]></TEXT>'
        '</NOTE></NOTES></PHYSICALWORKSPACE>',
      );
      expect(topology.notes, ['<b>x</b>']);
    });
  });

  group('cables', () {
    String devices(List<String> references) =>
        '<NETWORK><DEVICES>'
        '${[for (final r in references) '<DEVICE><ENGINE><SAVE_REF_ID>$r</SAVE_REF_ID></ENGINE></DEVICE>'].join()}'
        '</DEVICES>';

    String link(String cable, {String medium = 'eCopper'}) =>
        '<LINK><TYPE>$medium</TYPE><CABLE>$cable</CABLE></LINK>';

    PacketTracerTopology topology(
      List<String> references,
      List<String> links,
    ) => _fromXml(
      '${devices(references)}<LINKS>${links.join()}</LINKS></NETWORK>',
    );

    test('resolves FROM and TO to device positions', () {
      final cable = topology(
        ['a', 'b'],
        [link('<FROM>b</FROM><TO>a</TO><PORT>P1</PORT><PORT>P2</PORT>')],
      ).cables.single;
      expect((cable.from.device, cable.from.port), (2, 'P1'));
      expect((cable.to.device, cable.to.port), (1, 'P2'));
      expect(cable.medium, 'eCopper');
      expect(cable.cableType, isNull);
    });

    test('a reference that no device has stays unresolved', () {
      final cable = topology(
        ['a'],
        [link('<FROM>a</FROM><TO>zz</TO><PORT>P1</PORT>')],
      ).cables.single;
      expect(cable.from.device, 1);
      expect(cable.to.device, isNull);
      expect(cable.to.port, isNull);
    });

    test('a reference that two devices have resolves to none', () {
      final cable = topology(
        ['a', 'a'],
        [link('<FROM>a</FROM><TO>a</TO>')],
      ).cables.single;
      expect(cable.from.device, isNull);
      expect(cable.to.device, isNull);
    });

    test('an empty reference resolves to none', () {
      final cable = topology(
        ['', 'b'],
        [link('<FROM></FROM><TO>b</TO>')],
      ).cables.single;
      expect(cable.from.device, isNull);
      expect(cable.to.device, 2);
    });

    test('a link without CABLE has two unknown ends', () {
      final cable = topology(
        ['a'],
        ['<LINK><TYPE>eCopper</TYPE></LINK>'],
      ).cables.single;
      expect(cable.from.device, isNull);
      expect(cable.to.port, isNull);
      expect(cable.medium, 'eCopper');
      expect(cable.dceUnassignable, isFalse);
    });

    test('the DCE side is the end whose device and port match', () {
      final cable = topology(
        ['a', 'b'],
        [
          link(
            '<FROM>a</FROM><TO>b</TO><PORT>S0</PORT><PORT>S1</PORT>'
            '<DCEDEV>b</DCEDEV><DCEPORT>S1</DCEPORT>',
            medium: 'eSerial',
          ),
        ],
      ).cables.single;
      expect((cable.from.isDce, cable.to.isDce), (false, true));
      expect(cable.dceUnassignable, isFalse);
    });

    test('a serial cable whose DCE side fits no end is unassignable', () {
      for (final dce in [
        '<DCEDEV>b</DCEDEV><DCEPORT>S9</DCEPORT>',
        '<DCEDEV>zz</DCEDEV><DCEPORT>S0</DCEPORT>',
        '<DCEDEV>b</DCEDEV>',
        '',
      ]) {
        final cable = topology(
          ['a', 'b'],
          [
            link(
              '<FROM>a</FROM><TO>b</TO><PORT>S0</PORT><PORT>S1</PORT>$dce',
              medium: 'eSerial',
            ),
          ],
        ).cables.single;
        expect((cable.from.isDce, cable.to.isDce), (false, false), reason: dce);
        expect(cable.dceUnassignable, isTrue, reason: dce);
      }
    });

    test('a DCE side that fits both ends is unassignable', () {
      final cable = topology(
        ['a'],
        [
          link(
            '<FROM>a</FROM><TO>a</TO><PORT>S0</PORT><PORT>S0</PORT>'
            '<DCEDEV>a</DCEDEV><DCEPORT>S0</DCEPORT>',
            medium: 'eSerial',
          ),
        ],
      ).cables.single;
      expect(cable.dceUnassignable, isTrue);
      expect((cable.from.isDce, cable.to.isDce), (false, false));
    });

    test('a copper cable without DCE elements has no DCE side', () {
      final cable = topology(
        ['a', 'b'],
        [link('<FROM>a</FROM><TO>b</TO><PORT>P1</PORT><PORT>P2</PORT>')],
      ).cables.single;
      expect(cable.dceUnassignable, isFalse);
    });
  });
}
