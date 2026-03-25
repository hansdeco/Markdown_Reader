# Markdown Reader

PowerShell WinForms tool to browse, preview and export Markdown files from a folder tree or drag-and-drop selection.

## Features

- Folder scan with recursive Markdown file discovery
- Built-in Markdown preview in a GUI viewer
- Drag-and-drop support for one or more `.md` files
- Live filename filter for the current tree
- Single-file and full-tree export through Pandoc
- Optional dependency install flow for Pandoc and a PDF engine
- Works as script and packaged executable

## Quick Start

1. Open PowerShell 5.1 or later.
2. Run `MarkdownReader.ps1`.
3. Browse to a folder with Markdown files, or drag `.md` files onto the window.
4. Select a file in the tree to preview it.
5. Use the export buttons when Pandoc is available.

## Requirements

- Windows (WinForms)
- PowerShell 5.1 or later
- Pandoc for export features
- A PDF engine such as `wkhtmltox` or MiKTeX for PDF export

## Repository Contents

- `MarkdownReader.ps1`: Main GUI script
- `USERMANUAL.md`: Full documentation
- `CHANGELOG.md`: Version history
- `LICENSE`: MIT license
- Image, icon and installer assets

## Documentation

- User manual: [USERMANUAL.md](USERMANUAL.md)
- Changelog: [CHANGELOG.md](CHANGELOG.md)
- License: [LICENSE](LICENSE)
- Contributing: [CONTRIBUTING.md](CONTRIBUTING.md)
- Security: [SECURITY.md](SECURITY.md)

## Public Repo

- GitHub: <https://github.com/hansdeco/Markdown_Reader>

## Contributing

Issues and pull requests are welcome.