# 0002 Strict reading: reject instead of repair

## Status

Accepted.

## Context

Every file is untrusted input. The key of the format is public, so anyone can build a file with a valid tag. A file that is only half understood must not yield partial data, because nothing can be said about the rest. At the same time the XML in real files is not always well-formed: raw control characters occur (Cisco banners are delimited by, for example, the character 0x03).

## Decision

`decodePacketTracer` and `readPacketTracer` return either the full result or a rejection with a reason from a fixed set; there is no partial success, and a rejection carries no content.

- **Three checksums.** A file is accepted only if the EAX tag matches, the declared length equals the unpacked length and the Adler-32 value of the zlib stream matches. The format has no further checksums.
- **Size limits.** The file is limited to 32 MiB, checked before decrypting, and the unpacked XML to 64 MiB, checked against the declared length before unpacking and again while unpacking. Anyone can declare almost 4 GiB or pack zeros to a thousandth, and the tree needs about twelve times the XML in memory (figures in the comments of `lib/src/pkt_decode.dart`). The limits are parameters; the constants are public defaults.
- **Invalid UTF-8 is rejected, not replaced.** Replacing a byte with U+FFFD would silently alter text written in Latin-1, such as "Müller".
- **Foreign top-level content is rejected.** Anything but the root element and whitespace (text, declaration, DOCTYPE, comments, processing instructions) means the file is not what the format says; the measured files have none of it.
- **Malformed XML is rejected:** unclosed or wrongly nested elements, a `<` in text, several root elements, empty content. Raw control characters, in contrast, are read unchanged, as is everything else `package:xml` tolerates; the tree holds the characters as they are in the file.
- **The root element must be `PACKETTRACER5`,** and `PACKETTRACER5/VERSION` must exist exactly once with exactly one text node; otherwise the file is rejected.
- **Entities of a DOCTYPE declaration are never resolved,** so nested entities cannot blow the tree up; unknown entities stay as text.
- **The version is reported, not judged.** The package returns the text of the version element unchanged and keeps no list of accepted versions. The tests cover Packet Tracer 8.2.2.0400 and 9.0.1.0858 with a file each; newer versions write elements that have not been inventoried (9.0.1 writes additional paths compared to 8.2.2), so a caller that depends on the contents decides for itself which versions it accepts.

## Consequences

- A caller gets either a complete tree or a reason; it never has to guess what part of a file is trustworthy.
- A file with a legitimate but unusual construct (a declaration, a comment) is rejected until the format is known to allow it.
- Reasons are enums, not texts: wording for users belongs to the caller.

## Rejected

- **Repairing damaged files** (replacing invalid bytes, skipping unreadable parts): it would alter content without a trace and yield data of unknown quality.
- **Accepting ranges of versions:** nothing can be said about the elements of versions without a test file.
- **A list of accepted versions inside the package:** which versions are acceptable depends on what the caller does with the contents; the package can only report what it found.
- **Unlimited unpacking:** a file of 300 KB unpacks to 300 MiB (peak 531 MiB), one of 1 MB to 1 GiB.
