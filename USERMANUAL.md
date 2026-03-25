# Markdown Reader - User Manual

**Version:** 2.3
**Last updated:** 25/03/2026

## Overview

Markdown Reader is a PowerShell GUI application for browsing, reading and exporting Markdown (.md) files.
It can scan folders recursively, render Markdown in a built-in viewer, accept drag-and-drop input, export a single file or a full tree through Pandoc, and help install the required export dependencies from the script folder.

### Project repository

- GitHub: https://github.com/hansdeco/Markdown_Reader

---

## Getting started

### Starting the application

Run the script from PowerShell:
    .\\MarkdownReader.ps1

Or right-click the file in Explorer and choose **Run with PowerShell**.

On first launch the viewer shows a welcome page with a summary of supported Markdown elements.

---

## Main interface

| Area | Description |
|------|-------------|
| Toolbar | Folder path, browse button, scan button, optional dependency installer button |
| Tree view | Markdown files organised by folder structure |
| Search box | Live filename filter above the tree |
| Viewer header | File info plus export buttons |
| Viewer | Rendered Markdown preview |
| Status bar | Ready, warning, success and error messages |

> The **Deps installeren** button only appears when both Pandoc and wkhtmltopdf/wkhtmltox are missing and both installer files are present next to the script.

---

## Opening Markdown files

### Option 1: browse and scan a folder

1. Click **Browse...**.
2. Select a folder.
3. The script scans that folder and all subfolders.
4. Click a file in the tree to open it.

### Option 2: type a path manually

1. Enter or paste a folder path in the **Folder** box.
2. Press **Enter**.
3. The folder is scanned immediately.

### Option 3: drag and drop files

1. Select one or more .md files in Explorer.
2. Drop them on the form, viewer area or viewer header.
3. The first file opens immediately.
4. All dropped Markdown files are added to the tree view.

Notes:
- All dropped items must be .md files.
- Multiple Markdown files can be dropped at once.
- If the dropped files share a common parent folder, the tree uses that shared base path.
- If only one file is dropped, the tree will contain that single file context.
- The shared drop path logic is compatible with Windows PowerShell and no longer depends on Split-Path -LiteralPath ... -Parent.

---

## Tree view and search

### Tree view

The tree shows the active Markdown collection.
That collection can come from:
- a full folder scan
- a drag-and-drop action

Colour usage:

| Colour | Meaning |
|--------|---------|
| Blue | Root node |
| Orange | Folder node |
| Light text | Markdown file |

### Search

The **Search files...** box filters the current tree in real time.

Behaviour:
- matching is case-insensitive
- special wildcard characters are escaped safely
- clearing the search restores the full current tree without a new scan

---

## Exporting files

The viewer header can show up to four export buttons.
The header is forced above the embedded browser control so the buttons remain visible and clickable after opening or dropping files.

| Button | Result | Visibility rule |
|--------|--------|-----------------|
| **File to PDF** | Exports the currently open file to PDF | Visible only when **Pandoc** and a **PDF engine** are both available |
| **File export...** | Lets you choose another output format for the currently open file | Visible when **Pandoc** is available |
| **Tree to PDF** | Exports every file in the current tree to PDF | Visible only when **Pandoc** and a **PDF engine** are both available |
| **Tree export...** | Lets you choose another output format for the full current tree | Visible when **Pandoc** is available |

### Why some export buttons may be visible while PDF buttons are hidden

This is expected behaviour.
If **Pandoc** is installed but no PDF engine is installed yet:
- **File export...** and **Tree export...** remain visible
- **File to PDF** and **Tree to PDF** stay hidden

Reason:
- non-PDF export formats such as Word, HTML, EPUB or RTF only need **Pandoc**
- PDF export needs **Pandoc** plus a PDF engine such as **wkhtmltox** or **MiKTeX**

### Supported export formats

The format picker supports:
- PDF
- Word (.docx)
- OpenDocument (.odt)
- HTML
- EPUB
- RTF
- plain text
- LaTeX
- reStructuredText
- AsciiDoc
- MediaWiki

### Export behaviour

- Output files are written next to the source Markdown file.
- Existing output names are protected with a timestamp suffix.
- Single-file export opens a progress window with stderr feedback.
- Tree export processes files sequentially and shows per-file progress.
- The **Bestand openen** button appears after a successful single-file export.
- Pandoc is always invoked with `--from markdown-yaml_metadata_block` to prevent spurious YAML
  parse errors on Markdown files that contain no YAML front matter *(fixed in v2.3)*.

### Pandoc requirements

Markdown Reader can resolve Pandoc in two ways:
- via PATH
- via the Windows uninstall registry when Pandoc is installed locally but not on PATH

If Pandoc cannot be resolved, export windows show a clear error message.

### PDF note

PDF export still requires an external PDF engine such as:
- wkhtmltopdf / wkhtmltox
- MiKTeX
- TeX Live

Without a PDF engine, other formats like Word or HTML are usually the better fallback.

---

## License

This project is distributed under the MIT License.
See the `LICENSE` file in the same folder as `MarkdownReader.ps1` for the full text.

---

## Dependency installation via the GUI

