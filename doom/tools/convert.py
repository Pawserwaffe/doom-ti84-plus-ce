"""Convert DOOM1.WAD (shareware), or Episode 2 or 3 of DOOM.WAD, to Doom8088's compact lumps, packed into calculator
files DOOMD0.8xv, DOOMD1.8xv...

Port of the 256-colour path of https://github.com/FrenkelS/jWadUtil (no ZenNode rebuild).
Usage: python convert.py DOOM1.WAD path/to/jWadUtil/src/main/resources out_dir [episode]
An episode has its own pictures in the places where the game looks for those of Episode 1: SKY1, WIMAP0, WILV0x, HELP2
(the last picture) and FLOOR4_8 (behind the last text). The game sees which episode it is from the names of the maps.

Episode 2 is made smaller to fit: walls have 16 colors per patch, big monsters look the same from the left and right,
and the cyberdemon has half the columns. So is Episode 3, with the spider like the cyberdemon; see share_pictures too.

Pictures: int16 width, height, left, top, then the uint16 offset of each stored column. A column is made of: first row,
length, pixels; and ends with 255. See PATCH_COLUMN and the other macros in src/r_defs.h.

DOOMD0 starts with: "DM89", uint16 lump count, then 13 bytes per lump:
name[8], appvar number, uint16 offset, uint16 size.
"""
import collections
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
WADS = {"f0cefca49926d00903cf57551d901abe": "1", "1cd63c5ddff1bf8ce844237f580e9cf3": "23"}  # both version 1.9, and their episodes
FULL = [u for u in UNUSED if u not in ("BAL2", "STKEYS3", "STKEYS4", "STKEYS5")]
UNUSED_2 = FULL + """END CREDIT
    PFUB BFE BFG BFS BFUG FCAN SMT2 SPID FSKU POL1 POL6 SMIT TBLU TRE1 TRE2 VICTORY2 WIMAP1 WIMAP2 WILV2 TEXTURE2""".split()  # only in Episode 3, in no level, or renamed
UNUSED_3 = [u for u in FULL if u != "WIURH1"] + """ENDOOM CREDIT COL2 FCAN SMT2 PFUB1 VICTORY2 WIMAP1 WIMAP2 WILV2 TEXTURE2""".split()
ANIMATED = [["BLODGR%d" % i for i in (1, 2, 3, 4)], ["BLODRIP%d" % i for i in (1, 2, 3, 4)], ["FIREBLU1", "FIREBLU2"],
    ["FIRELAV3", "FIRELAVA"], ["FIREMAG1", "FIREMAG2", "FIREMAG3"], ["FIREWALA", "FIREWALB", "FIREWALL"],
    ["GSTFONT1", "GSTFONT2", "GSTFONT3"], ["ROCKRED1", "ROCKRED2", "ROCKRED3"], ["SLADRIP1", "SLADRIP2", "SLADRIP3"]]


class Lump:
    def __init__(self, name, data):
        self.name, self.data = name, data


def text(raw):
    return raw.split(b"\0")[0].decode("ascii").upper()


def records(fmt, data):
    return list(struct.iter_unpack("<" + fmt, data[:len(data) - len(data) % struct.calcsize("<" + fmt)]))


def read_wad(path, episode):
    wad = Path(path).read_bytes()
    episodes = WADS.get(hashlib.md5(wad).hexdigest())
    if not episodes:
        sys.exit("Expected the shareware DOOM1.WAD or the full DOOM.WAD, version 1.9")
    if episode and episode not in episodes:
        sys.exit("This WAD has no episode %s" % episode)
    count, table = struct.unpack_from("<ii", wad, 4)
    return int(episode or episodes[0]), [Lump(text(name), wad[pos:pos + size])
                                            for pos, size, name in struct.iter_unpack("<ii8s", wad[table:table + 16 * count])]


