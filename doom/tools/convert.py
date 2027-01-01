"""Convert shareware DOOM1.WAD to Doom8088's compact lumps, packed into calculator files DOOMD0.8xv to DOOMD23.8xv.

Port of the 256-colour path of https://github.com/FrenkelS/jWadUtil (no ZenNode rebuild).
Usage: python convert.py DOOM1.WAD path/to/jWadUtil/src/main/resources out_dir

DOOMD0 starts with: "DM88", uint16 lump count, then 13 bytes per lump:
name[8], appvar number, uint16 offset, uint16 size.
"""
import hashlib
import math
import struct
import sys
from pathlib import Path

NO_INDEX = 0xFFFF
DIVISORS = [0, 6818, 6628, 6449, 6279, 6087, 5906, 5736, 5575, 5423, 5279, 5120, 4971, 4830, 4697, 4554, 4435,
    4307, 4186, 4058, 3950, 3836, 3728, 3615, 3519, 3418, 3323, 3224, 3131, 3043, 2960, 2875, 2794,
    2711, 2633, 2560, 2485, 2415, 2348, 2281, 2213, 2153, 2089, 2032, 1975, 1918, 1864, 1810, 1757,
    1709, 1659, 1612, 1565, 1521, 1478, 1435, 1395, 1355, 1316, 1280, 1242, 1207, 1173, 1140, 1107,
    1075, 1045, 1015, 986, 959, 931, 905, 879, 854, 829, 806, 783, 760, 739, 718, 697,
    677, 658, 640, 621, 604, 586, 570, 553, 538, 522, 507, 493, 479, 465, 452, 439,
    427, 415, 403, 391, 380, 369, 359, 348, 339, 329, 319, 310, 302, 293, 285, 276,
    269, 261, 253, 246, 239, 232, 226, 219, 213, 207, 201, 195, 190, 184, 179]
UNUSED = """AMMNUM APBX APLS BAL2 BOSF BRDR D_ DEMO1 DEMO2 DPBD DPITMBK DSBD DSITMBK DMXGUS GENMIDI HELP1 IFOG MANF
    M_DETAIL M_DIS M_EPI M_GD M_LGTTL M_MSENS M_PAUSE M_RDTHIS M_SCRNSZ M_SGTTL STARMS STCDROM STCFN121 STDISK STFB
    STKEYS3 STKEYS4 STKEYS5 STPB STT VERTEXES WIA WIBP WIFRGS WIKILRS WILV1 WILV2 WIMINUS WIMSTAR WIOSTF WIOSTS
    WIP1 WIP2 WIP3 WIP4 WIURH1 WIVCTMS DS""".split()


class Lump:
    def __init__(self, name, data):
        self.name, self.data = name, data


def text(raw):
    return raw.split(b"\0")[0].decode("ascii").upper()


def records(fmt, data):
    return list(struct.iter_unpack("<" + fmt, data[:len(data) - len(data) % struct.calcsize("<" + fmt)]))


def read_wad(path):
    wad = Path(path).read_bytes()
    if hashlib.md5(wad).hexdigest() != "f0cefca49926d00903cf57551d901abe":
        sys.exit("Expected the shareware DOOM1.WAD, version 1.9")
    count, table = struct.unpack_from("<ii", wad, 4)
    return [Lump(text(name), wad[pos:pos + size])
            for pos, size, name in struct.iter_unpack("<ii8s", wad[table:table + 16 * count])]


