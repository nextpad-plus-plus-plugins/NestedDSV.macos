# Nested DSV Viewer for Nextpad++ (macOS)

Make delimited files with several record types readable: header, detail and
trailer lines (or any other mix, one record per line, identified by how the
line starts) get their fields coloured per record type, the panel tells you
which record and field the cursor is in, and you can jump between fields,
copy or paste a whole field, fold record blocks and pull fields out into a
report.

macOS port of [NestedDSV](https://github.com/shriprem/NestedDSV) v1.1.0.1 by
Shridhar Kumar (GPL-3.0, pinned `89608e3`). The viewer engine, the
configuration format and every dialog follow upstream method for method, so
the upstream documentation (linked from the ⓘ buttons) applies as written.
Configuration files are interchangeable with the Windows plugin.

## Use

Open the panel with **Plugins → Nested DSV Viewer → Show Nested DSV Viewer
Panel** (⌃⌥N) or the toolbar button, then pick a *File Type* (or let
*Auto-detect File Type* pick it).

| Command | Shortcut | |
|---|---|---|
| Show Nested DSV Viewer Panel | ⌃⌥N | Toggle the docked panel |
| Configure File Types | | File Type Metadata Editor: file types and their delimiter, record types, field labels |
| Configure Color Themes | | Viewer Theme Editor |
| Jump to Field | ⌃⌥J | Pick a field of the current record |
| Hop to Left / Right edge of the Field | ⌃⌥← / ⌃⌥→ | Field-by-field caret moves |
| Field Copy / Field Paste | ⌃⌥, / ⌃⌥. | Copy a field / replace it with the clipboard |
| Data Extraction | | Prefix + field + suffix line items (reusable templates) into a new tab |
| Sample Data Files | | Eight samples: Apollo missions, planets and moons, geological regions, Linnaeus taxonomy — each with two delimiters (pipe, caret, Unit Separator, comma, `::`, tilde) |

Delimiters: comma, pipe, tab, semicolon, colon, tilde, caret, Unit Separator
(ASCII 31), `||` and `::`; any other string can be set as `Delimiter=` in
`Viewer.ini`. The panel also has default-background and calltip options and
the *Folding* tools (Apply / Remove / Define fold structures, fold or unfold
by level, toggle the block at the caret). The “…” button lists the INI files
active for the current document.

Configuration lives in `~/Library/Application Support/Nextpad++/plugins/Config/NestedDSV/`
(`Viewer.ini`, `Themes.ini`, `FoldStructs.ini`, `FieldTypes.ini`,
`Extracts.ini`, `Preferences.ini`); every save keeps a timestamped copy in
`Backup/`.

## Differences from the Windows build

- **Shortcuts.** The host only wires chords that carry ⌘ or ⌃, so the
  Windows Alt chords become ⌃⌥ chords; Ctrl+F9 (show panel) becomes ⌃⌥N
  (F-keys need fn on Mac keyboards). The field chords are upstream's, the same
  as FWDataViz's: with both plugins installed the host keeps them for the one
  that loads first and leaves the other's menu-only (Windows resolves the
  clash the same way); reassign them in the Shortcut Mapper.
- **Lexed documents.** A lexer (a language or a User Defined Language)
  re-styles the text and rewrites fold levels on every pass, so upstream
  cannot visualize such files. This port switches a document it visualizes
  to *Normal Text*; *Clear* restores a built-in language.
- **Split view.** The other pane is restyled directly instead of switching
  views back and forth.
- Fixed upstream slips:
  - choosing a file type by hand now uses *that* type's delimiter (upstream
    keeps the delimiter of the first type the document had, or none);
  - saving the File Type editor regenerates the codes of the shipped types
    (`…_(PIPE)` → `…_PIPE`); fold structures and open documents now follow
    the new codes (upstream's regex match left fold structures on the old
    codes, so automatic folding stopped);
  - Hop on a blank or unknown line no longer sends the caret to the start of
    the document; hopping into a field the line doesn't have no longer jumps
    to the line start;
  - Data Extraction no longer copies the line's first character for a field
    the line doesn't have, extracts an empty last field as empty, and no
    longer returns the whole line for an empty first field;
  - the delimiter label reads “File Type - Delimiter:” (upstream's string
    says “Records Terminator”).
- Field Paste is a single undo step. A delimiter set by hand in the INI file
  is shown next to “Manually entered delimiter”.
- The theme swatches are drawn inside the Styles list; colours use native
  colour wells next to the upstream (BGR) hex values.

## Layout

- `src/core/` — portable C++17, no AppKit: `ConfigIO` (upstream, on an INI
  layer with the Win32 private-profile semantics), `VizEngine` (styling,
  cursor data, navigation, folding, extraction — upstream's method bodies),
  `ConfigModels` (load/serialize of the three editors), `Strings.hpp`
  (upstream `localization.h`, verbatim).
- `src/mac/` — the plugin: `PluginMain.mm` (menu, notifications),
  `NestedDSVPanel.mm` (the docked panel), one file per dialog, `MacUI.mm`
  (control helpers), `SelfTest.mm` (inert unless `NESTEDDSV_SELFTEST_SCRIPT`
  is set).
- `resources/` — the release's default INI files and sample data, byte for
  byte; `nesteddsv(_dark).png` toolbar icons from the upstream icon set.
- `tests/` — `ndsv_core_tests`: INI semantics, config round-trips against
  the shipped defaults, auto-detection of every sample, and the engine on an
  in-memory Scintilla document, with the golden taken from upstream's panel
  screenshot.

The macOS layer is shared in design with
[FWDataViz.macos](https://github.com/nextpad-plus-plus-plugins/FWDataViz.macos)
(upstream's two plugins share ~95% of their code).

## Build and test

```
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release && cmake --build build
ctest --test-dir build
cmake --install build      # ~/Library/Application Support/Nextpad++/plugins/NestedDSV
```

## Licence

GPL-3.0 (see LICENSE), © Shridhar Kumar; macOS port © 2026.
`doc/` keeps the upstream README and version history.
