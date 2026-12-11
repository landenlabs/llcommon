# set-version

A matched pair of version-bump scripts — `set-version.ps1` (Windows) and
`set-version.bash` (macOS/Linux) — that drop into any **C#, Python, C++, Swift, or Android**
repo, update every version-bearing file present, then commit, tag, and push to trigger the
project's GitHub Actions release.

Run the script from inside the target repo. It locates the repo root via git and
**auto-detects** which files to update — each category is edited only if present and silently
skipped otherwise. The same repo can contain any mix of C#, Python, C++, Swift, and Android
artifacts.

Keep one copy of the scripts here in `common` and run them by path (e.g.
`../../../common/set-version.bash`) rather than copying them into each repo; per-repo copies
drift out of date.

## Usage

```
set-version.ps1   [-version|--version] <X.Y.Z|vX.Y.Z>  [-message|--message] "<msg>"  [-force|--force]
set-version.bash  [-version|--version] <X.Y.Z|vX.Y.Z>  [-message|--message] "<msg>"  [-force|--force]
```

| Argument | Required | Notes |
|----------|----------|-------|
| `-version` / `--version` | yes | `X.Y.Z` or `vX.Y.Z`; validated against `^[vV]?\d+\.\d+(\.\d+(\.\d+)?)?$`. Leading `v` is optional and normalized internally. The flag itself is optional: the first bare argument is the version. |
| `-message` / `--message` | yes | Commit + annotated-tag message. Quoted (`'single'` or `"double"`) or as several unquoted words — trailing words are joined up to the next flag (handy from `cmd.exe`, which drops the quotes). The flag is optional: bare words after the version are the message. |
| `-force` / `--force` | no | Overwrite an existing tag, and (best-effort, via `gh`) delete the matching remote tag and published GitHub release. See behavior below. |

Flags are case-insensitive. Missing or invalid arguments print usage text and exit `1`.

The `.ps1` takes every argument as the literal string typed. Without that, calling it from a
PowerShell prompt turns number-like tokens into doubles (`-version 6.10` → `6.1`, `1.0` → `1`).

### Examples

```powershell
.\set-version.ps1 -version 1.2.3 -message "fix: long-path extraction"
.\set-version.ps1 --version v3.0  --message 'release notes' --force
.\set-version.ps1 1.2.3 bug fixes and code cleanup        # positional form
```

```bash
./set-version.bash -version 1.2.3 -message "fix: long-path extraction"
./set-version.bash --version v3.0 --message 'release notes' --force

# Android: pass the zero-padded form so the tag matches versionName (see below)
../../../common/set-version.bash -version 6.11.25 -message "release notes"
```

## Files changed

Detection is by **content match**, not hardcoded paths — relocated/renamed files still match,
and any category with no match is skipped without error. Source trees are searched recursively
from the repo root, excluding `.git`, `.claude` (agent worktrees), `bin`, `obj`, `node_modules`,
and build directories, plus anything git ignores (so `git add` never fails on an ignored path).

