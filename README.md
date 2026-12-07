<p align="center">
  <img src="screenshots/AppIcon.png" width="128" alt="ClipEditor icon">
</p>

<h1 align="center">ClipEditor</h1>

<p align="center">An editable clipboard history for the macOS menu bar, with a LaTeX formula editor and a notepad.</p>

<p align="center">
  <img src="screenshots/clipboard-library.png" width="32%" alt="Clipboard history">
  <img src="screenshots/latex-eq-editor.png" width="32%" alt="LaTeX formula editor">
  <img src="screenshots/notepad.png" width="32%" alt="Notepad">
</p>

## What it does

**History**
- Keeps the last 59 copies (formatted text and images), without duplicates.
- Each copy can be copied again or pasted straight into the previous app (Copy and Paste buttons). A single click just expands it.
- Rich text editor with undo/redo and one-click transformations: join lines, uppercase, lowercase, title case, remove formatting, clean up spaces and remove empty lines.
- Image editor: rotate, flip, crop, resize and extract text (OCR).
- Pin copies so they are not deleted.

**Formulas**
- LaTeX editor with live preview (KaTeX, works offline).
- Equation, align, gather, cases, array, matrices and similar environments. `tabular` and `eqnarray` are converted to `array` automatically.
- Formula list with thumbnails, search and pinning.
- Copy as LaTeX, image (PNG) or MathML.

**Notes**
- Multiple rich text notes with lists, search and automatic saving.
- Pin notes and copy them to the clipboard from the list.

**General**
- Everything is kept when you quit and reopen the app.
- Option to open at login.
- No network use, no accounts, no telemetry.

## Requirements

macOS 13 (Ventura) or later.

## Install

### Option 1: download the app

1. From the [Releases](../../releases) section, download `ClipEditor-universal.zip` (works on both Apple Silicon and Intel Macs).
2. Unzip it and drag `ClipEditor.app` to the Applications folder.
3. The app is not notarized by Apple, so macOS will block it the first time. To open it: System Settings, Privacy & Security, and click "Open Anyway" next to the ClipEditor notice. Alternatively, in Terminal:

       xattr -dr com.apple.quarantine /Applications/ClipEditor.app

### Option 2: build it yourself

You need the Xcode command line tools (`xcode-select --install`). You do not need to open Xcode.

    git clone https://github.com/lplaja/ClipEditor.git
    cd ClipEditor
    ./build.sh

This creates `ClipEditor.app` and opens it. With `./build.sh --universal` it also creates `ClipEditor-universal.zip`. You can also double-click `Build.command`.

## Permissions

- **Accessibility**: only for the Paste button, which simulates Cmd+V in the previous app. If you do not grant it, everything else works the same.
- **Pasteboard**: if macOS asks whether to allow ClipEditor to read the pasteboard from other apps, choose "Always Allow".

## Privacy

The history is stored on disk, unencrypted, in `~/Library/Application Support/ClipEditor/`. It contains whatever you have copied, so keep that in mind if you copy sensitive information. ClipEditor ignores what password managers mark as hidden or transient. You can empty the history with "Delete unpinned" or by deleting that folder.

## Credits

Made by lplaja with the help of Claude (vibe coded). Formulas are rendered with [KaTeX](https://katex.org) (MIT license, see `THIRD_PARTY_NOTICES.md`).

## Support

If you find ClipEditor useful, you can buy me a coffee. It is completely voluntary.

[![Buy Me a Coffee](https://img.shields.io/badge/Buy%20Me%20a%20Coffee-ffdd00?style=for-the-badge&logo=buy-me-a-coffee&logoColor=black)](https://buymeacoffee.com/lplaja)

## License

[MIT](LICENSE)
