# Changelog

## 2.4

### Documentation and licensing

#### MIT license file added
- Added a `LICENSE` file (MIT) to the Markup reader project folder.
- Updated the user manual to include a dedicated **License** section and reference the local `LICENSE` file.

---

## 2.3

### PDF export: YAML metadata parse crash fixed

#### Bug fix
- Pandoc crashed with `"Error parsing YAML metadata ... could not find expected ':'"` when exporting
  certain Markdown files to PDF (or any other format).
- **Root cause:** no `--from` flag was passed to Pandoc, so it auto-detected the input as `markdown`.
  The `markdown` reader has the `yaml_metadata_block` extension enabled by default, which causes Pandoc
  to attempt YAML front-matter parsing on every file — even files that contain no YAML at all.
  Content such as heading levels, bullet lists or inline code could confuse the YAML parser and produce
  a fatal parse error, causing the export to fail with exit code 0 (no process error, but Pandoc output absent).
- **Fix:** both pandoc invocations (single-file export and tree export) now explicitly pass
  `--from markdown-yaml_metadata_block`, which uses the full Markdown dialect but disables the YAML
  metadata block extension. All Markdown content is converted as before; the only change is that
  YAML front matter is never parsed.

---

## 2.2

### Code quality and standards alignment

#### Comment-based help header
- Added a PowerShell comment-based help block (`.SYNOPSIS`, `.DESCRIPTION`, `.NOTES`, `.CREATOR`) at the top of the script, consistent with other scripts in the repository.

#### Silent packaged mode
- Added packaged-app detection so host-console messages are suppressed when `MarkdownReader` runs as a compiled `.exe`.
- Replaced all `Write-Host` calls with a new `Write-AppHostMessage` wrapper that uses `Write-Information` internally, keeping script-mode diagnostics without showing extra pop-ups or console noise in the executable.

#### Multi-root asset resolver
- Added `Get-AppAssetPath` helper that searches for installer assets (`.msi`, `.exe`) across `$PSScriptRoot`, the application startup path, the process directory and the current working directory in order.
  This ensures installer files are located correctly regardless of whether the script runs directly or as a packaged `.exe`.
- Replaced bare `Join-Path $PSScriptRoot` installer-path lookups with `Get-AppAssetPath` calls.

#### Function renames (approved verbs / singular nouns)
| Old name | New name |
|----------|----------|
| `Update-DependencyUi` | `Sync-DependencyUi` |
| `Scan-Folder` | `Invoke-MarkdownFolderScan` |
| `Open-DroppedMarkdownFiles` | `Open-DroppedMarkdownSet` |
| `New-StyledTextBox` | `Get-StyledTextBox` |
| `New-StyledButton` | `Get-StyledButton` |
| `New-RowLabel` | `Get-RowLabel` |
| `Set-StatusLabel` | `Write-StatusLabel` |

#### Bug fixes

##### Accidental button recreation in drag-and-drop handler
- `Open-DroppedMarkdownSet` contained a stray `Get-StyledButton` call that silently replaced the global `$pandocButton` reference with a new, unparented button every time files were dropped.
  The rogue line has been removed; the install button is now only created once during form initialisation.

##### Invalid base href in HTML preview
- The `<base href>` tag in the generated HTML preview used doubled single-quotes (`''`), producing malformed HTML that could cause relative links and stylesheets to resolve incorrectly.
  Fixed to use a single-quoted attribute value (`'`).

#### Reliability improvements
- Replaced two empty `catch {}` blocks (in the dependency resolution path) with `Write-AppHostMessage` diagnostic calls so errors are no longer silently swallowed.

#### Cleanup
- Removed unused signature variables (`$sigH`, `$sigV`, `$sigTL`, `$sigTR`, `$sigBL`, `$sigBR`, `$sigB`).
- Removed unused global variable `$GLB_scriptcontributer`.
- File re-saved as UTF-8 with BOM to comply with PSScriptAnalyzer encoding rules.
- PSScriptAnalyzer warning count reduced from 28 to 0.

---
## 2.1

### UI fixes

