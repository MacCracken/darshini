# 002 — the agnos filesystem ABI differs from Linux in four ways, and `walk.cyr` hides all of them

**Applies to**: `src/walk.cyr`, `src/columns.cyr`, `src/git.cyr`, `src/color.cyr`, `src/tz.cyr`.
**Landed**: v1.3.0.

darshini builds for Linux x86_64 and for AGNOS from the same source. The
divergence is *not* a matter of different syscall numbers for the same calls —
the two ABIs disagree about the shape of the operations themselves. Everything
below is `#ifdef CYRIUS_TARGET_AGNOS`-gated so the Linux path stays
byte-identical.

**1. `stat` and `open` take an explicit path length on agnos.** Linux takes a
NUL-terminated cstr. The wrappers `d_stat` / `d_lstat` / `d_open_probe` /
`d_open_data` / `d_open_dir` in `walk.cyr` exist solely to hide this; call
them rather than the raw syscalls. (The open wrappers also carry the v1.4.1
non-blocking flags on Linux; agnos has no such flags, and its `fstat` is a
stub, so `d_fd_regular_size` answers "regular, size unknown" there. It does
have a no-follow open, `AO_NOFOLLOW` since 1.56.53, which `d_open_probe`
passes since v1.9.0.) `d_readlink` (v1.9.0) hides `readlink#70`'s second
length the same way. The one exception is `src/tz.cyr`: it can be pinned as a
source dep on its own, so since v1.8.2 it does not call `walk.cyr` and carries
the same split as `_tz_stat`, `_tz_open` and `_tz_fd_regular`.

