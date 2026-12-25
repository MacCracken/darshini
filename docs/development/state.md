# darshini — Current State

> Refreshed every release. CLAUDE.md is preferences/process/procedures
> (durable); this file is **state** (volatile). History lives in the
> [CHANGELOG](../../CHANGELOG.md); the forward plan in
> [`roadmap.md`](roadmap.md).

## Version

**1.9.0** — 2026-12-24: **AGNOS catches up with Linux.** `--git` takes a
relative path there and follows links to the repository they are really in,
and a grid in a terminal emulator's window has that window's width (darshana
1.6.0 → 1.8.1). On Linux, `--git` on a link to a directory, shown as itself
(`-d`, the root line of `-T`), reads the link's own status, not the
directory's. Cyrius 6.7.18 → 6.7.24.

Prior: **1.8.3** — 2026-11-06: **`src/tz.cyr` repairs** found when commandress
pinned it: a zone with `isdst` above 1 could end the process, `TZ=:EST5` read
as UTC, and offsets past 24 hours disagreed with `date`. No output change on
any real zone (A/B 0 / 1,808 against 1.8.2).

Prior: **1.8.2** — 2026-11-06: **`src/tz.cyr` stands alone**, so commandress
could pin that one file as a source dep. No output change on any target
(A/B 0 / 2,973 on x86_64, 0 / 2,955 on aarch64, 0 / 2,105 on agnos under
mirshi).

