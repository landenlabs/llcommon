#!/usr/bin/env bash
#
# set-version.bash - bump a project's version, commit, tag, and push to trigger
# the CI release. Portable across macOS and Linux (uses perl + iconv, not the
# BSD/GNU-divergent `sed -i`).
#
# Drop this script into any C#, Python, C++, Swift, or Android repo and run it from
# inside the repo. It locates the repo root via git and auto-detects which
# version-bearing files are present, updating each if found and skipping the rest:
#
#     VERSION                     bare  X.Y.Z
#     README.md                   <!-- VERSION -->vX.Y.Z  and  <!-- DATE -->dd-MMM-yyyy
#     *.csproj                    <Version>X.Y.Z</Version>
#     version.py / __init__.py    __version__ = "X.Y.Z"
#     *version_info*.py           filevers/prodvers tuples + FileVersion/ProductVersion
#     *.cpp / *.h / ...           #define VERSION / _VERSION "vX.Y.Z"
#     *.rc                        FILEVERSION/PRODUCTVERSION + strings + (C) year
#     *.swift                     let appVersion = "X.Y.Z" / let appBuildDate = "dd-MMM-yyyy"
#     build.gradle[.kts]          versionName "M.mm.pp" / versionCode M*10000+mm*100+pp (Android)
#
# Then: git add -> commit -> annotated tag -> push branch -> push tag.
# See SET-VERSION.md for the full reference.
#
# Usage:
#   ./set-version.bash [-version] <X.Y.Z|vX.Y.Z> [-message] "<msg>" [-force]

set -euo pipefail

usage() {
    if [ -n "${1:-}" ]; then echo "Error: $1" >&2; fi
    cat >&2 <<'EOF'
Usage: set-version.bash [-version] <X.Y.Z|vX.Y.Z> [-message] "<msg>" [-force]
  -version|--version   required, e.g. 1.2.3 or v1.2.3 (flag optional: first bare arg)
  -message|--message   required, commit + annotated-tag message (flag optional: remaining bare args)
  -force|--force       overwrite the tag if it already exists
EOF
    exit 1
}

# Lower-case a flag (portable to macOS bash 3.2, which lacks ${1,,}).
lc() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
is_flag() {
    case "$(lc "$1")" in -version|--version|-message|--message|-force|--force) return 0 ;; esac
    return 1
}

# ── Parse arguments (named -x / --x, plus positional) ────────────────────────
VERSION=""
MESSAGE=""
FORCE=0
BARE=()
while [ $# -gt 0 ]; do
    case "$(lc "$1")" in
        -version|--version) [ $# -ge 2 ] || usage "Missing value for $1"; VERSION="$2"; shift 2 ;;
        -message|--message)
            # Join trailing words up to the next known flag, so an unquoted
            # multi-word message works too.
            shift
            parts=()
            while [ $# -gt 0 ] && ! is_flag "$1"; do parts+=("$1"); shift; done
            if [ ${#parts[@]} -gt 0 ]; then MESSAGE="${parts[*]}"; fi ;;
        -force|--force)     FORCE=1; shift ;;
        -*)                 usage "Unknown argument: $1" ;;
        *)                  BARE+=("$1"); shift ;;   # positional: version first, then message words
    esac
done