| # | Artifact | Detect by | Edit | Encoding |
|---|----------|-----------|------|----------|
| 1 | `VERSION` (repo root) | always | write bare `X.Y.Z` | platform newline |
| 2 | `README.md` (repo root) | markers present | `<!-- VERSION -->` / `<!--version-->` → `vX.Y.Z`; `<!-- DATE -->` / `<!--date-->` → date. Case-insensitive, optional spaces | UTF-8 |
| 3 | `*.csproj` (C#) | file contains `<Version>` | `<Version>X.Y.Z</Version>` (bare) | UTF-8 |
| 4 | Python `__version__` | files named `version.py` / `_version.py` / `__init__.py` containing `__version__ = "..."` | bare `X.Y.Z` | UTF-8 (preserve BOM) |
| 5 | `*version_info*.py` (PyInstaller) | contains `filevers=` | `filevers` / `prodvers` tuples → `(a, b, c, d)`; `FileVersion` / `ProductVersion` strings → `a.b.c.d` | UTF-8 |
| 6 | `*.cpp` / `*.h` / `*.hpp` / `*.cc` | contains `#define VERSION` / `#define _VERSION "..."` | value → `"vX.Y.Z"` | preserve UTF-8 BOM if present |
| 7 | `*.rc` (Win32) | contains `FILEVERSION` | `FILEVERSION` / `PRODUCTVERSION` tuples → `a,b,c,d`; `FileVersion` / `ProductVersion` strings → `a.b.c.d`; `LegalCopyright … Copyright (C) <year>` → current year | **UTF-16 LE + BOM** |
| 8 | `*.swift` | contains `let appVersion =` | `let appVersion = "X.Y.Z"` (bare); `let appBuildDate = "..."` → date | UTF-8 |
| 9 | `build.gradle` / `build.gradle.kts` (Android) | a line starting with `versionCode` / `versionName` followed by a number or quote | `versionName` → `"M.mm.pp"` (zero-padded); `versionCode` → `M*10000 + mm*100 + pp`. Both `=` and Groovy's no-`=` form; `"…"` and `'…'` quotes (the existing quote is kept) | UTF-8 |

## Version-string conventions

- **git tag:** `vX.Y.Z` (matches CI `tags: v*` triggers).
- **`VERSION` file:** bare `X.Y.Z` (no leading `v`).
- **C# `<Version>` and Python `__version__`:** bare `X.Y.Z`.
- **C++ `#define VERSION` / `#define _VERSION`:** `"vX.Y.Z"` (keeps the `v`).
- **Win32 numeric tuple:** version split on `.`, int-cast, padded to 4 parts → `a,b,c,d`
  (tuples) and `a.b.c.d` (string values).
- **Swift `appVersion`:** bare `X.Y.Z`; `appBuildDate` uses the README date format.
- **Android `versionName`:** `M.mm.pp` — minor and patch zero-padded to two digits
  (`6.8.1` → `6.08.01`). **`versionCode`:** `M*10000 + mm*100 + pp` (`6.08.01` → `60801`), so
  it always increases as long as minor and patch stay below 100.
- **README date:** `dd-MMM-yyyy` (e.g. `30-May-2026`).

### Android notes

- **Pass the padded version** (`-version 6.08.01`, not `6.8.1`). Only `versionName` is
  padded; the tag and `VERSION` use the argument as typed. An unpadded argument gives tag
  `v6.8.1` with `versionName "6.08.01"`, and the release workflows' "tag matches versionName"
  check fails the build.
- **Only real assignments are edited.** Matches are anchored to the start of a line, so a
  string literal such as `resValue "string", "versionName", "v" + versionName` or
  `${android.defaultConfig.versionName}` is never touched.
- **Every `build.gradle[.kts]` in the repo is updated**, so a multi-module project gets the
  same version in each module that declares one. Library modules without
  `versionCode`/`versionName` lines are skipped.

## Execution behavior

1. **Parse + validate** arguments. Derive bare `ver`, `tag` (`v$ver`), date, year, the
   Win32 numeric/dotted forms, and the Android `versionName` / `versionCode`.
2. **Locate repo:** `git rev-parse --show-toplevel`; must be inside a git repo. All paths are
   resolved relative to the repo root regardless of the current directory.
3. **Existing-tag guard:** if the tag already exists →
   - without `--force`: **error and exit 1**;
   - with `--force`: **delete the local tag**, then clean up the remote (below),
     proceed, and **force-push** the tag at the end.

   **`--force` remote cleanup** (best-effort, needs an authenticated `gh` CLI):
   - If a **published GitHub release** exists for the tag, print it and **prompt
     `[y/N]`** before deleting it and its assets. In a non-interactive shell the
     release is **kept** (not silently destroyed) with a warning.
   - Delete the **remote tag** (`git push origin :refs/tags/<tag>`) so the re-push
     registers as a clean tag-create event.
   - If `gh` is missing or unauthenticated, release cleanup is **skipped with a
     warning** and only the tag is force-pushed. Declining the prompt (or skipped
     cleanup) may cause CI to fail when it tries to publish a duplicate release.
4. **Update artifacts** (table above); one `Updated:` line is printed per file touched.
5. **Commit + tag:** `git add` the changed files → `git commit -m <msg>` →
   `git tag -a <tag> -m <msg>` (annotated). If nothing changed (e.g. a `--force` re-run of the
   same version after a CI fix), the commit is skipped and the current `HEAD` is tagged.
6. **Push (two separate pushes):** `git push origin HEAD` (current branch — not hardcoded
   `main`), then `git push origin <tag>`. Separate pushes keep GitHub from coalescing the tag
   webhook and skipping the tag-triggered release workflow. With `--force`, the tag push adds
   `--force`.
7. **No local build** — building is left to CI.

git calls run through a helper (`Invoke-Git` / `run_git`) that surfaces output, merges stderr
(`2>&1`) so git warnings don't abort the script, and fails on a non-zero exit code.

## C# pre-flight build (`publish-csharp.ps1`)

The unified scripts intentionally do **no local build** — CI builds the release. For C#
projects on Windows, `publish-csharp.ps1` is an optional companion you run *before*
`set-version.ps1` to verify the Release build locally, so a broken build blocks tagging
instead of failing in CI after the tag is already pushed.

```powershell
.\publish-csharp.ps1                      # framework-dependent Release publish (default)
.\publish-csharp.ps1 -SelfContained -SingleFile   # self-contained single-file win-x64 build
# only if it succeeds:
.\set-version.ps1 -version 1.2.3 -message "..."
```

`publish-csharp.ps1` is a **purely local** action (runs the .NET SDK, writes `bin\<cfg>\...\publish\`; no git
or remote). Flavor is parameterized — default framework-dependent, with `-SelfContained`,
`-Runtime <RID>`, `-SingleFile`, `-Configuration`, `-Output`, and `-Project`. Set the flavor
to match your GitHub Actions release build so local output equals the released artifact.

The widgets (`projects-cs/_dlang/widgets/set-version.ps1`) use a thin wrapper that runs
`publish-csharp.ps1` and then, only if the build passes, this `set-version.ps1` with the
same arguments: `..\set-version.ps1 6.12.06 bug fixes`.

## Encoding notes

- **`.rc` files are UTF-16 LE with BOM.** PowerShell reads/writes with
  `[System.Text.Encoding]::Unicode`. bash round-trips through `iconv` (UTF-16LE ↔ UTF-8),
  edits with `perl -pe`, and re-prepends the BOM.
- **C++ source may carry a UTF-8 BOM** (Visual Studio). Both scripts detect `EF BB BF` and
  preserve it on write.
- **bash uses `perl -i -pe`** rather than `sed -i` to avoid the BSD-vs-GNU `-i` incompatibility
  that made the original `.sh` Linux-incompatible. `perl` ships on macOS and virtually all
  Linux.
