"""A picture kept as a file: a PNG whose pixels are stored as they are, so that nothing has to pack them."""


def big(mut out: List[UInt8], value: UInt32):
    for shift in [24, 16, 8, 0]:
        out.append(UInt8((value >> UInt32(shift)) & 0xFF))


def chunk(mut out: List[UInt8], table: List[UInt32], kind: String, data: List[UInt8]):
    big(out, UInt32(len(data)))
    var start = len(out)
    for byte in kind.as_bytes():
        out.append(byte)
    out.extend(data.copy())
    var crc: UInt32 = 0xFFFFFFFF
    for n in range(start, len(out)):
        crc = table[Int((crc ^ UInt32(out[n])) & 0xFF)] ^ (crc >> 8)
    big(out, crc ^ 0xFFFFFFFF)


def png(pixels: List[UInt32], width: Int, height: Int) -> List[UInt8]:
    """The file's bytes, of pixels with their red lowest; how clear they are is left out."""
    var table = List[UInt32]()
    for n in range(256):
        var c = UInt32(n)
        for _ in range(8):
            c = (c >> 1) ^ (UInt32(0xEDB88320) if c & 1 == 1 else UInt32(0))
        table.append(c)
    var rows = List[UInt8](capacity=height * (width * 3 + 1))
    var a: UInt32 = 1
    var b: UInt32 = 0
    for y in range(height):
        rows.append(0)  # As it is, no difference to a neighbour.
        b = (b + a) % 65521
        for x in range(width):
            var pixel = pixels[y * width + x]
            for shift in range(0, 24, 8):
                var byte = (pixel >> UInt32(shift)) & 0xFF
                rows.append(UInt8(byte))
                a = (a + byte) % 65521
                b = (b + a) % 65521
    var packed = List[UInt8](capacity=len(rows) + len(rows) // 65535 * 5 + 16)
    packed.append(0x78)
    packed.append(0x01)
    var at = 0
    while at < len(rows):
        var many = min(len(rows) - at, 65535)
        packed.append(UInt8(1) if at + many == len(rows) else UInt8(0))
        for part in [many & 0xFF, many >> 8, (many & 0xFF) ^ 0xFF, (many >> 8) ^ 0xFF]:
            packed.append(UInt8(part))
        for n in range(at, at + many):
            packed.append(rows[n])
        at += many
    big(packed, b << 16 | a)
    var head = List[UInt8]()
    big(head, UInt32(width))
    big(head, UInt32(height))
    for byte in [8, 2, 0, 0, 0]:  # Eight bits each of red, green and blue.
        head.append(UInt8(byte))
    var out: List[UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
    chunk(out, table, "IHDR", head)
    chunk(out, table, "IDAT", packed)
    chunk(out, table, "IEND", List[UInt8]())
    return out^
