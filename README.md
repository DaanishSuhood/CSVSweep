# CSVSweep

Searches across many CSV files at once and shows every matching row in one grid. Rows you care about
can be collected into a persistent list and exported as a new CSV.

Script: [`CSVSweep.ahk`](CSVSweep.ahk), or from the [latest release](https://github.com/DaanishSuhood/CSVSweep/releases/latest) either the
installer `CSVSweep-Setup-<version>.exe` or the portable `CSVSweep.exe`. Neither needs an AutoHotkey install,
and both update themselves from this repo's releases.

---

## Requirements

| Requirement | Notes |
| --- | --- |
| [AutoHotkey v2.0+](https://www.autohotkey.com/) | Only needed to run the `.ahk` script; `CSVSweep.exe` runs without it. Declares `#Requires AutoHotkey v2.0` |

No Office, Python, or other dependency — the CSV parser is built into the script.

## Getting started

1. Install it from the [latest release](https://github.com/DaanishSuhood/CSVSweep/releases/latest) (see [Installing](#installing)), use the portable
   `CSVSweep.exe` from the same page, or run `CSVSweep.ahk` with AutoHotkey v2.
2. Load files: **Browse Files** to multi-select CSVs, or **Scan Folder** to pull in every `.csv`
   under a folder **recursively**. Both add to the existing set; duplicates are ignored.
3. Type a term and press **Search** (or `Enter` — the button is the default).
4. Select the rows you want and click **Add to List**.
5. **Export List** writes them out as a CSV.

## Installing

1. Download `CSVSweep-Setup-<version>.exe` from the
   [latest release](https://github.com/DaanishSuhood/CSVSweep/releases/latest).
2. Run it. It installs for your user account only, to `%LOCALAPPDATA%\Programs\CSVSweep`, so there is no
   UAC prompt.
3. Keep or untick **Create a Start menu shortcut** and **Create a desktop shortcut**; both are ticked by
   default. On the last page, tick **Launch CSVSweep** to start it right away.

**No install needed?** The release also has a portable `CSVSweep.exe`. Put it in a folder of its own, since it saves `CSVSweep_list.dat` beside itself.
Or run `CSVSweep.ahk` directly with AutoHotkey v2.

To upgrade, let CSVSweep do it (see [Updating CSVSweep](#updating-csvsweep)), or run a newer setup over the
existing install; there's no need to uninstall first, and your saved list is kept.

**Uninstalling:** go to **Settings → Apps → Installed apps → CSVSweep → Uninstall**. This removes the
program and both shortcuts. It then asks whether to delete your saved list (`CSVSweep_list.dat`) too; the default is to keep it. Your CSV files are never touched.

> **"Windows protected your PC" warning:** CSVSweep isn't code-signed, so SmartScreen may warn about
> it. Click **More info → Run anyway** to continue. To check that your download is the genuine file,
> compare it with the release's `SHA256SUMS.txt`: in PowerShell, run
> `Get-FileHash .\CSVSweep-Setup-<version>.exe` and check that the hash matches.

## Updating CSVSweep

Every time CSVSweep starts, it asks the GitHub API for the
[latest release](https://github.com/DaanishSuhood/CSVSweep/releases/latest) (drafts and pre-releases
are skipped). If that release is newer, it asks whether to update, and **Help → Check for updates**
becomes **Help → Install CSVSweep <version>**. It never asks in the middle of a search; use the Help
menu once it is done. **Help → Check for updates** runs the check by hand, and **Help → About** shows
the version you have.

Saying yes:

1. CSVSweep downloads the release file that matches how it was installed, plus `SHA256SUMS.txt`, and
   checks the file's hash. A missing or mismatched checksum stops the update, and nothing is changed.
2. Only then does CSVSweep close and hand over to a helper, which:
   - **Installed copy**: runs `CSVSweep-Setup-<version>.exe /SILENT`. It upgrades in place, keeping the
     folder and the shortcut choices.
   - **Portable copy**: moves the old `CSVSweep.exe` aside, copies the new one in, and deletes the old
     one. If the copy fails, the old exe is put back.
3. The helper starts the new CSVSweep. If anything failed, it starts the old copy again and shows the
   error.

A copy counts as installed when the installer's uninstall entry points at the folder it is running
from; anything else is treated as portable. Running `CSVSweep.ahk` as a script only offers to open the
release page, since a script has no exe to swap (`git pull` updates a checkout). The helpers and the
log of the last update are written to `%TEMP%` as `CSVSweep-update-check.*` and `CSVSweep-self-update.*`.

1.0.0 has no updater, so a 1.0.0 copy has to be replaced by hand once.

## Search options

| Option | Effect |
| --- | --- |
| *(neither ticked)* | Case-insensitive substring match on any cell in the row |
| **Case Sensitive** | Exact-case substring match |
| **Fuzzy Search** | Tolerates typos — see below |

A row is a hit if **any** cell in it matches, and the whole row is shown.

### Fuzzy search

Fuzzy mode first tries a plain substring match (the fast path). Failing that, it computes the
Levenshtein edit distance between the search term and each *word* in the cell — split on spaces,
commas, semicolons, tabs, slashes, backslashes, hyphens, underscores, and dots — and accepts the row
when similarity (`1 - distance / longer length`) reaches **0.6**. The whole cell text is also compared
the same way, so multi-word terms still work.

It is much slower than a substring search, since the distance is computed per word per cell. On a
large set of files, search first without it.

## Working with results

| Action | How |
| --- | --- |
| Select rows | Click, `Ctrl`-click, `Shift`-click |
| Select all | `Ctrl+A` |
| Copy to clipboard | `Ctrl+C` — tab-separated, so it pastes straight into Excel |
| Open the source file | Double-click a row — opens the file the row came from in its default application |
| Right-click | Context menu with copy and add/remove |

`Ctrl+C`, `Ctrl+A`, `Delete`, `Ctrl+Z`, and `Ctrl+Y` are registered with `HotIf(IsLVFocused)`, so they
only fire while the grid itself has keyboard focus and never hijack the search box.

## The list

The list is a working set that survives across searches and across restarts.

| Button | In results view | In list view |
| --- | --- | --- |
| **Add to List** / **Remove Selected** | Adds the selected rows, skipping ones already in the list | Removes the selected rows |
| **View List** / **View Results** | Switches to the list | Switches back to the results |
| **Export List** | Saves the list as a CSV with a `File`, `Col 1`, `Col 2`, … header row | same |
| **Clear List** | Empties the list | same |
| **Clear** | Clears loaded files, results, and the search box — **leaves the list alone** | same |

`Ctrl+Z` / `Ctrl+Y` undo and redo list changes (add, remove, clear). `Delete` removes selected rows
while in list view.

The list is written to **`CSVSweep_list.dat`** next to the script after every change, and reloaded
on startup, so closing the script does not lose it. It is plain CSV despite the extension — the
counter in the corner shows how many rows it holds.

Duplicates are prevented by hashing the full row contents, so the same row found by two different
searches is only stored once.

## How it works

Files are read as **UTF-8** and parsed by a hand-written state machine that handles quoted fields,
escaped `""` quotes inside them, embedded newlines, and a missing trailing newline. Unreadable files
are collected and reported in one dialog at the end rather than stopping the search.

The ListView is rebuilt for each result set: columns are dropped and re-created to match the widest
row found (`File` plus `Col 1…n`), redraw is suspended while rows are added, and data columns are
sized with `AutoHdr`. The window is resizable and the grid grows with it.

## Building a release

Needs [AutoHotkey v2](https://www.autohotkey.com/) (for Ahk2Exe) and
[Inno Setup 6](https://jrsoftware.org/isinfo.php) (`winget install --id JRSoftware.InnoSetup -e`). Then:

```powershell
.\publish.ps1                 # artifacts\publish\CSVSweep.exe + artifacts\installer\CSVSweep-Setup-<version>.exe
.\publish.ps1 -SkipInstaller  # only the .exe
```

Either way it also writes `artifacts\SHA256SUMS.txt` to attach to the release. The installer is built
from [`installer\CSVSweep.iss`](installer/CSVSweep.iss). The version comes from the `AppVersion := "x.y.z"`
line at the top of `CSVSweep.ahk`, so bump it there before a release. Ahk2Exe stamps the exe from that
same line, and `publish.ps1` checks that the two agree. The icon is set by the `;@Ahk2Exe-…` lines,
so keep `CSVSweep.ico` beside the script.

**The updater depends on the release layout**, so every release needs:

| What | Why |
| --- | --- |
| Tag `v<version>`, matching `AppVersion` | Compared with the running version |
| A published, non-pre-release release | `releases/latest` ignores drafts and pre-releases |
| `CSVSweep.exe` | What portable copies download |
| `CSVSweep-Setup-<version>.exe` | What installed copies download |
| `SHA256SUMS.txt` listing both | An update whose file is not listed, or does not match, is refused |

```powershell
gh release create v1.1.0 artifacts\publish\CSVSweep.exe artifacts\installer\CSVSweep-Setup-1.1.0.exe artifacts\SHA256SUMS.txt THIRD-PARTY-NOTICES.txt
```

## Limitations

- **Comma-delimited only.** Semicolon-separated exports (common on non-English Windows) and
  tab-separated files are not parsed correctly.
- **UTF-8 only.** A CSV saved as ANSI or UTF-16 will read as mojibake or fail.
- **No header handling.** The first row of each file is treated as data, and columns are labelled
  `Col 1`, `Col 2`, … rather than by name — so the same column position in files with different
  layouts lands in the same grid column.
- Everything is parsed on every search; nothing is cached. Large file sets mean a wait each time, and
  the GUI is frozen during it, with progress shown only in the status bar.
- Double-click matches the source file **by filename**, so if two loaded files share a name the wrong
  one may open.
- Export always writes the generic `File` / `Col n` header.
- `CSVSweep_list.dat` lives beside the script (or exe), so it is shared by every copy of the script in that
  folder.

## License

[MIT](LICENSE)

The released exe contains the AutoHotkey v2 interpreter, which is under the GNU GPL v2. See [THIRD-PARTY-NOTICES.txt](THIRD-PARTY-NOTICES.txt).
