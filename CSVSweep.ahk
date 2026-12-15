#Requires AutoHotkey v2.0
;@Ahk2Exe-SetMainIcon CSVSweep.ico
;@Ahk2Exe-SetName CSVSweep
;@Ahk2Exe-SetDescription CSVSweep

; The one place the version is set: Ahk2Exe stamps it into the exe from the line
; below, publish.ps1 names the installer from it, and the update check compares
; it with the latest GitHub release. Keep it directly above the Let line.
AppName := "CSVSweep"
AppVersion := "1.1.1"
;@Ahk2Exe-Let U_version = %A_PriorLine~U)^(.+"){1}(.+)".*$~$2%
;@Ahk2Exe-SetVersion %U_version%

AppRepo := "DaanishSuhood/CSVSweep"
; The installer's AppId, which names its uninstall key - how an installed copy
; tells itself apart from a portable one.
InstallerKey := "HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\{6DA82C8A-BFBF-4084-9262-EF2EC69CB04D}_is1"
; Update state (see Updates at the end): the check and download in flight, and
; the newer release the last check found ("" when there is none).
UpdCheckPID := 0, UpdPID := 0, UpdCheckManual := false, UpdMenu := ""
UpdLatest := "", UpdLatestTag := "", UpdLatestPage := ""

if !A_IsCompiled && FileExist(A_ScriptDir "\CSVSweep.ico")
    TraySetIcon(A_ScriptDir "\CSVSweep.ico")

; ============================================================
; CSVSweep — Search multiple CSV files
; ============================================================

global CsvFiles := []
global Results := []
global MaxCols := 0
global LV := ""
global SB := ""
global FileCountText := ""
global SearchEdit := ""
global FileGroupBox := ""
global SearchGroupBox := ""
global BtnExportList := ""
global BtnClear := ""
global BtnAddToList := ""
global BtnClearList := ""
global BtnToggleView := ""
global ListCountText := ""
global SelectedList := []
global SelectedKeys := Map()
global ViewMode := "results"
global ListFilePath := A_ScriptDir "\CSVSweep_list.dat"
global UndoStack := []
global RedoStack := []
; Set while a search runs, so an update never closes CSVSweep in the middle of one.
global Searching := false

BuildGui()
LoadListFromDisk()
UpdateListCountText()
UpdCheck(false)

BuildGui() {
    global LV, SB, FileCountText, SearchEdit
    global FileGroupBox, SearchGroupBox, BtnExportList, BtnClear
    global BtnAddToList, BtnClearList, BtnToggleView, ListCountText

    mainGui := Gui("+Resize +MinSize640x400", "CSVSweep")
    mainGui.SetFont("s10", "Segoe UI")
    mainGui.OnEvent("Size", GuiResize)
    mainGui.OnEvent("Close", GuiClose)

    ; --- File Selection GroupBox ---
    FileGroupBox := mainGui.AddGroupBox("x10 y8 w880 h58", "File Selection")
    mainGui.AddButton("x25 y30 w120", "Browse Files").OnEvent("Click", BrowseFiles)
    mainGui.AddButton("x155 y30 w120", "Scan Folder").OnEvent("Click", ScanFolder)
    FileCountText := mainGui.AddText("x290 y33 w300 h25 0x200", "No files loaded")

    ; --- Search GroupBox ---
    SearchGroupBox := mainGui.AddGroupBox("x10 y75 w880 h58", "Search")
    mainGui.AddText("x25 y99", "Search:")
    SearchEdit := mainGui.AddEdit("x85 y96 w300 vSearchTerm")
    SearchEdit.OnEvent("Change", (*) => "")
    mainGui.AddButton("x395 y96 w80 vBtnSearch Default", "Search").OnEvent("Click", DoSearch)
    mainGui.AddCheckBox("x490 y99 vCaseSensitive", "Case Sensitive")
    mainGui.AddCheckBox("x620 y99 vFuzzySearch", "Fuzzy Search")

    ; Set cue banner placeholder text on search edit
    SendMessage(0x1501, 1, StrPtr("Type a term to search..."), SearchEdit)

    ; --- Results ListView ---
    LV := mainGui.AddListView("x10 y143 w880 h380 +LV0x10000 Grid", ["File"])
    LV.ModifyCol(1, 150)
    LV.OnEvent("DoubleClick", OpenFileFromResult)
    LV.OnEvent("ContextMenu", LVContextMenu)

    ; --- Action Buttons ---
    BtnAddToList := mainGui.AddButton("x10 y533 w120", "Add to List")
    BtnAddToList.OnEvent("Click", AddOrRemoveSelected)
    BtnToggleView := mainGui.AddButton("x140 y533 w100", "View List")
    BtnToggleView.OnEvent("Click", ToggleView)
    BtnExportList := mainGui.AddButton("x250 y533 w120", "Export List")
    BtnExportList.OnEvent("Click", ExportList)
    BtnClearList := mainGui.AddButton("x380 y533 w80", "Clear List")
    BtnClearList.OnEvent("Click", ClearList)
    BtnClear := mainGui.AddButton("x470 y533 w80", "Clear")
    BtnClear.OnEvent("Click", ClearAll)
    ListCountText := mainGui.AddText("x560 y537 w200 h25 0x200", "List: 0 row(s)")

    ; --- Status Bar ---
    SB := mainGui.AddStatusBar(, "Ready")

    ; Ctrl+C copies the current row selection and Ctrl+A selects every row,
    ; but only while the ListView itself has keyboard focus (a native
    ; ListView has no built-in select-all - that's shell/Explorer behavior,
    ; not something the control provides) so this doesn't hijack the search box
    HotIf(IsLVFocused)
    Hotkey("^c", CopySelectedRows)
    Hotkey("^a", SelectAllRows)
    Hotkey("Delete", DeleteSelected)
    Hotkey("^z", Undo)
    Hotkey("^y", Redo)
    HotIf()

    UpdAddMenu(mainGui)
    mainGui.Show("w900 h620")
}

GuiResize(thisGui, MinMax, Width, Height) {
    global LV, FileGroupBox, SearchGroupBox, BtnExportList, BtnClear
    global BtnAddToList, BtnClearList, BtnToggleView, ListCountText
    if MinMax = -1
        return

    try {
        margin := 10
        gbWidth := Width - 2 * margin

        ; Resize GroupBoxes to match window width
        FileGroupBox.Move(,, gbWidth)
        SearchGroupBox.Move(,, gbWidth)

        ; Resize ListView to fill available space
        lvY := 143
        lvW := gbWidth
        lvH := Height - lvY - 72
        if lvH < 50
            lvH := 50
        LV.Move(margin, lvY, lvW, lvH)

        ; Reposition action buttons below ListView
        btnY := lvY + lvH + 10
        BtnAddToList.Move(margin, btnY)
        BtnToggleView.Move(margin + 130, btnY)
        BtnExportList.Move(margin + 240, btnY)
        BtnClearList.Move(margin + 370, btnY)
        BtnClear.Move(margin + 460, btnY)
        ListCountText.Move(margin + 550, btnY + 4)
    }
}

GuiClose(thisGui) {
    ExitApp()
}

IsLVFocused(*) {
    global LV
    return DllCall("GetFocus", "ptr") = LV.Hwnd
}

SelectAllRows(*) {
    global LV, SB
    LV.Modify(0, "Select")
    SB.SetText(LV.GetCount() " row(s) selected")
}

; ============================================================
; Open File from ListView Double-Click
; ============================================================

OpenFileFromResult(LV, RowNumber) {
    global CsvFiles
    if RowNumber = 0
        return

    fileName := LV.GetText(RowNumber, 1)
    for filePath in CsvFiles {
        SplitPath(filePath, &name)
        if name = fileName {
            try Run(filePath)
            return
        }
    }
}

; ============================================================
; File Selection
; ============================================================

BrowseFiles(ctrl, *) {
    global CsvFiles, FileCountText

    selected := FileSelect("M",, "Select CSV Files", "CSV Files (*.csv)")
    if !selected || !selected.Length
        return

    ; FileSelect with "M" returns an array: first element is dir, rest are filenames
    dir := selected[1]
    loop selected.Length - 1 {
        filePath := dir "\" selected[A_Index + 1]
        if !HasFile(filePath)
            CsvFiles.Push(filePath)
    }

    FileCountText.Value := CsvFiles.Length " file(s) loaded"
}

ScanFolder(ctrl, *) {
    global CsvFiles, FileCountText

    folder := DirSelect(, 3, "Select folder to scan for CSV files")
    if !folder
        return

    loop Files folder "\*.csv", "R"
        if !HasFile(A_LoopFileFullPath)
            CsvFiles.Push(A_LoopFileFullPath)

    FileCountText.Value := CsvFiles.Length " file(s) loaded"
}

HasFile(path) {
    global CsvFiles
    for f in CsvFiles
        if f = path
            return true
    return false
}

; ============================================================
; Fuzzy Matching
; ============================================================

LevenshteinDistance(s1, s2) {
    len1 := StrLen(s1)
    len2 := StrLen(s2)

    if len1 = 0
        return len2
    if len2 = 0
        return len1

    ; Use two rows instead of full matrix for memory efficiency
    prevRow := []
    currRow := []
    loop len2 + 1
        prevRow.Push(A_Index - 1)
    loop len2 + 1
        currRow.Push(0)

    loop len1 {
        i := A_Index
        currRow[1] := i

        loop len2 {
            j := A_Index
            cost := (SubStr(s1, i, 1) = SubStr(s2, j, 1)) ? 0 : 1

            insert := prevRow[j + 1] + 1
            delete := currRow[j] + 1
            replace := prevRow[j] + cost

            minVal := insert
            if delete < minVal
                minVal := delete
            if replace < minVal
                minVal := replace

            currRow[j + 1] := minVal
        }

        ; Swap rows
        temp := prevRow
        prevRow := currRow
        currRow := temp
    }

    return prevRow[len2 + 1]
}

FuzzyMatch(cellText, searchTerm, caseSensitive := false, threshold := 0.6) {
    if cellText = ""
        return false

    if !caseSensitive {
        cellText := StrLower(cellText)
        searchTerm := StrLower(searchTerm)
    }

    ; Fast path: exact substring match
    if InStr(cellText, searchTerm)
        return true

    ; Check search term against each word in the cell
    words := StrSplit(cellText, [" ", ",", ";", "`t", "/", "\", "-", "_", "."])
    for word in words {
        word := Trim(word)
        if word = ""
            continue

        maxLen := StrLen(word)
        if StrLen(searchTerm) > maxLen
            maxLen := StrLen(searchTerm)

        if maxLen = 0
            continue

        dist := LevenshteinDistance(word, searchTerm)
        similarity := 1 - (dist / maxLen)

        if similarity >= threshold
            return true
    }

    ; Also check against the full cell text for multi-word search terms
    maxLen := StrLen(cellText)
    if StrLen(searchTerm) > maxLen
        maxLen := StrLen(searchTerm)

    if maxLen > 0 {
        dist := LevenshteinDistance(cellText, searchTerm)
        similarity := 1 - (dist / maxLen)
        if similarity >= threshold
            return true
    }

    return false
}

; ============================================================
; CSV Parsing
; ============================================================

ParseCSV(text) {
    rows := []
    row := []
    field := ""
    inQuotes := false
    len := StrLen(text)
    i := 1

    while i <= len {
        ch := SubStr(text, i, 1)

        if inQuotes {
            if ch = '"' {
                if SubStr(text, i + 1, 1) = '"' {
                    field .= '"'
                    i += 2
                } else {
                    inQuotes := false
                    i += 1
                }
            } else {
                field .= ch
                i += 1
            }
            continue
        }

        if ch = '"' {
            inQuotes := true
            i += 1
        } else if ch = "," {
            row.Push(field)
            field := ""
            i += 1
        } else if ch = "`r" {
            i += 1
        } else if ch = "`n" {
            row.Push(field)
            rows.Push(row)
            row := []
            field := ""
            i += 1
        } else {
            field .= ch
            i += 1
        }
    }

    ; Flush trailing field/row if the file didn't end with a newline
    if field != "" || row.Length > 0 {
        row.Push(field)
        rows.Push(row)
    }

    return rows
}

ReadCSVFile(filePath) {
    text := FileRead(filePath, "UTF-8")
    return ParseCSV(text)
}

; ============================================================
; Search Logic
; ============================================================

DoSearch(ctrl, *) {
    global Searching
    if Searching
        return
    Searching := true
    try RunSearch(ctrl)
    finally Searching := false
}

RunSearch(ctrl) {
    global CsvFiles, Results, MaxCols, LV, SB, SearchEdit, ViewMode, BtnToggleView, BtnAddToList

    searchTerm := SearchEdit.Value
    if searchTerm = "" {
        MsgBox("Please enter a term to search.", "CSVSweep", "Icon!")
        return
    }
    if CsvFiles.Length = 0 {
        MsgBox("Please load CSV files first.", "CSVSweep", "Icon!")
        return
    }

    thisGui := ctrl.Gui
    caseSensitive := thisGui["CaseSensitive"].Value
    fuzzyEnabled := thisGui["FuzzySearch"].Value

    ; Reset results
    Results := []
    MaxCols := 0
    seenRows := Map()

    totalFiles := CsvFiles.Length
    skippedFiles := []

    for idx, filePath in CsvFiles {
        fileName := ""
        SplitPath(filePath, &fileName)
        SB.SetText((fuzzyEnabled ? "Fuzzy searching " : "Searching ") idx "/" totalFiles ": " fileName)

        rows := ""
        try {
            rows := ReadCSVFile(filePath)
        } catch as err {
            skippedFiles.Push(fileName ": " err.Message)
            continue
        }

        for rowIdx, row in rows {
            if row.Length > MaxCols
                MaxCols := row.Length

            rowMatched := false
            for cellText in row {
                isMatch := fuzzyEnabled
                    ? FuzzyMatch(cellText, searchTerm, caseSensitive)
                    : InStr(cellText, searchTerm, caseSensitive)
                if isMatch {
                    rowMatched := true
                    break
                }
            }

            if rowMatched {
                key := filePath "|" rowIdx
                if !seenRows.Has(key) {
                    seenRows[key] := true
                    rowData := [fileName]
                    for cellText in row
                        rowData.Push(cellText)
                    Results.Push(rowData)
                }
            }
        }
    }

    ViewMode := "results"
    BtnToggleView.Text := "View List"
    BtnAddToList.Text := "Add to List"
    ShowResults()

    if skippedFiles.Length > 0 {
        msg := "Could not read " skippedFiles.Length " file(s):`n"
        for f in skippedFiles
            msg .= "`n  - " f
        MsgBox(msg, "CSVSweep", "Iconi")
    }
}

; ============================================================
; ListView Population
; ============================================================

MaxDataCols(rows) {
    maxCols := 0
    for row in rows
        if row.Length > maxCols
            maxCols := row.Length
    return maxCols > 0 ? maxCols - 1 : 0
}

PopulateListView(rows, maxCols) {
    global LV

    LV.Opt("-Redraw")
    LV.Delete()

    ; Delete existing columns and rebuild
    while LV.GetCount("Col") > 0
        LV.DeleteCol(1)

    ; Add columns
    LV.InsertCol(1,, "File")
    loop maxCols
        LV.InsertCol(A_Index + 1,, "Col " A_Index)

    ; Add rows
    for row in rows {
        cols := []
        loop maxCols + 1 {
            if A_Index <= row.Length
                cols.Push(row[A_Index])
            else
                cols.Push("")
        }
        LV.Add("", cols*)
    }

    ; Auto-size columns
    LV.ModifyCol(1, 150)
    loop maxCols {
        LV.ModifyCol(A_Index + 1, "AutoHdr")
    }

    LV.Opt("+Redraw")
}

ShowResults() {
    global Results, MaxCols, SB

    PopulateListView(Results, MaxCols)
    SB.SetText(Results.Length " row(s) found")
}

ShowListView() {
    global SelectedList, SB

    PopulateListView(SelectedList, MaxDataCols(SelectedList))
    SB.SetText(SelectedList.Length " row(s) in list")
}

ToggleView(*) {
    global ViewMode, BtnToggleView, BtnAddToList

    if ViewMode = "results" {
        ViewMode := "list"
        BtnToggleView.Text := "View Results"
        BtnAddToList.Text := "Remove Selected"
        ShowListView()
    } else {
        ViewMode := "results"
        BtnToggleView.Text := "View List"
        BtnAddToList.Text := "Add to List"
        ShowResults()
    }
}

; ============================================================
; Export
; ============================================================

CSVEscape(field) {
    if InStr(field, ",") || InStr(field, '"') || InStr(field, "`n") || InStr(field, "`r")
        return '"' StrReplace(field, '"', '""') '"'
    return field
}

JoinCSVRow(fields) {
    line := ""
    for idx, field in fields {
        if idx > 1
            line .= ","
        line .= CSVEscape(field)
    }
    return line
}

ExportList(ctrl, *) {
    global SelectedList, SB

    if SelectedList.Length = 0 {
        MsgBox("No rows in list to export. Select rows and click 'Add to List' first.", "CSVSweep", "Icon!")
        return
    }

    savePath := FileSelect("S16",, "Save List As", "CSV Files (*.csv)")
    if !savePath
        return

    if !InStr(savePath, ".csv")
        savePath .= ".csv"

    SB.SetText("Exporting...")

    try {
        maxCols := MaxDataCols(SelectedList)

        headerCols := ["File"]
        loop maxCols
            headerCols.Push("Col " A_Index)

        text := JoinCSVRow(headerCols) "`r`n"

        for row in SelectedList {
            padded := []
            loop maxCols + 1
                padded.Push(A_Index <= row.Length ? row[A_Index] : "")
            text .= JoinCSVRow(padded) "`r`n"
        }

        if FileExist(savePath)
            FileDelete(savePath)
        FileAppend(text, savePath, "UTF-8")

        SB.SetText("Exported " SelectedList.Length " row(s)")
        MsgBox("List exported to:`n" savePath, "CSVSweep", "Iconi")
    } catch as err {
        MsgBox("Export failed:`n" err.Message, "CSVSweep", "Icon!")
        SB.SetText("Export failed")
    }
}

; ============================================================
; Selected List
; ============================================================

RowKey(cells) {
    key := ""
    for idx, c in cells
        key .= (idx > 1 ? Chr(1) : "") c
    return key
}

GetSelectedRows() {
    global LV

    numCols := LV.GetCount("Col")
    rows := []
    rowNum := 0
    while (rowNum := LV.GetNext(rowNum)) {
        cells := []
        loop numCols
            cells.Push(LV.GetText(rowNum, A_Index))
        rows.Push(cells)
    }
    return rows
}

UpdateListCountText() {
    global SelectedList, ListCountText
    ListCountText.Value := "List: " SelectedList.Length " row(s)"
}

RebuildSelectedKeys() {
    global SelectedList, SelectedKeys
    SelectedKeys := Map()
    for row in SelectedList
        SelectedKeys[RowKey(row)] := true
}

PushUndoSnapshot() {
    global UndoStack, RedoStack, SelectedList
    UndoStack.Push(SelectedList.Clone())
    RedoStack := []
}

SaveListToDisk() {
    global SelectedList, ListFilePath

    text := ""
    for row in SelectedList
        text .= JoinCSVRow(row) "`r`n"

    try {
        if FileExist(ListFilePath)
            FileDelete(ListFilePath)
        if text != ""
            FileAppend(text, ListFilePath, "UTF-8")
    }
}

LoadListFromDisk() {
    global SelectedList, SelectedKeys, ListFilePath

    if !FileExist(ListFilePath)
        return

    try {
        text := FileRead(ListFilePath, "UTF-8")
    } catch {
        return
    }

    for row in ParseCSV(text) {
        if !row.Length
            continue
        key := RowKey(row)
        if !SelectedKeys.Has(key) {
            SelectedKeys[key] := true
            SelectedList.Push(row)
        }
    }
}

AddOrRemoveSelected(*) {
    global ViewMode
    if ViewMode = "list"
        RemoveSelectedFromList()
    else
        AddSelectedToList()
}

DeleteSelected(*) {
    global ViewMode
    if ViewMode = "list"
        RemoveSelectedFromList()
}

AddSelectedToList(*) {
    global SelectedList, SelectedKeys, SB

    selected := GetSelectedRows()
    if !selected.Length {
        SB.SetText("No rows selected")
        return
    }

    newRows := []
    skipped := 0
    for cells in selected {
        if SelectedKeys.Has(RowKey(cells))
            skipped += 1
        else
            newRows.Push(cells)
    }

    if newRows.Length {
        PushUndoSnapshot()
        for cells in newRows {
            SelectedKeys[RowKey(cells)] := true
            SelectedList.Push(cells)
        }
        UpdateListCountText()
        SaveListToDisk()
    }

    SB.SetText(newRows.Length " new row(s) added" (skipped ? " (" skipped " duplicate skipped)" : "") " - " SelectedList.Length " total in list")
}

RemoveSelectedFromList(*) {
    global SelectedList, SelectedKeys, SB

    selected := GetSelectedRows()
    if !selected.Length {
        SB.SetText("No rows selected")
        return
    }

    removeKeys := Map()
    for cells in selected
        removeKeys[RowKey(cells)] := true

    kept := []
    for row in SelectedList
        if !removeKeys.Has(RowKey(row))
            kept.Push(row)

    removedCount := SelectedList.Length - kept.Length
    if !removedCount {
        SB.SetText("No matching row(s) in list")
        return
    }

    PushUndoSnapshot()
    SelectedList := kept
    RebuildSelectedKeys()

    UpdateListCountText()
    SaveListToDisk()
    ShowListView()
    SB.SetText(removedCount " row(s) removed - " SelectedList.Length " total in list")
}

ClearList(*) {
    global SelectedList, SelectedKeys, SB, ViewMode

    if !SelectedList.Length {
        SB.SetText("List already empty")
        return
    }

    PushUndoSnapshot()
    SelectedList := []
    SelectedKeys := Map()
    UpdateListCountText()
    SaveListToDisk()
    if ViewMode = "list"
        ShowListView()
    SB.SetText("List cleared")
}

Undo(*) {
    global UndoStack, RedoStack, SelectedList, SB, ViewMode

    if !UndoStack.Length {
        SB.SetText("Nothing to undo")
        return
    }

    RedoStack.Push(SelectedList.Clone())
    SelectedList := UndoStack.Pop()
    RebuildSelectedKeys()

    UpdateListCountText()
    SaveListToDisk()
    if ViewMode = "list"
        ShowListView()
    SB.SetText("Undo - " SelectedList.Length " row(s) in list")
}

Redo(*) {
    global UndoStack, RedoStack, SelectedList, SB, ViewMode

    if !RedoStack.Length {
        SB.SetText("Nothing to redo")
        return
    }

    UndoStack.Push(SelectedList.Clone())
    SelectedList := RedoStack.Pop()
    RebuildSelectedKeys()

    UpdateListCountText()
    SaveListToDisk()
    if ViewMode = "list"
        ShowListView()
    SB.SetText("Redo - " SelectedList.Length " row(s) in list")
}

; ============================================================
; Clipboard Copy
; ============================================================

TSVEscape(field) {
    if InStr(field, "`t") || InStr(field, '"') || InStr(field, "`n") || InStr(field, "`r")
        return '"' StrReplace(field, '"', '""') '"'
    return field
}

JoinTSVRow(fields) {
    line := ""
    for idx, field in fields {
        if idx > 1
            line .= "`t"
        line .= TSVEscape(field)
    }
    return line
}

JoinRows(lines) {
    text := ""
    for idx, line in lines
        text .= (idx > 1 ? "`r`n" : "") line
    return text
}

CopySelectedRows(*) {
    global SB

    selected := GetSelectedRows()
    if !selected.Length {
        SB.SetText("No rows selected")
        return
    }

    lines := []
    for cells in selected
        lines.Push(JoinTSVRow(cells))

    A_Clipboard := JoinRows(lines)
    SB.SetText(lines.Length " row(s) copied")
}

LVContextMenu(GuiCtrl, Item, IsRightClick, X, Y) {
    global Results, SelectedList, ViewMode

    if (ViewMode = "list" ? !SelectedList.Length : !Results.Length)
        return

    m := Menu()
    m.Add("Copy Selected Row(s)", (*) => CopySelectedRows())
    if ViewMode = "list"
        m.Add("Remove Selected from List", (*) => RemoveSelectedFromList())
    else
        m.Add("Add Selected to List", (*) => AddSelectedToList())
    m.Show()
}

; ============================================================
; Clear
; ============================================================

ClearAll(ctrl, *) {
    global CsvFiles, Results, MaxCols, LV, SB, FileCountText, SearchEdit, ViewMode

    CsvFiles := []
    Results := []
    MaxCols := 0

    ; Leave the grid alone if it's currently showing the list rather than
    ; search results - Clear only resets loaded files / search results.
    if ViewMode = "results" {
        LV.Opt("-Redraw")
        LV.Delete()
        while LV.GetCount("Col") > 0
            LV.DeleteCol(1)
        LV.InsertCol(1, 150, "File")
        LV.Opt("+Redraw")
    }

    FileCountText.Value := "No files loaded"
    SearchEdit.Value := ""
    SB.SetText("Ready")
}

; ============================================================
; Update hooks (the updater itself is under Updates below)
; ============================================================
; What would be cut off by CSVSweep closing, or "" when nothing is. The list is
; saved after every change, so only a running search counts.
UpdBusyWith() {
    return Searching ? "search" : ""
}

; Nothing new may start while the update downloads.
UpdLock(locked) {
    SB.Gui["BtnSearch"].Enabled := !locked
}

; "" puts the status bar back to its resting text.
UpdStatus(text) {
    SB.SetText(text = "" ? "Ready" : text)
}

; ============================================================================
;  Updates
; ============================================================================
; Ported from SnagDL; this section is the same in every app that has it; only
; UpdBusyWith, UpdLock and UpdStatus above it are written per app.
; A check runs at every start and asks the GitHub API for the latest release.
; An update downloads the matching asset, checks it against the release's
; SHA256SUMS.txt while the app is still open, and only then hands over to a
; helper that waits for the app to close, swaps it, and starts the new version.

; Help menu: Check for updates (renamed to Install <version> once one is found)
; and About. Call before the window is first shown.
UpdAddMenu(g) {
    global UpdMenu
    UpdMenu := Menu()
    UpdMenu.Add("&Check for updates...", (*) => UpdClicked())
    UpdMenu.Add()
    UpdMenu.Add("&About " AppName, (*) => UpdAbout())
    bar := MenuBar()
    bar.Add("&Help", UpdMenu)
    g.MenuBar := bar
}

UpdAbout() {
    if MsgBox(AppName " " AppVersion (A_IsCompiled ? "" : " (running as a script)")
        . "`n`nIncludes AutoHotkey v2, licensed under the GNU GPL v2. See THIRD-PARTY-NOTICES.txt in the"
        . " install folder or on the project page."
        . "`n`nhttps://github.com/" AppRepo "`n`nOpen the project page?", "About " AppName, "YesNo Iconi") = "Yes"
        Run("https://github.com/" AppRepo)
}

UpdClicked() {
    if UpdPID && ProcessExist(UpdPID) {
        MsgBox(AppName " is already downloading its update.", AppName, "Icon!")
        return
    }
    if UpdLatest != ""
        UpdOffer(true)
    else
        UpdCheck(true)
}

UpdCheck(manual) {
    global UpdCheckPID, UpdCheckManual

    if UpdCheckPID && ProcessExist(UpdCheckPID) {
        ; Asking from the menu during the start-up check takes over its reporting.
        UpdCheckManual := UpdCheckManual || manual
        return
    }

    scriptPath := UpdWriteScript(A_Temp "\" AppName "-update-check.ps1", UpdCheckScriptText())
    if scriptPath = ""
        return
    outPath := A_Temp "\" AppName "-update-check.txt"
    if FileExist(outPath)
        try FileDelete(outPath)

    cmd := 'cmd.exe /c ""powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "' scriptPath '"'
        . ' -Repo "' AppRepo '" -App "' AppName '" -Out "' outPath '" > nul 2>&1"'
    try {
        Run(cmd, A_Temp, "Hide", &pid)
    } catch as err {
        if manual
            MsgBox("Failed to start the update check: " err.Message, AppName, "IconX")
        return
    }

    UpdCheckPID := pid
    UpdCheckManual := manual
    if manual && UpdBusyWith() = ""
        UpdStatus("Checking for an update...")
    SetTimer(UpdPollCheck, 500)
}

UpdPollCheck() {
    global UpdCheckPID, UpdLatest, UpdLatestTag, UpdLatestPage

    if ProcessExist(UpdCheckPID)
        return
    SetTimer(UpdPollCheck, 0)
    UpdCheckPID := 0
    if UpdCheckManual && UpdBusyWith() = ""
        UpdStatus("")

    tag := "", page := "", errMsg := ""
    try {
        Loop Parse FileRead(A_Temp "\" AppName "-update-check.txt", "UTF-8"), "`n", "`r" {
            parts := StrSplit(A_LoopField, "|", , 2)
            if parts.Length < 2
                continue
            switch parts[1] {
                case "TAG": tag := parts[2]
                case "PAGE": page := parts[2]
                case "CHECK-ERR": errMsg := parts[2]
            }
        }
    } catch
        errMsg := "the check produced no output - is PowerShell blocked?"

    ; Tags are "v1.2.3"; anything that is not a plain version is not trusted.
    latest := RegExReplace(tag, "^[vV]")
    if errMsg = "" && !RegExMatch(latest, "^\d+(\.\d+){0,3}$")
        errMsg := "the latest release has an unexpected tag (" tag ")"

    if errMsg != "" {
        if UpdCheckManual
            MsgBox("Could not check for an update:`n" errMsg, AppName, "IconX")
        return
    }

    if VerCompare(latest, AppVersion) <= 0 {
        if UpdCheckManual
            MsgBox(AppName " " AppVersion " is the latest version.", AppName, "Iconi")
        return
    }

    UpdLatest := latest
    UpdLatestTag := tag
    UpdLatestPage := page
    try UpdMenu.Rename("1&", "&Install " AppName " " latest "...")
    UpdOffer(UpdCheckManual)
}

; The start-up check only asks while nothing is running, so it never pops up in
; the middle of a job; the Help menu still offers it afterwards.
UpdOffer(manual) {
    busy := UpdBusyWith()
    if busy != "" {
        if manual
            MsgBox(AppName " " UpdLatest " is available. Finish the current " busy
                . " first, then choose Help > Install " AppName " " UpdLatest ".", AppName, "Iconi")
        return
    }

    ; A script run by AutoHotkey has no exe to swap - it is usually a git
    ; checkout, so it gets pointed at the release instead.
    if !A_IsCompiled {
        if MsgBox(AppName " " UpdLatest " is available (this is " AppVersion ", running as a script).`n`n"
            . "Open the release page?", AppName, "YesNo Iconi") = "Yes"
            Run(UpdLatestPage != "" ? UpdLatestPage : "https://github.com/" AppRepo "/releases/latest")
        return
    }

    how := UpdIsInstalled() ? "runs its installer" : "replaces " AppName ".exe"
    if MsgBox(AppName " " UpdLatest " is available - you have " AppVersion ".`n`n"
        . "Update now? " AppName " downloads it, checks it, then closes, " how ", and reopens.",
        AppName, "YesNo Iconi") = "Yes"
        UpdStart()
}

; Installed copies go through the installer, so the uninstaller and its record
; stay in step; anything else is a portable copy and is swapped in place.
UpdIsInstalled() {
    try {
        loc := RegRead(InstallerKey, "InstallLocation")
        return RTrim(loc, "\") = A_ScriptDir
    }
    return false
}

UpdStart() {
    global UpdPID

    busy := UpdBusyWith()
    if busy != "" {
        MsgBox("Finish the current " busy " first.", AppName, "Icon!")
        return
    }

    scriptPath := UpdWriteScript(A_Temp "\" AppName "-self-update.ps1", UpdScriptText())
    if scriptPath = ""
        return

    mode := UpdIsInstalled() ? "installer" : "portable"
    cmd := 'cmd.exe /c ""powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "' scriptPath '"'
        . ' -Stage download -Mode ' mode ' -App "' AppName '" -Repo "' AppRepo '" -Tag "' UpdLatestTag '"'
        . ' -Work "' UpdWorkDir() '" > "' UpdLogPath() '" 2>&1"'
    try {
        Run(cmd, A_Temp, "Hide", &pid)
    } catch as err {
        MsgBox("Failed to start the update: " err.Message, AppName, "IconX")
        return
    }

    UpdPID := pid
    ; Nothing new may start: the app closes the moment the download is checked.
    UpdLock(true)
    UpdStatus("Downloading " AppName " " UpdLatest " - it closes and reopens by itself when ready...")
    SetTimer(UpdPollDownload, 500)
}

UpdPollDownload() {
    global UpdPID

    if ProcessExist(UpdPID)
        return
    ; A job that started during the download (a file dropped on the window, say)
    ; is let finish first, since the app closes next.
    if UpdBusyWith() != ""
        return
    SetTimer(UpdPollDownload, 0)
    UpdPID := 0

    logText := ""
    try logText := FileRead(UpdLogPath())
    ready := RegExMatch(logText, "m)^UPDATE-READY\|(.+?)\s*$", &m) ? m[1] : ""

    if ready = "" || !FileExist(ready) {
        UpdLock(false)
        UpdStatus("")
        errLine := RegExMatch(logText, "m)^ERROR: (.+?)\s*$", &e) ? e[1] : "the download stopped without saying why"
        MsgBox("The update was not applied - " AppName " " AppVersion " is unchanged.`n`n"
            . errLine "`n`nThe log is at " UpdLogPath(), AppName, "IconX")
        return
    }

    ; From here the helper carries on alone: it waits for this process to end,
    ; so the app must close right after starting it.
    mode := UpdIsInstalled() ? "installer" : "portable"
    cmd := 'cmd.exe /c ""powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "'
        . A_Temp '\' AppName '-self-update.ps1" -Stage apply -Mode ' mode ' -App "' AppName '"'
        . ' -File "' ready '" -Exe "' A_ScriptFullPath '" -AppPid ' ProcessExist()
        . ' -Work "' UpdWorkDir() '" >> "' UpdLogPath() '" 2>&1"'
    try {
        Run(cmd, A_Temp, "Hide")
    } catch as err {
        UpdLock(false)
        UpdStatus("")
        MsgBox("Failed to start the update: " err.Message, AppName, "IconX")
        return
    }
    ExitApp()
}

UpdLogPath() => A_Temp "\" AppName "-self-update.log"
UpdWorkDir() => A_Temp "\" AppName "-self-update"

UpdWriteScript(path, text) {
    try {
        if FileExist(path)
            FileDelete(path)
        FileAppend(text, path, "UTF-8")
    } catch as err {
        MsgBox("Could not write the helper script to " path ":`n" err.Message, AppName, "IconX")
        return ""
    }
    return path
}

UpdJoin(lines) {
    out := ""
    for line in lines
        out .= line "`n"
    return out
}

; The helper scripts are kept free of double quotes and backticks so they need
; no escaping here.
UpdCheckScriptText() {
    return UpdJoin([
        "param(",
        "    [Parameter(Mandatory = $true)][string]$Repo,",
        "    [Parameter(Mandatory = $true)][string]$App,",
        "    [Parameter(Mandatory = $true)][string]$Out",
        ")",
        "",
        "$ErrorActionPreference = 'Stop'",
        "$ProgressPreference = 'SilentlyContinue'",
        "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12",
        "$lines = @()",
        "try {",
        "    # releases/latest skips drafts and pre-releases, so only a published",
        "    # release is ever offered.",
        "    $r = Invoke-RestMethod -Uri ('https://api.github.com/repos/' + $Repo + '/releases/latest') -Headers @{ 'User-Agent' = $App } -TimeoutSec 20",
        "    $lines += 'TAG|' + $r.tag_name",
        "    $lines += 'PAGE|' + $r.html_url",
        "}",
        "catch { $lines += 'CHECK-ERR|' + ($_.Exception.Message -replace '[\r\n\|]', ' ') }",
        "[IO.File]::WriteAllText($Out, ($lines -join [char]10), (New-Object Text.UTF8Encoding $false))"
    ])
}

; One script, two stages. download: fetch the release asset for this kind of
; copy and check it against SHA256SUMS.txt, ending with UPDATE-READY|<file>.
; apply: wait for the app to exit, run the installer or swap the exe, restart it.
; If apply fails, the old copy is started again and the error shown, since the
; app itself is no longer open to show it.
UpdScriptText() {
    return UpdJoin([
        "param(",
        "    [Parameter(Mandatory = $true)][ValidateSet('download', 'apply')][string]$Stage,",
        "    [Parameter(Mandatory = $true)][ValidateSet('installer', 'portable')][string]$Mode,",
        "    [Parameter(Mandatory = $true)][string]$App,",
        "    [Parameter(Mandatory = $true)][string]$Work,",
        "    [string]$Repo = '',",
        "    [string]$Tag = '',",
        "    [string]$File = '',",
        "    [string]$Exe = '',",
        "    [int]$AppPid = 0",
        ")",
        "",
        "$ErrorActionPreference = 'Stop'",
        "$ProgressPreference = 'SilentlyContinue'",
        "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12",
        "$hdr = @{ 'User-Agent' = $App }",
        "",
        "if ($Stage -eq 'download') {",
        "    try {",
        "        $r = Invoke-RestMethod -Uri ('https://api.github.com/repos/' + $Repo + '/releases/tags/' + $Tag) -Headers $hdr -TimeoutSec 30",
        "        $name = [regex]::Escape($App)",
        "        $pattern = if ($Mode -eq 'installer') { '^' + $name + '-Setup-.+\.exe$' } else { '^' + $name + '\.exe$' }",
        "        $asset = $r.assets | Where-Object { $_.name -match $pattern } | Select-Object -First 1",
        "        if (-not $asset) { throw ('release ' + $Tag + ' has no ' + $Mode + ' download') }",
        "        $sums = $r.assets | Where-Object { $_.name -eq 'SHA256SUMS.txt' } | Select-Object -First 1",
        "        if (-not $sums) { throw ('release ' + $Tag + ' has no SHA256SUMS.txt to check the download against') }",
        "",
        "        if (Test-Path -LiteralPath $Work) { Remove-Item -LiteralPath $Work -Recurse -Force }",
        "        New-Item -ItemType Directory -Path $Work | Out-Null",
        "        $dl = Join-Path $Work $asset.name",
        "        $sumFile = Join-Path $Work 'SHA256SUMS.txt'",
        "",
        "        Write-Output ('Downloading ' + $asset.name + ' from ' + $Tag + ' ...')",
        "        Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $dl -Headers $hdr -UseBasicParsing",
        "        Invoke-WebRequest -Uri $sums.browser_download_url -OutFile $sumFile -Headers $hdr -UseBasicParsing",
        "",
        "        # sha256sum format: hash, two spaces (or space and *), file name.",
        "        $expected = ''",
        "        foreach ($line in Get-Content -LiteralPath $sumFile) {",
        "            $p = $line.Trim() -split '\s+', 2",
        "            if ($p.Count -eq 2 -and $p[1].TrimStart('*') -eq $asset.name) { $expected = $p[0].ToLowerInvariant() }",
        "        }",
        "        if (-not $expected) { throw ($asset.name + ' is not listed in SHA256SUMS.txt') }",
        "        $actual = (Get-FileHash -LiteralPath $dl -Algorithm SHA256).Hash.ToLowerInvariant()",
        "        if ($actual -ne $expected) { throw ('checksum mismatch for ' + $asset.name + ' - expected ' + $expected + ', got ' + $actual) }",
        "        Write-Output ('Checksum OK: ' + $actual)",
        "        Write-Output ('UPDATE-READY|' + $dl)",
        "    }",
        "    catch {",
        "        Write-Output ('ERROR: ' + $_.Exception.Message)",
        "        exit 1",
        "    }",
        "    exit 0",
        "}",
        "",
        "try {",
        "    Write-Output ('Waiting for ' + $App + ' to close ...')",
        "    try { Wait-Process -Id $AppPid -Timeout 30 -ErrorAction Stop } catch {}",
        "",
        "    if ($Mode -eq 'installer') {",
        "        # Setup reuses the folder and the shortcut choices of the install it",
        "        # upgrades; under /SILENT its own launch checkbox does not run.",
        "        Write-Output 'Running the installer ...'",
        "        $p = Start-Process -FilePath $File -ArgumentList '/SILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/NOCANCEL' -Wait -PassThru",
        "        if ($p.ExitCode -ne 0) { throw ('Setup exited with code ' + $p.ExitCode) }",
        "    }",
        "    else {",
        "        # The old exe is moved aside rather than overwritten, so a failed copy",
        "        # can put it back. Windows can hold it for a moment after exit.",
        "        $backup = $Exe + '.old'",
        "        if (Test-Path -LiteralPath $backup) { Remove-Item -LiteralPath $backup -Force }",
        "        $moved = $false",
        "        for ($i = 0; $i -lt 20 -and -not $moved; $i++) {",
        "            try { Move-Item -LiteralPath $Exe -Destination $backup -Force; $moved = $true }",
        "            catch { Start-Sleep -Milliseconds 500 }",
        "        }",
        "        if (-not $moved) { throw ($Exe + ' is still in use') }",
        "        try { Copy-Item -LiteralPath $File -Destination $Exe -Force }",
        "        catch {",
        "            if (Test-Path -LiteralPath $Exe) { Remove-Item -LiteralPath $Exe -Force }",
        "            Move-Item -LiteralPath $backup -Destination $Exe -Force",
        "            throw",
        "        }",
        "        Remove-Item -LiteralPath $backup -Force -ErrorAction SilentlyContinue",
        "    }",
        "",
        "    Write-Output ('Starting the new ' + $App + ' ...')",
        "    Start-Process -FilePath $Exe",
        "    try { Remove-Item -LiteralPath $Work -Recurse -Force -ErrorAction Stop } catch {}",
        "    Write-Output 'UPDATE-DONE'",
        "}",
        "catch {",
        "    $msg = $_.Exception.Message",
        "    Write-Output ('ERROR: ' + $msg)",
        "    if ($Exe -and (Test-Path -LiteralPath $Exe)) { Start-Process -FilePath $Exe }",
        "    Add-Type -AssemblyName System.Windows.Forms",
        "    [void][Windows.Forms.MessageBox]::Show(($App + ' could not update: ' + $msg + [Environment]::NewLine + [Environment]::NewLine + 'The log is at ' + (Join-Path $env:TEMP ($App + '-self-update.log'))), $App, 'OK', 'Error')",
        "    exit 1",
        "}"
    ])
}