Markdown Reader can assist with installing the export dependencies below from the script folder:
- Pandoc
- one PDF engine: **wkhtmltox** or **MiKTeX**

The toolbar button is called **Deps installeren**.
Its label can also change to **Pandoc installeren** or **PDF engine installeren**, depending on what is still missing.

### When the button is shown

The button is visible when at least one missing dependency has a matching installer next to the script:
- **Pandoc** is missing and `pandoc.msi` exists next to the script
- a PDF engine is missing and either `wkhtmltox.exe` or `miktex.exe` exists next to the script

A PDF engine counts as available when Markdown Reader detects one of these:
- wkhtmltopdf / wkhtmltox
- MiKTeX

### Installation flow

1. Click the dependency install button.
2. A single installation window opens.
3. If **Pandoc** is missing and `pandoc.msi` is present, the script installs Pandoc first.
4. If no PDF engine is installed yet, the script then installs one PDF engine from the same window.
5. The current preference order is `wkhtmltox.exe` first, then `miktex.exe` if `wkhtmltox.exe` is not present.
6. The same output window is reused for the full sequence.

### Required files next to the script

Recommended file placement:

    Markup reader\
        MarkdownReader.ps1
        LICENSE
        pandoc.msi
        wkhtmltox.exe
        miktex.exe
        CHANGELOG.md
        USERMANUAL.md

Important filename expectations:
- Pandoc installer: `pandoc.msi`
- wkhtmltox installer: `wkhtmltox.exe`
- MiKTeX installer: `miktex.exe`

The script expects these filenames explicitly.
If the files are renamed, the built-in installer button will not detect them.

### Pandoc installer notes

- Pandoc is installed through `msiexec`.
- The installation window shows MSI activity and status updates.
- If the installer fails with exit code 1603, administrator rights are usually required.

### wkhtmltox installer notes

- The script can start `wkhtmltox.exe` after Pandoc succeeds, or directly if only the PDF engine is missing.
- The current installer flow assumes the wkhtmltox installer supports the silent switch `/S`.
- If your specific wkhtmltox installer uses another silent switch, the script will need a small adjustment.
- The installer file must be named exactly `wkhtmltox.exe`.

### MiKTeX installer notes

- The script can use `miktex.exe` as an alternative PDF-engine installer when no PDF engine is installed yet.
- MiKTeX is only selected automatically when `wkhtmltox.exe` is not available beside the script.
- The current installer flow starts MiKTeX with the silent argument `--unattended`.
- The installer file must be named exactly `miktex.exe`.

---

## Pandoc reference

### What is Pandoc?

Pandoc is a universal document converter created by John MacFarlane.
It is used by Markdown Reader to convert Markdown to formats such as Word, HTML, EPUB and PDF.

| Resource | Link |
|----------|------|
| Official website | https://pandoc.org |
| Documentation / User Guide | https://pandoc.org/MANUAL.html |
| Installation instructions | https://pandoc.org/installing.html |
| GitHub repository | https://github.com/jgm/pandoc |
| GitHub releases | https://github.com/jgm/pandoc/releases |
|
| License | GNU GPL v2 |

### Pandoc installer expected by this script

Markdown Reader expects the Windows MSI installer to be placed next to the script and named exactly pandoc.msi.

---

## wkhtmltox reference

### What is wkhtmltox?

wkhtmltox is a toolkit that includes wkhtmltopdf, a utility that converts HTML to PDF using the Qt WebKit rendering engine.
In the context of Markdown Reader, it is one of the practical PDF-engine options that can help Pandoc produce PDF output.

| Resource | Link |
|----------|------|
| Official website | https://wkhtmltopdf.org |
| Downloads / installer information | https://wkhtmltopdf.org/downloads.html |
| Source repository | https://github.com/wkhtmltopdf/wkhtmltopdf |

### Installer expected by this script

Markdown Reader expects the wkhtmltox installer to be placed next to the script and named exactly `wkhtmltox.exe`.
This filename is checked explicitly by the dependency button logic.

---

## MiKTeX reference

### What is MiKTeX?

MiKTeX is a modern TeX/LaTeX distribution for Windows, macOS and Linux.
For Markdown Reader users, MiKTeX is relevant because Pandoc can use a LaTeX engine from MiKTeX to generate PDF output.

If you prefer a LaTeX-based PDF workflow instead of wkhtmltopdf, MiKTeX is one of the strongest options on Windows.

| Resource | Link |
|----------|------|
| Official website | https://miktex.org |
| Download page | https://miktex.org/download |
| Documentation | https://miktex.org/docs |
| Package manager docs | https://miktex.org/howto/install-miktex |
| GitHub organization | https://github.com/MiKTeX |

### Why you might choose MiKTeX

- Better fit for LaTeX-driven PDF generation.
- Strong option when you want high-quality typographic PDF output.
- Useful when Pandoc templates or LaTeX packages are part of your workflow.

### Notes for Markdown Reader

