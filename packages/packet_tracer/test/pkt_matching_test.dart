import 'package:packet_tracer/packet_tracer.dart';
import 'package:test/test.dart';
import 'package:xml/xml.dart';

import 'support/altered_files.dart';

const _task = 'vlan_task_8.2.2.pkt';
const _task9 = 'vlan_task_9.0.1.pkt';
const _solution = 'vlan_solution_8.2.2.pkt';

PacketTracerTopology _solutionTopology() =>
    topologyOf(alteredFixture(_solution, (_) {}));

/// The solution matched with the [other] file, which is [_solution] changed
/// by [change].
DeviceMatching _match(
  void Function(XmlDocument xml) change, {
  String other = _solution,
}) => matchDevices(
  _solutionTopology(),
  topologyOf(alteredFixture(other, change)),
);

const _identity = {
  1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8, //
  9: 9, 10: 10, 11: 11, 12: 12, 13: 13, 14: 14, 15: 15, 16: 16,
};

PacketTracerTopology _topology(List<PacketTracerDevice> devices) =>
    PacketTracerTopology(devices: devices, cables: const [], notes: const []);

void main() {
  group('test files', () {
    test('all 16 devices of the task are found by name in the solution', () {
      final matching = matchDevices(
        _solutionTopology(),
        topologyOf(alteredFixture(_task, (_) {})),
      );

      expect(matching.pairs, _identity);
      expect(matching.methods.values.toSet(), {MatchMethod.name});
      expect(matching.methods.keys, matching.pairs.keys);
      expect(matching.unmatchedOther, isEmpty);
      expect(matching.unmatchedReference, isEmpty);
      expect(matching.ambiguities, isEmpty);
    });

    test('the task of Packet Tracer 9.0.1 matches the solution too', () {
      final matching = matchDevices(
        _solutionTopology(),
        topologyOf(alteredFixture(_task9, (_) {})),
      );

      expect(matching.pairs, _identity);
    });

    test('a file matches itself', () {
      expect(_match((_) {}).pairs, _identity);
    });
  });

  group('by name', () {
    test('a changed order of the devices does not matter', () {
      final matching = _match(reverseDevices);

      expect(matching.pairs, {for (var i = 1; i <= 16; i++) i: 17 - i});
      expect(matching.methods.values.toSet(), {MatchMethod.name});
    });

    test('a removed device is missing, the later ones move up', () {
      final matching = _match((xml) => removeDevice(xml, 6));

      expect(matching.unmatchedReference, [6]);
      expect(matching.unmatchedOther, isEmpty);
      expect(matching.pairs, hasLength(15));
      expect(matching.pairs[5], 5);
      expect(matching.pairs[6], 7);
      expect(matching.pairs[15], 16);
      expect(matching.ambiguities, isEmpty);
    });

    test('an added device is new, with the next free position', () {
      final matching = _match((xml) {
        final copy = deviceElements(xml)[15].copy();
        final engine = copy.getElement('ENGINE')!;
        engine.getElement('NAME')!.innerText = 'Printer1';
        engine.getElement('SAVE_REF_ID')!.innerText = 'save-ref-id:1';
        deviceElements(xml).first.parent!.children.add(copy);
      });

      expect(matching.unmatchedOther, [17]);
      expect(matching.unmatchedReference, isEmpty);
      expect(matching.pairs, hasLength(16));
      // The printer of the reference could correspond to the new one, but it
      // is matched to the printer with the same name.
      expect(matching.ambiguities, isEmpty);
    });

    test('a name that occurs twice in one file matches nothing by name', () {
      final matching = _match((xml) {
        for (final position in [1, 2, 3]) {
          renameDevice(xml, position, 'Dup');
        }
      });

      expect(matching.pairs, _identity);
      for (final position in [1, 2, 3]) {
        expect(matching.methods[position], isNot(MatchMethod.name));
      }
    });

    test('an empty name matches nothing by name', () {
      final reference = _topology([
        const PacketTracerDevice(position: 1, type: 'A', name: ''),
        const PacketTracerDevice(position: 2, type: 'B', name: ''),
      ]);
      final other = _topology([
        const PacketTracerDevice(position: 1, type: 'B', name: ''),
        const PacketTracerDevice(position: 2, type: 'A', name: ''),
      ]);

      final matching = matchDevices(reference, other);

      expect(matching.pairs, {1: 2, 2: 1});
      expect(matching.methods.values.toSet(), {MatchMethod.typeAndModel});
    });
  });

  group('by cabling', () {
    test('devices with changed names are found through their cables', () {
      final matching = _match((xml) {
        for (final position in [1, 2, 3, 4, 5, 6, 12, 13, 14]) {
          renameDevice(xml, position, 'Other$position');
        }
        reverseDevices(xml);
      });

      expect(matching.pairs, {for (var i = 1; i <= 16; i++) i: 17 - i});
      expect(matching.ambiguities, isEmpty);
      expect(
        matching.methods.values.where((m) => m != MatchMethod.name),
        hasLength(9),
      );
      expect(matching.methods.values, contains(MatchMethod.cabling));
    });

    test('without any names the cabling and the types decide', () {
      final matching = _match((xml) {
        for (var i = 1; i <= 16; i++) {
          renameDevice(xml, i, 'X');
        }
        reverseDevices(xml);
      });

      expect(matching.pairs, {for (var i = 1; i <= 16; i++) i: 17 - i});
      expect(matching.methods.values.toSet(), {
        MatchMethod.cabling,
        MatchMethod.typeAndModel,
      });
    });
  });

  group('by type and model', () {
    test('the only open device with this type and model is paired', () {
      final reference = _topology([
        const PacketTracerDevice(
          position: 1,
          type: 'Pc',
          model: 'PC-PT',
          name: 'A',
        ),
        const PacketTracerDevice(
          position: 2,
          type: 'Server',
          model: 'S',
          name: 'B',
        ),
      ]);
      final other = _topology([
        const PacketTracerDevice(
          position: 1,
          type: 'Server',
          model: 'S',
          name: 'C',
        ),
        const PacketTracerDevice(
          position: 2,
          type: 'Pc',
          model: 'PC-PT',
          name: 'D',
        ),
      ]);

      final matching = matchDevices(reference, other);

      expect(matching.pairs, {1: 2, 2: 1});
      expect(matching.methods, {
        1: MatchMethod.typeAndModel,
        2: MatchMethod.typeAndModel,
      });
    });

    test('type and model are compared as written, null with null', () {
      final reference = _topology([
        const PacketTracerDevice(position: 1, type: 'Pc', name: 'A'),
      ]);
      final withModel = _topology([
        const PacketTracerDevice(
          position: 1,
          type: 'Pc',
          model: 'X',
          name: 'B',
        ),
      ]);
      final withoutModel = _topology([
        const PacketTracerDevice(position: 1, type: 'Pc', name: 'B'),
      ]);

      expect(matchDevices(reference, withModel).pairs, isEmpty);
      expect(matchDevices(reference, withoutModel).pairs, {1: 1});
    });
  });

  group('ambiguities', () {
    test('two open devices of the same kind on both sides are not paired', () {
      final matching = _match((xml) {
        for (final position in [1, 3]) {
          renameDevice(xml, position, 'PC');
          removeCablesOf(
            xml,
            engineElement(xml, position).getElement('SAVE_REF_ID')!.innerText,
          );
        }
      });

      expect(matching.unmatchedOther, [1, 3]);
      expect(matching.unmatchedReference, [1, 3]);
      expect(matching.pairs, hasLength(14));
      expect(matching.ambiguities, hasLength(2));
      expect(matching.ambiguities[0].other, 1);
      expect(matching.ambiguities[0].reference, [1, 3]);
      expect(matching.ambiguities[1].other, 3);
      expect(matching.ambiguities[1].reference, [1, 3]);
    });

    test('an open device without candidate is not ambiguous', () {
      final matching = _match((xml) => removeDevice(xml, 7));

      expect(matching.unmatchedReference, [7]);
      expect(matching.ambiguities, isEmpty);
    });
  });

  group('empty topologies', () {
    test('two empty topologies match nothing and report nothing', () {
      final matching = matchDevices(_topology(const []), _topology(const []));

      expect(matching.pairs, isEmpty);
      expect(matching.unmatchedOther, isEmpty);
      expect(matching.unmatchedReference, isEmpty);
      expect(matching.ambiguities, isEmpty);
    });
  });
}
