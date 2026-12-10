# 0003 Topology model with raw values

## Status

Accepted.

## Context

Most uses of a `.pkt` file need the same facts: which devices exist, how they are cabled, which addresses, VLANs and configuration lines they have, which notes are in the file. Reading them from the XML tree takes knowledge of the format that every consumer would otherwise repeat: where the elements are, that cables name devices through references that are valid only inside one file, which cable end is the DCE side, that the order of devices is the only stable identity. A model that also judged the values (known device types, address formats) would have to be right for every Packet Tracer version and for every use of the data. The test files cover two versions, and newer versions write elements that have not been inventoried (see ADR 0002).

## Decision

The package interprets the XML tree as a topology model (`PacketTracerTopology`) and matches the devices of two files (`matchDevices`).

- **Raw values.** Every string is the text of the element or attribute exactly as written. A value is `null` when its element or attribute is absent or cannot be read; an empty element is an empty string. Truth values are `bool?` (`null` for anything but `true` and `false`), VLAN numbers `int?`.
- **No validation of content and no sets of known values.** The model does not check device types, models, media, address formats or port names, and it drops nothing because it looks unusual. What a consumer accepts is its decision.
- **Complete configurations.** The lines are exactly as in the file, in a list; they are neither filtered nor split into parts. All network cards are listed, with absent elements as `null`.
- **Structure is interpreted, content is not.** Where a value is not a content but a structure of the file, the model resolves it: cable ends name devices by `SAVE_REF_ID`, which the model turns into device positions (a reference that no device or several devices carry resolves to nothing), the first and second `PORT` of a cable belong to its two ends, and the DCE side is assigned to the end that matches device and port.
- **Device positions.** A device is identified by its place in `NETWORK/DEVICES`, from 1. The internal references are not exposed.
- **Matching.** Devices of two files are matched by name (unique in both files), by cabling (same type and model, counting cables to already matched devices at the same ports, a pair only if each is the other's unique best), and by type and model (the only open device of both files). The last two steps repeat until nothing changes. Open devices that could correspond by type and model are reported as ambiguities and not paired, because a wrong pair yields differences that do not exist. Numbering of unmatched devices for display is for the caller.
- **Additive.** The functions, results and limits of 0.1.0 do not change.

## Consequences

- A consumer gets devices, cables and configurations without knowing the XML; it still sees everything the file says, including values that Packet Tracer versions may add.
- A consumer that wants only known device types or valid addresses checks that itself, and it can tell "absent" from "present but empty".
- Matching depends on names and cabling only through raw text: a device whose type or model is absent matches other devices with an absent type or model.
- New elements of a future version stay unread until the model is extended; the list of the elements read is in `lib/src/pkt_topology.dart`.

## Rejected

- **Validating values against measured sets** (known types, models, media): the sets would be a guess about versions that were never measured, and every unknown value would be hidden or rejected without the consumer's consent.
- **Splitting configuration lines into commands and arguments:** the syntax of IOS is not part of the file format, and any split would be a choice that suits some uses and breaks others.
- **Filtering the network cards to those with an address:** whether an empty card matters is the consumer's decision; the cards are cheap to filter and impossible to recover.
- **Exposing the internal references of devices for matching:** they change at every save, so using them would give wrong matches between files saved at different times.
- **Pairing ambiguous devices anyway:** a guess would turn into differences that are not in the files.
