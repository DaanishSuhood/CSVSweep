# CSVSweep

Searches many CSV files at once and shows every matching row in one grid, in one AutoHotkey v2 script,
`CSVSweep.ahk`. Rows can be kept in a list that persists between runs and exported as a new CSV.

## Build

- Run `CSVSweep.ahk` with AutoHotkey v2 to test it. `.\publish.ps1` builds `artifacts\publish\CSVSweep.exe` and
  `artifacts\installer\CSVSweep-Setup-<version>.exe` (Inno Setup 6, `installer\CSVSweep.iss`), then writes
  `artifacts\SHA256SUMS.txt`. `-SkipInstaller` builds only the exe.
- The version is set once, in `AppVersion := "x.y.z"` at the top of the script. The `;@Ahk2Exe-Let` line directly
  under it stamps the exe, and `publish.ps1` fails if the two disagree. Keep them next to each other.
- Commits for a release are titled `CSVSweep x.y.z: <what changed>`.

## Releases and updates

The updater reads `releases/latest`, so every release needs: tag `v<version>` matching `AppVersion`, published
(not a draft or pre-release), with `CSVSweep.exe`, `CSVSweep-Setup-<version>.exe` and `SHA256SUMS.txt` listing
both. An update whose file isn't in the sums is refused. Never change the installer's `AppId`: upgrades and the
app use it to find the install.

The `Updates` section at the end of the script is ported from SnagDL and is identical in MergeTool, SheetSplit and
CSVSweep. Only `UpdBusyWith`, `UpdLock` and `UpdStatus` are written per app. Port changes to it across all four
repos.

## Decisions to keep

- `CSVSweep.exe` embeds the AutoHotkey interpreter (GPLv2). `THIRD-PARTY-NOTICES.txt` (the notice plus the
  GPLv2 text) is in the repo root and the installer copies it beside `LICENSE.txt`. Keep both; the app's own
  code stays MIT. Attach the file to every release too: it is the portable exe's only copy, and the
  About box points to it.
- CSVs are parsed by a hand-written state machine: quoted fields, `""` inside quotes, newlines inside fields, and
  a missing final newline. Test all four after touching it.
- Comma-delimited, UTF-8 only, and no header row: the first row is data and columns are `Col 1…n`. These are
  documented limits. If one changes, update the README's Limitations.
- A file that can't be read is collected and reported in one dialog at the end; it doesn't stop the search.
- Fuzzy search tries a plain substring first (the fast path). It then compares the term with each word of the cell
  and with the whole cell by Levenshtein similarity, accepting at 0.6. The README documents the threshold and the
  word separators, so keep them in step.
- The grid is rebuilt per result set to the widest row (`File` plus `Col n`), with redraw suspended while rows go
  in.
- Ctrl+C and Ctrl+A act only while the grid has focus, so they don't take over the search box.
- The kept list is `CSVSweep_list.dat` beside the script/exe (git-ignored), saved after every change. That's why
  only a running search counts in `UpdBusyWith`.

## Style

Comments and messages are plain and explain why. Line endings are CRLF for `.ahk`. Keep the README in step with
behaviour.