class Converter:
    def __init__(self, episode, lumps):
        self.episode, self.lumps = episode, lumps
        self.unpacked = set()  # patches that keep all their colors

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

    def select(self):
        """Leave only this episode's levels, and the textures and patches that they use."""
        names = [l.name for l in self.lumps]
        levels = [names.index(n) for n in names if len(n) == 4 and n[0] == "E" and n[2] == "M"]
        used = {"AASTINKY", "SKY%d" % self.episode}
        seen_through = {"SKY%d" % self.episode}  # or drawn by other code than the walls
        gone = set()
        for first in levels:
            level = self.lumps[first:first + 11]
            if level[0].name[1] != str(self.episode):
                gone.update(level)
                continue
            sides = records("hh8s8s8sh", level[3].data)
            for side in sides:
                used.update(text(raw) for raw in side[2:5])
            for line in records("7H", level[2].data):
                if line[6] != NO_INDEX:
                    seen_through.update(text(sides[i][4]) for i in line[5:7])
        for names in used, seen_through:  # also what these change to
            names |= {"SW%d%s" % (n, name[3:]) for name in names if name[:3] in ("SW1", "SW2") for n in (1, 2)}
            names |= {name for group in ANIMATED if names & set(group) for name in group}

        patches = [text(raw) for raw, in records("8s", self.find("PNAMES").data[4:])]
        kept, textures = [], []
        for lump in (self.find("TEXTURE1"), self.find("TEXTURE2")):
            count, = struct.unpack_from("<i", lump.data)
            for offset in struct.unpack_from("<%di" % count, lump.data, 4):
                size = 22 + 10 * struct.unpack_from("<h", lump.data, offset + 20)[0]
                texture = bytearray(lump.data[offset:offset + size])
                if text(texture[:8]) in used:
                    for at in range(22, size, 10):
                        patch = patches[struct.unpack_from("<h", texture, at + 4)[0]]
                        if patch not in kept:
                            kept.append(patch)
                        struct.pack_into("<h", texture, at + 4, kept.index(patch))
                        if text(texture[:8]) in seen_through:
                            self.unpacked.add(patch)
                    if text(texture[:8]) == "SKY%d" % self.episode:
                        texture[:8] = b"SKY1".ljust(8, b"\0")
                    textures.append(texture)
        assert len(textures) <= 256
        offsets = [4 + 4 * len(textures) + sum(map(len, textures[:i])) for i in range(len(textures))]
        self.find("TEXTURE1").data = struct.pack("<%di" % (len(offsets) + 1), len(offsets), *offsets) + b"".join(textures)
        self.find("PNAMES").data = struct.pack("<i", len(kept)) + b"".join(p.encode().ljust(8, b"\0") for p in kept)
        gone.update(l for l in self.between("P_START", "P_END") if l.data and l.name not in kept)
        self.lumps = [l for l in self.lumps if l not in gone]

    def raw(self, lump):
        """A whole screen picture as 240 x 160 pixels without columns."""
        pixels, columns = bytearray(240 * 160), struct.unpack_from("<320i", lump.data, 8)
        for x in range(240):
            column, at = bytearray(200), columns[x * 4 // 3]
            while lump.data[at] != 255:
                top, length = lump.data[at], lump.data[at + 1]
                column[top:top + length] = lump.data[at + 3:at + 3 + length]
                at += length + 4
            for y in range(160):
                pixels[240 * y + x] = column[y * 5 // 4]
        return bytes(pixels)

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
        things, lines, sides, verts, segs, ssectors, _, sectors, reject, blockmap = self.lumps[first + 1:first + 11]
        assert (things.name, blockmap.name) == ("THINGS", "BLOCKMAP")

        # A seg keeps its sectors as 8 bits and, in the top bits of its line number, a ninth. Back sector 255 is none:
        # a large level gets a sector 255 that nothing uses.
        sector_list, seg_sector = records("hh8s8shhh", sectors.data), lambda s: s
        if len(sector_list) > 255:
            count, old = len(sector_list), int.from_bytes(reject.data, "little")
            seg_sector = lambda s: s + (s >= 255)
            bits = sum(1 << seg_sector(a) * (count + 1) + seg_sector(b)
                       for a in range(count) for b in range(count) if old >> a * count + b & 1)
            reject.data = bits.to_bytes(((count + 1) ** 2 + 7) // 8, "little")
            sector_list.insert(255, (0, 0) + sector_list[0][2:5] + (0, 0))

        # The number of the row of each sector, then the rows: many are the same.
        count, bits = len(sector_list), int.from_bytes(reject.data, "little")
        rows = [(bits >> count * i & (1 << count) - 1).to_bytes((count + 7) // 8, "little") for i in range(count)]
        unique = list(dict.fromkeys(rows))
        reject.data = bytes(map(unique.index, rows)) + b"".join(unique)

        # The tag of a line has 8 bits. Large ones get a free number.
        line_tags = {l[4] for l in records("7H", lines.data)}
        tags = {t: t for t in line_tags | {s[6] for s in sector_list}}
        for tag in sorted(t for t in line_tags if t > 127):
            tags[tag] = next(t for t in range(1, 128) if t not in tags.values())

        # Drop other players' starts and multiplayer-only things.
        things.data = b"".join(
            struct.pack("<hhhBB", x, y, kind, angle // 45 & 255, options & 255)
            for x, y, angle, kind, options in records("5h", things.data)
            if kind not in (2, 3, 4, 11) and not options & 16)

        vertexes = records("hh", verts.data)
        tex = lambda raw: max(self.texture_names.index(text(raw)), 0) if text(raw) in self.texture_names else 0
        old_sides = [(seg_sector(sector), struct.pack("<hBBBBB", xoff, yoff & 255, tex(top), tex(bottom), tex(mid),
                                                      seg_sector(sector) & 255))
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
        if len(sector_list) > 256:  # a sector number that is lower than the one before shows that 256 was passed
            order = sorted(range(len(new_sides)), key=lambda i: new_sides[i][0])
            moved = {old: new for new, old in enumerate(order)}
            moved[NO_INDEX] = NO_INDEX
            new_sides = [new_sides[i] for i in order]
            new_lines = [l[:5] + (moved[l[5]], moved[l[6]]) for l in new_lines]
        sides.data = b"".join(data for _, data in new_sides)
        lines.data = b"".join(
            struct.pack("<4h2HBBB", *vertexes[v1], *vertexes[v2], front, back, flags & 255, special & 255, tags[tag] & 255)
            for v1, v2, flags, special, tag, front, back in new_lines)

        out = b""
        for v1, v2, angle, line, which, offset in records("6H", segs.data):
            flags, sidenums = new_lines[line][2], new_lines[line][5:7]
            other = sidenums[which ^ 1]
            front = new_sides[sidenums[which]][0]
            back = new_sides[other][0] if flags & 4 and other != NO_INDEX else 255
            assert line < 0x4000
            out += struct.pack("<4h4HBB", *vertexes[v1], *vertexes[v2], offset, angle + 0x4000 & 0xFFFF, sidenums[which],
                               line | front >> 8 << 14 | back >> 8 << 15, front & 255, back & 255)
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
            struct.pack("<4hBBh", floor, ceiling, flat(fpic), flat(cpic), light & 255, special & 255, tags[tag])
            for floor, ceiling, fpic, cpic, light, special, tag in sector_list)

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

    def sixteen_colors(self, pixels):
        """The 16 colors that fit best, and which of them each color becomes."""
        count = collections.Counter(pixels)
        far = lambda a, b: sum(w * (x - y) ** 2 for w, x, y in zip((2, 4, 3), self.palette[a], self.palette[b]))
        chosen = [count.most_common(1)[0][0]]
        while len(chosen) < min(16, len(count)):
            chosen.append(max(sorted(count), key=lambda c: count[c] * min(far(c, k) for k in chosen)))
        for _ in range(8):
            groups = {k: [] for k in chosen}
            for c in sorted(count):
                groups[min(chosen, key=lambda k: far(c, k))].append(c)
            chosen = [min(g, key=lambda k: sum(count[c] * far(c, k) for c in g)) for g in groups.values() if g]
        chosen = sorted(set(chosen))
        return chosen, {c: min(range(len(chosen)), key=lambda i: far(c, chosen[i])) for c in count}

    def picture(self, lump, repeat, same=1, packed=False, wall=False):
        """Keep only every 'repeat'th column, and store identical columns once. 'same' of those in a row get the
        first one's pixels. Packed: 2 pixels per byte. An unpacked wall has the last pixel of a column twice."""
        width, height, left, top = struct.unpack_from("<4h", lump.data)
        columns = []
        for at in struct.unpack_from("<%di" % width, lump.data, 8)[::repeat]:
            posts = []
            while lump.data[at] != 255:
                length = lump.data[at + 1]
                posts.append((lump.data[at], lump.data[at + 3:at + 3 + length]))
                at += length + 4
            columns.append(posts)
        columns = [columns[i - i % same] for i in range(len(columns))]

        offsets, seen = [], {}
        body = b""
        start = 8 + 2 * len(columns)
        if packed:
            colors, index = self.sixteen_colors(b"".join(pixels for posts in columns for _, pixels in posts))
            left = start
            body = bytes(colors).ljust(16, b"\0")
        for posts in columns:
            column = b""
            for first, pixels in posts:
                column += bytes((first, len(pixels)))
                if packed:
                    half = [index[p] for p in pixels] + [0]
                    column += bytes(a << 4 | b for a, b in zip(half[::2], half[1::2]))
                else:
                    column += pixels + pixels[-1:] * wall
            column += b"\xff"
            if column not in seen:
                seen[column] = start + len(body)
                body += column
            offsets.append(seen[column])
        lump.data = struct.pack("<4h%dH" % len(offsets), width, height, left, top, *offsets) + body

    def mirror_sides(self):
        """Show a thing from the left as its mirrored picture from the right, as the small monsters do."""
        names = {l.name: l for l in self.between("S_START", "S_END")}
        for name in [n for n in names if len(n) == 6 and n[5] == "8"]:
            for right, left in ("28", "37", "46"):
                names[name[:5] + right].name += name[4] + left
                self.lumps.remove(names[name[:5] + left])

    def share_pictures(self):
        """Episode 3 has all the big monsters. Monsters face what they attack, so the other views of those frames are
        only seen when they fight each other: show the walking ones. Two pairs of frames hardly differ. Of the
        pictures of THE END with more and more bullet holes, show three."""
        lumps = {(l.name[:4], l.name[i], l.name[i + 1]): l for l in self.between("S_START", "S_END")
                 for i in range(4, len(l.name), 2)}
        for name, frames in ("HEAD", "BCD"), ("SPID", "GH"), ("CYBR", "EF"):
            for frame in frames:
                for side in "2345678":
                    lumps[name, frame, side].data = lumps[name, "A", side].data
        for side in "12345678":
            lumps["HEAD", "F", side].data = lumps["HEAD", "E", side].data
            lumps["SPID", "H", side].data = lumps["SPID", "G", side].data
        for stage, other in (1, 0), (2, 3), (4, 3), (5, 6):
            self.find("END%d" % stage).data = self.find("END%d" % other).data

    def run(self, extra_dir):
        extra = {p.stem.upper(): p.read_bytes() for p in Path(extra_dir).glob("*.LMP")}
        self.palette = records("3B", self.find("PLAYPAL").data[:768])
        if self.episode > 1:
            self.select()
            extra["WIMAP0"] = self.raw(self.find("WIMAP%d" % (self.episode - 1)))
            if self.episode == 2:
                extra["HELP2"] = self.raw(self.find("VICTORY2"))
                self.find("FLOOR4_8").data = self.find("SFLR6_1").data
                self.find("DEMO3").data = self.find("DEMO2").data  # a recording of this episode
            else:  # two pictures, that scroll
                extra["HELP2"] = self.raw(self.find("PFUB1"))
                extra["PFUB2"] = self.raw(self.find("PFUB2"))
                self.find("FLOOR4_8").data = self.find("MFLR8_4").data
            self.mirror_sides()
            if self.episode == 3:
                self.share_pictures()
            self.lumps = [l for l in self.lumps if not l.name.startswith("WILV0")]
            for lump in self.prefixed("WILV%d" % (self.episode - 1)):
                lump.name = "WILV0" + lump.name[5:]
        self.textures()
        for m in range(1, 10):
            self.map("E%dM%d" % (self.episode, m))
        replaced = ("HELP2", "STBAR", "TITLEPIC", "WIMAP0") + ("PFUB2",) * (self.episode == 3)
        for name in replaced:
            self.find(name).data = extra[name] if name == "STBAR" else zx0(extra[name])
        for name in ["M_ARUN", "M_GAMMA"] + ["STGANUM%d" % i for i in range(10)] + ["PLAYPAL%d" % i for i in range(1, 6)]:
            self.lumps.append(Lump(name, extra[name]))

        for lump in self.prefixed("PLAY"):  # the player's own sprite looks like a zombieman
            if not lump.name.startswith("PLAYPAL") and lump.name not in ("PLAYN0", "PLAYW0", "PLAYV0"):
                lump.data = self.find("POSS" + lump.name[4:]).data
        self.find("PLAYV0").data = self.find("POSSU0").data

        if self.episode == 1:
            for name in ("CREDIT", "SW18_7"):
                self.lumps.remove(self.find(name))
        flats = [self.find("F_START"), self.find("F_END")] + self.between("F_START", "F_END")
        self.lumps = [l for l in self.lumps if not l.name.startswith((None, tuple(UNUSED), tuple(UNUSED_2), tuple(UNUSED_3))[self.episode])
                      and (l not in flats or l.name == "FLOOR4_8")]

        for lump in self.prefixed("DP"):
            length, = struct.unpack_from("<h", lump.data, 2)
            lump.data = struct.pack("<h%dh" % length, length, *(DIVISORS[b] for b in lump.data[4:4 + length]))
        sprites = self.between("S_START", "S_END")
        walls = [l for l in self.between("P_START", "P_END") if l.data]
        menus = [l for p in ("STC", "STF", "STG", "STK", "STY", "M_", "WI", "END") for l in self.prefixed(p) if l.name not in ("WIMAP0", "ENDOOM")]
        for lump in sprites:
            self.picture(lump, 2, 2 if lump.name.startswith(("CYBR", "SPID")) else 1)
        for lump in walls:
            if lump.name in self.unpacked or self.episode == 1:
                lump.data = lump.data[:4] + bytes(2) + lump.data[6:]  # 0: not packed, see PACKED_COLORS
            self.picture(lump, 4, packed=self.episode > 1 and lump.name not in self.unpacked, wall=True)
        for lump in menus:
            self.picture(lump, 1)
        for lump in self.prefixed("PLAYPAL"):
            lump.data = lump.data[:768]


def zx0(data):
    """Pack data for zx0_Decompress of the toolchain. Takes the longest match, a better one is left unused."""
    out, mask, where, backtrack = bytearray(), 0, 0, True

    def bit(value):
        nonlocal mask, where, backtrack
        if backtrack:
            backtrack = False
            if value:
                out[-1] |= 1
            return
        if not mask:
            mask, where = 128, len(out)
            out.append(0)
        if value:
            out[where] |= mask
        mask >>= 1

    def number(value, invert=0):
        for i in reversed(range(value.bit_length() - 1)):
            bit(0)
            bit(value >> i & 1 ^ invert)
        bit(1)

    def length(at, offset):
        n = 0
        while at + n < len(data) and data[at + n] == data[at + n - offset]:
            n += 1
        return n

    at, literals, last, places = 0, 0, 1, collections.defaultdict(list)
    def flush():
        nonlocal literals
        if literals:
            bit(0)
            number(literals)
            out.extend(data[at - literals:at])
            literals = 0
    while at < len(data):
        again = length(at, last) if literals and at >= last else 0
        size, offset = max(((length(at, at - p), p - at) for p in places[data[at:at + 3]][-64:] if at - p <= 32640),
                           default=(0, 0))
        offset = -offset
        cost = lambda o: 10 + 2 * ((o - 1) // 128 + 1).bit_length()
        if again and (again >= size or (size - again) * 7 < cost(offset)):
            size, offset = again, last
            flush()
            bit(0)
            number(size)
        elif at and size * 7 > cost(offset) + 2 * size.bit_length():
            flush()
            bit(1)
            number((offset - 1) // 128 + 1, 1)
            out.append(127 - (offset - 1) % 128 << 1)
            backtrack = True
            number(size - 1)
            last = offset
        else:
            size = 1
            literals += 1
        for i in range(at, at + size):
            places[data[i:i + 3]].append(i)
        at += size
    flush()
    bit(1)
    number(256, 1)
    assert unzx0(out) == data
    return bytes(out)


def unzx0(packed):
    out, at, bits, left = bytearray(), 0, 0, 0
    pending = None

    def byte():
        nonlocal at
        at += 1
        return packed[at - 1]

    def bit():
        nonlocal bits, left, pending
        if pending is not None:
            value, pending = pending, None
            return value
        if not left:
            bits, left = byte(), 8
        left -= 1
        return bits >> left & 1

    def number(invert=0):
        value = 1
        while not bit():
            value = value << 1 | bit() ^ invert
        return value

    def copy(offset, size):
        for _ in range(size):
            out.append(out[-offset])

    last, literal = 1, True  # the first bit is not stored: it is always 'literals'
    while True:
        if literal:
            size = number()
            out.extend(byte() for _ in range(size))
            if not bit():
                copy(last, number())
                literal = not bit()
                if literal:
                    continue
        high = number(1)
        if high == 256:
            return bytes(out)
        low = byte()
        last = high * 128 - (low >> 1)
        pending = low & 1
        copy(last, number() + 1)
        literal = not bit()


def pack(lumps, limit=65000):
    """Place each lump whole inside one appvar; identical lumps are stored once."""
    bins = [bytearray(b"DM89" + struct.pack("<H", len(lumps)) + bytes(13 * len(lumps)))]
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
    wad, extra, out, episode = (sys.argv[1:] + [""])[:4]
    converter = Converter(*read_wad(wad, episode))
    converter.run(extra)
    bins = pack(converter.lumps)
    Path(out).mkdir(parents=True, exist_ok=True)
    for i, data in enumerate(bins):
        Path(out, "DOOMD%d.8xv" % i).write_bytes(appvar("DOOMD%d" % i, data))
    print("%d lumps, %d appvars, %d bytes" % (len(converter.lumps), len(bins), sum(map(len, bins))))
