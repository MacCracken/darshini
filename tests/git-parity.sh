#!/bin/sh
# git-parity.sh — darshini's --git column against real git (ADR 0005).
#
# Builds repositories that exercise every ignore rule darshini
# reimplements, then requires:
#   1. the set of paths darshini marks '!' to equal `git check-ignore`'s,
#      in every directory (nested .gitignore files, negation, anchoring,
#      classes, `**`, escapes, trailing spaces, CRLF, an excluded
#      directory's contents, info/exclude, core.excludesFile);
#   2. `.git` and everything in it to carry no status;
#   3. a submodule to read '.' when its HEAD is the recorded commit and
#      'M' after it moves, and its own files to be listed through its
#      `gitdir:` file;
#   4. a linked worktree to work, with the common dir's info/exclude;
#   5. a directory listed through a symlink to get the status of the
#      repository it is really in, and a symlink shown as itself (`-d`, the
#      `-T` root line) the status git has for the link, and none when the
#      link is in no repository; a file reached through a link the status of
#      the repository it is in; and a worktree's top, shown as itself, its
#      own — with the x86_64 build, and with the agnos build when MIRSHI
#      names a mirshi (1.14.0 or later, for the working directory);
#   6. (as root, or with passwordless sudo as on CI) a repository owned
#      by another user to get no column until safe.directory lists it.
# HOME / XDG_CONFIG_HOME point into a temp dir and GIT_CONFIG_NOSYSTEM is
# set, for git and darshini alike, so the user's own config can't leak in.
#
# Usage (from the repository root, after `cyrius build`, and `cyrius build
# --agnos` to build/darshini-agnos when MIRSHI is set):
#   [MIRSHI=<path>] tests/git-parity.sh
set -eu
export LC_ALL=C
B="$PWD/build/darshini"
[ -x "$B" ] || { echo "git-parity: build/darshini not built" >&2; exit 1; }
AGNOS="$PWD/build/darshini-agnos"
if [ -n "${MIRSHI:-}" ]; then
    [ -x "$MIRSHI" ] && [ -f "$AGNOS" ] || { echo "git-parity: MIRSHI is set, but it or build/darshini-agnos is missing" >&2; exit 1; }
fi
T="$(mktemp -d)"
T="$(cd "$T" && pwd -P)"
cleanup() {
    chmod -R u+rwX "$T" 2>/dev/null || true
    if [ -e "$T/owned" ]; then sudo -n rm -rf "$T/owned" 2>/dev/null || true; fi
    rm -rf "$T"
}
trap cleanup EXIT
export HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" GIT_CONFIG_NOSYSTEM=1
mkdir -p "$XDG_CONFIG_HOME/git"
G="git -c user.email=ci@ci -c user.name=ci -c init.defaultBranch=main -c protocol.file.allow=always"
fail=0
ok() { echo "git-parity: ok   $1"; }
bad() { echo "git-parity: FAIL $1"; fail=1; }

# darshini's '!' set for every directory of repo $1 (excluding .git).
darshini_ignored() {
    (
        cd "$1"
        find . -path ./.git -prune -o -type d -print | sed 's|^\./||; s|^\.$||' | while IFS= read -r d; do
            "$B" --git -1 --no-color --no-icons "${d:-.}" | while IFS= read -r line; do
                case "$line" in
                    "! "*) n="${line#??}"; if [ -n "$d" ]; then echo "$d/$n"; else echo "$n"; fi ;;
                esac
            done
        done | sort
    )
}

git_ignored() {
    (
        cd "$1"
        find . -path ./.git -prune -o -print | sed 's|^\./||' | grep -v '^\.$' | sort \
            | git check-ignore --stdin | sort || true
    )
}

compare_ignores() {   # $1 = label, $2 = repo
    darshini_ignored "$2" > "$T/got"
    git_ignored "$2" > "$T/want"
    n=$(wc -l < "$T/want")
    if diff -u "$T/want" "$T/got" > "$T/diff"; then
        ok "$1: '!' set == git check-ignore ($n ignored paths)"
    else
        bad "$1: '!' set differs from git check-ignore (- git only, + darshini only):"
        sed -n '3,$p' "$T/diff" | grep -E '^[-+]' | head -20
    fi
}

# ------------------------------------------------------------ 1. rules
R="$T/repo"
mkdir -p "$R"
$G init -q "$R"
cd "$R"
printf 'tracked\n' > README
mkdir -p src build sub/gen sub/x sub/nested/deep gen doc/a/b logs/important crlf/only
printf 'int x;\n' > src/main.c
printf 'k\n' > build/keep.txt
$G add README src/main.c
$G add -f build/keep.txt
$G commit -qm init
cat > .gitignore <<'EOF'
# comment
*.log
!keep.log
/TODO
build/
*.py[cod]
**/gen/
doc/**/x.md
\#hash
sp\
trail
 lead