**2. `lstat` is newer on agnos than the target** — syscall 6 is `close` there,
not `lstat`, and through v1.7.0 `d_lstat` was `stat#33`, which follows, so on
agnos a symlink reported its target. agnos grew `lstat#102` at 1.56.53 (the
stdlib's `sys_lstat(path, len, buf)`), and since v1.8.0 `d_lstat` uses it when
the kernel has it. Which call is decided once, on the first path that can
decide it: `#33` and `#102` succeed on exactly the same backends (ext2, ZFS,
the `/fonts` intercept — both return -1 on FAT / exFAT), so lstat failing
where stat succeeds means no `#102` (older kernels, mirshi before 1.13.0), and
those keep `#33`. A fixed probe path such as `/` would not do: it need not be on a
backend either call serves. The 1.7.0 stat-error rule (`emit_stat_error`)
follows the same answer — on with `#102`, off on the fallback, where a broken
link cannot be stat'd. CI runs both: a mirshi with `#102`, under which the
agnos build must print what the x86_64 build prints, and an older one without
it (since v1.9.0; through v1.8.3 only the fallback).
(Through v1.3.4 the Linux arm issued the literal 6 too, which is why the
`--aarch64` build rendered `?` for every stat-derived column — 6 is
`lsetxattr` there. Since v1.4.0 it calls the stdlib's arch-aware `sys_lstat`,
and the aarch64 build's output is byte-identical to x86_64's. aarch64 Linux is
a declared target since v1.8.0.)

**3. The directory-read ABI is a different call with a different record
layout.** Linux is `getdents64` (#217); agnos is `getdents` (#29) with a
packed `AgnosDirent`. From v1.3.0 to v1.4.0 darshini parsed the agnos form
itself (`_d_dir_list_agnos`), because the stdlib `dir_list` was Linux-only.
The stdlib has since grown the agnos arm, and `dir_list_checked` (cyrius
6.6.10) reports read errors instead of folding them into "empty" — so
v1.4.1 retired darshini's copy and calls the stdlib on every target.

⛔ **Do not "simplify" that onto agnos `sys_readdir` (#81)**, added to the
stdlib in cycc 6.4.44. It looks like a drop-in replacement and is not: its
records are a fixed 64 bytes with the name at +0 and the type at +63, which
**caps filenames at 63 bytes**. Adopting it would silently truncate or drop
longer names.

**4. The working directory is text, and newer than the target.** agnos has one
per process since 1.57.18 (`getcwd#113`; the stdlib's `sys_getcwd` answers -38
on an older kernel). The kernel joins a relative path to it and cleans the
result as text, before any link is followed: `link/..` is the directory that
holds `link`, where Linux gives the parent of what it points to. An absolute
path is not cleaned. `--git` has to find the same directory the listing came
from, so since v1.9.0 `_git_make_absolute` joins and cleans in the same way
(`_git_fold_dotdot`). The entry's own name comes from the cleaned path too:
`link/.` and `link/name/..` are the link, and `.` is one when the working
directory was reached through a link, because the kernel keeps that name. So
`_git_physical_name`, and the name that the icon and mime rules of a path
argument see, take the last component after the cleaning. Through v1.8.3
`_git_make_absolute` returned a relative path unchanged, the walk up to the
repository found no anchor, and the column silently did not appear unless the
path was absolute or named the top of the worktree itself; that is still what
an older kernel gets.

There is no `/proc` either, so the real directory behind a path comes from
`_git_follow_links`, which reads the links one component at a time. The Linux
build never calls it, but the tests hold it against `/proc/self/fd` there.
(agnos's stat also has no owner field, so the v1.5.0 `safe.directory` ownership
check is compiled out.)

**The console size is console-wide, not per-fd.** There is no
`ioctl`/`TIOCGWINSZ`; agnos reports the console grid through `winsize#60`,
which darshana's `tty_winsize` reads. It describes the framebuffer, not fd 1,
so it answers the same for a pipe or a file. Hence two deliberate, opposite
defaults (v1.4.0): `term_width` returned 0 on agnos, so decoration and
multi-column layout never reached a redirected listing; and name sanitization
keys on `tty_isatty`. Each fails safe in its own direction. Through darshana
1.4.0 `tty_isatty` also read the console, so sanitization was on whenever the
console was up, redirected or not. From darshana 1.5.0 (darshini 1.6.1) it
asks agnos 1.57.13's `fd_kind#111` about the fd itself (the console or a
terminal emulator's #97 channel), so a redirected listing is written raw, as
on Linux; on older kernels, and under mirshi before 1.12.1, it keeps the
console answer.
Through v1.8.0 `term_width` returned 0 on every kernel and `-l` showed no link
targets on agnos (v1.7.0 gates them on the same `tty_isatty`). Since v1.8.1
both are on where darshana 1.6.0's `tty_isatty_is_per_fd()` is 1 (agnos >=
1.57.13) and `tty_isatty(1)` is 1: color, icons, the grid and link targets on
the console or a terminal emulator's channel, as on Linux, and still nothing in
a redirected listing. Where the probe is 0 (an older kernel) it is all still
off. The grid takes `tty_winsize`'s width: the console's on the console, and
since v1.9.0 (darshana 1.8.0, agnos >= 1.57.17) an emulator window's own, once
the emulator has set it. A window that was never sized still answers with the
console's grid, as every window did through v1.8.3, so its rows wrap when it is
narrower. Sanitization keeps keying on `tty_isatty` alone: on an older
kernel that sanitizes a redirected listing too, the safe direction.

**Consequence for error handling**: agnos reports a flat `-1` rather than a
specific errno, so the fine-grained `ENOENT` / `EACCES` branches simply fall
through to the generic message there. Code that switches on a specific errno
must degrade sensibly when it gets `-1` instead.

**Testing**: the agnos build runs under `mirshi --root <dir> <binary>`, and
`tests/parity.sh --agnos` holds its output against the x86_64 build's. mirshi
starts a program in the root directory and has no emulator window, so those
two need the real kernel (`tests/agnos-live.sh`). There is no substitute for
actually running it — the Linux build passing proves nothing about these paths.
