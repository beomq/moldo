#!/usr/bin/env python3
"""Generate and publish face-only Moldo expression assets with sprite-gen."""
from __future__ import annotations

import argparse
import concurrent.futures
import subprocess
from collections import deque
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
BASE_DIR = ROOT / "assets/avatar/base"
OUTPUT_DIR = ROOT / "assets/avatar/expressions"
WORK_DIR = Path("/tmp/moldo-expression-gen")
SPRITE_GEN = Path("/Users/beomseok/.cache/uv/archive-v0/IDOXTUPfnThbPucHDENSO/bin/sprite-gen")
SPRITE_PYTHON = SPRITE_GEN.with_name("python")
EXPECTED_VERSION = "1.59.0"
EXPECTED_COMMIT = "27254c14c54deb638bfaace38a2806eed940e29f"
MOODS = ("waiting", "sleepy", "asleep", "happy")
GENERATED_MOODS = MOODS
FACE_BOX = (196, 270, 316, 340)
EXPRESSIONS = {
    "waiting": "gently expectant, slightly widened bright eyes and a tiny eager soft smile, clearly distinct from the attached normal face",
    "sleepy": "gently half-closed sleepy eyes and a tiny subtly drowsy mouth",
    "asleep": "fully closed peaceful eyes and a tiny relaxed sleeping mouth",
    "happy": "delighted happy eyes and a tiny joyful smile",
}


def base_path(level: int) -> Path:
    return BASE_DIR / f"base_lv{level}.png"


def output_path(level: int, mood: str) -> Path:
    return OUTPUT_DIR / f"{level}_{mood}.png"


def candidate_path(level: int, mood: str) -> Path:
    return WORK_DIR / f"{level}_{mood}.png"


def check_tool() -> None:
    if not SPRITE_GEN.is_file():
        raise SystemExit(f"Pinned sprite-gen is missing: {SPRITE_GEN}")
    actual = subprocess.run(
        [str(SPRITE_PYTHON), "-c", "import importlib.metadata as m; print(m.version('sprite-gen'))"],
        check=True, capture_output=True, text=True,
    ).stdout.strip()
    if actual != EXPECTED_VERSION:
        raise SystemExit(f"Expected sprite-gen {EXPECTED_VERSION}, got {actual}")
    for level in range(1, 6):
        with Image.open(base_path(level)) as image:
            if image.size != (512, 512) or image.mode != "RGBA":
                raise SystemExit(f"Invalid base identity reference: {base_path(level)}")


def generation_prompt(level: int, mood: str) -> str:
    return (
        f"Edit the attached level-{level} Moldo pixel-art avatar as one centered 512x512 sprite. "
        "Preserve the character body EXACTLY: same silhouette, position, scale, faceted geometry, "
        "colors, highlights, dark-purple outline, hard pixel grid, transparent framing, and anchor. "
        f"Change ONLY the tiny face to {EXPRESSIONS[mood]}. Keep every face mark inside the body. "
        "No tears, ZZZ, symbols, props, limbs, shadows, scenery, text, extra sparkles, or detached "
        "marks. Render against a perfectly flat pure green #00FF00 background for chroma keying."
    )


def generate(level: int, mood: str) -> None:
    WORK_DIR.mkdir(parents=True, exist_ok=True)
    subprocess.run([
        str(SPRITE_GEN), "gen", "--provider", "codex", "--ref", str(base_path(level)),
        "--transparent", "--chroma-key", "green",
        "--report", str(WORK_DIR / f"{level}_{mood}.report.json"),
        "--out", str(candidate_path(level, mood)), "--prompt", generation_prompt(level, mood),
    ], check=True)


def is_ink(pixel: tuple[int, int, int, int]) -> bool:
    r, g, b, alpha = pixel
    return alpha >= 128 and r < 105 and g < 65 and b < 205


def nearest_fill(pixels, old_ink):
    left, top, right, bottom = FACE_BOX
    queue, fills = deque(), {}
    for y in range(top, bottom):
        for x in range(left, right):
            if (x, y) not in old_ink:
                fills[(x, y)] = pixels[y * 512 + x]
                queue.append((x, y))
    while queue:
        x, y = queue.popleft()
        for point in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
            px, py = point
            if left <= px < right and top <= py < bottom and point not in fills:
                fills[point] = fills[(x, y)]
                queue.append(point)
    return fills


def projected_candidate_ink(candidate: Image.Image, base: Image.Image):
    source_box, target_box = candidate.getchannel("A").getbbox(), base.getchannel("A").getbbox()
    if source_box is None or target_box is None:
        raise SystemExit("Empty source or candidate")
    sl, st, sr, sb = source_box
    tl, tt, tr, tb = target_box
    sw, sh, tw, th = sr - sl, sb - st, tr - tl, tb - tt
    left, top, right, bottom = FACE_BOX
    source_face = (
        round(sl + (left - tl) * sw / tw), round(st + (top - tt) * sh / th),
        round(sl + (right - tl) * sw / tw), round(st + (bottom - tt) * sh / th),
    )
    pixels, result = candidate.load(), set()
    for y in range(source_face[1], source_face[3]):
        for x in range(source_face[0], source_face[2]):
            if is_ink(pixels[x, y]):
                tx, ty = round(tl + (x - sl) * tw / sw), round(tt + (y - st) * th / sh)
                if left <= tx < right and top <= ty < bottom:
                    result.add((tx, ty))
    return result