#### Export window language and layout
- All Dutch strings in `Show-ExportWindow` and `Show-TreeExportWindow` replaced with English:
  "Bezig met exporteren" → "Exporting...", "Klaar" → "Done", "geslaagd" → "completed",
  "mislukt" → "failed", "Opties" → "Args", "Pandoc werd niet gevonden" → "Pandoc not found",
  "Kan pandoc niet starten" → "Could not start pandoc".
- "Bestand openen" button renamed to "Open file".
- Fixed black rendering artifact on the "Open file" button: the status label width was reduced
  from 460 to 370 px so it no longer overlaps the button (which starts at x=390).

---

## 2.0

### Bug fixes

#### Format picker and single-file export buttons now work
- `Show-ExportWindow` was called by the **File to PDF** and **File export...** buttons but was never defined, causing both buttons to silently do nothing.
  The function has been added as a full single-file export window modelled after `Show-TreeExportWindow`.
- The export window shows pandoc path, input file, output path and arguments before starting.
- Pandoc stderr output is captured and shown line by line with colour coding (errors red, warnings orange, other output muted).
- On success the output path is shown in green and a **Bestand openen** button opens the exported file with its default application.
- On failure the exit code is shown in red.
- The progress bar runs as a marquee during export and fills on completion.
- Applied the same `WaitForExit(3000)` timeout fix to `Show-TreeExportWindow` for consistency.
- `Show-FormatPicker` was called by both **File export...** and **Tree export...** buttons but was also never defined.
  The function has been added as a styled listbox dialog listing all 11 supported output formats.
  Double-click or Enter confirms, Escape or Cancel dismisses. Returns a hashtable `{Fmt, Ext, Label}` or `$null`.
  The result is passed via `$pForm.Tag` to avoid PowerShell closure variable scoping issues.

---

## 1.8

### Bug fixes

#### Dependency installer hang fixed
- The monitoring timer in the installer window was never started after launching an installer process.
  As a result the installer ran and completed correctly in the background, but the script never detected this and the window hung indefinitely.
  Fixed by calling `$iTimer.Start()` immediately after a successful `Start-Process` call.
- Added `$iTimer.Stop()` + `return` in the catch block so a failed start does not fall through to `$iTimer.Start()`.
- Replaced `$st.Proc.WaitForExit()` (no timeout) with `$st.Proc.WaitForExit(3000)` to prevent a potential UI freeze on unexpected process handle states.
- Added `$st.Proc.Refresh()` before the `HasExited` check to ensure a fresh process state is read each timer tick.
- Removed a duplicate nested `if ($sinceHeartbeat -ge 5)` block that was a leftover copy-paste.

#### Pandoc detection improvements
- `Get-PandocExecutablePath` now checks the well-known per-user install path (`$env:LOCALAPPDATA\Pandoc\pandoc.exe`) and the per-machine path (`$env:ProgramFiles\Pandoc\pandoc.exe`) before falling back to PATH scanning and the registry.
  This ensures Pandoc is detected immediately after a per-user MSI install, even before the current PowerShell session PATH is refreshed.

#### Known issues documentation
- Added a **Known issues** section to the user manual describing the hang symptom, its cause, and the restart workaround for users on older versions.

---

## 1.7

### Dependency installer expansion

#### Combined dependency installer
- The toolbar install button is now renamed to **Deps installeren**.
- The button is only shown when **Pandoc** and **wkhtmltopdf/wkhtmltox** are both not installed.
- The button is also only shown when both installer files are present next to the script: pandoc.msi and wkhtmltox.exe.
- Clicking the button opens a single installation window that first installs **Pandoc** and then **wkhtmltox**.
- The same output window is reused for both installation steps, so the full dependency flow is visible in one place.

#### Dependency detection
- Pandoc detection continues to work via PATH or the Windows uninstall registry.
- wkhtmltopdf detection is now also supported via PATH or the Windows uninstall registry.
- Export button visibility and enabled state are now refreshed centrally through Update-DependencyUi.

#### PDF dependency guidance
- wkhtmltox is now treated as an installable PDF dependency alongside Pandoc for easier PDF export setup.
- User documentation now also includes dedicated MiKTeX guidance as an alternative LaTeX-based PDF path.

---

## 1.6

### Drag & Drop and export reliability