logs/**
!logs/important/
foo?.txt
[Mm]akefile.bak
a*b
EOF
printf '!a.log\nlocal.txt\n/anchored.txt\nnested/deep/*.tmp\n' > sub/.gitignore
printf '!out.o\n' > build/.gitignore
printf '*.swp\r\nonly/\r\n' > crlf/.gitignore
mkdir -p .git/info
printf '*.tmp\n!root.tmp\n' > .git/info/exclude
printf '*.orig\n.DS_Store\n' > "$XDG_CONFIG_HOME/git/ignore"
for f in a.log keep.log TODO src/TODO build/out.o build/keep.log x.pyc x.py sub/gen/g.c gen/z doc/x.md \
         doc/a/b/x.md '#hash' 'sp ' trail ' lead' lead logs/a.txt logs/important/b.txt foo1.txt foo12.txt \
         Makefile.bak makefile.bak aXXb sub/a.log sub/local.txt local.txt sub/anchored.txt sub/x/anchored.txt \
         sub/nested/deep/f.tmp crlf/a.swp crlf/only/x root.tmp y.tmp z.orig .DS_Store; do
    : > "$f"
done
printf 'changed\n' >> README
cd - > /dev/null
compare_ignores "ignore rules" "$R"

# ------------------------------------------------------------ 2. .git
if "$B" --git -1 --no-color --no-icons "$R" | grep -qx '  \.git' \
   && ! "$B" --git -1 --no-color --no-icons "$R/.git" | grep -qv '^  '; then
    ok ".git and its contents carry no status"
else
    bad ".git or its contents carry a status"
fi
if "$B" --git -1 --no-color --no-icons "$R" | grep -qx 'M README'; then ok "modified tracked file is M"
else bad "modified tracked file is not M"; fi

# ------------------------------------------------------- 3. submodule
S="$T/subsrc"
$G init -q "$S"
printf 's\n' > "$S/s.txt"
$G -C "$S" add s.txt
$G -C "$S" commit -qm s
$G -C "$R" submodule add -q "$S" mod
$G -C "$R" commit -qm sub
if "$B" --git -1 --no-color --no-icons "$R" | grep -qx '\. mod'; then ok "submodule at its recorded commit is ."
else bad "submodule at its recorded commit is not ."; fi
if "$B" --git -1 --no-color --no-icons "$R/mod" | grep -qx '\. s\.txt'; then
    ok "a submodule's own files are listed through its gitdir: file"
else bad "submodule files not resolved through gitdir:"; fi
printf 'n\n' > "$R/mod/new.txt"
$G -C "$R/mod" add new.txt
$G -C "$R/mod" commit -qm move
if "$B" --git -1 --no-color --no-icons "$R" | grep -qx 'M mod'; then ok "submodule whose HEAD moved is M"
else bad "submodule whose HEAD moved is not M"; fi

# -------------------------------------------------- 4. linked worktree
$G -C "$R" worktree add -q "$T/wt" 2> /dev/null
: > "$T/wt/w.tmp"
out="$("$B" --git -1 --no-color --no-icons "$T/wt")"
if printf '%s\n' "$out" | grep -qx '\. src' && printf '%s\n' "$out" | grep -qx '! w\.tmp'; then
    ok "linked worktree: tracked files, and the common dir's info/exclude"
else
    bad "linked worktree:"; printf '%s\n' "$out" | head -10
fi
compare_ignores "worktree" "$T/wt"

# ----------------------------------------------------------- 5. links
# Two repositories and a directory in neither. The first has links to a
# directory of its own, to one in the second, to the second's top, to the
# directory outside, to a file, to nothing. The directory outside has a link
# into the first. Expected statuses are git's: '.' for a path `git ls-files`
# has, '!' for one `git check-ignore` has, '?' for the rest.
K="$T/links"
mkdir -p "$K/bin" "$K/plain"
: > "$K/plain/p"
ln -s ../A/sub "$K/plain/into"
$G init -q "$K/A"
$G init -q "$K/B"
mkdir "$K/A/sub" "$K/B/src"
printf 's\n' > "$K/A/sub/s.c"
printf 'b\n' > "$K/B/src/b.c"
$G -C "$K/B" add src
$G -C "$K/B" commit -qm b
ln -s sub "$K/A/to_sub"
ln -s ../B/src "$K/A/other"
ln -s ../B "$K/A/top"
ln -s ../plain "$K/A/outside"
ln -s /B/src "$K/A/rooted"
ln -s sub/s.c "$K/A/to_file"
ln -s nowhere "$K/A/broken"
$G -C "$K/A" add sub to_sub other top outside rooted to_file broken
$G -C "$K/A" commit -qm a
ln -s sub "$K/A/new_link"
ln -s sub "$K/A/ign_link"
echo /ign_link >> "$K/A/.git/info/exclude"
: > "$K/B/src/new.c"
LINKS="to_sub other top outside to_file broken new_link ign_link sub"
for l in $LINKS; do
    if [ -n "$($G -C "$K/A" ls-files -- "$l")" ]; then echo ". $l"
    elif $G -C "$K/A" check-ignore -q "$l"; then echo "! $l"
    else echo "? $l"; fi
done > "$T/want_links"

# $1 = label, $2 = what the paths start with, the rest = the command.
check_links() {
    lab="$1"; at="$2"; shift 2
    if [ "$("$@" --git -1 --no-color --no-icons "$at/A/other")" = ". b.c
? new.c" ]; then ok "$lab: a listing through a link has its own repository's status"
    else bad "$lab: --git A/other:"; "$@" --git -1 --no-color --no-icons "$at/A/other"; fi
    if [ "$("$@" --git -1 --no-color --no-icons "$at/A/to_sub/../../B/src/../src")" = ". b.c
? new.c" ]; then ok "$lab: .. after a link"
    else bad "$lab: .. after a link:"; "$@" --git -1 --no-color --no-icons "$at/A/to_sub/../../B/src/../src"; fi
    if [ "$("$@" --git --no-color --no-icons "$at/A/other/b.c")" = ". $at/A/other/b.c" ]; then
        ok "$lab: a file through a link has its own repository's status"
    else bad "$lab: --git A/other/b.c:"; "$@" --git --no-color --no-icons "$at/A/other/b.c"; fi
    if [ "$("$@" -d --git --no-color --no-icons "$at/A")" = ". $at/A" ] \
       && [ "$("$@" -T --git --no-color --no-icons "$at/A" | sed -n 1p)" = ". $at/A" ]; then
        ok "$lab: a worktree's top shown as itself has its own status"
    else bad "$lab: -d --git, or -T --git, on a worktree's top:"; "$@" -d --git --no-color --no-icons "$at/A"; fi
    if [ "$("$@" -T --git --no-color --no-icons "$at/A/outside" | sed -n 1p)" = "$at/A/outside" ]; then
        ok "$lab: a tree outside every repository has no column, its root line included"
    else bad "$lab: -T --git A/outside:"; "$@" -T --git --no-color --no-icons "$at/A/outside"; fi
    # Under -T the column is the listed directory's, so the root line is blank.
    if [ "$("$@" -d --git --no-color --no-icons "$at/plain/into")" = "$at/plain/into" ] \
       && [ "$("$@" -T --git --no-color --no-icons "$at/plain/into" | sed -n 1p)" = "  $at/plain/into" ]; then
        ok "$lab: a link in no repository has no status from where it points"
    else bad "$lab: -d --git, or -T --git, plain/into:"; "$@" -d --git --no-color --no-icons "$at/plain/into"; fi
    for l in $LINKS; do
        "$@" -d --git --no-color --no-icons "$at/A/$l" | sed "s|$at/A/||"
    done > "$T/got_links"
    if diff "$T/want_links" "$T/got_links" > "$T/diff"; then ok "$lab: a link shown as itself has the link's status"
    else bad "$lab: -d --git on links (< git, > darshini):"; cat "$T/diff"; fi
    for l in $LINKS; do
        [ "$l" = to_file ] || [ "$l" = broken ] || [ "$l" = outside ] \
            || "$@" -T --git --no-color --no-icons "$at/A/$l" | sed -n "1s|$at/A/||p"
    done > "$T/got_links"
    grep -v -e to_file -e broken -e outside "$T/want_links" > "$T/want_tree"
    if diff "$T/want_tree" "$T/got_links" > "$T/diff"; then ok "$lab: and so does the tree's root line"
    else bad "$lab: -T --git root line (< git, > darshini):"; cat "$T/diff"; fi
}
check_links "links" "$K" "$B"
cd "$K/A"
if [ "$("$B" -d --git --no-color --no-icons .)" = ". ." ] \
   && [ "$("$B" -T --git --no-color --no-icons . | sed -n 1p)" = ". ." ]; then ok "links: a worktree's top as ."
else bad "links: -d --git ., or -T --git ., in a worktree's top:"; "$B" -d --git --no-color --no-icons .; fi
cd - > /dev/null
if [ -n "${MIRSHI:-}" ]; then
    # Under --root the agnos build sees $K as "/", so /B/src is a real path.
    cp "$AGNOS" "$K/bin/darshini"
    cd "$K"
    check_links "links, agnos" "" "$MIRSHI" --root "$K" bin/darshini
    check_links "links, agnos, from the working directory" "." "$MIRSHI" --root "$K" bin/darshini
    # agnos cleans a relative path as text, so A/other/.. is A, not B.
    if [ "$("$MIRSHI" --root "$K" bin/darshini --git -1 --no-color --no-icons A/other/../sub)" = ". s.c" ]; then
        ok "links, agnos: .. in a relative path removes the link's name"
    else bad "links, agnos: --git A/other/../sub"; fi
    if [ "$("$MIRSHI" --root "$K" bin/darshini --git -1 --no-color --no-icons /A/rooted)" = ". b.c
? new.c" ]; then ok "links, agnos: an absolute target starts at the root"
    else bad "links, agnos: --git /A/rooted"; fi
    # So `link/.` and `link/<name>/..` name the link, whether <name> is there
    # or not.
    mkdir "$K/A/sub/in" "$K/B/in" "$K/B/src/in" "$K/plain/in"
    for tail in /. /./ /in/.. /gone/..; do
        for l in $LINKS; do
            "$MIRSHI" --root "$K" bin/darshini -d --git --no-color --no-icons "A/$l$tail" | sed "s|A/\(.*\)$tail\$|\1|"
        done > "$T/got_links"
        if diff "$T/want_links" "$T/got_links" > "$T/diff"; then ok "links, agnos: a link named with a final $tail"
        else bad "links, agnos: -d --git on links with a final $tail (< git, > darshini):"; cat "$T/diff"; fi
        for l in $LINKS; do
            [ "$l" = to_file ] || [ "$l" = broken ] || [ "$l" = outside ] \
                || "$MIRSHI" --root "$K" bin/darshini -T --git --no-color --no-icons "A/$l$tail" \
                    | sed -n "1s|A/\(.*\)$tail\$|\1|p"
        done > "$T/got_links"
        if diff "$T/want_tree" "$T/got_links" > "$T/diff"; then ok "links, agnos: and as a tree's root, $tail"
        else bad "links, agnos: -T --git root line with a final $tail (< git, > darshini):"; cat "$T/diff"; fi
    done
    if [ "$("$MIRSHI" --root "$K" bin/darshini --git --no-color --no-icons A/other/b.c/.)" = ". A/other/b.c/." ]; then
        ok "links, agnos: a file named with a final /."
    else bad "links, agnos: --git A/other/b.c/."; fi
    cd - > /dev/null
else
    echo "git-parity: skip the agnos build's links (set MIRSHI to a mirshi binary)"
fi

# ------------------------------------------------------- 6. ownership
# Needs a repository owned by a different uid. CI runs unprivileged with
# passwordless sudo: chown it to root. Run as root (a container, or
# locally under `unshare --map-root-user --map-auto`), chown it to uid 1.
# The listing holds `.git` as well as `f`, so only `f`'s line is checked
# ("f" = no column, "? f" = column). Through v1.5.0's first CI run this
# compared the whole listing against "f" and failed on correct output.
OWN_CHOWN=""
if [ "$(id -u)" = 0 ]; then OWN_CHOWN="chown -R 1:1"
elif sudo -n true 2> /dev/null; then OWN_CHOWN="sudo -n chown -R 0:0"
fi
if [ -n "$OWN_CHOWN" ]; then
    O="$T/owned"
    $G init -q "$O"
    : > "$O/f"
    # The repository allowing itself must not count (git honors
    # safe.directory only from system / global config): written before
    # the chown, so the first check below proves it is ignored.
    printf '[safe]\n\tdirectory = *\n' >> "$O/.git/config"
    $OWN_CHOWN "$O"
    f_line() { "$B" --git -1 --no-color --no-icons "$O" | grep -E '^(f|[.M?!] f)$' || true; }
    if [ "$(f_line)" = "f" ]; then ok "another user's repository: no column (its own safe.directory ignored)"
    else bad "another user's repository: got '$(f_line)', want 'f'"; fi
    printf '[safe]\n\tdirectory = %s\n' "$O" > "$HOME/.gitconfig"
    if [ "$(f_line)" = "? f" ]; then ok "... until safe.directory lists it"
    else bad "safe.directory = path: got '$(f_line)', want '? f'"; fi
    printf '[safe]\n\tdirectory = %s/*\n' "$T" > "$HOME/.gitconfig"
    if [ "$(f_line)" = "? f" ]; then ok "... or a <path>/* above it"
    else bad "safe.directory = <path>/*: got '$(f_line)', want '? f'"; fi
    printf '[safe]\n\tdirectory = *\n\tdirectory =\n' > "$HOME/.gitconfig"
    if [ "$(f_line)" = "f" ]; then ok "an empty safe.directory resets the list"
    else bad "* then empty: got '$(f_line)', want 'f'"; fi
    rm -f "$HOME/.gitconfig"
else
    echo "git-parity: skip ownership (needs root or passwordless sudo)"
fi

exit $fail
