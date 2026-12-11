# LanDen Labs Python project conventions

Apply this structure to every LanDen Labs Python program under this directory, not just one-off requests. Reference implementations: `py-color-picker`, `py-git-tool` (older projects may not have caught up to every rule below — treat the newest project as the source of truth when they disagree).

1. **`set-version.bash` / `set-version.ps1` are the single source of truth for version + publish date.** They update `VERSION`, the app's version literal, README.md `<!-- VERSION -->`/`<!-- DATE -->` markers, and any in-app dialogs/title bars that display version or build date.
   - Single-file apps hardcode `VERSION = "vX.Y.Z"` directly in the main script (no separate `version.py`) — see `py-git-tool`/`py-firestore`. `set-version.bash`'s standalone-literal fallback block rewrites that line in place; app code just references the module-level `VERSION` constant. Any in-app "Built" date derived from a file's mtime should target the main script itself, not a sibling file.
   - Genuine multi-file packages (a real `package/` directory with multiple importable modules) keep `__version__ = "X.Y.Z"` in the package's `__init__.py` instead — sibling modules use `from . import __version__` — since `set-version.bash` already searches for `__init__.py`/`version.py`/`_version.py`. Don't introduce a separate `version.py` for these either.
   - Every project gets a `VERSION` file and copies of `set-version.bash`/`.ps1` unmodified (they're generic/portable — same bytes across projects).

2. **Every Python program gets a GitHub Action** (`.github/workflows/build.yml`) that builds on `v*` tag push and publishes a GitHub Release, plus it must manage its image assets (icon.png/.icns/.ico via `make-icons.py`, and `screens/landenlabs_400.webp`).
   - Copy the `build.yml` pattern (matrix over macos-latest/windows-latest, pyinstaller `--onefile`, `--icon`; add `--windowed` + `--add-data icon.png` only for GUI/Qt apps, omit for console CLIs). Keep `make-icons.py` (Pillow-based, generates `.ico`+`.icns` from `icon.png`) and the `screens/` folder with `landenlabs_400.webp` in every repo.

3. **README.md and About dialogs must show the `landenlabs_400.webp` animation**, not just a static icon.
   - README top table links to it; in-app, use `QMovie` on `screens/landenlabs_400.webp` inside the About dialog (aspect-ratio-preserving display size, play-once-then-freeze).

4. **Application title bars show:** `AppName - version - LanDen Labs 2026`.
   - e.g. `self.setWindowTitle("%s - %s - LanDen Labs 2026" % (APP_NAME, VERSION))`.

5. **Every `.py` file starts with the copyright header**, including helper scripts like `make-icons.py`/`version.py`, not just the main entrypoint:
   ```python
   #!/usr/bin/env python3
   # ----------------------------------------------------------------------
   # Copyright (c) 2026 LanDen Labs - Dennis Lang
   # https://landenlabs.com
   # ----------------------------------------------------------------------
   ```

6. **Every repo is licensed Apache 2.0.**
   - Include a top-level `LICENSE` file with the standard Apache 2.0 text, and reference it from README.md (e.g. a "License" section). Copyright headers (rule 5) state authorship; `LICENSE` states the actual terms.

Exception: forked/vendored third-party code (e.g. `mini-time-based-one-time-password`, a fork of Susam Pal's MIT-licensed `mintotp`) keeps its original upstream license and header instead of these rules.