class Converter:
    def __init__(self, lumps):
        self.lumps = lumps

    def find(self, name):
        return next(l for l in self.lumps if l.name == name)

    def prefixed(self, prefix):
        return [l for l in self.lumps if l.name.startswith(prefix)]

    def between(self, start, end):
        names = [l.name for l in self.lumps]
        return self.lumps[names.index(start) + 1:names.index(end)]

    def textures(self):
        lump = self.find("TEXTURE1")
        count, = struct.unpack_from("<i", lump.data)
        body, offsets, self.texture_names = b"", [], []
        for offset in struct.unpack_from("<%di" % count, lump.data, 4):
            name, _, width, height, _, patches = struct.unpack_from("<8sihhih", lump.data, offset)
            offsets.append(4 + 4 * count + len(body))
            self.texture_names.append(text(name))
            body += struct.pack("<8shhh", name, width, height, patches)
            for p in range(patches):
                body += lump.data[offset + 22 + 10 * p:offset + 28 + 10 * p]
        lump.data = struct.pack("<%di" % (count + 1), count, *offsets) + body
        pnames = self.find("PNAMES")
        pnames.data = pnames.data[:4] + pnames.data[4:].upper()

    def flat_color(self, cache, free, name):
        if name not in cache:
            pixels = self.find(name).data
            average = [int(math.sqrt(sum(self.palette[p][c] ** 2 for p in pixels) // len(pixels))) for c in range(3)]
            best = min(sorted(free), key=lambda i: sum((a - b) ** 2 for a, b in zip(average, self.palette[i])))
            free.remove(best)
            cache[name] = best
        return cache[name]

    def map(self, name):
        first = [l.name for l in self.lumps].index(name)
        things, lines, sides, verts, segs, ssectors, _, sectors, _, blockmap = self.lumps[first + 1:first + 11]
        assert (things.name, blockmap.name) == ("THINGS", "BLOCKMAP")

        # Drop other players' starts and multiplayer-only things.
        things.data = b"".join(
            struct.pack("<hhhBB", x, y, kind, angle // 45 & 255, options & 255)
            for x, y, angle, kind, options in records("5h", things.data)
            if kind not in (2, 3, 4, 11) and not options & 16)

        vertexes = records("hh", verts.data)
        tex = lambda raw: max(self.texture_names.index(text(raw)), 0) if text(raw) in self.texture_names else 0
        old_sides = [struct.pack("<hBBBBB", xoff, yoff & 255, tex(top), tex(bottom), tex(mid), sector)
                     for xoff, yoff, top, bottom, mid, sector in records("hh8s8s8sh", sides.data)]

        # Share identical sides, except on lines with a special (their textures or offsets can change).
        new_sides, shared, new_lines = [], {}, []
        def side(index, special):
            if index == NO_INDEX:
                return NO_INDEX
            data = old_sides[index]
            if not special and data in shared:
                return shared[data]
            new_sides.append(data)
            if not special:
                shared[data] = len(new_sides) - 1
            return len(new_sides) - 1
        for v1, v2, flags, special, tag, front, back in records("7H", lines.data):
            front = side(front, special)
            new_lines.append((v1, v2, flags, special, tag, front, side(back, special)))
        sides.data = b"".join(new_sides)
        lines.data = b"".join(
            struct.pack("<4h2HBBB", *vertexes[v1], *vertexes[v2], front, back, flags & 255, special & 255, tag & 255)
            for v1, v2, flags, special, tag, front, back in new_lines)

        out = b""
        for v1, v2, angle, line, which, offset in records("6H", segs.data):
            flags, sidenums = new_lines[line][2], new_lines[line][5:7]
            other = sidenums[which ^ 1]
            out += struct.pack("<4h4HBB", *vertexes[v1], *vertexes[v2], offset, angle + 0x4000 & 0xFFFF,
                               sidenums[which], line, new_sides[sidenums[which]][6],
                               new_sides[other][6] if flags & 4 and other != NO_INDEX else 255)
        segs.data = out

        expected = 0
        for count, start in records("HH", ssectors.data):
            assert start == expected
            expected += count
        ssectors.data = bytes(count for count, _ in records("HH", ssectors.data))

        cache, free = {}, set(range(256))
        def flat(raw):
            flat_name = text(raw)
            if flat_name.startswith("NUKAGE"):
                return -3
            return -2 if flat_name == "F_SKY1" else self.flat_color(cache, free, flat_name)
        sectors.data = b"".join(
            struct.pack("<4hBBh", floor, ceiling, flat(fpic), flat(cpic), light & 255, special & 255, tag)
            for floor, ceiling, fpic, cpic, light, special, tag in records("hh8s8shhh", sectors.data))

        # Blocks whose line list is the tail of another block's list share it.
        words = [w for w, in records("H", blockmap.data)]
        cells = words[2] * words[3]
        lists = []
        for offset in words[4:4 + cells]:
            end = words.index(NO_INDEX, offset + 1)
            lists.append(words[offset + 1:end])
        out, offsets, placed = words[:4] + [0] * cells, [0] * cells, []
        for cell in sorted(range(cells), key=lambda c: -len(lists[c])):
            items = lists[cell]
            # Every list is read from offset + 1, so the word before a shared tail may be anything.
            match = next((o + len(l) - len(items) for l, o in placed if l[len(l) - len(items):] == items), None)
            if match is None:
                match = len(out)
                out += [0] + items + [NO_INDEX]
                placed.append((items, match))
            offsets[cell] = match
        out[4:4 + cells] = offsets
        blockmap.data = struct.pack("<%dH" % len(out), *out)

    @staticmethod
    def picture(lump, repeat):
        """Keep only every 'repeat'th column, and store identical columns once."""
        width, = struct.unpack_from("<h", lump.data)
        columns = []
        for start in struct.unpack_from("<%di" % width, lump.data, 8):
            end = start
            while lump.data[end] != 255:
                end += lump.data[end + 1] + 4
            columns.append(lump.data[start:end + 1])
        offsets, body, seen = [], b"", {}
        for x in range(width):
            column = columns[x - x % repeat]
            if column not in seen:
                seen[column] = 8 + 4 * width + len(body)
                body += column
            offsets.append(seen[column])
        lump.data = lump.data[:8] + struct.pack("<%di" % width, *offsets) + body

    def run(self, extra_dir):
        extra = {p.stem.upper(): p.read_bytes() for p in Path(extra_dir).glob("*.LMP")}
        self.palette = records("3B", self.find("PLAYPAL").data[:768])
        self.textures()
        for m in range(1, 10):
            self.map("E1M%d" % m)
        replaced = ("HELP2", "STBAR", "TITLEPIC", "WIMAP0")
        for name in replaced:
            self.find(name).data = extra[name]
        for name in ["M_ARUN", "M_GAMMA"] + ["STGANUM%d" % i for i in range(10)] + ["PLAYPAL%d" % i for i in range(1, 6)]:
            self.lumps.append(Lump(name, extra[name]))

        for lump in self.prefixed("PLAY"):  # the player's own sprite looks like a zombieman
            if not lump.name.startswith("PLAYPAL") and lump.name not in ("PLAYN0", "PLAYW0", "PLAYV0"):
                lump.data = self.find("POSS" + lump.name[4:]).data
        self.find("PLAYV0").data = self.find("POSSU0").data

        for name in ("CREDIT", "SW18_7"):
            self.lumps.remove(self.find(name))
        flats = [self.find("F_START"), self.find("F_END")] + self.between("F_START", "F_END")
        self.lumps = [l for l in self.lumps if not l.name.startswith(tuple(UNUSED))
                      and (l not in flats or l.name == "FLOOR4_8")]

        for lump in self.prefixed("DP"):
            length, = struct.unpack_from("<h", lump.data, 2)
            lump.data = struct.pack("<h%dh" % length, length, *(DIVISORS[b] for b in lump.data[4:4 + length]))
        sprites = self.between("S_START", "S_END")
        walls = self.between("P1_START", "P1_END")
        menus = [l for p in ("STC", "STF", "STG", "STK", "STY", "M_", "WI") for l in self.prefixed(p) if l.name != "WIMAP0"]
        for group, repeat in ((sprites, 2), (walls, 4), (menus, 1)):
            for lump in group:
                self.picture(lump, repeat)


def pack(lumps, limit=65000):
    """Place each lump whole inside one appvar; identical lumps are stored once."""
    bins = [bytearray(b"DM88" + struct.pack("<H", len(lumps)) + bytes(13 * len(lumps)))]
    where = {b"": (0, 0)}
    for lump in sorted(lumps, key=lambda l: -len(l.data)):
        if lump.data in where:
            continue
        number = next((i for i, b in enumerate(bins) if len(b) + len(lump.data) <= limit), None)
        if number is None:
            number = len(bins)
            bins.append(bytearray())
        where[lump.data] = number, len(bins[number])
        bins[number] += lump.data
    for i, lump in enumerate(lumps):
        struct.pack_into("<8sBHH", bins[0], 6 + 13 * i, lump.name.encode(), *where[lump.data], len(lump.data))
    for i, lump in enumerate(lumps):  # self-check: every lump reads back
        name, number, offset, size = struct.unpack_from("<8sBHH", bins[0], 6 + 13 * i)
        assert bytes(bins[number][offset:offset + size]) == lump.data
    return bins


def appvar(name, data):
    """The contents of an archived .8xv file, as TI Connect CE takes it."""
    data = struct.pack("<H", len(data)) + data
    entry = struct.pack("<HHB8sBBH", 13, len(data), 0x15, name.encode(), 0, 0x80, len(data)) + data
    return struct.pack("<11s42sH", b"**TI83F*\x1a\n", b"", len(entry)) + entry + struct.pack("<H", sum(entry) & 0xFFFF)


if __name__ == "__main__":
    wad, extra, out = sys.argv[1:]
    converter = Converter(read_wad(wad))
    converter.run(extra)
    bins = pack(converter.lumps)
    Path(out).mkdir(parents=True, exist_ok=True)
    for i, data in enumerate(bins):
        Path(out, "DOOMD%d.8xv" % i).write_bytes(appvar("DOOMD%d" % i, data))
    print("%d lumps, %d appvars, %d bytes" % (len(converter.lumps), len(bins), sum(map(len, bins))))
