"""Build the speed test, run it in the headless emulator, and compare every frame with the reference.

Usage: python tools/bench.py [--save] [--profile]
Needs CEDEV, CEMU (headless emulator) and BENCH_IMAGE (state with the DOOMD appvars, at the home screen).
Tests high, low and lowest detail, and high detail with simplified walls. --save makes this run the new reference (a missing one is always saved). --profile also samples which functions are running.
"""
import bisect
import collections
import concurrent.futures
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CEDEV = Path(os.environ.get("CEDEV", "C:/CEdev"))
CEMU = os.environ.get("CEMU", "C:/CEmu/cemu-headless.exe")
IMAGE = os.environ["BENCH_IMAGE"]
REFERENCE = ROOT / "tools" / "bench-reference.json"
FRAMES = 200
DETAIL = {"high": 0, "low": 1, "lowest": 3, "simple": 0} # simple: high detail with simplified walls
PAGES = range(0x340000, 0x3B0000, 0x4000)
env = dict(os.environ, PATH=str(CEDEV / "bin") + os.pathsep + os.environ["PATH"])


def run(*args, cwd=ROOT):
    done = subprocess.run([str(a) for a in args], cwd=cwd, env=env, capture_output=True, text=True, stdin=subprocess.DEVNULL)
    if done.returncode:
        sys.exit("\n".join(l for l in (done.stdout + done.stderr).splitlines() if "[cc]" not in l)[-3000:])
    return done.stdout


def emulate(image, commands):
    done = subprocess.run([CEMU, "--image", str(image)], input="\n".join(commands + ["quit", ""]), capture_output=True,
                          text=True, timeout=110)
    replies = [l for l in done.stdout.splitlines() if l.startswith(("OK", "ERR"))]
    if any(l.startswith("ERR") for l in replies):
        sys.exit("\n".join(l for l in replies if l.startswith("ERR")))
    return replies


def peeks(replies):
    return [bytes.fromhex("".join(r.split()[2:])) for r in replies if r.startswith("OK peek")]


run(CEDEV / "bin" / "make.exe", "BENCH=1", "-j6")
out = ROOT / "bin-bench"
obj = out / "DOOMCE.obj"
tools = CEDEV / "binutils" / "bin"
symbols = {}
for line in run(tools / "z80-none-elf-nm.exe", "-n", obj).splitlines():
    address, _, name = line.split()[-3:] if len(line.split()) == 3 else (None, None, None)
    if name:
        symbols[name] = int(address, 16)

