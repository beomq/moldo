# Moldo avatar expressions

`scripts/avatar_expressions.py` produces the 20 files at `assets/avatar/expressions/{level}_{mood}.png` (`level=1..5`; moods `waiting`, `sleepy`, `asleep`, `happy`).

## Contract

- Identity refs: `assets/avatar/base/base_lv1.png` through `base_lv5.png`.
- Pinned generator: `/Users/beomseok/.cache/uv/archive-v0/IDOXTUPfnThbPucHDENSO/bin/sprite-gen`, version `1.59.0`, commit `27254c14c54deb638bfaace38a2806eed940e29f`.
- Explicit provider `codex`, green chroma key, transparent output.
- All four moods use sprite-gen face candidates. Generated images are raw candidates only; deterministic body-bbox normalization transplants dark face ink onto the original base. Waiting must be gently expectant and visibly distinct from normal.
- Published files are 512x512 RGBA. Original alpha, silhouette, facets, palette, and anchor stay unchanged; edits are confined to `x=196..315, y=270..339`. Accessories remain separate overlays.
- Reject tears, ZZZ, symbols, detached marks, redraw drift, and misaligned faces by visual review.

## Workflow

```sh
PY=/Users/beomseok/.cache/uv/archive-v0/IDOXTUPfnThbPucHDENSO/bin/python
$PY scripts/avatar_expressions.py check

# Required first-sample gate: inspect raw and finalized output before batching.
$PY scripts/avatar_expressions.py generate --level 1 --mood waiting
$PY scripts/avatar_expressions.py finalize --level 1 --mood waiting

# Continue with low concurrency only after sample acceptance.
$PY scripts/avatar_expressions.py generate-batch --jobs 3
$PY scripts/avatar_expressions.py finalize-all
$PY scripts/avatar_expressions.py verify-all
$PY scripts/avatar_expressions.py contact-sheet
```

Raw PNGs/reports stay in `/tmp/moldo-expression-gen`; do not track them. Inspect the final contact sheet and representative decoration stacks before shipping.

## Provider evidence

At `2026-09-12 13:51 KST`, Codex exited `1` before output with:

```text
You've hit your usage limit. Upgrade to Pro (https://chatgpt.com/explore/pro), visit https://chatgpt.com/codex/settings/usage to purchase more credits or try again at 5:22 PM.
```

The user-requested immediate retry at `2026-09-12 14:08 KST` succeeded at `14:12 KST` using Codex session `01a09407-a563-7f02-b199-f677bcdc7d2c`. Its first raw candidate was 1254x1254, confirming that publication must project only its face rather than resize the redraw.
