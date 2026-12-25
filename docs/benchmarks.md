# darshini — bench baseline

Captured 2026-05-23 at v0.9.0 via `cyrius bench
tests/darshini.bcyr` on the maintainer's x86_64 Linux box.
**Refreshed 2026-05-23 at v1.1.0** after the merge-sort +
git-hashmap upgrades, at v1.1.2 (hot paths), and at **v1.4.1**
(end-to-end listing cost: buffered stdout, `--git` directory
lookup) — sections at the bottom, newest last.
Pure-algorithm benchmarks — filesystem I/O excluded (those vary
with kernel page cache + fs state and are dominated by syscall
overhead, not by darshini's code).

| Path                          | Iters    | Avg     | Notes |
|-------------------------------|----------|---------|-------|
| `sort_entries` best=5         | 100 000  | 578 ns  | Already-sorted 5-entry; pure scan. |
| `sort_entries` best=100       |  10 000  | 11 µs   | Already-sorted 100-entry; ~110 ns/entry. |
| `sort_entries` best=1000      |   1 000  | 112 µs  | Already-sorted 1000-entry; ~110 ns/entry — linear in N for best case (no shifts). |
| `sort_entries` worst=100      |   1 000  | 394 µs  | Reverse-sorted 100-entry; O(N²) shifts. |
| `sort_entries` worst=1000     |     100  | 36.2 ms | Reverse-sorted 1000-entry; O(N²) shifts. **Hot-path candidate** for a merge-sort upgrade post-v1. |
| `pick_cols` 1k@80, no-decor   |  10 000  | 177 µs  | Iterates column counts, recomputing per-col widths. Sub-frame at typical entry counts. |
| `pick_cols` 1k@200, icons+git |  10 000  | 133 µs  | Wider TTY → fewer iterations before fit. |
| `color_for_mode` (dir)        | 1 000 000|   3 ns  | Pure mode-bit dispatch; effectively free. |
| `icon_for_entry` `.cyr`       | 100 000  | 345 ns  | Walk the lookup chain (filename → prefix → type → ext → generic). |
| `mime_for_entry` `.md`        | 100 000  | 615 ns  | Same shape as icon, longer chain (inode → filename → ext → exec → magic → fallback). |

## Real-world cost per listing

Typical home-directory listing (100 entries, already-sorted):
- `sort_entries`: ~11 µs
- `pick_cols` (TTY width 200): ~13 µs (scales linearly with N for the column-width compute)
- Per-entry decoration picks: 100 × (3 + 345 + 615) ≈ 96 µs
- **Algorithmic total: ~120 µs.** Dwarfed by the per-entry `lstat(2)` (~3-5 µs each = 300-500 µs total).

Worst-case 1k-entry reverse-sorted directory under `-l --git --mime`:
- `sort_entries` worst: 36 ms — dominant
- `pick_cols`: 177 µs
- Decoration: 1000 × ~1 µs = 1 ms
- 1000 lstats: ~3-5 ms
- 1000 git linear-scan lookups: O(N²) on the tracked vec — also a follow-up
- **Total: 40-50 ms.** Noticeable but acceptable for v1.0 (`tree` in a deep node_modules behaves similarly).

## Optimization candidates (post-v1)

Status at v1.4.1: 1, 2 and 4 shipped (v1.1.0 / v1.1.0 / v1.1.2); 3
stays deferred (see the roadmap). Kept as written for the record.

1. **Merge-sort replacement for `sort_entries`**. Removes the
   O(N²) worst case. Estimated ship: v1.1 if user feedback flags
   the 1k-reverse case as a real pain point. The maintainer's
   daily-use directories (this repo, dotfiles, home directory)
   are < 100 entries, so deferring is safe.
2. **Hashmap for tracked-paths lookup in `git_status_for`**.
   Currently linear-scan; for repos > ~5k tracked files the
   `--git` cost goes quadratic. Same v1.1 trigger.
3. **Mime magic-probe caching**. Repeated invocations on the
   same directory re-open and re-read the first 16 bytes of
   every extensionless file. A persistent (LRU?) cache between
   invocations would amortize. Probably overkill — most
   listings don't re-run within seconds.
4. **Replace per-entry `path_join` allocation** with a stack
   buffer. The current code mallocs a fresh path per entry per
   decoration pass. Net pressure on the bump allocator.

None of these block v1.0. They go on the v1.1+ enhancement
backlog if the maintainer hits them in real use.

## How to reproduce

```sh
cyrius build src/main.cyr build/darshini       # cleanliness check
cyrius bench tests/darshini.bcyr               # run this set
# Capture new numbers + diff into a follow-up section here.
```

## v1.1.0 refresh — 2026-05-23

After the merge-sort upgrade (eliminates O(N²) worst case)
and the git tracked-set hashmap (linear-scan → O(1) avg).

| Path                          | v0.9.0   | v1.1.0   | Δ |
|-------------------------------|----------|----------|---|
| `sort_entries` best=5         | 578 ns   | 1 µs     | 1.7× slower (merge-sort overhead at tiny N) |
| `sort_entries` best=100       | 11 µs    | 44 µs    | 4× slower |
| `sort_entries` best=1000      | 112 µs   | 635 µs   | 5.6× slower |
| `sort_entries` worst=100      | 394 µs   | 48 µs    | **8× faster** |
| `sort_entries` worst=1000     | 36.2 ms  | 640 µs   | **56× faster** |
| `pick_cols` 1k@80 no-decor    | 177 µs   | 177 µs   | flat |
| `pick_cols` 1k@200 icons+git  | 133 µs   | 133 µs   | flat |
| `color_for_mode` (dir)        | 3 ns     | 3 ns     | flat |
| `icon_for_entry` `.cyr`       | 345 ns   | 380 ns   | flat (within noise) |
| `mime_for_entry` `.md`        | 615 ns   | 623 ns   | flat |

**Verdict**: trade was right. The worst-case sort path was
36 ms — perceptible. Now it's sub-ms across the board. The
best-case regression (5.6× at 1k) sits at 635 µs total — still
well under any perception threshold and dwarfed by the actual
`lstat(2)` syscall cost on the same listing.

Git hashmap delta isn't visible at this repo's 117-file index
size (linear scan was already sub-µs). The win lands at
~5k+ tracked files where the linear-scan goes quadratic — that
upgrade is preemptive for large-repo users, not a measurable
improvement at typical scales.

### v1.2 hot-path optimization candidates

- ~~Hybrid sort~~ — **shipped in v1.1.2.** Insertion-sort cutoff
  at the merge-sort leaves (< 16 elements). Restored best-case
  perf at small N; slight regression on the
  fully-reverse-sorted worst case (acceptable: real-world
  directories are nearly-sorted, not adversarial).
- ~~`pick_cols` early-out~~ — **shipped in v1.1.2.** Widest-aware
  short-circuit returns 1 col immediately when the widest entry
  doesn't fit. Skips the full per-col iteration loop.
- ~~`path_join` buffer reuse~~ — **shipped in v1.1.2.** Local
  `_path_join_into` helper writes into one per-listing heap
  buffer (`alloc(PATH_BUF_SIZE)`, reused for every entry; the
  v1.1.2 text said "stack"). `compute_decor` uses it;
  lib/fs.cyr's `path_join` stays for cases where caller-owned
  allocation is needed (tree.cyr's recursion).

## v1.1.2 refresh — 2026-05-23

| Path                                            | v1.1.0   | v1.1.1   | v1.1.2   | Δ vs 1.0 |
|-------------------------------------------------|----------|----------|----------|----------|
| `sort_entries` best=5                           | 1 µs     | 1 µs     | 726 ns   | 1.4× slower than v1.0's 578 ns, but better than v1.1.0 |
| `sort_entries` best=100                         | 44 µs    | 44 µs    | 30 µs    | 2.7× slower than v1.0's 11 µs (insertion was unbeatable here) |
| `sort_entries` best=1000                        | 635 µs   | 635 µs   | 493 µs   | 4.4× slower than v1.0's 112 µs |
| `sort_entries` worst=100                        | 48 µs    | 48 µs    | 70 µs    | **5.6× faster than v1.0's 394 µs** |
| `sort_entries` worst=1000                       | 640 µs   | 640 µs   | 820 µs   | **44× faster than v1.0's 36.2 ms** |
| `pick_cols` 1k@80 no-decor                      | 177 µs   | 177 µs   | 182 µs   | flat |
| `pick_cols` 1k@200 icons+git                    | 133 µs   | 133 µs   | 139 µs   | flat |
| `pick_cols` 1k@10 widest-doesnt-fit (early-out) | n/a      | n/a      | 33 µs    | new bench; was full iteration before |
| `path_join` (str_builder)                       | n/a      | n/a      | 305 ns   | reference: the v1.0 path |
| `_path_join_into` (buf reuse)                   | n/a      | n/a      | 72 ns    | **4.2× faster** — used by compute_decor |
| `color_for_mode` (dir)                          | 3 ns     | 3 ns     | 3 ns     | flat |
| `icon_for_entry` `.cyr`                         | 380 ns   | 380 ns   | 368 ns   | flat (within noise) |
| `mime_for_entry` `.md`                          | 623 ns   | 623 ns   | 614 ns   | flat |

**Verdict on the sort trade**: v1.1.2 best-case (already-
sorted, which is what real-world directories overwhelmingly
look like) recovered most of the v1.1.0 regression while
keeping the v1.0→v1.1 worst-case win largely intact (still
44× faster than v1.0). Worst-case absolute is ~820 µs — well
under any perception threshold.

**Verdict on `_path_join_into`**: 4.2× per-call cost reduction.
At a 1000-entry listing under `-l --git --mime`, that saves
~233 µs of pure path-join work (1000 × 233 ns) — meaningful
but secondary to the larger lstat + per-entry decoration costs.

## v1.4.1 refresh — 2026-10-15: whole-listing cost

The tables above time pure functions. v1.4.1's changes are in what
those tables exclude — write syscalls and the `--git` directory lookup —
so this refresh times **whole invocations** (`stdout` to `/dev/null`,
best of three, same machine, v1.4.0 vs v1.4.1 built from the same
toolchain). Output is byte-identical in every row (checked by hash).

| Invocation | v1.4.0 | v1.4.1 | Why |
|---|---|---|---|
| `-l` on 5,000 entries | 35.0 ms | 20.3 ms | stdout buffered: 40,000 `write(2)` → 4 |
| `-1` on 5,000 entries | 11.3 ms | 7.3 ms | 10,000 writes → 1 |
| `-T /usr/share` (80k entries) | 438 ms | 271 ms | one write per ancestor level per line → buffered |
| `-T -l /usr/share` | 662 ms | 310 ms | + per-entry stat / formatter scratch on the stack |
| `-T --git` over a 20k-file repo in 2k dirs | 491 ms | 77 ms | directory status: index scan per dir → prefix set |
| `--git d00` (100 subdirs) in that repo | 13.3 ms | 12.3 ms | the set is built once, one insert per directory |

The `cyrius bench` micro-benchmarks are unchanged within noise at
v1.4.1 (`sort_entries` best=1000 499 µs, worst=1000 827 µs; `pick_cols`
1k@80 186 µs; `_path_join_into` 73 ns) — the case-only sort tiebreak
runs only when two names compare equal ignoring case.

On a terminal stdout is line-buffered rather than block-buffered, so
`-T` still streams line by line; the win there is the per-row pieces
(padding spaces, connectors, escapes) collapsing into one write per line.

## v1.4.2 refresh — 2026-10-15: stdlib sort

`sort_entries` moved from darshini's hybrid merge sort to the stdlib's
`vec_sort_by` (introsort with an insertion cutoff and an O(n)
already-sorted pre-scan, no allocation). Output is byte-identical (A/B
304 / 304, ~230k lines of real trees); `cyrius bench`, stable across
repeated runs:

| Path | v1.4.1 (merge) | v1.4.2 (stdlib) |
|---|---|---|
| `sort_entries` best=5 | 590 ns | 404 ns |
| `sort_entries` best=100 | 29.2 µs | 8.5 µs |
| `sort_entries` best=1000 | 499 µs | 88 µs |
| `sort_entries` worst=100 | 70.5 µs | 29.1 µs |
| `sort_entries` worst=1000 | 827 µs | 470 µs |

Best-case 1k is back near v1.0's insertion-sort 112 µs while keeping an
O(n log n) worst case. `-T /usr/share` peak RSS 24.8 → 22.7 MB — the
merge sort's n-slot scratch vec per directory is gone. Whole-listing
times move within noise (sorting was never the dominant cost; lstat is).

## v1.5.0 refresh — 2026-10-15: the gitignore engine

`--git` now runs git's full ignore rules (ADR 0005): a `wildmatch` port,
one `.gitignore` read per directory (cached), and a memoized
excluded-directory verdict per directory. New `cyrius bench` entries:

| Path | Avg |
|---|---|
| `_ig_list_match`, Python-template list (8 patterns), no match | 846 ns |
| `_ig_list_match`, same list, `*.py[cod]` hit | 653 ns |
| `wildmatch` `**/a*b/**` vs a 6-level path | 389 ns |

Whole listings (best of three, 1.4.2 vs 1.5.0): `-T --git` on a 20k-file
repository with nested `.gitignore` files 95.1 → 98.0 ms; `--git` on one
of its 100-entry directories 12.7 → 13.0 ms; `-T --git` on the cyrius
repository 45.8 → 41.0 ms; `-T /usr/share` (no `--git`) 274.1 → 274.8 ms
— all within noise. The per-directory memo is what keeps the ancestor
rule (an excluded directory's contents are ignored) from costing a
pattern scan per ancestor per entry.

## v1.6.0 refresh — 2026-10-15: dates and widths

`format_mtime` now computes the civil date with Howard Hinnant's
constant-time algorithm instead of chrono's per-year-looping
`epoch_to_date`; `--local-time` adds a zone lookup (binary search over
the TZif transitions; past the last one, the footer rule):

| Path | Avg |
|---|---|
| `format_mtime` UTC | 58 ns |
| `format_mtime --local-time` (America/New_York, transition table) | 123 ns |
| `format_mtime --local-time` (year 2100, footer rule) | 196 ns |

Whole listings, 1.5.0 vs 1.6.0 (best of three): `-l` on 5,000 entries
20.6 → 19.3 ms; `-T -l /usr/share` 295.5 → 277.8 ms — within noise. The
grid's cell widths cost nothing for ASCII names (one byte scan, no vec);
only a listing holding a multibyte name decodes UTF-8.

## v1.9.0 refresh — 2026-12-25: cyrius 6.7.24

The benchmarked functions are the same as in 1.8.3; the compiler moved from
6.7.18 to 6.7.24 and darshana from 1.6.0 to 1.8.1. Each side was built by its
own pinned compiler, on the same machine (a Ryzen 7 5800H), alternating, best of
24. The machine was busy with other work, so compare the two columns with each
other and not with the sections above. The gains are rough for the same reason:
two shorter comparisons that day, best of nine and best of five, also had every
entry faster, but one entry (`pick_cols` 1k@10) has moved by more than 20 points
between comparisons.

| Path | 1.8.3 | 1.9.0 | Less time |
|---|---|---|---|
| `sort_entries` best=5 | 973 ns | 608 ns | 38 % |
| `sort_entries` best=100 | 21.8 µs | 13.1 µs | 40 % |
| `sort_entries` best=1000 | 203 µs | 125 µs | 38 % |
| `sort_entries` worst=100 | 68.5 µs | 44.7 µs | 35 % |
| `sort_entries` worst=1000 | 1.01 ms | 690 µs | 32 % |
| `pick_cols` 1k@80, no decoration | 580 µs | 406 µs | 30 % |
| `pick_cols` 1k@200, icons + git | 436 µs | 263 µs | 40 % |
| `pick_cols` 1k@10, the widest does not fit | 106 µs | 68.3 µs | 36 % |
| `path_join` (the stdlib's) | 595 ns | 298 ns | 50 % |
| `_path_join_into` | 158 ns | 67 ns | 58 % |
| `color_for_mode` (dir) | 6.2 ns | 3.6 ns | 43 % |
| `icon_for_entry` `.cyr` | 901 ns | 405 ns | 55 % |
| `mime_for_entry` `.md` | 1,328 ns | 807 ns | 39 % |
| `_ig_list_match`, no match | 1,088 ns | 802 ns | 26 % |
| `_ig_list_match`, `*.py[cod]` hit | 1,240 ns | 842 ns | 32 % |
| `wildmatch` `**/a*b/**` vs a 6-level path | 778 ns | 524 ns | 33 % |
| `format_mtime` UTC | 123 ns | 98 ns | 20 % |
| `format_mtime --local-time` (transition table) | 248 ns | 217 ns | 12 % |
| `format_mtime --local-time` (year 2100, footer rule) | 473 ns | 320 ns | 32 % |

Whole listings with the release (DCE) builds, CPU time, best of 40:

| Command | 1.8.3 | 1.9.0 |
|---|---|---|
| `-l /usr/bin` (2,465 entries) | 14.3 ms | 11.9 ms |
| `-l --mime /usr/bin` | 15.5 ms | 12.7 ms |
| `-l --local-time /usr/bin` | 15.8 ms | 12.4 ms |
| `-T --git` on this repository | 3.8 ms | 3.3 ms |
| `-l` on one file | 0.35 ms | 0.31 ms |
