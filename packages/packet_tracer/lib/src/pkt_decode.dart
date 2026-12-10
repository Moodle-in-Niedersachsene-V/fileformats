/// Gets the XML out of the bytes of a Packet Tracer file (`.pkt`).
///
/// The function works on bytes only: it gets no file name and no path and needs
/// no `dart:io`. It rejects instead of repairing (see the ADRs of this
/// package): a rejection carries only a fixed reason, never content.
///
/// ## Format
///
/// According to the public description of the format in the project
/// `aacanadaa/packet-tracer-pkt-format` (README and
/// `docs/FORMAT_SPECIFICATION.md`), read there only as a source of facts; the
/// code is written anew. It applies to the family from Packet Tracer 5.3.3
/// on; older files without encryption are not recognized and are rejected.
/// A file of length `n` passes four steps (all indices from 0, every byte
/// computation modulo 256):
///
/// 1. Outer obfuscation: the bytes are in reverse order, and each one is
///    combined (XOR) with the low byte of `n * (1 - i)`. Undone: byte `i` of
///    the result is byte `n - 1 - i` of the file XOR `(n * (1 - i)) & 0xFF`.
///    `n` is the length of the whole file including the tag; from `i = 2` on
///    the product is negative, and what is needed is its low byte in two's
///    complement (in Dart, `&` yields exactly that).
/// 2. Encryption: Twofish in EAX mode (`TwofishEax`), key 16 bytes of `0x89`,
///    nonce 16 bytes of `0x10`, no header. The last 16 bytes are the tag. It
///    is the only recognition of the format: the file has no marker at its
///    start, so a wrong tag means "not a Packet Tracer file of this format,
///    or modified".
/// 3. Inner obfuscation: byte `i` of the plaintext of length `m` is combined
///    (XOR) with `(m - i) & 0xFF`; the same step undoes it.
/// 4. Compression like Qt's `qCompress`: 4 bytes length of the unpacked data
///    (unsigned, big endian), followed by a zlib stream (RFC 1950). The length
///    of the unpacked data must equal the declared one.
///
/// The result is XML in UTF-8 with the root element `PACKETTRACER5`. The XML
/// is not always well-formed (raw control characters in configuration lines),
/// which is why this function returns bytes and does not check the XML.
///
/// ## Measured
///
/// On `.pkt` files from Packet Tracer 8.2.2.0400 and 9.0.1.0858: the tag
/// matches, and the XML starts without an XML declaration straight with
/// `<PACKETTRACER5>` and a line break. The version is the text of the element
/// `PACKETTRACER5/VERSION`. A file of just under 100 KB unpacks to a good
/// 1 MB of XML; the whole thing takes about 10 ms.
///
/// ## Key length
///
/// The description names a key of 128 bits (16 bytes), and with it the tag of
/// the measured files matches. The EAX mode of `pointycastle`, which supports
/// only 128-bit keys, is therefore enough.
///
/// ## Unpacking
///
/// With `package:archive` instead of `ZLibCodec` from `dart:io`, so that the
/// function needs no `dart:io`. In the Dart VM the package itself uses the zlib
/// of `dart:io` and otherwise its own pure Dart implementation; for this data
/// the result is the same. The checksum of the zlib stream is verified
/// (`verify`).
///
/// The output buffer is created in the declared length right away (not by
/// repeated doubling, which briefly needs one and a half times that), and
/// `maxOutputSize` with the same length aborts at the first byte beyond it
/// with an `ArchiveLimitException`, an `ArchiveException`. A stream that
/// unpacks beyond its declaration therefore never requests more memory than
/// the declaration, and at that point the declaration is at most
/// `maxDecodedBytes`. Like any stream with a wrong length it counts as not
/// unpackable ([DecodeRejection.decompressionFailed]);
/// [DecodeRejection.tooLarge] is the reason if the declaration alone is above
/// the limit.
///
/// ## Limits
///
/// The key of the format is public: anyone can build a file with a valid tag
/// whose length field reaches almost 4 GiB or whose zlib stream unpacks to far
/// more than it declares (zeros pack to a thousandth), and so request a lot of
/// memory. Without a limit, a file of 300 KB unpacks to 300 MiB (peak
/// 531 MiB), one of 1 MB to 1 GiB. Hence two limits, each with the reason
/// [DecodeRejection.tooLarge], each checked before the work becomes expensive:
///
/// * [defaultMaxFileBytes] (32 MiB) against the length of the file, before
///   decrypting.
/// * [defaultMaxDecodedBytes] (64 MiB) against the length field, before
///   unpacking.
///
/// The yardstick is the unpacked XML, because reading it to a tree
/// (`readPacketTracer`) needs about twelve times that in memory and about 50 ms
/// per MiB (measured in an executable built with `dart compile exe`: 50 MiB of
/// XML give a peak of 640 MiB and 2.6 s). The test files have 16 devices and
/// 1.1 to 1.2 MB of XML (about 75 KB per device); 64 MiB are about fifty times
/// that and suffice for networks with several hundred devices, and the tree
/// stays below 1 GiB. A larger XML is not expected for a single network and is
/// rejected instead of read.
///
/// Text packs to about a thirteenth (test files: 83 to 96 KB); only embedded
/// images (Base64) hardly pack. A file of 32 MiB can therefore carry an XML of
/// the size of the limit even if it consists largely of images. The check
/// before decrypting keeps its cost small (about 40 MiB/s, peak about three
/// times the file): a file of 31.6 MiB whose content cannot be packed (random
/// data as Base64) takes 1.0 s and 107 MiB of peak.
///
/// A stream of 1 MB that unpacks to 1 GiB and declares 64 MiB is rejected after
/// 0.1 s with [DecodeRejection.decompressionFailed] and needs 83 MiB of peak
/// (about 20 MiB of that the program); with a declaration above the limit it is
/// rejected after 30 ms with [DecodeRejection.tooLarge], without anything being
/// allocated.
///
/// ## Checksums
///
/// A file carries exactly three checks, all verified here: the EAX tag, the
/// length before the zlib stream and the Adler-32 checksum at the end of the
/// zlib stream. The XML itself contains no checksum and no hash over the
/// content; the elements with such names (`MD5PASSWORD`, `RSA_KEY`,
/// `SIGNATURE`, `CERTIFICATE` under `OPTIONS/IPC_MANAGER`) are settings of the
/// simulated devices or of the program. "Checksum matches" therefore means:
/// this function returns [DecodedXml].
///
/// ## Contents of the XML
///
/// Inventory of all element paths and attributes in three files (two from
/// 8.2.2.0400, one from 9.0.1.0858, about 1300 to 1400 distinct paths). It was
/// searched for the user name and the name of the operating system account, the
/// computer name, e-mail addresses and the names of the test accounts,
/// case-insensitively, in plain text, after resolving entities and percent
/// encoding, in Base64 (as Latin-1 and UTF-16LE) and in UTF-16LE in the raw
/// bytes. Base64 contents in UTF-16BE (`CUSTOM_VARS`) and hex contents
/// (`COMMAND_LOGS`) were decrypted individually and searched.
///
/// Creator and environment data:
///
/// - `OPTIONS/RECENT_FILES/FILE`: Windows paths of recently opened files with
///   user name and file name, so also a name in the file name; the only hit of
///   the search. May be empty.
/// - `USER_PROFILE/NAME`, `EMAIL`, `ADDITIONAL_INFO`: the profile in Packet
///   Tracer; "Guest" and empty in the test files, otherwise name and e-mail. A
///   filled profile was not measured.
/// - `OPTIONS/LAST_LOGIN_SERVER`, `OPTIONS/LAST_LOGON_TIME` (Unix seconds):
///   login at Cisco.
/// - `OPTIONS/MULTIUSER/NAME`, `MU_PASSWORD`, `MU_PEERS/PEER`: multiuser.
/// - `OPTIONS/CONFIGPATH`, `OPTIONS/IPC_MANAGER/METAFILE_PATH`,
///   `.../SCRIPT_MODULE/FILE_PATH`, `.../USER_APP/FILE_PATH`: relative paths of
///   the installation; `PIXMAPBANK/IMAGE/IMAGE_PATH` (path of an image).
/// - `COMMAND_LOGS/LOG_ENTRY`: command history, Latin-1 as hex, five fields
///   separated by NUL (time as text, device name, prompt, input, spelled-out
///   command). A search in plain text finds nothing here.
/// - Timestamps: `DEVICE/ENGINE/STARTTIME` and
///   `SMART_LICENSE_CLIENT/CREATE_TIME` (milliseconds),
///   `VTP/UPDATE_TIMESTAMP`.
/// - `FILE_MANAGER/.../FILE_CONTENT/TEXT` can carry images as Base64 (JPEG with
///   an Exif block); Exif can name the creator and the device.
///   `MANIFEST_AUTHOR_NAME`, `MANIFEST_AUTHOR_LINK` and
///   `SCRIPT_MODULE/PT_APP_META/AUTHOR`, `CONTACT` are author fields (empty).
///
/// Free text that a person can write:
/// `PHYSICALWORKSPACE/NOTES/NOTE/TEXT` (notes), `.../ENVIRONMENT/NOTES`,
/// `GEOVIEW_GRAPHICSITEMS/ParentPhyObject/NoteEdits`,
/// `NETWORK/DESCRIPTION`, `SCENARIOSET/SCENARIO/NAME` and `DESCRIPTION`,
/// `CLUSTERS/.../NAME`, `ACL_FILTER/NAME`,
/// `RECTANGLES/.../DevicePlacement_ShapeName`,
/// names in the physical workspace (`PHYSICALWORKSPACE/.../NODE/NAME`, `PATH`,
/// `HOMERACK`, `DEVICE/WORKSPACE/PHYSICAL`, `PARENT_PATH`), per device
/// `ENGINE/NAME` (displayed name), `SYS_NAME`, `DESCRIPTION`, `SYS_CONTACT`,
/// `SYS_LOCATION`, `RUNNINGCONFIG/LINE`, `STARTUPCONFIG/LINE` and
/// `FILE_CONTENT/CONFIG/LINE` (containing `hostname`, `description`,
/// `banner`, `username`), `VLANS/VLAN@name`, `PORT/DESCRIPTION`, pool, DNS and
/// SSID names, users and passwords of the services (`FTP_SERVER`,
/// `HTTP_SERVER`, `EMAIL_CLIENT`, `EMAIL_SERVER`,
/// `CELLULAR_CLIENT/CO_USERNAME`, `WPA_EAP_USERID`, `IOE_USER_MANAGER`,
/// `ACS_SERVER`), files on the devices (`FILE_MANAGER`), `CUSTOM_VARS`,
/// `OPTIONS/ANSWER_TREE_CHECK_BOX` (contains device names) and
/// `OPTIONS/SCRIPT_MODULE_MANAGER/.../DATA_STORE/CONTENT`. The test files
/// contain only default values and invented content there, but that proves
/// nothing about other files.
///
/// Everything else is numbers, booleans, coordinates, colors, addresses (IP,
/// MAC), identifiers (UUID, `SAVE_REF_ID`, `MEM_ADDR`, `DEV_ADDR`, serial
/// numbers), model and type designations and fixed enumerations.
///
/// 9.0.1 writes the same paths as 8.2.2 and additionally, among others,
/// `FILTERS@IEC`, `@MODBUS`, `@Meraki`, `@Profinet`, per port `ACL_IN_ID`,
/// `ACL_OUT_ID`, `ACLv6_IN_ID`, `ACLv6_OUT_ID`, `SPEED`, `AUTONEGOTIATESPEED`,
/// `FIBERMULTIMODE`, per device `PTP_PROCESS`, `SMART_LICENSE_CLIENT`,
/// `SENSOR_ENABLED`, `IGNORED_VERSION`, `IGNORE_TEMPLATE_CREATION_TIME`,
/// window sizes under `OPTIONS` and `ICP_*` coordinates; none of them carries
/// free text except the timestamps under `SMART_LICENSE_CLIENT`. The date
/// format in `COMMAND_LOGS` differs between the versions.
///
/// This function checks neither the version nor the readability of the XML;
/// `readPacketTracer` does that.
library;

