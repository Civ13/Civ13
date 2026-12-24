using System.Buffers.Binary;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Civ13.ServerManagement.Mesh;

// One RM01 frame: a JSON object header and raw payload bytes.
public sealed record Rm01Frame(JsonObject Header, byte[] Payload);

// rigmesh's RM01 wire framing (components/rigmesh-protocol/src/Framing/FrameCodec.php):
//   4 bytes  ASCII "RM01"
//   4 bytes  big-endian uint32 header JSON length (1 to 256 KiB)
//   4 bytes  big-endian uint32 payload length (0 to 16 MiB)
//   N bytes  UTF-8 JSON header (an object; PHP writes an empty one as [])
//   M bytes  raw payload
// The limits match the PHP defaults so neither side accepts a frame the other would refuse.
public static class Rm01 {
    public static ReadOnlySpan<byte> Magic => "RM01"u8;
    public const int PrefixBytes = 12;
    public const int MaxHeaderBytes = 262_144;
    public const int MaxPayloadBytes = 16_777_216;
    private const int MaxDepth = 64;

    public static byte[] Encode(JsonObject header, ReadOnlySpan<byte> payload = default) {
        var json = Encoding.UTF8.GetBytes(header.ToJsonString());
        if (json.Length > MaxHeaderBytes) throw new ArgumentException($"RM01 header is {json.Length} bytes, over {MaxHeaderBytes}.", nameof(header));
        if (payload.Length > MaxPayloadBytes) throw new ArgumentException($"RM01 payload is {payload.Length} bytes, over {MaxPayloadBytes}.", nameof(payload));
        var frame = new byte[PrefixBytes + json.Length + payload.Length];
        Magic.CopyTo(frame);
        BinaryPrimitives.WriteUInt32BigEndian(frame.AsSpan(4), (uint)json.Length);
        BinaryPrimitives.WriteUInt32BigEndian(frame.AsSpan(8), (uint)payload.Length);
        json.CopyTo(frame.AsSpan(PrefixBytes));
        payload.CopyTo(frame.AsSpan(PrefixBytes + json.Length));
        return frame;
    }

    // The first whole frame in buffer, or null while more bytes are needed. consumed is its size.
    // A wrong magic, an out-of-range length or a header that is not a JSON object throws
    // InvalidDataException: the stream cannot be resynchronised, so the caller drops the connection.
    public static Rm01Frame? TryDecode(ReadOnlySpan<byte> buffer, out int consumed) {
        consumed = 0;
        if (buffer.Length < PrefixBytes) return null;
        if (!buffer[..4].SequenceEqual(Magic)) throw new InvalidDataException("RM01 frame magic is wrong.");
        var headerLength = BinaryPrimitives.ReadUInt32BigEndian(buffer[4..]);
        var payloadLength = BinaryPrimitives.ReadUInt32BigEndian(buffer[8..]);
        if (headerLength == 0 || headerLength > MaxHeaderBytes) throw new InvalidDataException($"RM01 header length {headerLength} is out of bounds.");
        if (payloadLength > MaxPayloadBytes) throw new InvalidDataException($"RM01 payload length {payloadLength} is out of bounds.");
        var size = PrefixBytes + (int)headerLength + (int)payloadLength;
        if (buffer.Length < size) return null;
        var headerBytes = buffer.Slice(PrefixBytes, (int)headerLength);
        JsonObject header;
        try {
            var node = JsonNode.Parse(headerBytes, documentOptions: new JsonDocumentOptions { MaxDepth = MaxDepth });
            header = node switch {
                JsonObject o => o,
                JsonArray { Count: 0 } => [],
                _ => throw new InvalidDataException("RM01 header must be a JSON object."),
            };
        } catch (JsonException e) { throw new InvalidDataException("RM01 header is not valid JSON.", e); }
        consumed = size;
        return new Rm01Frame(header, buffer.Slice(PrefixBytes + (int)headerLength, (int)payloadLength).ToArray());
    }
}
