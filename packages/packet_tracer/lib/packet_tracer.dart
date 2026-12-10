/// Reads and writes the XML inside Cisco Packet Tracer `.pkt` files.
library;

export 'src/pkt_decode.dart'
    show
        DecodeRejected,
        DecodeRejection,
        DecodeResult,
        DecodedXml,
        decodePacketTracer,
        defaultMaxDecodedBytes,
        defaultMaxFileBytes;
export 'src/pkt_encode.dart' show encodePacketTracer;
export 'src/pkt_read.dart'
    show
        PacketTracerFile,
        ReadRejected,
        ReadRejection,
        ReadResult,
        readPacketTracer;
export 'src/pkt_matching.dart'
    show DeviceAmbiguity, DeviceMatching, MatchMethod, matchDevices;
export 'src/pkt_topology.dart'
    show
        PacketTracerCable,
        PacketTracerCableEnd,
        PacketTracerDevice,
        PacketTracerNetworkCard,
        PacketTracerTopology,
        PacketTracerVlan;