#### Export buttons and export execution
- The export buttons in the viewer header are now hosted in a dedicated top panel so they remain clickable above the embedded browser control.
- Export now resolves pandoc.exe via PATH or the Pandoc uninstall registry entry, so export can still work even when Pandoc is installed but not exposed on PATH.
- Single-file and tree export both launch the resolved pandoc.exe directly instead of relying on cmd /c pandoc ....
- When Pandoc cannot be resolved, the export windows now show a clear error instead of appearing to do nothing.

#### Drag & Drop improvements
- Dropped Markdown files are now added to the in-memory file collection and shown in the tree view.
- The tree is rebuilt immediately after drag-and-drop and the first dropped file opens automatically.
- Multiple .md files can now be dropped at once, as long as every dropped item is a Markdown file.
- When multiple files are dropped from related folders, the script determines a shared base path for the tree so the structure remains readable.
- The shared drop base path now uses [System.IO.Path]::GetDirectoryName(...), avoiding the Windows PowerShell Split-Path -LiteralPath -Parent parameter-set error at startup.

#### Viewer header behaviour
- The file info label and export buttons now sit in a dedicated header panel above the WebBrowser control.
- The viewer header is explicitly brought back to the front after the browser control is added, so the export buttons stay visible and clickable.
- Drag-and-drop remains available on the form, viewer panel and header area.

---

## 1.5

### Export redesign

#### Four export buttons
The two export buttons are replaced by four, located in the file info bar to the right of the filename:

| Button | Action |
|--------|--------|
| **File to PDF** | Exports the open file directly to PDF via Pandoc |
| **File export...** | Opens a format picker, then exports the open file |
| **Tree to PDF** | Exports every file in the scanned tree to PDF |
| **Tree export...** | Opens a format picker, then exports every file in the tree |

- File buttons are enabled when a file is open; Tree buttons are enabled after a successful scan.
- All four buttons are only visible when Pandoc is installed.

#### Format picker (Show-FormatPicker)
- A styled dialog listing 11 output formats supported by Pandoc:
  Word (.docx), OpenDocument (.odt), HTML (.html), EPUB (.epub), Rich Text (.rtf),
  Plain text (.txt), LaTeX (.tex), reStructuredText (.rst), AsciiDoc (.adoc), MediaWiki (.wiki), PDF (.pdf).
- Double-click or press Enter to confirm; Escape to cancel.
- A note reminds the user that PDF requires an external PDF engine.

#### Tree export (Show-TreeExportWindow)
- Processes all scanned .md files sequentially, one pandoc process at a time.
- Per-file progress: filename, OK/FOUT result and output path shown line by line.
- Progress bar tracks completed files (0 -> 100 %).
- Counter label shows N / total bestanden verwerkt in real time.
- Summary on completion: number of successes and failures.
- Output of each file lands next to its source file; datetime stamp appended if the target already exists.

#### Pandoc command
- All non-PDF formats now explicitly pass -t <format> to Pandoc to ensure correct output regardless of extension recognition.
- PDF uses extension-based inference (no -t flag), consistent with Pandoc's PDF pipeline.

---

## 1.4

### Export via Pandoc

#### Export PDF and Export Word buttons
- Two export buttons (**Export PDF** and **Export Word**) appear in the file info bar when Pandoc is installed.
- Buttons are disabled until a file is opened; they enable automatically when a file is loaded.
- If Pandoc is installed after using the **Pandoc installeren** button, the export buttons appear immediately without restarting the application.

#### Output file naming
- Exported file is saved in the same folder as the source .md file, with the same stem and the appropriate extension (.pdf or .docx).
- If a file with that name already exists, a datetime stamp (_yyyy-MM-dd_HH-mm-ss) is appended to prevent overwriting.

#### Export output window
- A styled output window shows the exact pandoc command being executed.
- Pandoc stderr output (warnings, errors) is captured and shown line by line in colour.
- A marquee progress bar runs during export; it fills on completion.
- On success: the full output path is shown in green and an **Bestand openen** button launches the file with its default application.
- On failure: the exit code is shown; PDF failures include a hint about required PDF engines (wkhtmltopdf / LaTeX) and a suggestion to export to Word first.

