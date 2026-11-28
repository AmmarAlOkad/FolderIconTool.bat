# Portable Folder Icon Tool

A single-file `.bat` script for **Windows 7 and newer** that sets custom folder icons automatically—no installs or third-party tools needed. Just drop it into any folder (like `Movies` or `Games`) and run it.

Inspired by [RightClick-Folder-Icon-Tools (RCFI)](https://github.com/ramdany7/RightClick-Folder-Icon-Tools). This project was created as a simpler solution for Windows 7, since RCFI does not support it.

## Limitations

* **No built-in WebP / AVIF / HEIC on Windows 7:** Windows 7 doesn't decode modern web formats natively (even if the file ends in `.jpg`). Save them as real `.jpg`/`.png`, or install a Windows WIC codec (such as Google's WebP Codec).
* **Direct subfolders only:** Bulk options only affect folders directly next to the script; nested subfolders are left alone.
* **Windows 7 icon cache:** When replacing an older icon, Explorer may keep showing the old one even after pressing `F5`. Use option **`[6]`** to reset the cache.
* **Ignored folders:** Folders starting with `.` or `$` (and Windows system folders) are skipped.
* **Editing the script:** If you modify `FolderIconTool.bat`, save it as **ANSI** or **UTF-8 without BOM**.

## How to Use

### 1. Place the script

Drop `FolderIconTool.bat` directly into the parent folder:

```text
Movies\
 ├── FolderIconTool.bat
 ├── 1 movie part 1\
 │    └── poster.jpg
 └── 2 movie part 2\
      └── custom.ico
```

You can move or copy it anywhere—it adapts to whichever folder it's in.

### 2. Run it and choose an option

Double-click `FolderIconTool.bat`:

* **`[1]` Auto-Apply** — Sets icons for all subfolders, skipping any that already have one. Uses `.ico` if present, otherwise converts an image in that folder.
* **`[2]` Force Rebuild** — Re-converts images and overwrites existing icons (handy after swapping posters).
* **`[3]` Single Folder** — Drag and drop one folder and one icon/image to apply it.
* **`[4]` Apply to All** — Drag and drop one icon/image to use it on every subfolder.
* **`[5]` Clear / Reset** — Restores default icons on all subfolders (with an option to delete `folder.ico`).
* **`[6]` Fix Stuck Icons** — Clears the Windows 7 icon cache and optionally restarts Explorer.

## Supported Formats

* **Works out of the box:** `.ico`, `.png`, `.jpg`, `.jpeg`, `.jfif`, `.bmp`, `.gif`, `.tif`, `.tiff`, `.tga`, `.ppm`, `.pgm`, `.pbm`, `.cur`, `.emf`, `.wmf` (plus `.exe`/`.dll` in options 3 & 4).
* **Works if a codec/preview handler is installed:** `.webp`, `.psd`, `.svg`, `.dds`, `.heic`, `.avif`, and camera RAW files.

## Good to Know

* **Image priority:** If a folder has several images, files named `folder`, `poster`, `cover`, `icon`, or `thumb` are picked first.
* **No stretched posters:** Rectangular images (like movie posters) keep their aspect ratio with transparent padding.
* **Portable:** Icons use relative paths, so moving your `Movies` folder to another drive keeps them working. If copying ever strips folder icons, run option **`[1]`** to restore them without rebuilding.