- MiKTeX is treated as a valid PDF engine by the export button logic.
- The built-in installer can also use MiKTeX when `miktex.exe` is present next to the script and no PDF engine is installed yet.
- If both `wkhtmltox.exe` and `miktex.exe` are present, the current installer flow prefers `wkhtmltox.exe` first.
- The expected installer filename is explicitly `miktex.exe`.
- If PDF export fails because no PDF engine is found, installing MiKTeX is still a valid next step.

---

## Markdown support

The viewer supports common Markdown features such as:
- ATX headings (# to ######)
- setext headings
- bold, italic and bold+italic
- strikethrough
- inline code
- fenced code blocks
- ordered and unordered lists
- blockquotes
- tables
- horizontal rules
- links
- images

Security and rendering notes:
- relative links and images resolve relative to the opened file location
- unsafe URL schemes such as javascript: are blocked
- HTML attribute values are encoded before rendering

---

## Status colours

| Colour | Meaning |
|--------|---------|
| Grey | Informational |
| Green | Success |
| Orange | Warning |
| Red | Error |

---

## Strengths

- Fast, lightweight GUI for local Markdown browsing without requiring a full editor.
- Clear folder-based tree view and live search for documentation sets.
- Safe rendering improvements for links and image attributes.
- Relative links and images work correctly from the source file location.
- Drag-and-drop supports one or more Markdown files and immediately updates the tree.
- Export flow is integrated directly in the viewer and no longer depends only on PATH detection for Pandoc.
- The dependency installer now covers both Pandoc and wkhtmltox in one guided flow.
- Tree export is useful for converting a whole documentation set in one run.

---

## Weaknesses

- The viewer still relies on the legacy System.Windows.Forms.WebBrowser control, which is based on old Internet Explorer technology.
- Markdown support is practical but not full CommonMark or GitHub-Flavored Markdown parity.
- PDF export still depends on an extra PDF engine outside Pandoc itself.
- Drag-and-drop only accepts .md files; folders and mixed selections are intentionally rejected.
- Large documentation trees may still feel heavy because scanning, rendering and tree building all happen on the UI thread.
- The current export logic writes output beside the source files, which may not always be the desired destination.
- The built-in dependency installer does not currently install MiKTeX.
- The wkhtmltox installer flow assumes a /S silent switch, which may vary by installer build.

---

## Known issues

### Dependency installer window hangs after installation completes

**Affects:** Windows computers where the current PowerShell session PATH was not yet updated by a previous installer.

**Symptom:**
The installer window stays open and appears stuck, even though the dependency was successfully installed in the background.
The progress bar keeps spinning and the window does not advance to the next step or close automatically.

**Cause (fixed in v1.8):**
The monitoring timer that polls the installer process was never started after launching the installer.
As a result the installer ran and completed in the background, but the script never detected this and kept waiting indefinitely.
This has been resolved.

**Workaround:**
1. Close the stuck installer window using the **Close** button (it becomes active after the installation finishes).
   If the Close button is not yet active, wait a few more seconds.
2. Close the Markdown Reader script completely.
3. Restart the script.
4. On restart the newly installed dependency is detected automatically.
5. If a second dependency is still missing, the **Install deps** button reappears.
   Click it to install the remaining dependency.
6. Repeat steps 2 to 5 once more if the second dependency also causes a hang.
   Each restart picks up what was installed in the previous run.

**Note:** Two restarts at most are needed in the worst case (one per dependency).
After both dependencies are installed and detected, the export buttons appear and everything works normally.

---

## Notes

- The script creates a temporary HTML file in the system temp folder while viewing a file.
- A browser emulation registry key is written under HKCU for better rendering in the embedded browser control.
- Basic viewing works without Pandoc; Pandoc is only required for export.
- PDF export quality and requirements depend on the selected PDF engine.

---

## Third-party acknowledgement

### Pandoc

Markdown Reader offers optional integration with **Pandoc**, the open-source document converter by John MacFarlane.

| Item | Value |
|------|-------|
| Website | https://pandoc.org |
| Repository | https://github.com/jgm/pandoc |
| License | GNU GPL v2 |

Pandoc is not bundled into the script itself and remains subject to its own license and release terms.

### wkhtmltox

Markdown Reader can also use **wkhtmltox** and its `wkhtmltopdf` component as a PDF engine for Pandoc-based PDF export.

| Item | Value |
|------|-------|
| Website | https://wkhtmltopdf.org |
| Downloads | https://wkhtmltopdf.org/downloads.html |
| Repository | https://github.com/wkhtmltopdf/wkhtmltopdf |

wkhtmltox is not bundled into the script itself and remains subject to its own license and release terms.

### MiKTeX

Markdown Reader documentation also refers to **MiKTeX** as an optional PDF-engine path for Pandoc-based PDF export.

| Item | Value |
|------|-------|
| Website | https://miktex.org |
| Documentation | https://miktex.org/docs |
| GitHub | https://github.com/MiKTeX |

MiKTeX is not bundled into the script itself and remains subject to its own license and release terms.

---

## Signature

```scripting@decoster.tech
╔════════════════════════════════════════════╗
║  ██ ██  WRITTEN DESIGNED BY DECOSTER.TECH  ║
║  █████                                      ║
╚══██ ██══════════════════════════════════════╝
    ██ ██ans
```