import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'pkt_cipher.dart';
import 'twofish_eax.dart';

/// Length of the length field before the zlib stream.
const _lengthFieldLength = 4;

/// The largest file in bytes that is decrypted by default: 32 MiB (reasoning
/// in the section "Limits" of the library comment of this file).
const defaultMaxFileBytes = 32 * 1024 * 1024;

/// The largest length in bytes that the unpacked data may have according to
/// the length field, by default: 64 MiB (reasoning in the section "Limits" of
/// the library comment of this file).
const defaultMaxDecodedBytes = 64 * 1024 * 1024;

/// Returns the XML of a Packet Tracer file from its [bytes].
///
/// [maxFileBytes] and [maxDecodedBytes] are the limits; tests lower them so
/// they do not have to build files of the size of the limits.
DecodeResult decodePacketTracer(
  Uint8List bytes, {
  int maxFileBytes = defaultMaxFileBytes,
  int maxDecodedBytes = defaultMaxDecodedBytes,
}) {
  if (bytes.length > maxFileBytes) {
    return const DecodeRejected(DecodeRejection.tooLarge);
  }
  final eax = packetTracerCipher.decrypt(
    nonce: packetTracerNonce,
    ciphertextWithTag: removeOuterObfuscation(bytes),
  );
  final plaintext = switch (eax) {
    EaxPlaintext(:final bytes) => bytes,
    EaxRejected() => null,
  };
  if (plaintext == null) {
    return const DecodeRejected(DecodeRejection.tagMismatch);
  }
  xorInnerObfuscation(plaintext);
  final result = _unpack(plaintext, maxDecodedBytes);
  plaintext.fillRange(0, plaintext.length, 0);
  return result;
}

