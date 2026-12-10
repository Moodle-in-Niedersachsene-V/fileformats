import 'dart:io';
import 'dart:typed_data';

/// The Packet Tracer test files with the version written in them.
///
/// They carry the invented name "Erika Mustermann" in three places: as the
/// second line of a note (`PHYSICALWORKSPACE/NOTES/NOTE/TEXT`), in the device
/// name "PC-ErikaM" (`ENGINE/NAME` of the first device) and in the line
/// " description Anschluss Erika Mustermann" of the first `RUNNINGCONFIG`. The
/// recently opened files (`OPTIONS/RECENT_FILES/FILE`) are invented paths with
/// "erika.mustermann" or are missing.
const fixtureVersions = {
  'vlan_task_8.2.2.pkt': '8.2.2.0400',
  'vlan_solution_8.2.2.pkt': '8.2.2.0400',
  'vlan_task_9.0.1.pkt': '9.0.1.0858',
};

const fixturesDirectory = 'test/fixtures';

Uint8List readFixture(String name) =>
    File('$fixturesDirectory/$name').readAsBytesSync();
