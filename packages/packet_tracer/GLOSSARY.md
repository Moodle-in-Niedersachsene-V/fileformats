# Glossary: packet_tracer

- **Packet Tracer file**: a file with the extension `.pkt`, written by Cisco Packet Tracer. Its content is XML behind obfuscation, encryption and compression. Not covered: `.pka` activity files.
- **Tag**: the last 16 bytes of the encrypted data, the authentication tag of the EAX mode. The file has no marker at its start, so the tag is the only recognition of the format. Avoid "signature" and "checksum" for it; see *checksum*.
- **Outer obfuscation**: the first layer of the file: the bytes are in reverse order and combined with a byte derived from the file length and the position. It is undone before decrypting.
- **Inner obfuscation**: the layer below the encryption: each byte is combined with a byte derived from the length and the position of the decrypted data. The same step applies and removes it.
- **Declared length**: the 4 bytes (big endian) before the zlib stream that state how many bytes the unpacked XML has. It must equal the real length.
- **Checksum**: one of the three checks of a file: the tag, the declared length and the Adler-32 value at the end of the zlib stream. The XML contains no further checksum.
- **Decoding**: turning the bytes of a file into the XML bytes (outer obfuscation, decryption, inner obfuscation, unpacking). The result is not checked for well-formedness.
- **Reading**: decoding plus parsing the XML to a tree and checking its root element and version element.
- **Encoding**: the exact inverse of decoding; it packs given XML into file bytes and does not create or edit content.
- **Root element**: `PACKETTRACER5`, the only element at the top level of the XML.
- **Version**: the text of `PACKETTRACER5/VERSION`, for example `8.2.2.0400`. The package reports it and does not judge it.
- **Rejection**: the result for a file that is not fully understood; it consists of a reason from a fixed set and never carries content. The package rejects instead of repairing.
- **Limit**: the maximum size of the file and of the unpacked XML, checked before the expensive steps; see `defaultMaxFileBytes` and `defaultMaxDecodedBytes`.
