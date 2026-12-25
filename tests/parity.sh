#!/bin/sh
# parity.sh — two darshini builds must produce identical bytes and exit
# codes across a mode matrix, on a pipe and under a PTY.
#
# Used by CI for the DCE release build vs the normal build, for the
# aarch64 build (under qemu-aarch64) vs x86_64, and for the agnos build
# (under mirshi) vs x86_64. Run from the repository root, so the listing
# is the checkout itself. The matrix also lists a directory of symlinks
# that this script makes in build/parity-links and removes again.
#
# Usage: tests/parity.sh [--agnos] "<reference command>" "<candidate command>"
#   e.g. tests/parity.sh ./build/darshini "qemu-aarch64 ./build/darshini-aarch64"
#
# --agnos: the candidate is the agnos build. An agnos syscall fails with a
# flat -1, so a missing path is "cannot stat" there: the reference's message
# is read as that one before the comparison. It needs mirshi 1.14.0 or
# later; an older one lacks calls the build asks for, and says so on stderr.
set -u

agnos=0
if [ "${1:-}" = "--agnos" ]; then agnos=1; shift; fi
ref="$1"
cand="$2"
fail=0
n=0

L=build/parity-links
rm -rf "$L"
mkdir -p "$L/d" || { echo "parity: cannot create $L"; exit 1; }
# The captures get a directory of their own: with fixed names in /tmp, two
# runs at once compared each other's output.
T=$(mktemp -d) || exit 1
trap 'rm -rf "$L" "$T"' EXIT
echo hello > "$L/f"
printf '#!x\n' > "$L/x"
chmod 755 "$L/x"
: > "$L/d/inner"
ln -s f "$L/to_f"
ln -s d "$L/to_d"
ln -s x "$L/to_x"
ln -s nowhere "$L/broken"
ln -s loop_b "$L/loop_a"
ln -s loop_a "$L/loop_b"

# $1 = what ran: compare one pair of captures, the reference's first.
same() {
    if [ $agnos -eq 1 ]; then
        sed 's/: no such file or directory/: cannot stat/' "$2" > "$2.n"
        mv "$2.n" "$2"
    fi
    cmp -s "$2" "$3" && return 0
    echo "parity: $1"
    diff "$2" "$3" | cat -v | head -5
    fail=1
    return 1
}

for mode in "" "-1" "-l" "-lh" "-lF" "-F" "-T" "-T -l" "-T --git" "-l --git" "--git" \
            "-l --mime" "-d src" "-dF src" "src docs" "-l README.md" "-F -- src" \
            "--help" "--version" "--bogus" "/nonexistent" \
            "$L" "-lF $L" "-l --mime $L" "-T -l $L" "-ld $L/to_d $L/broken" "$L/to_d"; do
    $ref $mode > "$T/ref" 2>&1; rr=$?
    $cand $mode > "$T/cand" 2>&1; rc=$?
    n=$((n + 1))
    if [ "$rr" != "$rc" ]; then
        echo "parity: '$mode' exit $rr vs $rc"; fail=1
        continue
    fi
    same "'$mode' differs on a pipe" "$T/ref" "$T/cand" || continue
    # A PTY with no size of its own, then one 60 cells wide: the grid.
    for size in "" "stty cols 60 rows 24; "; do
        script -qec "$size$ref $mode" /dev/null > "$T/ref_tty" 2>&1
        script -qec "$size$cand $mode" /dev/null > "$T/cand_tty" 2>&1
        same "'$mode' differs under a PTY${size:+ 60 cells wide}" "$T/ref_tty" "$T/cand_tty" || break
    done
done
[ $fail -eq 0 ] && echo "parity: $n modes identical (pipe + PTY): $cand == $ref"
exit $fail
