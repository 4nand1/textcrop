# TextCrop

<img src="icon.png" width="96" alt="TextCrop icon">

Press **⇧⌘2**, drag a box around anything on screen, and the text is in your clipboard. Videos, images, scanned PDFs, apps that don't let you select.

![sample](sample.png)

→ `Өнөөдөр Үүрээр Өвөр Монгол руу явна.`

- Can open at login; Mongolian interface on Mongolian systems
- Lives in the menu bar. No account, no cloud: recognition runs on your Mac
- ~30 languages out of the box through Apple Vision (English, Russian, Chinese, Japanese, Korean, Arabic, Thai, Vietnamese and more)
- 100+ more through optional Tesseract, including **Mongolian**, which Apple Vision cannot read
- With Tesseract installed, **Automatic** recognises Mongolian by itself, keeps the English words in it, and reads dark menus, coloured buttons and tables
- Reads QR codes and barcodes too
- Shows what it copied next to the pointer
- macOS 13+

## Install

Built for Apple silicon and Intel. Not yet tested on an Intel Mac.

1. Download `TextCrop.zip` from [Releases](../../releases), unzip, move `TextCrop.app` to Applications.
2. The app is not notarized. After the first launch attempt open **System Settings → Privacy & Security** and click **Open Anyway**.
3. The first capture asks for **Screen Recording** permission. Allow it and reopen the app. After an update macOS may ask again: remove TextCrop from that list with the − button and add it again.

Or build it yourself: `./build.sh`

## More languages

```bash
brew install tesseract tesseract-lang
```

Reopen TextCrop. Mongolian then works in **Automatic**; for the others pick the language marked *(Tesseract)* in the menu.

## Tips

- If **Automatic** gets a non-Latin script wrong, pick that language in the menu.
- Press Escape to cancel a capture.

## Status

Early version. Recognition is covered by `TextCrop --selftest` (English, European, Russian, Korean, Mongolian) on drawn text, not on real screenshots. The hotkey, the crosshair capture, the menu and the note next to the pointer have not been tested by hand yet.

## More small Mac tools

- [Mixi](https://github.com/4nand1/mixi): per-app volume
- [File Shrinker](https://github.com/4nand1/file-shrinker): shrink files to fit an upload limit
- [Mongolian Amount Writer](https://github.com/4nand1/mongolian-amount-writer): Mongolian amount in words
- [Mongolian Lunar Calendar](https://github.com/4nand1/mongolian-lunar-calendar): Bileg, the Mongolian lunar calendar

MIT

## Design

The rules shared by all these tools: [DESIGN.md](DESIGN.md).