def finalize(level: int, mood: str, candidate_file: Path | None = None) -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    destination = output_path(level, mood)
    with Image.open(base_path(level)) as base_file, Image.open(candidate_file or candidate_path(level, mood)) as generated_file:
        base, candidate = base_file.convert("RGBA"), generated_file.convert("RGBA")
    base_pixels = list(base.get_flattened_data())
    left, top, right, bottom = FACE_BOX
    old_ink = {(x, y) for y in range(top, bottom) for x in range(left, right)
               if is_ink(base_pixels[y * 512 + x])}
    new_ink = projected_candidate_ink(candidate, base)
    if not 20 <= len(new_ink) <= 1000:
        raise SystemExit(f"Implausible projected face mask ({len(new_ink)} pixels)")
    fills = nearest_fill(base_pixels, old_ink)
    result, result_pixels = base.copy(), None
    result_pixels = result.load()
    for point in old_ink:
        result_pixels[point] = fills[point]
    canonical_ink = [base_pixels[y * 512 + x] for x, y in old_ink]
    darkest = min(canonical_ink, key=lambda color: sum(color[:3]))
    for point in new_ink:
        result_pixels[point] = darkest
    result.save(destination, optimize=True)
    verify_one(level, mood)


def verify_one(level: int, mood: str) -> None:
    with Image.open(base_path(level)) as before_file, Image.open(output_path(level, mood)) as after_file:
        before, after = before_file.convert("RGBA"), after_file.convert("RGBA")
    before_pixels = list(before.get_flattened_data())
    after_pixels = list(after.get_flattened_data())
    if after.size != (512, 512) or [p[3] for p in before_pixels] != [p[3] for p in after_pixels]:
        raise SystemExit(f"Size or alpha differs: {output_path(level, mood)}")
    left, top, right, bottom = FACE_BOX
    changes = []
    for index, (old, new) in enumerate(zip(before_pixels, after_pixels)):
        if old != new:
            point = (index % 512, index // 512)
            changes.append(point)
            if not (left <= point[0] < right and top <= point[1] < bottom):
                raise SystemExit(f"Out-of-face change {point}: {output_path(level, mood)}")
    if not changes:
        raise SystemExit(f"Expression does not differ from normal: {output_path(level, mood)}")
    if not set(after_pixels).issubset(set(before_pixels)):
        raise SystemExit(f"Noncanonical color introduced: {output_path(level, mood)}")


def verify_all() -> None:
    for level in range(1, 6):
        for mood in MOODS:
            if not output_path(level, mood).is_file():
                raise SystemExit(f"Missing {output_path(level, mood)}")
            verify_one(level, mood)
    print("20/20 outputs: 512x512 RGBA, canonical alpha/palette, face-only changes")


def contact_sheet(destination: Path) -> None:
    sheet = Image.new("RGBA", (5 * 256, 4 * 256), "white")
    for row, mood in enumerate(MOODS):
        for column, level in enumerate(range(1, 6)):
            with Image.open(output_path(level, mood)) as image:
                thumb = image.resize((256, 256), Image.Resampling.NEAREST)
            sheet.alpha_composite(thumb, (column * 256, row * 256))
    sheet.convert("RGB").save(destination)
    print(destination)


def main() -> None:
    parser = argparse.ArgumentParser()
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("check")
    one = commands.add_parser("generate")
    one.add_argument("--level", type=int, choices=range(1, 6), required=True)
    one.add_argument("--mood", choices=GENERATED_MOODS, required=True)
    batch = commands.add_parser("generate-batch")
    batch.add_argument("--jobs", type=int, choices=range(1, 5), default=3)
    finish = commands.add_parser("finalize")
    finish.add_argument("--level", type=int, choices=range(1, 6), required=True)
    finish.add_argument("--mood", choices=MOODS, required=True)
    finish.add_argument("--candidate", type=Path)
    commands.add_parser("finalize-all")
    commands.add_parser("verify-all")
    sheet = commands.add_parser("contact-sheet")
    sheet.add_argument("--out", type=Path, default=WORK_DIR / "contact-sheet.png")
    args = parser.parse_args()
    check_tool()
    if args.command == "check":
        print(f"sprite-gen {EXPECTED_VERSION} ({EXPECTED_COMMIT}); bases valid")
    elif args.command == "generate":
        generate(args.level, args.mood)
    elif args.command == "generate-batch":
        jobs = [(level, mood) for level in range(1, 6) for mood in GENERATED_MOODS
                if not candidate_path(level, mood).is_file()]
        with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as pool:
            for future in concurrent.futures.as_completed([pool.submit(generate, *job) for job in jobs]):
                future.result()
    elif args.command == "finalize":
        finalize(args.level, args.mood, args.candidate)
    elif args.command == "finalize-all":
        for level in range(1, 6):
            for mood in MOODS:
                finalize(level, mood)
    elif args.command == "verify-all":
        verify_all()
    else:
        contact_sheet(args.out)


if __name__ == "__main__":
    main()