with tempfile.TemporaryDirectory() as tmp:
    tmp = Path(tmp)
    run(CEDEV / "bin" / "convbin.exe", "-j", "8ek", "-i", out / "DOOMCE.8ek", "-k", "8xv-split", "--maxvarsize", "65200",
        "-o", tmp / "DoomIn.8xv", "-n", "DoomIn")
    shutil.copy(ROOT.parent / "app-installer" / "bin" / "DOOMINST.8xp", tmp)
    install = ["lcd-dma 1"]
    for part in sorted(tmp.glob("DoomIn.*.8xv")) + [tmp / "DOOMINST.8xp"]:
        install += ["send-file archive " + part.as_posix(), "run 2500"]
    for key, wait in (("apps", 1500), ("2", 1500), ("enter", 1500), ("down", 300), ("down", 300), ("enter", 1500),
                      ("enter", 2500), ("down", 500), ("enter", 9000), ("enter", 2500), ("mode", 1500), ("apps", 1500)):
        install += ["key " + key, "run %d" % wait]
    ready = tmp / "ready.ce"
    emulate(IMAGE, install + ["save-state " + ready.as_posix()])

    def measure(mode):
        """Run until all frames are done, checking every 5 emulated seconds."""
        with subprocess.Popen([CEMU, "--image", str(ready)], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                              stderr=subprocess.DEVNULL, text=True, bufsize=1) as emu:
            def ask(command):
                print(command, file=emu.stdin, flush=True)
                for line in emu.stdout:
                    if line.startswith(("OK", "ERR")):
                        return line
                sys.exit("the emulator stopped")
            peek = lambda name, size: peeks([ask("peek %06X %d" % (symbols[name], size))])[0]
            ask("lcd-dma 1")
            ask("key 3")
            ask("run 1500")
            if mode == "simple":
                ask("poke %06X 01" % symbols["_simplewalls"])
            if DETAIL[mode]:
                ask("poke %06X %02X" % (symbols["_lowdetail"], DETAIL[mode]))
            if peek("_bench_frames", 2) != bytes(2):
                sys.exit("the detail was set too late")
            ask("run 3500")
            stats = lambda: {k: int(v) for k, v in re.findall(r"([a-z-]+)=(\d+)", ask("stats"))}
            before = stats()
            for _ in range(40):
                ask("run 5000")
                count = int.from_bytes(peek("_bench_frames", 2), "little")
                if count == FRAMES:
                    break
                after = stats()
            spent = {k: after[k] - before[k] for k in after}
            print(mode + " detail: waiting for flash: %.0f%% of the time, %d misses in %d reads" % (100 * spent["flash-delay"] / spent["cycles"],
                                                                                   spent["flash-misses"], spent["flash-accesses"]))
            errors = int.from_bytes(peek("_bench_errors", 2), "little")
            print("math check: " + ("%d ERRORS" % errors if errors else "OK"))
            enums = re.findall(r"enum \{(.*?)\};", (ROOT / "src/ce/b_bench.h").read_text())
            for names, symbol, scale, unit in zip(enums, ("_bench_phases", "_bench_counts"), (32.768, 1), (" ms", "")):
                names = names.replace(" ", "").split(",")[:-1]
                data = peek(symbol, 4 * len(names))
                print(mode + ": " + ", ".join("%s %.1f%s" % (n[2:].lower(), int.from_bytes(data[4 * i:4 * i + 4], "little") / scale / (FRAMES - 1), unit)
                                              for i, n in enumerate(names)))
            result = count, peek("_bench_ticks", 4), peek("_bench_sums", 3 * FRAMES)
            ask("screenshot " + (out / (mode + ".bmp")).as_posix())
            ask("quit")
            return result

    def sample(count=1500):
        commands = ["lcd-dma 1", "key 3", "run 4000"] + ["run 37", "regs"] * count
        return emulate(ready, commands + ["peek %06X 4096" % a for a in PAGES])

    with concurrent.futures.ThreadPoolExecutor() as pool:
        sampling = pool.submit(sample) if "--profile" in sys.argv else None
        results = dict(zip(DETAIL, pool.map(measure, DETAIL)))
    reference = json.loads(REFERENCE.read_text()) if REFERENCE.exists() and "--save" not in sys.argv else {}
    for mode, (count, ticks, sums) in results.items():
        if count != FRAMES:
            sys.exit("only %d frames finished, see bin-bench/%s.bmp" % (count, mode))
        ms = int.from_bytes(ticks, "little") / 32.768 / (FRAMES - 1)
        sums = [sums[i:i + 3].hex() for i in range(0, 3 * FRAMES, 3)]
        old = reference.setdefault(mode, {"ms": ms, "sums": sums})
        bad = [i for i in range(FRAMES) if sums[i] != old["sums"][i]]
        print("%s detail: %.1f ms per frame, %.2f frames per second, %.2fx the reference speed; %s" % (
            mode, ms, 1000 / ms, old["ms"] / ms,
            "%d frames DIFFER, first %d" % (len(bad), bad[0]) if bad else "all %d frames identical" % FRAMES))
    REFERENCE.write_text(json.dumps(reference))

    if "--profile" in sys.argv:
        # Find where the installer put the code: match flash bytes against the linked text section.
        text = tmp / "text.bin"
        run(tools / "z80-none-elf-objcopy.exe", "-O", "binary", "-j", ".text", obj, text)
        code = text.read_bytes()
        section = re.search(r"\.text\s+(\d+)\s+(\d+)", run(tools / "z80-none-elf-size.exe", "-A", obj))
        start = int(section[2])
        replies = sampling.result()
        votes = collections.Counter()
        for address, data in zip(PAGES, peeks(replies)):
            for o in range(0, 4080, 48):
                i = code.find(data[o:o + 16])
                if i >= 0 and code.find(data[o:o + 16], i + 1) < 0:
                    votes[address + o - i - start] += 1
        base = votes.most_common(1)[0][0]
        named = sorted((a, n) for n, a in symbols.items() if start <= a < start + len(code))
        starts = [a for a, _ in named]
        found = collections.Counter()
        for reply in replies:
            pc = re.search("pc=([0-9A-F]+)", reply)
            if pc:
                pc = int(pc[1], 16) - base
                if start <= pc < start + len(code):
                    found[named[bisect.bisect(starts, pc) - 1][1]] += 1
                elif 0 <= pc + base - 0xE30800 < 1024:
                    found["(fast memory)"] += 1
                else:
                    found["(elsewhere)"] += 1
        del found["_B_FrameDone"]
        for name, n in found.most_common(26):
            print("%5.1f%% %s" % (100 * n / sum(found.values()), name))