---

## 1.3

### Pandoc installer integration

#### Pandoc install button
- A **Pandoc installeren** button appears in the toolbar when pandoc.msi is present in the script folder but Pandoc is not yet installed on the system.
- The button is hidden automatically if Pandoc is already installed, or if no pandoc.msi is found next to the script.
- After a successful install the button disappears; after a failed install it stays visible so the user can try again.

#### Installation output window
- Clicking the button opens a separate styled output window that runs msiexec silently (/qn) in the background.
- A marquee progress bar runs during installation; it switches to a filled bar on completion.
- The MSI verbose log is tailed in real time - Action lines, warnings, errors and completion messages are shown in colour (white / orange / red / green).
- Exit code 1603 (insufficient privileges) triggers an extra hint to re-run as Administrator.
- The **Sluiten** button is disabled during installation and enabled once the process finishes.

---

## 1.2

### UX improvements

#### Auto-scan on browse
- Selecting a folder via the **Browse** button now immediately triggers a scan - no need to click **Scan** afterwards.
- The **Scan** button remains available for manually re-scanning (e.g. after typing a path directly).

---

## 1.1

### Security & rendering improvements

#### URL safety
- Links and images are now processed via Convert-MarkdownUrlToHtmlAttribute, which blocks unsafe URL schemes (e.g. javascript:, vbscript:); only http, https, mailto and file are allowed through.
- Images with a blocked or empty src are left as raw Markdown text instead of rendering a broken tag.
- Links with a blocked or empty href render as plain text instead of a dead anchor.
- HTML attribute values are now properly encoded via Convert-HtmlAttributeValue (handles &, <, >, ").

#### Relative image & link paths
- ConvertTo-MarkdownHtml accepts a DocumentBasePath parameter and injects a <base href> tag pointing to the document's own folder, so relative images and links resolve correctly when the HTML is loaded from the temp file.

#### Search filter
- Search query is now escaped with WildcardPattern::Escape before matching, preventing special characters ([, ], *, ?) in filenames from breaking the filter.
- Matching is explicitly case-insensitive via WildcardOptions::IgnoreCase.

---

## 1.0

### Initial release

#### Folder scanning & tree view
- Browse to any root folder via the **Browse** button or by typing a path directly and pressing Enter.
- **Scan** button discovers all .md files recursively through all subfolders.
- Tree view auto-categorises files by folder structure: each subfolder becomes a collapsible node.
- Root node shown in accent blue, folder nodes in orange, file nodes in the default text colour.
- Tree expands fully after every scan.

#### Live search / filter
- Search box above the tree filters file nodes by filename in real time as you type.
- Placeholder text Search files... shown when the box is empty; cleared automatically on focus.
- Filter rebuilds the tree from the cached file list - no re-scan needed.

#### Markdown rendering
- Selected file is converted to a full HTML document and displayed in an embedded WebBrowser control.
- Dark CSS theme (#1E1E2E background, #89B4FA headings, #A6E3A1 code blocks) matches the application colour scheme.
- Supports: ATX headers (H1-H6), setext headers, bold, italic, bold+italic, strikethrough, inline code, fenced code blocks (   and ~~~), unordered lists, ordered lists, blockquotes, tables with header row detection, horizontal rules, links, images.
- Inline code spans are extracted before HTML-encoding to prevent double-escaping.
- HTML written to a temporary file so the WebBrowser renders UTF-8 correctly; temp file is deleted on form close.
- IE11 browser emulation registry key (FEATURE_BROWSER_EMULATION = 11001) set at startup for proper CSS rendering.

#### Drag & Drop
- Any single .md file can be dropped anywhere on the form or viewer panel.
- File info bar highlights in accent blue during a valid drag-over; reverts on drop or leave.

#### File info bar
- Shows the filename, file size (KB), last-modified date and full directory path of the currently open file.
- Displays a welcome message with a feature overview on first launch.

#### Welcome page
- On startup, the viewer shows a built-in welcome document listing all supported Markdown elements in a table.

#### Decoster.tech signature
- Dark theme colours, Segoe UI / Consolas / Lucida Console fonts.
- DECOSTER.TECH box-drawing signature block in the footer.