if [ ${#BARE[@]} -gt 0 ]; then
    if [ -z "$VERSION" ]; then VERSION="${BARE[0]}"; BARE=("${BARE[@]:1}"); fi
    if [ ${#BARE[@]} -gt 0 ]; then
        [ -z "$MESSAGE" ] || usage "Unexpected argument: ${BARE[0]}"
        MESSAGE="${BARE[*]}"
    fi
fi

[ -n "$VERSION" ] || usage "Missing required -version"
[ -n "${MESSAGE//[[:space:]]/}" ] || usage "Missing required -message"

# ── Derive version strings ───────────────────────────────────────────────────
VER="${VERSION#[vV]}"
if ! [[ "$VER" =~ ^[0-9]+\.[0-9]+(\.[0-9]+(\.[0-9]+)?)?$ ]]; then
    usage "Invalid version '$VERSION' (expected X.Y.Z or vX.Y.Z)"
fi
TAG="v$VER"
# LC_ALL=C keeps the month name English (e.g. "Dec"), matching the .ps1's
# InvariantCulture; a non-English locale would otherwise change README dates.
DATE="$(LC_ALL=C date +'%d-%b-%Y')"
YEAR="$(date +'%Y')"

# Win32 VERSIONINFO needs a 4-part numeric tuple: split, int-cast, pad to 4.
IFS='.' read -r -a RAW <<< "$VER"
PARTS=()
for idx in 0 1 2 3; do PARTS+=("$(( 10#${RAW[idx]:-0} ))"); done
WIN_TUPLE="${PARTS[0]},${PARTS[1]},${PARTS[2]},${PARTS[3]}"           # 1,2,3,0
WIN_TUPLE_SP="${PARTS[0]}, ${PARTS[1]}, ${PARTS[2]}, ${PARTS[3]}"     # 1, 2, 3, 0
WIN_DOTS="${PARTS[0]}.${PARTS[1]}.${PARTS[2]}.${PARTS[3]}"            # 1.2.3.0

# ── Locate repo root ─────────────────────────────────────────────────────────
ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || { echo "Not inside a git repository." >&2; exit 1; }
cd "$ROOT"

echo "Repo    : $ROOT"
echo "Version : $VER  ->  tag $TAG"
echo "Date    : $DATE"
echo

# ── Existing-tag guard ───────────────────────────────────────────────────────
if [ "$(git tag -l "$TAG")" = "$TAG" ]; then
    if [ "$FORCE" -eq 1 ]; then
        echo "Tag '$TAG' exists - removing local tag (force)."
        git tag -d "$TAG"
    else
        echo "Tag '$TAG' already exists. Re-run with -force, or delete it: git tag -d $TAG" >&2
        exit 1
    fi
fi

# ── Force: clean up the remote tag and any published GitHub release ──────────
# A GitHub release is a separate object from the tag; force-pushing the tag does
# NOT remove it, so a CI step like `gh release create` would fail on the
# duplicate. Remote cleanup is best-effort and needs an authenticated `gh`.
if [ "$FORCE" -eq 1 ]; then
    if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
        if gh release view "$TAG" >/dev/null 2>&1; then
            info="$(gh release view "$TAG" --json name,tagName,assets \
                    --jq '"\(.name)  (tag \(.tagName), \(.assets | length) asset(s))"' 2>/dev/null || true)"
            echo
            echo "A published GitHub release exists for $TAG :"
            echo "  $info"
            ans="n"
            if [ -t 0 ]; then
                printf 'Delete this release and its assets? [y/N] '
                read -r ans || ans="n"   # EOF (Ctrl-D) must not abort under set -e
            else
                echo "Non-interactive shell - not deleting the release. Re-run in a terminal to confirm." >&2
            fi
            case "$ans" in
                y|Y|yes|YES)
                    if gh release delete "$TAG" --yes; then echo "Deleted : GitHub release $TAG"
                    else echo "Could not delete release $TAG (continuing)." >&2; fi ;;
                *) echo "Keeping release $TAG - CI may fail to publish a duplicate." >&2 ;;
            esac
        fi
    else
        echo "gh CLI not available/authenticated - skipping GitHub release cleanup." >&2
    fi

    # Delete the remote tag so the re-push registers as a clean tag-create event.
    echo "Deleting: remote tag $TAG (if present)"
    git push origin ":refs/tags/$TAG" 2>/dev/null || true
fi

# ── Helpers ──────────────────────────────────────────────────────────────────
CHANGED=()
add_changed() { CHANGED+=("$1"); }

# Directories never searched for source files.
PRUNE=( -type d \( -name .git -o -name .claude -o -name bin -o -name obj -o -name node_modules \
        -o -name build -o -name dist -o -name out -o -name packages -o -name .vs \) -prune )

# List files matching the given find predicates (e.g. -name '*.csproj'), minus
# pruned directories and anything git ignores (e.g. nested worktrees), so that
# 'git add' never fails on an ignored path.
repo_find() {
    local list ignored
    list="$(find . "${PRUNE[@]}" -o -type f \( "$@" \) -print)"
    [ -n "$list" ] || return 0
    # check-ignore exits 1 when nothing is ignored; that's not an error.
    ignored="$(printf '%s\n' "$list" | git check-ignore --stdin 2>/dev/null || true)"
    if [ -z "$ignored" ]; then
        printf '%s\n' "$list"
    else
        printf '%s\n' "$list" | grep -vxF -f <(printf '%s\n' "$ignored") || true
    fi
}

# True if the file begins with a UTF-16 LE BOM (FF FE).
is_utf16le() {
    [ "$(head -c 2 "$1" | od -An -tx1 | tr -d ' \n')" = "fffe" ]
}

# ── 1. VERSION (always, repo root, bare X.Y.Z) ───────────────────────────────
printf '%s\n' "$VER" > VERSION
add_changed "VERSION"
echo "Updated : VERSION  ($VER)"

# ── 2. README.md (version + date markers, both styles, case-insensitive) ─────
if [ -f README.md ] && grep -qiE '<!--[[:space:]]*(version|date)[[:space:]]*-->' README.md; then
    perl -0pi -e "s/(<!--\s*version\s*-->)v?[^\s<]*/\${1}$TAG/gi; s/(<!--\s*date\s*-->)[^\r\n<]*/\${1}$DATE/gi" README.md
    add_changed "README.md"
    echo "Updated : README.md  (version=$TAG  date=$DATE)"
fi

# ── 3. C#: <Version> in any .csproj ──────────────────────────────────────────
while IFS= read -r f; do
    if grep -q '<Version>' "$f"; then
        perl -0pi -e "s|<Version>[^<]*</Version>|<Version>$VER</Version>|g" "$f"
        add_changed "$f"; echo "Updated : $f  (<Version>$VER</Version>)"
    fi
done < <(repo_find -name '*.csproj')

# ── 4. Python: __version__ = "X.Y.Z" ─────────────────────────────────────────
while IFS= read -r f; do
    if grep -qE '__version__[[:space:]]*=' "$f"; then
        perl -0pi -e "s/(__version__\s*=\s*[\"'])[^\"']*([\"'])/\${1}$VER\${2}/g" "$f"
        add_changed "$f"; echo "Updated : $f  (__version__ = $VER)"
    fi
done < <(repo_find -name version.py -o -name _version.py -o -name __init__.py)

# ── 5. PyInstaller: *version_info*.py tuples + version strings ───────────────
while IFS= read -r f; do
    if grep -q 'filevers' "$f"; then
        perl -0pi -e "
            s/(filevers\s*=\s*\()[^)]*(\))/\${1}$WIN_TUPLE_SP\${2}/g;
            s/(prodvers\s*=\s*\()[^)]*(\))/\${1}$WIN_TUPLE_SP\${2}/g;
            s/(u?'FileVersion',\s*u?')[^']*(')/\${1}$WIN_DOTS\${2}/g;
            s/(u?'ProductVersion',\s*u?')[^']*(')/\${1}$WIN_DOTS\${2}/g;
        " "$f"
        add_changed "$f"; echo "Updated : $f  ($WIN_DOTS)"
    fi
done < <(repo_find -name '*version_info*.py')

# ── 6. C++: #define VERSION / _VERSION "vX.Y.Z" (perl preserves any UTF-8 BOM)
while IFS= read -r f; do
    if grep -qE '#define[[:space:]]+_?VERSION[[:space:]]+"' "$f"; then
        perl -0pi -e "s/(#define\s+_?VERSION\s+\")[^\"]*(\")/\${1}$TAG\${2}/g" "$f"
        add_changed "$f"; echo "Updated : $f  (#define VERSION \"$TAG\")"
    fi
done < <(repo_find -name '*.cpp' -o -name '*.cc' -o -name '*.cxx' \
            -o -name '*.h' -o -name '*.hpp' -o -name '*.hh')

# ── 7. Win32 .rc: VERSIONINFO + string values + copyright year ───────────────
# Edit on a UTF-8 copy, then convert back to UTF-16 LE (the BOM round-trips).
rc_subs() {
    perl -0pi -e "
        s/FILEVERSION\s+\d+,\s*\d+,\s*\d+,\s*\d+/FILEVERSION $WIN_TUPLE/g;
        s/PRODUCTVERSION\s+\d+,\s*\d+,\s*\d+,\s*\d+/PRODUCTVERSION $WIN_TUPLE/g;
        s/(VALUE\s+\"FileVersion\",\s+)\"[^\"]*\"/\${1}\"$WIN_DOTS\"/g;
        s/(VALUE\s+\"ProductVersion\",\s+)\"[^\"]*\"/\${1}\"$WIN_DOTS\"/g;
        s/(VALUE\s+\"LegalCopyright\",\s+\"[^\"]*Copyright \(C\) )\d{4}/\${1}$YEAR/g;
    " "$1"
}
while IFS= read -r f; do
    if grep -qa 'FILEVERSION' "$f"; then
        if is_utf16le "$f"; then
            tmp="$(mktemp)"
            iconv -f UTF-16LE -t UTF-8 "$f" > "$tmp"
            rc_subs "$tmp"
            iconv -f UTF-8 -t UTF-16LE "$tmp" > "$f"
            rm -f "$tmp"
        else
            rc_subs "$f"
        fi
        add_changed "$f"; echo "Updated : $f  ($WIN_DOTS  (c) $YEAR)"
    fi
done < <(repo_find -name '*.rc')

# ── 8. Swift: let appVersion = "X.Y.Z" / let appBuildDate = "dd-MMM-yyyy" ────
while IFS= read -r f; do
    if grep -qE 'let[[:space:]]+appVersion[[:space:]]*=' "$f"; then
        perl -0pi -e "
            s/(let\s+appVersion\s*=\s*\")[^\"]*(\")/\${1}$VER\${2}/g;
            s/(let\s+appBuildDate\s*=\s*\")[^\"]*(\")/\${1}$DATE\${2}/g;
        " "$f"
        add_changed "$f"; echo "Updated : $f  (appVersion=$VER  appBuildDate=$DATE)"
    fi
done < <(repo_find -name '*.swift')

# ── 9. Android: versionName / versionCode in build.gradle.kts / build.gradle ─
# Convention: versionName = M.mm.pp (minor/patch zero-padded, e.g. 6.04.20) and
# versionCode = M*10000 + mm*100 + pp (e.g. 60420). Only files that already
# contain a versionCode/versionName assignment are touched.
# versionName may be quoted with " (Kotlin .kts, Groovy) or ' (Groovy only); the
# matching quote is kept. Matches are anchored to the start of a line, so string
# literals such as `resValue "string", "versionName", ...` are never touched.
# versionCode is only replaced when its value is a bare integer literal (optionally
# followed by a // comment), so derived values such as a Wear module's
# `versionCode = 1_000_000_000 + phoneConfig.versionCode` are left alone.
GRADLE_NAME="$(printf '%d.%02d.%02d' "${PARTS[0]}" "${PARTS[1]}" "${PARTS[2]}")"
GRADLE_CODE="$(( PARTS[0] * 10000 + PARTS[1] * 100 + PARTS[2] ))"
while IFS= read -r f; do
    if grep -qE '^[[:space:]]*version(Code|Name)[[:space:]]*=?[[:space:]]*[0-9"'"'"']' "$f"; then
        perl -0pi -e "
            s/^([ \t]*versionCode[ \t]*=?[ \t]*)\d+(?=[ \t]*(?:\/\/[^\n]*)?(?:\r?\n|\z))/\${1}$GRADLE_CODE/mg;
            s/^([ \t]*versionName[ \t]*=?[ \t]*)([\"'])[^\"'\n]*\2/\${1}\${2}$GRADLE_NAME\${2}/mg;
        " "$f"
        add_changed "$f"; echo "Updated : $f  (versionName=$GRADLE_NAME  versionCode=$GRADLE_CODE)"
    fi
done < <(repo_find -name 'build.gradle.kts' -o -name 'build.gradle')

# ── Commit, tag, push ────────────────────────────────────────────────────────
echo
git add -- "${CHANGED[@]}"
# Nothing staged (e.g. -force re-run of the same version after a CI fix): a
# commit would fail AFTER the old tag was already deleted, so tag HEAD instead.
if git diff --cached --quiet; then
    echo "No file changes - tagging the current HEAD."
else
    git commit -m "$MESSAGE"
fi
git tag -a "$TAG" -m "$MESSAGE"
echo "Tagged  : $TAG"

# Push branch and tag as SEPARATE operations so GitHub delivers two webhook
# events; --follow-tags can coalesce them and skip the tag-triggered release.
echo "Pushing : branch -> origin"
git push origin HEAD
echo "Pushing : tag $TAG -> origin"
if [ "$FORCE" -eq 1 ]; then git push origin "$TAG" --force; else git push origin "$TAG"; fi

echo
echo "Done. Pushed $TAG - CI build + release should now run."
