# Historical KC builder patches

The repo-owned KC linker implements both placement policies below. The native image and KC wrapper select it by default.
The patches remain available for fixture comparisons and explicit legacy `KC_BUILDER` overrides.
[Current tooling](../../docs/ci.md#kernel-collection-tools) · [Placement measurements](../../docs/kc-space.md)

| Patch | Legacy file | Behavior |
| --- | --- | --- |
| 0001 | `scripts/kc-build.py` | `KC_NATIVE_PLACEMENT=best-fit` places the largest segment of each kind first in the smallest suitable gap. `first-fit` follows descriptor order. |
| 0002 | `scripts/kc_native.py` | `KC_NATIVE_CONST_TO_TEXT=1` puts relocation-free `__DATA,__const` and `__DATA_CONST,__const` in `__TEXT,__const`. |

Apply these patches only to a legacy builder checkout used for a compatibility comparison or override.

```sh
git -C "$LEGACY_TREE" apply --check "$PWD"/patches/k27-kc/000[123]-*.patch
git -C "$LEGACY_TREE" apply "$PWD"/patches/k27-kc/000[123]-*.patch
```

0003 is piano's own (replace the native kexts in the base) and is applied after upstream's two; it was numbered 0002 until the
sync of 2026-12-07 brought upstream's 0002 (relocation-free `__const`), which keeps its number because `tooling/kc/UPSTREAM` names it.
