"""Run a bit-exact fixed-point dot-product regression with Icarus Verilog."""

import argparse
from pathlib import Path
import random
import shutil
import subprocess


ROOT = Path(__file__).resolve().parents[1]


def test_vectors():
    rng = random.Random(2028)
    yield [(0, 32767)]
    yield [(256, 512), (-256, 384)]  # 1*2 - 1*1.5 = 0.5
    for raw in (127, 128, 129, -127, -128, -129, 384, -384):
        yield [(1, raw)]  # Check both sides of half-LSB boundaries.
    for raw in (32767, -32768):
        yield [(256, raw)]
    yield [(256, 32767), (1, 128)]
    yield [(256, -32768), (1, -128)]
    yield [(-32768, -32768)]
    yield [(32767, -32768)]
    # A large partial sum must cancel before rounding and saturation.
    yield ([(32767, 32767)] * 32767 + [(32767, -32767)] * 32767
           + [(256, 128), (0, 0)])
    for _ in range(300):
        bound = rng.choice([8, 256, 2048, 32767])
        yield [(rng.randint(-bound, bound), rng.randint(-bound, bound))
               for _ in range(rng.randint(1, 32))]


def expected(vector):
    total = sum(a * b for a, b in vector)
    rounded = (abs(total) + 128) // 256
    if total < 0:
        rounded = -rounded
    clipped = max(-32768, min(32767, rounded))
    return (int(clipped != rounded) << 16) | (clipped & 0xffff)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--vcd", action="store_true", help="also write a VCD waveform")
    args = parser.parse_args()
    iverilog, vvp = shutil.which("iverilog"), shutil.which("vvp")
    if not iverilog or not vvp:
        parser.error("Icarus Verilog (iverilog and vvp) must be on PATH")

    work = ROOT / "build"
    work.mkdir(exist_ok=True)
    vectors = list(test_vectors())
    with (work / "stimulus.hex").open("w", encoding="ascii") as stream:
        for vector in vectors:
            for i, (a, b) in enumerate(vector):
                stream.write(f"{int(i == len(vector)-1):01x}{a & 0xffff:04x}{b & 0xffff:04x}\n")
    (work / "golden.hex").write_text(
        "".join(f"{expected(vector):05x}\n" for vector in vectors), encoding="ascii"
    )
    subprocess.run([
        iverilog, "-g2012", "-Wall", "-s", "tb_dot_product",
        f"-Ptb_dot_product.TERMS={sum(map(len, vectors))}",
        f"-Ptb_dot_product.VECTORS={len(vectors)}", "-o", "sim.vvp",
        str(ROOT / "rtl" / "dot_product.v"), str(ROOT / "tb" / "tb_dot_product.sv"),
    ], cwd=work, check=True)
    subprocess.run([vvp, "sim.vvp", *(["+vcd"] if args.vcd else [])],
                   cwd=work, check=True)


if __name__ == "__main__":
    main()