Prior: **1.8.1** — 2026-10-28: darshana 1.5.0 → 1.6.0, and **AGNOS
decoration**. Where darshana's new `tty_isatty_is_per_fd()` is 1 (agnos
≥ 1.57.13) and stdout is a terminal, agnos gets what a Linux terminal
gets: color, icons, the grid (at the console's width) and `-l` link
targets. Redirected output and older kernels were unchanged, and so was
Linux (A/B 0 / 276 on x86_64, aarch64 and agnos under mirshi).
Checked on a real agnos 1.57.14 boot (`tests/agnos-live.sh`, 30 / 30 plus
three decorated console listings, the 1.8.0 build undecorated there).

Prior: **1.8.0** — platforms: aarch64 Linux declared (release asset,
Pi-verified), agnos lists symlinks as themselves (lstat#102, probed).
Prior: **1.7.0** — behavior: link targets under `-l` on a terminal,
`NO_COLOR`, unstat-able entries reported (exit 1), the folder glyph for
every directory, icon / mime tables generated from CYML. **1.6.1** — toolchain and dependency patch, 2026-10-28 (cyrius
6.7.18, darshana 1.5.0, CI on `ubuntu-26.04` with SHA-pinned actions;
two gates fixed for 26.04's uutils coreutils). **1.6.0** — display
correctness: columns in terminal cells, path arguments as one decorated
listing, `--local-time` with glibc's TZ semantics, pre-1970 dates.
Earlier: **1.5.0** — `--git` reimplements git's rules
([ADR 0005](../adr/0005-git-status-semantics.md)). **1.4.x** — audit
and repair sweep, stdlib sort, CI cross-target runs. Earlier releases:
see the CHANGELOG.

## Toolchain

- **Cyrius pin**: `6.7.24` (in `cyrius.cyml [package].cyrius`)
- `lib/` is generated: `rm -rf lib/ && cyrius deps` (35 files at
  6.7.24 — the declared `[deps].stdlib` footprint, closed).
- Moving a dep tag: `cyrius deps` keeps the old commit row in
  `cyrius.lock` (fail-closed); delete `cyrius.lock` and run `cyrius
  deps` again to re-pin, then `cyrius deps --locked` to check.

## Shape

Binary (`darshini`). Single-shot CLI: walk a directory, render entries
to stdout, exit. Pipe-aware (plain output on non-TTY).

## Source

- `src/main.cyr` — entry point, argv parser (`parse_cli`), per-path
  dispatch (`run` / `run_all`), the path-argument listing
  (`render_args`), help / usage text
- `src/cli.cyr` — pure argv helpers (`_arg_eq`, `_parse_pos_int`,
  `_long_flag_code`); split out at v1.4.1 so the suite can include them
- `src/walk.cyr` — the buffered checked writer (`d_write` / `d_flush` /
  `_d_write_raw`), the stat / open wrappers (`d_stat`, `d_lstat`,
  `d_open_probe` / `_data` / `_dir`, `d_readlink`, `d_fd_regular_size`),
  `classify_path`, `check_dir_readable`, `list_dir_checked` (stdlib
  `dir_list_checked`, all targets), `d_basename`, `ModeBit` enum
- `src/render.cyr` — `_str_cmp_ci` / `str_lt_ci` (case-insensitive,
  raw-byte tiebreak: a strict total order), `sort_entries` (stdlib
  `vec_sort_by`), `print_entries`, `format_perms` / `_size_*` /
  `format_mtime` (Hinnant civil dates; UTC or `--local-time`)
- `src/width.cyr` / `src/width_table.cyr` — terminal cell width of
  UTF-8 (v1.6.0; the table is generated)
- `src/tz.cyr` — civil-date arithmetic and `--local-time`: TZif reader,
  POSIX TZ rules, glibc's posixrules fallback (v1.6.0). Stdlib-only
  since v1.8.2, with its own `_tz_` file helpers, so that it can be
  pinned alone; `tz_init` / `tz_offset` are a contract
- `src/long.cyr` — `-l` (two-pass: collect, then emit aligned), for a
  directory's entries and path arguments alike; `emit_link_target`
  (` -> target` on a terminal, v1.7.0)
- `src/columns.cyr` — `term_width` (darshana `tty_winsize`; on agnos 0
  unless `tty_isatty` is per fd), `pick_cols`, `render_columns`
- `src/color.cyr` — `color_for_mode`, `compute_decor` (one lstat pass
  for every decoration) and `compute_decor_args` (the same for path
  arguments), `emit_decorated`, the untrusted-text writers
  (`_write_name_bytes` / `_write_err_bytes` over darshana's
  `tty_sanitize_buf`), `emit_error` / `emit_dir_error` /
  `emit_stat_error` + `stat_failed` (v1.7.0)
- `src/icons.cyr` — the icon lookup chain (directory first, v1.7.0),
  file-type overrides, fallback glyph
- `src/icons_table.cyr` / `src/mime_table.cyr` — **generated** from
  `icons/default.cyml` / `mime/default.cyml` by `tests/gen-tables.sh`
  (v1.7.0); never edited by hand
- `src/tree.cyr` — `-T`: depth-stack recursion, read-error reporting
- `src/ignore.cyr` — git's `wildmatch` (port) and gitignore pattern
  parsing / list matching; pure (v1.5.0)
- `src/gitcfg.cyr` — minimal git-config reader for the three keys
  `--git` needs (v1.5.0)
- `src/git.cyr` — repo discovery (physical path on every target,
  `gitdir:` files, `commondir`), a link's own repository
  (`git_open_link`), ownership (`safe.directory`), config, index v2/v3/v4
  (SHA-1 / SHA-256) parser with gitlink capture, ignore precedence and
  excluded-directory inheritance (memoized per directory), submodule
  `HEAD` status, status classifier, per-repo parse cache, prefix set
- `src/mime.cyr` — inode / filename / extension / exec / magic chain
  (ADR 0003) over the generated tables

## Features

| Feature | Since |
|---------|-------|
| Listing, `-l` / `-h`, multi-column / `-1`, color, icons, `-T` / `--level`, `--git`, `--mime` | M1–M8 (v0.2–v0.9) |
| v1.0 freeze | v1.0.0 |
| `--help` / `--version` / `-F` / `-d`; multi-path | v1.1.0 / v1.1.1 |
| AGNOS target | v1.3.0 |
| Checked writes (write error → exit 1) | v1.3.3 |
| Terminal sanitization of every untrusted name / path | v1.3.2, complete v1.4.0 |
| `--` end of options; `-F` on path arguments; read errors reported | v1.4.1 |
| `--git` with git's own rules: full ignore precedence, submodules, worktrees, `safe.directory` ([ADR 0005](../adr/0005-git-status-semantics.md)) | v1.5.0 |
| Columns in terminal cells; path arguments as one decorated listing; `-T -l --mime`; `--local-time`; pre-1970 dates | v1.6.0 |
| Symlink targets on a terminal; `NO_COLOR`; unstat-able entries reported (exit 1); folder glyph for every directory; icon / mime tables generated from CYML | v1.7.0 |
| aarch64 Linux declared (release asset); agnos lists symlinks as themselves (lstat#102) | v1.8.0 |
| AGNOS decoration (color, icons, grid, link targets) where `tty_isatty` is per fd | v1.8.1 |
| AGNOS: `--git` on a relative path and through links; the grid at an emulator window's own width | v1.9.0 |

Supported targets: **Linux x86_64, Linux aarch64** (declared v1.8.0),
**AGNOS**. aarch64 output is byte-identical to x86_64's: CI checks a
27-mode matrix under qemu on every push (since v1.4.2), the release
job checks the shipped binaries the same way, and the release steps
below run it on real hardware. The agnos build is held to the same
matrix under mirshi (v1.9.0).

## Tests

- `tests/darshini.tcyr` — **640** assertions (598 at v1.8.3; 582 at v1.8.2:
  `tz.cyr`'s own helpers and everything its read refuses; 543 at v1.8.1, 542 at
  v1.8.0, 540 at v1.7.0, 527 at v1.6.0, 463 at v1.5.0, 301 at v1.4.0). v1.9.0:
  `..` removed as text, absolute paths, and links followed component by
  component, held against `/proc/self/fd`. v1.8.1:
  the decoration contract holds on agnos too. v1.8.0: the `d_lstat`
  probe decides. v1.7.0: the directory-only folder rule,
  the generated tables. v1.6.0: terminal cells (CJK, combining, emoji,
  malformed), the cells grid, path-argument decoration, civil dates and
  their round trip, POSIX TZ rules, TZif zones. Earlier: v1.5.0: git's 137-row wildmatch table (t3070),
  gitignore pattern semantics, precedence and inheritance, `.git`
  marks, git-config parsing, ownership / `safe.directory` matching.
  Pure helpers per module, the sanitizer rule, column math, the chrono
  layout pin, and since v1.4.1: the sort tiebreak and merge path,
  `classify_indicator`, the mtime bound, P / E sizes, `--level` bounds,
  `_long_flag_code`, `d_basename`, hand-built index images (v2, v3
  extended flags, v4 prefix compression, long names, SHA-256, misframing),
  `_git_oid_len`, every `--git` status outcome including the u32 compare
  and `git_status_for_root`, the hardened magic probe. Cross-targets,
  both run by CI since v1.4.2: aarch64 under `qemu-aarch64` 640 / 640;
  agnos under mirshi 564 / 564, and 584 / 584 in a run without `--root`,
  where mirshi lets the suite make links (no ownership or TZif tests on
  agnos; its errno assertions expect agnos's flat `-1`).
- `tests/darshini.fcyr` — 8 fuzz targets with named invariants
  (v1.5.0 added wildmatch vs an independent reference matcher, v1.6.0
  the civil-date round trip):
  `.git/index` (v2/v3/v4, SHA-1/SHA-256 framing), `.gitignore` (CRLF
  differential), magic bytes, `_path_join_into` (canary), the name
  sanitizer, the mtime formatter (v1.4.1, mutation-validated). Runs in
  CI since v1.4.1.
- `tests/darshini.bcyr` — micro-benchmarks (`cyrius bench`).
- `tests/tz-parity.sh` (v1.6.0: `--local-time` vs GNU `date(1)` across
  ~30 zones and TZ forms, random instants and every DST transition;
  fails without GNU date — v1.6.1 — and on Ubuntu 26.04 uses `gnudate`
  from gnu-coreutils),
  `tests/tz-standalone.sh` (v1.8.2: builds `src/tz.cyr` in a scratch
  project from the stdlib alone, x86_64 / aarch64 / agnos, with and
  without DCE, and compares it with GNU `date`; the agnos run needs
  `MIRSHI=<path>`, which CI's agnos step exports),
  `tests/git-parity.sh` (v1.5.0: `--git` vs real git — ignore sets,
  `.git`, submodules, worktrees, links and worktree tops shown as
  themselves (v1.9.0; the agnos build too when
  `MIRSHI` is set), ownership with sudo or as root; run it
  locally with the ownership part via
  `unshare --map-root-user --map-auto sh tests/git-parity.sh`),
  `tests/parity.sh` (two builds, 27 modes, pipe + PTY; `--agnos` for the
  agnos build under mirshi),
  `tests/gen-tables.sh` (v1.7.0: writes `src/icons_table.cyr` /
  `src/mime_table.cyr` from the CYML; CI regenerates and diffs),
  `tests/examples.sh` (regenerates the golden `docs/examples/README.md`)
  — CI helpers, runnable locally from the repo root.
- `tests/agnos-live.sh` + `tests/agnos_live.cyr` (v1.8.0) — the agnos
  build on a **real agnos kernel** in QEMU (KVM when `/dev/kvm` is
  writable): the driver runs as init, spawns `/bin/darshini` with a real
  argv and its output redirected to files (which must stay plain), and
  asserts 54 checks, 24 of them new at v1.9.0: `--git` from a working
  directory and through links, paths that end in `/.` or `/..`, and emulator
  windows of four widths and one with no size. Three console listings are
  checked from the serial log — decorated, with link targets, a grid
  (v1.8.1). `LIVE_REF_BIN`, a pre-1.8.1 agnos build, adds a console listing
  that must stay plain.
  Needs `../agnos/build/agnos` (>= 1.57.18), `../gnoboot/build/BOOTX64.EFI`,
  OVMF, qemu, git, parted / mtools / mkfs.ext2. Not CI: a release
  step (below).
- CI (`.github/workflows/ci.yml`, every job on `ubuntu-26.04`, actions
  pinned by commit SHA since v1.6.1) — build, golden examples, strict
  lint, tests, fuzz, agnos (mirshi) + aarch64 (qemu) suite / fuzz runs
  and aarch64 output parity, git parity, tz parity, tz standalone, 29
  smoke gates, DCE parity, security scan, generated tables, docs /
  version consistency.
  `release.yml` also checks the shipped aarch64 binary against the
  shipped x86_64 one (v1.8.0).

### Release steps (not CI)

Each needs hardware or builds a runner lacks; run them before tagging.

- **aarch64 on a Raspberry Pi** (`ssh pi`, a Pi 4 on Linux 7.0). Do it
  in **one ssh session**: the Pi's systemd-logind removes a user's
  `/dev/shm` files when their last session ends (`RemoveIPC`), so files
  copied in one `scp` are gone by the next `ssh`. Stream a bundle in on
  stdin and results out on stdout. Run the aarch64 suite from a
  checkout with `build/darshini` present (two tests read the checkout
  and the build), the fuzz harness, and a capture of the A/B matrix
  over a fixture tarball extracted identically on both machines,
  compared byte for byte with the x86_64 capture. (The fixture's socket
  is recreated after extraction, with its mode set explicitly: `bind()`
  applies the umask, and the Pi's ssh session runs with 002.)
  v1.8.0: 542 / 542, fuzz ok, 276 / 276 captures identical. v1.8.2:
  582 / 582, fuzz ok, and 1.8.1 against 1.8.2 on the Pi itself, 0 /
  1,647 captures differ.
- **agnos on a real kernel**: `sh tests/agnos-live.sh`, with
  `LIVE_REF_BIN=<a pre-1.8.1 agnos build>` for the undecorated contrast
  (a 1.8.1 or later build decorates, and fails that check). v1.8.2:
  30 / 30 and the console segments on agnos 1.57.17. v1.9.0: 54 / 54 and
  the console segments on agnos 1.58.2.

## Dependencies

- stdlib — string, fmt, alloc, io, vec, str, syscalls, args, fs,
  chrono, hashmap, assert, bench (`cyrius.cyml [deps].stdlib`).
- `[deps.darshana]` (git, tag **1.8.1**; needs cyrius ≥ 6.7.2 on
  Linux, ≥ 6.7.22 for an AGNOS build) — used:
  `tty_sgr_buf` / `tty_sgr_reset_buf` + `TTY_FG_*`, `tty_winsize`,
  `tty_isatty`, `tty_isatty_is_per_fd` (v1.8.1), `tty_sanitize_buf` / `tty_has_ctl` +
  `TTY_SANITIZE_UTF8`. API frozen since 1.0.0 (additive only).
- CI test harness: [mirshi](https://github.com/MacCracken/mirshi)
  `1.14.0` (`MIRSHI_VERSION` in `ci.yml`), under which the agnos build
  prints what the x86_64 one does, and `1.11.3` (`MIRSHI_OLD_VERSION`,
  kept on purpose), which has no `lstat#102`, `console_mode#110`,
  `fd_kind#111` or `getcwd#113` and so runs the older-kernel paths. It
  prints one `ENOSYS agnos#…` line on stderr per missing call.

## Consumers

The binary is end-user-facing: its consumers are user shell sessions
and the maintainer's `ls` alias.

- **No program pins darshini today.** commandress pinned one file,
  `src/tz.cyr`, from 1.5.1 to 1.7.1, and takes its zone from the stdlib's
  `chrono_tz` (cyrius 6.7.23) since 1.7.2. The file can still be pinned
  that way, and its contract is `tz_init()` and `tz_offset(t)`. `cyrius
  deps` also walks darshini's own manifest, so such a dep brings
  `[deps.darshana]` along: vendored and prepended to the consumer's
  compile, though `tz.cyr` calls none of it and DCE drops it.
  `modules = []` in the consumer's manifest did not stop it (cyrius
  6.7.18).

## Next

See [`roadmap.md`](roadmap.md): nothing scheduled past 1.9.0 in 1.x.
Waiting on upstream: macOS / BSD (darshana arms). Then 2.0.

## Known gotchas

- **`var buf[N]` is N bytes, not N slots** (the language guide is wrong
  here). Size every stack buffer against what the consumer can write.
  [`../architecture/001-var-buf-is-bytes.md`](../architecture/001-var-buf-is-bytes.md).
- **stdout is buffered** (v1.4.1). Everything bound for fd 1 must go
  through `d_write`; a bare `sys_write(1, …)` would land out of order.
  stderr writes flush stdout first, `main()` flushes before the exit
  check, and a harness that writes through `d_write` (the fuzz target)
  must call `d_flush()` before exiting.
- **Untrusted text has exactly two writers**: `_write_name_bytes`
  (stdout) and `_write_err_bytes` (stderr) in `color.cyr`. Anything
  darshini prints that it did not author goes through one of them —
  since v1.7.0 that includes a symlink's target (via `emit_decorated`).
  Metadata is untrusted too — `format_mtime` bounds the year for that
  reason.
- **mtime is UTC by default** (the v1.0 locale-free contract);
  `--local-time` opts into the user's zone. For POSIX TZ strings it
  follows glibc deliberately — including glibc's rule that such a
  string applies no DST before 1970 (northern rules), and its
  posixrules history for a DST name with no rule — so it agrees with
  GNU `date` and `ls -l`; past posixrules' last transition darshini uses
  the string's own offsets where glibc (a defect) uses the file's.
  uutils' `date` (Ubuntu 26.04's default `/usr/bin/date`) disagrees on
  exactly those strings — DST before 1970, a no-rule name read as UTC —
  so `tests/tz-parity.sh` insists on GNU's (`gnudate` there).
- **`src/tz.cyr` compiles without the rest of darshini** (v1.8.2).
  Anything it calls must come from the stdlib or live in the file as
  `_tz_` / `_TZ_`, and `walk.cyr`'s wrappers and `S_IF*` are off limits.
  darshini's own build cannot catch a slip, since it compiles every
  file together; `tests/tz-standalone.sh` does. Reading a zone must
  stay bounded and non-blocking: a prompt may do it on every redraw.
- **Grid widths are cells, from a generated table**: regenerate
  `src/width_table.cyr` with `tests/gen-width-table.py` (deliberately,
  not in CI — a runner's Python may carry another Unicode version).
- **AGNOS terminal detection depends on the kernel**: `tty_isatty` is
  per fd on agnos ≥ 1.57.13 (darshana 1.5.0, `fd_kind#111`) and "is the
  console up" on older kernels and under mirshi before 1.12.1.
  Decoration and link targets (v1.8.1) need darshana's
  `tty_isatty_is_per_fd()` to be 1 as well, so they are off on the
  fallback; sanitization keys on `tty_isatty` alone, so on the fallback a
  redirected listing is sanitized. Opposite defaults, each failing safe. The agnos grid width
  is the console's, or an emulator window's own once the emulator has set
  its size (v1.9.0, agnos ≥ 1.57.17). agnos also has a stub `fstat`;
  `lstat` is probed (below)
  ([`../architecture/002-agnos-fs-abi-split.md`](../architecture/002-agnos-fs-abi-split.md)).
- **agnos resolves `..` as text, before links** (v1.9.0): `link/..` is
  the directory holding `link` there, and the parent of what it points to
  on Linux. That holds for a relative path; an absolute one is not
  cleaned. `_git_make_absolute` follows the target's rule, or `--git`
  would judge one directory and list another. A path argument's own name
  is the cleaned path's last component there, never the last one typed:
  `link/.` is `link`. The working directory needs
  agnos ≥ 1.57.18; before it a relative path has a `--git` column only
  when it names the top of a worktree.
- **CI runs on uutils coreutils** (ubuntu-26.04: `date`, `od`, `touch`,
  `stat`… are the Rust ports). In a `run:` block never
  end a pipe from a coreutils producer with `grep -q` / `head`: uutils
  writes as it goes and dies of SIGPIPE, which under pipefail fails a
  positive check and can silently pass a negative one — use
  `grep … > /dev/null`. GitHub's default for a block without `shell:` is
  `bash -e`, with no pipefail; the blocks here hold either way. An
  oracle that must be GNU says so by name (`tests/tz-parity.sh` →
  `gnudate`). Replay CI in an `ubuntu:26.04` container to see it.
- **Stat errors are reported once, by whoever lstats** (v1.7.0). The
  decor pass reports when its caller passes `report` (the stat carries
  data: `-l`, `-F`, `--mime`, `--git` with a repo); `render_long`
  reports only on its own lstat path (no decor pass); the tree always.
  A new lstat site must pick one of those, or an entry is reported
  twice or not at all. `emit_stat_error` is a no-op on agnos unless
  `d_lstat` is lstat#102 (`d_has_lstat() == 1`).
- **agnos lstat is probed, not assumed** (v1.8.0, walk.cyr). Under
  mirshi before 1.13.0 the probe prints `mirshi: ENOSYS agnos#102 -> -1` on stderr —
  once per process, more when the first entries probed are broken links
  (both calls fail, nothing is decided). Classify it out of an agnos
  A/B like the other `ENOSYS` lines. On FAT / exFAT agnos can stat
  nothing (#33 and #102 serve ext2 and ZFS), so a listing there that
  needs the stat reports every entry.
- **Generated tables**: edit `icons/default.cyml` / `mime/default.cyml`,
  then `sh tests/gen-tables.sh icons > src/icons_table.cyr` (or `mime`).
  The generator uses byte lengths (`LC_ALL=C`), so gawk and mawk write
  identical files — checked in an `ubuntu:26.04` container.
- **`format_mtime` reads chrono's `DateTime` by named offset**
  (`DT_YEAR`…), pinned by assertions against the `dt_*` accessors.
  Migrating to the accessors was measured and rejected (each re-runs
  `epoch_to_date` with a fresh allocation).
- **Never swap the agnos directory read onto `sys_readdir` (#81)**: its
  64-byte records cap names at 63 bytes. The stdlib's `dir_list_checked`
  uses getdents (#29), which is what darshini wants.
- **Include order is convention, not a compiler requirement.** cycc
  resolves a call to a function defined later — in the same file or a
  later include (probed on 6.7.9 at v1.4.1, on 6.7.18 and 6.7.24); older
  comments in the tree claimed otherwise. `main.cyr` keeps dependency
  order for readability.
  The compiler does reject an arity mismatch, so a signature change
  fails the build at every stale call site.
- **The stdlib has a `path_basename`** that keeps trailing slashes;
  darshini's is `d_basename`.
- **`--git` reads the environment** (v1.5.0): `HOME`,
  `XDG_CONFIG_HOME`, `GIT_CONFIG_NOSYSTEM`, `SUDO_UID` — as git does for
  the same settings. It does not honor `GIT_DIR` / `GIT_WORK_TREE`, and
  matching is case-sensitive (`core.ignoreCase` is not read). A test
  that must not see the user's own git config sets `HOME` /
  `XDG_CONFIG_HOME` to a temp dir and `GIT_CONFIG_NOSYSTEM=1`, as
  `tests/git-parity.sh` does.
- **Directory marks don't aggregate**: a directory whose untracked
  contents are all ignored, but which matches no pattern itself, shows
  `?` (git shows nothing for it). ADR 0005 §6.