/// Unpacks the content in the format of `qCompress`. It is rejected with
/// `tooLarge` if the length field is above [maxDecodedBytes], before anything
/// is unpacked or allocated, and with `decompressionFailed` if it does not
/// unpack completely and with a matching length and checksum (details in the
/// library comment of this file, "Unpacking").
DecodeResult _unpack(Uint8List packed, int maxDecodedBytes) {
  const failed = DecodeRejected(DecodeRejection.decompressionFailed);
  if (packed.length <= _lengthFieldLength) return failed;
  final length = ByteData.sublistView(packed).getUint32(0, Endian.big);
  if (length > maxDecodedBytes) {
    return const DecodeRejected(DecodeRejection.tooLarge);
  }
  final output = OutputMemoryStream(size: length);
  try {
    final unpacked = const ZLibDecoder().decodeStream(
      InputMemoryStream(Uint8List.sublistView(packed, _lengthFieldLength)),
      output,
      verify: true,
      maxOutputSize: length,
    );
    if (!unpacked) return failed;
  } on ArchiveException {
    return failed;
  }
  final xml = output.getBytes();
  return xml.length == length ? DecodedXml(xml) : failed;
}

/// Outcome of [decodePacketTracer]: either XML or a reason without content.
sealed class DecodeResult {
  const DecodeResult();
}

/// The XML of the file in UTF-8, not checked for well-formedness.
final class DecodedXml extends DecodeResult {
  final Uint8List bytes;

  const DecodedXml(this.bytes);
}

/// No XML comes out of the file.
final class DecodeRejected extends DecodeResult {
  final DecodeRejection reason;

  const DecodeRejected(this.reason);
}

enum DecodeRejection {
  /// The tag does not match: the file is not a Packet Tracer file of the
  /// encrypted format (5.3.3 and later), is too short, or was modified.
  tagMismatch,

  /// The decrypted content does not unpack completely, or its length or
  /// checksum do not match; this includes a stream that unpacks beyond its
  /// length field.
  decompressionFailed,

  /// The file is larger than the file limit, or its length field for the
  /// unpacked data is larger than the decoded limit. Nothing is unpacked.
  tooLarge,
}
