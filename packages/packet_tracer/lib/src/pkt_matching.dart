/// Matches the devices of two topologies: [matchDevices].
///
/// `SAVE_REF_ID` cannot be used: Packet Tracer assigns it anew at every save,
/// so it says nothing about which device in one file is which in another. The
/// reference file and the other file hold the same topology in the best case
/// (a task and its solution), and the devices are matched in this order:
///
/// 1. By name, if it occurs exactly once in both files. An absent or empty
///    name matches nothing.
/// 2. By cabling: same type and model, counting the cables that lead from the
///    same port to an already matched device at the same port. A pair holds
///    only if each of the two has the most such cables of all candidates for
///    the other, and alone. Repeated as long as new pairs arise, because every
///    pair makes more cables countable.
/// 3. By type and model, if exactly one of the still open devices of each file
///    has this type and model; then step 2 again, until nothing changes.
///
/// What stays open is new in the other file or missing from it. If open
/// devices remain that could correspond by type and model, the result names
/// them as an [DeviceAmbiguity]; they are not paired, because a wrong pair
/// would yield differences that do not exist.
///
/// Type and model are compared as written, `null` equals `null`. How devices
/// without a counterpart are numbered for display is for the caller to decide.
library;

import 'pkt_topology.dart';

/// How a pair of devices was found.
enum MatchMethod {
  /// The name occurs exactly once in both files.
  name,

  /// Same type and model and the most cables to matched devices.
  cabling,

  /// The only open devices of both files with this type and model.
  typeAndModel,
}

/// The result of [matchDevices]. All positions are device positions (from 1).
final class DeviceMatching {
  /// Position in the other file → position in the reference file.
  final Map<int, int> pairs;

  /// Position in the other file → how its pair was found; the keys are those
  /// of [pairs].
  final Map<int, MatchMethod> methods;

  /// Positions in the other file without a counterpart, ascending.
  final List<int> unmatchedOther;

  /// Positions in the reference file without a counterpart, ascending.
  final List<int> unmatchedReference;

  /// Open devices that could correspond by type and model, one entry for every
  /// open device of the other file with at least one such candidate.
  final List<DeviceAmbiguity> ambiguities;

  const DeviceMatching({
    required this.pairs,
    required this.methods,
    required this.unmatchedOther,
    required this.unmatchedReference,
    required this.ambiguities,
  });
}

/// An open device of the other file and the open devices of the reference file
/// it could correspond to.
final class DeviceAmbiguity {
  /// Position in the other file.
  final int other;

  /// Positions in the reference file, ascending.
  final List<int> reference;

  const DeviceAmbiguity(this.other, this.reference);
}

/// Matches the devices of [other] with those of [reference], see the library
/// comment for the order.
DeviceMatching matchDevices(
  PacketTracerTopology reference,
  PacketTracerTopology other,
) {
  final pairs = <int, int>{};
  final methods = <int, MatchMethod>{};
  void pair(int inOther, int inReference, MatchMethod method) {
    pairs[inOther] = inReference;
    methods[inOther] = method;
  }

  final namesInReference = _uniqueNames(reference);
  for (final MapEntry(key: name, value: inOther) in _uniqueNames(
    other,
  ).entries) {
    if (namesInReference[name] case final inReference?) {
      pair(inOther, inReference, MatchMethod.name);
    }
  }

  final neighboursInReference = _neighbours(reference);
  final neighboursInOther = _neighbours(other);
  bool sameKind(PacketTracerDevice a, PacketTracerDevice b) =>
      a.type == b.type && a.model == b.model;
  List<PacketTracerDevice> openInOther() => [
    for (final d in other.devices)
      if (!pairs.containsKey(d.position)) d,
  ];
  List<PacketTracerDevice> openInReference() => [
    for (final d in reference.devices)
      if (!pairs.containsValue(d.position)) d,
  ];

  bool byCabling() {
    int matchingCables(PacketTracerDevice a, PacketTracerDevice b) => [
      for (final (port, neighbour, neighbourPort)
          in neighboursInOther[a.position] ?? [])
        if (pairs[neighbour] case final counterpart?)
          if ((neighboursInReference[b.position] ?? []).contains((
            port,
            counterpart,
            neighbourPort,
          )))
            1,
    ].length;
    final openReference = openInReference();
    final openOther = openInOther();
    final scores = {
      for (final a in openOther)
        for (final b in openReference)
          if (sameKind(a, b)) (a.position, b.position): matchingCables(a, b),
    };
    // The one candidate with the most cables for the device [of], or null if
    // there are none or several with the same highest number.
    int? best(int of, bool ofOther) {
      var highest = 0;
      int? candidate;
      for (final MapEntry(key: (a, b), value: score) in scores.entries) {
        if ((ofOther ? a : b) != of) continue;
        if (score > highest) {
          highest = score;
          candidate = ofOther ? b : a;
        } else if (score == highest) {
          candidate = null;
        }
      }
      return highest > 0 ? candidate : null;
    }

    final found = [
      for (final a in openOther)
        if (best(a.position, true) case final b?
            when best(b, false) == a.position)
          (a.position, b),
    ];
    for (final (a, b) in found) {
      pair(a, b, MatchMethod.cabling);
    }
    return found.isNotEmpty;
  }

  bool byTypeAndModel() {
    final openReference = openInReference();
    final openOther = openInOther();
    var progress = false;
    for (final a in openOther) {
      final inReference = openReference.where((b) => sameKind(a, b)).toList();
      final inOther = openOther.where((x) => sameKind(a, x));
      if (inReference.length == 1 && inOther.length == 1) {
        pair(a.position, inReference.single.position, MatchMethod.typeAndModel);
        progress = true;
      }
    }
    return progress;
  }

  bool progress;
  do {
    while (byCabling()) {}
    progress = byTypeAndModel();
  } while (progress);

  final openOther = openInOther();
  final openReference = openInReference();
  return DeviceMatching(
    pairs: pairs,
    methods: methods,
    unmatchedOther: [for (final d in openOther) d.position],
    unmatchedReference: [for (final d in openReference) d.position],
    ambiguities: [
      for (final a in openOther)
        if ([
              for (final b in openReference)
                if (sameKind(a, b)) b.position,
            ]
            case final candidates when candidates.isNotEmpty)
          DeviceAmbiguity(a.position, candidates),
    ],
  );
}

/// Name → position, only names that occur exactly once; absent and empty names
/// count for nothing.
Map<String, int> _uniqueNames(PacketTracerTopology topology) {
  final names = <String, int>{};
  final repeated = <String>{};
  for (final device in topology.devices) {
    final name = device.name;
    if (name == null || name.isEmpty) continue;
    if (names.containsKey(name)) repeated.add(name);
    names[name] = device.position;
  }
  return names..removeWhere((name, _) => repeated.contains(name));
}

/// Position → (own port, neighbour, port of the neighbour) for every cable
/// with both devices and both ports known.
Map<int, List<(String, int, String)>> _neighbours(
  PacketTracerTopology topology,
) {
  final neighbours = <int, List<(String, int, String)>>{};
  for (final cable in topology.cables) {
    if ((cable.from.device, cable.from.port, cable.to.device, cable.to.port)
        case (final d1?, final p1?, final d2?, final p2?)) {
      (neighbours[d1] ??= []).add((p1, d2, p2));
      (neighbours[d2] ??= []).add((p2, d1, p1));
    }
  }
  return neighbours;
}
