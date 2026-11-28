@echo off
title Portable Folder Icon Tool (Windows 7+)
setlocal DisableDelayedExpansion

where powershell >nul 2>&1
if errorlevel 1 (
    echo [ERROR] PowerShell was not found on this system.
    pause
    exit /b 1
)

:: Dynamically detect the directory where this script is located
set "WORK_DIR=%~dp0"
if "%WORK_DIR:~-1%"=="\" if not "%WORK_DIR:~-2%"==":\" set "WORK_DIR=%WORK_DIR:~0,-1%"
set "BAT_SELF=%~f0"

:MENU
cls
echo ============================================================
echo   Portable Folder Icon Tool (Windows 7+ / Self-Contained)
echo ============================================================
echo   Location: "%WORK_DIR%"
echo.
echo   [1] Auto-Apply Icons to Subfolders
echo       (Skips folders that already have an icon)
echo   [2] Force Rebuild All Icons from Images
echo       (Overwrites existing icons using images in each folder)
echo   [3] Set Icon for ONE Folder (Drag and Drop / Folder Name)
echo   [4] Apply ONE Icon, Image, or EXE/DLL to ALL Subfolders
echo   [5] Clear / Reset Icons on All Subfolders
echo   [6] Fix Stuck Icons (Clear Windows 7 Icon Cache)
echo   [0] Exit
echo ============================================================
echo.
set "CHOICE="
set /p "CHOICE=Select an option [0-6]: "

if "%CHOICE%"=="1" goto :OPT_AUTO
if "%CHOICE%"=="2" goto :OPT_REBUILD
if "%CHOICE%"=="3" goto :OPT_SINGLE
if "%CHOICE%"=="4" goto :OPT_APPLY_ALL
if "%CHOICE%"=="5" goto :OPT_CLEAR
if "%CHOICE%"=="6" goto :OPT_CACHE
if "%CHOICE%"=="0" exit /b 0
goto :MENU

:OPT_AUTO
set "ACTION=AUTO"
set "ARG1="
set "ARG2="
call :RUN_PS
pause
goto :MENU

:OPT_REBUILD
set "ACTION=REBUILD"
set "ARG1="
set "ARG2="
call :RUN_PS
pause
goto :MENU

:OPT_SINGLE
echo.
set "ARG1="
set "ARG2="
set /p "ARG1=Drag and drop folder (or type subfolder name, e.g. 1 movie part 1): "
if not defined ARG1 goto :MENU
set /p "ARG2=Drag and drop .ico, image, .cur, or .exe/.dll: "
if not defined ARG2 goto :MENU
set "ACTION=SINGLE"
call :RUN_PS
pause
goto :MENU

:OPT_APPLY_ALL
echo.
set "ARG1="
set "ARG2="
set /p "ARG1=Drag and drop .ico, image, .cur, or .exe/.dll for ALL subfolders: "
if not defined ARG1 goto :MENU
set "ACTION=APPLY_ALL"
call :RUN_PS
pause
goto :MENU

:OPT_CLEAR
echo.
set "ARG1="
set "ARG2="
set /p "ARG1=Also delete generated folder.ico files? (Y/N): "
set "ACTION=CLEAR"
call :RUN_PS
pause
goto :MENU

:OPT_CACHE
echo.
echo Sending icon cache refresh...
ie4uinit.exe -ClearIconCache >nul 2>&1
set "RESTART_EXP="
set /p "RESTART_EXP=Delete Windows 7 IconCache.db and restart Explorer? (Y/N): "
if /i "%RESTART_EXP%"=="Y" (
    echo Stopping Explorer...
    taskkill /f /im explorer.exe >nul 2>&1
    attrib -h -s -r "%LOCALAPPDATA%\IconCache.db" >nul 2>&1
    del /f /q "%LOCALAPPDATA%\IconCache.db" >nul 2>&1
    echo Restarting Explorer...
    start explorer.exe
    echo Done!
) else (
    echo Done. Press F5 in your folder window to refresh.
)
echo.
pause
goto :MENU

:RUN_PS
echo.
powershell -STA -NoProfile -ExecutionPolicy Bypass -Command "$m='###'+'PS_START###'; $t=[IO.File]::ReadAllText($env:BAT_SELF); Invoke-Expression ($t.Substring($t.IndexOf($m)+$m.Length))"
ie4uinit.exe -ClearIconCache >nul 2>&1
echo.
goto :eof

###PS_START###
[void][System.Reflection.Assembly]::LoadWithPartialName('System.Drawing')

$script:HasWic = $false
try {
    $a1 = [System.Reflection.Assembly]::LoadWithPartialName('WindowsBase')
    $a2 = [System.Reflection.Assembly]::LoadWithPartialName('PresentationCore')
    if ($a1 -and $a2) { $script:HasWic = $true }
} catch {
    $script:HasWic = $false
}

$csharpHelper = @'
using System;
using System.IO;
using System.Text;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class FolderIconHelper
{
    [DllImport("shell32.dll")]
    public static extern void SHChangeNotify(int wEventId, uint uFlags, IntPtr dwItem1, IntPtr dwItem2);

    [DllImport("shell32.dll", EntryPoint = "SHChangeNotify", CharSet = CharSet.Unicode)]
    private static extern void SHChangeNotifyStr(
        int wEventId,
        uint uFlags,
        [MarshalAs(UnmanagedType.LPWStr)] string dwItem1,
        [MarshalAs(UnmanagedType.LPWStr)] string dwItem2);

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct SHFOLDERCUSTOMSETTINGS
    {
        public uint dwSize;
        public uint dwMask;
        public IntPtr pvid;
        public IntPtr pszWebViewTemplate;
        public uint cchWebViewTemplate;
        public IntPtr pszWebViewTemplateVersion;
        public IntPtr pszInfoTip;
        public uint cchInfoTip;
        public IntPtr pclsid;
        public uint dwFlags;
        [MarshalAs(UnmanagedType.LPWStr)]
        public string pszIconFile;
        public uint cchIconFile;
        public int iIconIndex;
        public IntPtr pszLogo;
        public uint cchLogo;
    }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = true)]
    private static extern int SHGetSetFolderCustomSettings(
        ref SHFOLDERCUSTOMSETTINGS pfcs,
        string pszPath,
        uint dwReadWrite);

    [DllImport("gdi32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool DeleteObject(IntPtr hObject);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern uint PrivateExtractIcons(
        string lpszFile, int nIconIndex, int cxIcon, int cyIcon,
        IntPtr[] phicon, uint[] piconid, uint nIcons, uint flags);

    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool DestroyIcon(IntPtr hIcon);

    [StructLayout(LayoutKind.Sequential)]
    private struct SIZE
    {
        public int cx;
        public int cy;
        public SIZE(int cx, int cy) { this.cx = cx; this.cy = cy; }
    }

    [ComImport]
    [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    [Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b")]
    private interface IShellItemImageFactory
    {
        [PreserveSig]
        int GetImage(SIZE size, int flags, out IntPtr phbm);
    }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = true)]
    private static extern int SHCreateItemFromParsingName(
        [MarshalAs(UnmanagedType.LPWStr)] string pszPath,
        IntPtr pbc,
        [MarshalAs(UnmanagedType.LPStruct)] Guid riid,
        [MarshalAs(UnmanagedType.Interface)] out IShellItemImageFactory ppv);

    public static bool SetFolderIcon(string dirPath, string iconPath, int iconIndex)
    {
        try
        {
            SHFOLDERCUSTOMSETTINGS fcs = new SHFOLDERCUSTOMSETTINGS();
            fcs.dwSize = (uint)Marshal.SizeOf(typeof(SHFOLDERCUSTOMSETTINGS));
            fcs.dwMask = 0x00000010; // FCSM_ICONFILE
            fcs.pszIconFile = iconPath;
            fcs.cchIconFile = 0;
            fcs.iIconIndex = iconIndex;
            int hr = SHGetSetFolderCustomSettings(ref fcs, dirPath, 0x00000002); // FCS_FORCEWRITE
            return (hr == 0);
        }
        catch
        {
            return false;
        }
    }

    public static void NotifyPathChanged(string path)
    {
        try
        {
            // SHCNE_ATTRIBUTES | SHCNE_UPDATEITEM | SHCNE_UPDATEDIR with SHCNF_PATHW (0x0005)
            SHChangeNotifyStr(0x00000800, 0x0005, path, null);
            SHChangeNotifyStr(0x00002000, 0x0005, path, null);
            SHChangeNotifyStr(0x00001000, 0x0005, path, null);
        }
        catch { }
    }

    private static Bitmap RenderSquare(Image src, int size)
    {
        double ratio = Math.Min((double)size / src.Width, (double)size / src.Height);
        int newW = Math.Max(1, (int)Math.Round(src.Width * ratio));
        int newH = Math.Max(1, (int)Math.Round(src.Height * ratio));
        int posX = (size - newW) / 2;
        int posY = (size - newH) / 2;

        Bitmap bmp = new Bitmap(size, size, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(bmp))
        {
            g.Clear(Color.Transparent);
            g.InterpolationMode  = InterpolationMode.HighQualityBicubic;
            g.SmoothingMode      = SmoothingMode.HighQuality;
            g.PixelOffsetMode    = PixelOffsetMode.HighQuality;
            g.CompositingQuality = CompositingQuality.HighQuality;
            g.DrawImage(src, new Rectangle(posX, posY, newW, newH), 0, 0, src.Width, src.Height, GraphicsUnit.Pixel);
        }
        return bmp;
    }

    private static byte[] EncodePngEntry(Bitmap bmp)
    {
        using (MemoryStream ms = new MemoryStream())
        {
            bmp.Save(ms, ImageFormat.Png);
            return ms.ToArray();
        }
    }

    private static byte[] EncodeDibEntry(Bitmap bmp)
    {
        int s = bmp.Width;
        int andStride = ((s + 31) / 32) * 4;
        int xorSize = s * s * 4;
        int andSize = andStride * s;

        BitmapData bd = bmp.LockBits(new Rectangle(0, 0, s, s), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        byte[] pixels;
        int stride = Math.Abs(bd.Stride);
        try
        {
            pixels = new byte[stride * s];
            Marshal.Copy(bd.Scan0, pixels, 0, pixels.Length);
        }
        finally
        {
            bmp.UnlockBits(bd);
        }

        using (MemoryStream ms = new MemoryStream(40 + xorSize + andSize))
        using (BinaryWriter bw = new BinaryWriter(ms))
        {
            bw.Write((UInt32)40);                   // biSize
            bw.Write((Int32)s);                     // biWidth
            bw.Write((Int32)(s * 2));               // biHeight (XOR + AND)
            bw.Write((UInt16)1);                    // biPlanes
            bw.Write((UInt16)32);                   // biBitCount
            bw.Write((UInt32)0);                    // biCompression (BI_RGB)
            bw.Write((UInt32)(xorSize + andSize));  // biSizeImage
            bw.Write((Int32)0);                     // biXPelsPerMeter
            bw.Write((Int32)0);                     // biYPelsPerMeter
            bw.Write((UInt32)0);                    // biClrUsed
            bw.Write((UInt32)0);                    // biClrImportant

            for (int y = s - 1; y >= 0; y--)
            {
                bw.Write(pixels, y * stride, s * 4);
            }

            byte[] andRow = new byte[andStride];
            for (int y = s - 1; y >= 0; y--)
            {
                Array.Clear(andRow, 0, andStride);
                int rowOff = y * stride;
                for (int x = 0; x < s; x++)
                {
                    if (pixels[rowOff + x * 4 + 3] == 0)
                    {
                        andRow[x >> 3] |= (byte)(0x80 >> (x & 7));
                    }
                }
                bw.Write(andRow, 0, andStride);
            }

            return ms.ToArray();
        }
    }

    public static void WriteMultiSizeIco(Image src, string icoPath)
    {
        int[] sizes = new int[] { 256, 48, 32, 16 };
        byte[][] entries = new byte[sizes.Length][];

        for (int i = 0; i < sizes.Length; i++)
        {
            using (Bitmap bmp = RenderSquare(src, sizes[i]))
            {
                entries[i] = (sizes[i] >= 256) ? EncodePngEntry(bmp) : EncodeDibEntry(bmp);
            }
        }

        using (FileStream fs = new FileStream(icoPath, FileMode.Create, FileAccess.Write))
        using (BinaryWriter bw = new BinaryWriter(fs))
        {
            bw.Write((UInt16)0);
            bw.Write((UInt16)1);
            bw.Write((UInt16)sizes.Length);

            uint offset = (uint)(6 + 16 * sizes.Length);
            for (int i = 0; i < sizes.Length; i++)
            {
                byte dim = (sizes[i] >= 256) ? (byte)0 : (byte)sizes[i];
                bw.Write(dim);
                bw.Write(dim);
                bw.Write((byte)0);
                bw.Write((byte)0);
                bw.Write((UInt16)1);
                bw.Write((UInt16)32);
                bw.Write((UInt32)entries[i].Length);
                bw.Write((UInt32)offset);
                offset += (uint)entries[i].Length;
            }

            for (int i = 0; i < entries.Length; i++)
            {
                bw.Write(entries[i]);
            }
        }
    }

    public static Bitmap GetShellThumbnail(string path, int size)
    {
        IShellItemImageFactory factory = null;
        IntPtr hBitmap = IntPtr.Zero;
        try
        {
            Guid iid = new Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b");
            int hr = SHCreateItemFromParsingName(path, IntPtr.Zero, iid, out factory);
            if (hr != 0 || factory == null) return null;

            hr = factory.GetImage(new SIZE(size, size), 0x09, out hBitmap);
            if (hr != 0 || hBitmap == IntPtr.Zero) return null;

            Bitmap bmp = Image.FromHbitmap(hBitmap);
            try
            {
                Bitmap copy = new Bitmap(bmp.Width, bmp.Height, PixelFormat.Format32bppArgb);
                using (Graphics g = Graphics.FromImage(copy))
                {
                    g.DrawImage(bmp, 0, 0, bmp.Width, bmp.Height);
                }
                return copy;
            }
            finally
            {
                bmp.Dispose();
            }
        }
        catch
        {
            return null;
        }
        finally
        {
            if (hBitmap != IntPtr.Zero) DeleteObject(hBitmap);
            if (factory != null) Marshal.ReleaseComObject(factory);
        }
    }

    public static Bitmap ExtractModuleIcon(string path)
    {
        int[] sizes = new int[] { 256, 128, 64, 48, 32 };
        for (int i = 0; i < sizes.Length; i++)
        {
            IntPtr[] hIcons = new IntPtr[1];
            uint[] ids = new uint[1];
            try
            {
                uint count = PrivateExtractIcons(path, 0, sizes[i], sizes[i], hIcons, ids, 1, 0);
                if (count > 0 && hIcons[0] != IntPtr.Zero)
                {
                    try
                    {
                        using (Icon ic = Icon.FromHandle(hIcons[0]))
                        {
                            return ic.ToBitmap();
                        }
                    }
                    finally
                    {
                        DestroyIcon(hIcons[0]);
                    }
                }
            }
            catch { }
        }
        try
        {
            using (Icon ic = Icon.ExtractAssociatedIcon(path))
            {
                if (ic != null) return ic.ToBitmap();
            }
        }
        catch { }
        return null;
    }

    public static Bitmap LoadTga(string path)
    {
        try
        {
            byte[] data = File.ReadAllBytes(path);
            if (data.Length < 18) return null;

            int idLen = data[0];
            int cmType = data[1];
            int imgType = data[2];
            int cmLen = data[5] | (data[6] << 8);
            int cmEntryBits = data[7];
            int width = data[12] | (data[13] << 8);
            int height = data[14] | (data[15] << 8);
            int bpp = data[16];
            int desc = data[17];

            if (width <= 0 || height <= 0 || width > 16384 || height > 16384) return null;
            if (imgType != 1 && imgType != 2 && imgType != 3 && imgType != 9 && imgType != 10 && imgType != 11) return null;

            int pos = 18 + idLen;
            int cmBytesPerEntry = (cmEntryBits + 7) / 8;
            byte[] cmap = null;
            if (cmType == 1 && cmLen > 0)
            {
                int cmTotal = cmLen * cmBytesPerEntry;
                if (pos + cmTotal > data.Length) return null;
                cmap = new byte[cmTotal];
                Buffer.BlockCopy(data, pos, cmap, 0, cmTotal);
                pos += cmTotal;
            }

            int bytesPerPixel = (bpp + 7) / 8;
            if (bytesPerPixel < 1 || bytesPerPixel > 4) return null;

            int totalPixels = width * height;
            byte[] raw = new byte[totalPixels * bytesPerPixel];
            bool isRle = (imgType == 9 || imgType == 10 || imgType == 11);

            if (!isRle)
            {
                if (pos + raw.Length > data.Length) return null;
                Buffer.BlockCopy(data, pos, raw, 0, raw.Length);
            }
            else
            {
                int outIdx = 0;
                int p = 0;
                while (p < totalPixels && pos < data.Length)
                {
                    byte hdr = data[pos++];
                    int count = (hdr & 0x7F) + 1;
                    if ((hdr & 0x80) != 0)
                    {
                        if (pos + bytesPerPixel > data.Length) break;
                        for (int c = 0; c < count && p < totalPixels; c++, p++)
                        {
                            for (int k = 0; k < bytesPerPixel; k++)
                                raw[outIdx++] = data[pos + k];
                        }
                        pos += bytesPerPixel;
                    }
                    else
                    {
                        int chunk = count * bytesPerPixel;
                        if (pos + chunk > data.Length) break;
                        for (int c = 0; c < count && p < totalPixels; c++, p++)
                        {
                            for (int k = 0; k < bytesPerPixel; k++)
                                raw[outIdx++] = data[pos++];
                        }
                    }
                }
            }

            byte[] bgra = new byte[totalPixels * 4];
            bool topOrigin = (desc & 0x20) != 0;
            bool rightOrigin = (desc & 0x10) != 0;
            int baseType = isRle ? (imgType - 8) : imgType;
            bool anyNonZeroAlpha = false;

            for (int y = 0; y < height; y++)
            {
                int dstY = topOrigin ? y : (height - 1 - y);
                for (int x = 0; x < width; x++)
                {
                    int dstX = rightOrigin ? (width - 1 - x) : x;
                    int srcOff = (y * width + x) * bytesPerPixel;
                    int dstOff = (dstY * width + dstX) * 4;
                    byte b = 0, g = 0, r = 0, a = 255;

                    if (baseType == 3)
                    {
                        b = g = r = raw[srcOff];
                        if (bytesPerPixel == 2) a = raw[srcOff + 1];
                    }
                    else if (baseType == 1 && cmap != null)
                    {
                        int idx = (bytesPerPixel == 1) ? raw[srcOff] : (raw[srcOff] | (raw[srcOff + 1] << 8));
                        int cOff = idx * cmBytesPerEntry;
                        if (cOff + cmBytesPerEntry <= cmap.Length)
                            DecodeTgaColor(cmap, cOff, cmBytesPerEntry, out b, out g, out r, out a);
                    }
                    else
                    {
                        DecodeTgaColor(raw, srcOff, bytesPerPixel, out b, out g, out r, out a);
                    }

                    if (a != 0) anyNonZeroAlpha = true;
                    bgra[dstOff] = b;
                    bgra[dstOff + 1] = g;
                    bgra[dstOff + 2] = r;
                    bgra[dstOff + 3] = a;
                }
            }

            if (!anyNonZeroAlpha)
            {
                for (int i = 3; i < bgra.Length; i += 4) bgra[i] = 255;
            }

            Bitmap bmp = new Bitmap(width, height, PixelFormat.Format32bppArgb);
            BitmapData bd = bmp.LockBits(new Rectangle(0, 0, width, height), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
            try
            {
                Marshal.Copy(bgra, 0, bd.Scan0, bgra.Length);
            }
            finally
            {
                bmp.UnlockBits(bd);
            }
            return bmp;
        }
        catch
        {
            return null;
        }
    }

    private static void DecodeTgaColor(byte[] buf, int off, int bppBytes, out byte b, out byte g, out byte r, out byte a)
    {
        b = g = r = 0; a = 255;
        if (bppBytes == 4)
        {
            b = buf[off]; g = buf[off + 1]; r = buf[off + 2]; a = buf[off + 3];
        }
        else if (bppBytes == 3)
        {
            b = buf[off]; g = buf[off + 1]; r = buf[off + 2]; a = 255;
        }
        else if (bppBytes == 2)
        {
            int v = buf[off] | (buf[off + 1] << 8);
            b = (byte)((v & 0x1F) << 3);
            g = (byte)(((v >> 5) & 0x1F) << 3);
            r = (byte)(((v >> 10) & 0x1F) << 3);
            a = 255;
        }
    }

    public static Bitmap LoadNetpbm(string path)
    {
        try
        {
            byte[] data = File.ReadAllBytes(path);
            if (data.Length < 7 || data[0] != (byte)'P') return null;
            int mode = data[1] - (byte)'0';
            if (mode < 1 || mode > 6) return null;

            int pos = 2;
            string sW = NextPbmToken(data, ref pos);
            string sH = NextPbmToken(data, ref pos);
            if (sW == null || sH == null) return null;
            int w = int.Parse(sW);
            int h = int.Parse(sH);
            if (w <= 0 || h <= 0 || w > 16384 || h > 16384) return null;

            int maxVal = 1;
            if (mode != 1 && mode != 4)
            {
                string sM = NextPbmToken(data, ref pos);
                if (sM == null) return null;
                maxVal = int.Parse(sM);
                if (maxVal <= 0) maxVal = 255;
            }
            if (mode >= 4 && pos < data.Length)
            {
                if (data[pos] == '\r' && pos + 1 < data.Length && data[pos + 1] == '\n') pos += 2;
                else if (data[pos] == ' ' || data[pos] == '\t' || data[pos] == '\r' || data[pos] == '\n') pos++;
            }

            byte[] bgra = new byte[w * h * 4];
            if (mode == 6)
            {
                int step = (maxVal > 255) ? 2 : 1;
                for (int i = 0; i < w * h && pos + 3 * step <= data.Length; i++)
                {
                    int r = (step == 1) ? data[pos] : ((data[pos] << 8) | data[pos + 1]); pos += step;
                    int g = (step == 1) ? data[pos] : ((data[pos] << 8) | data[pos + 1]); pos += step;
                    int b = (step == 1) ? data[pos] : ((data[pos] << 8) | data[pos + 1]); pos += step;
                    int o = i * 4;
                    bgra[o] = (byte)(b * 255 / maxVal);
                    bgra[o + 1] = (byte)(g * 255 / maxVal);
                    bgra[o + 2] = (byte)(r * 255 / maxVal);
                    bgra[o + 3] = 255;
                }
            }
            else if (mode == 5)
            {
                int step = (maxVal > 255) ? 2 : 1;
                for (int i = 0; i < w * h && pos + step <= data.Length; i++)
                {
                    int v = (step == 1) ? data[pos] : ((data[pos] << 8) | data[pos + 1]); pos += step;
                    byte c = (byte)(v * 255 / maxVal);
                    int o = i * 4;
                    bgra[o] = c; bgra[o + 1] = c; bgra[o + 2] = c; bgra[o + 3] = 255;
                }
            }
            else if (mode == 4)
            {
                int rowBytes = (w + 7) / 8;
                for (int y = 0; y < h; y++)
                {
                    for (int x = 0; x < w; x++)
                    {
                        int byteIdx = pos + y * rowBytes + (x / 8);
                        if (byteIdx >= data.Length) break;
                        bool black = ((data[byteIdx] >> (7 - (x % 8))) & 1) != 0;
                        byte c = black ? (byte)0 : (byte)255;
                        int o = (y * w + x) * 4;
                        bgra[o] = c; bgra[o + 1] = c; bgra[o + 2] = c; bgra[o + 3] = 255;
                    }
                }
            }
            else if (mode == 3)
            {
                for (int i = 0; i < w * h; i++)
                {
                    string sr = NextPbmToken(data, ref pos);
                    string sg = NextPbmToken(data, ref pos);
                    string sb = NextPbmToken(data, ref pos);
                    if (sb == null) break;
                    int o = i * 4;
                    bgra[o] = (byte)(int.Parse(sb) * 255 / maxVal);
                    bgra[o + 1] = (byte)(int.Parse(sg) * 255 / maxVal);
                    bgra[o + 2] = (byte)(int.Parse(sr) * 255 / maxVal);
                    bgra[o + 3] = 255;
                }
            }
            else if (mode == 2)
            {
                for (int i = 0; i < w * h; i++)
                {
                    string sv = NextPbmToken(data, ref pos);
                    if (sv == null) break;
                    byte c = (byte)(int.Parse(sv) * 255 / maxVal);
                    int o = i * 4;
                    bgra[o] = c; bgra[o + 1] = c; bgra[o + 2] = c; bgra[o + 3] = 255;
                }
            }
            else if (mode == 1)
            {
                for (int i = 0; i < w * h; i++)
                {
                    string sv = NextPbmToken(data, ref pos);
                    if (sv == null) break;
                    byte c = (sv == "1") ? (byte)0 : (byte)255;
                    int o = i * 4;
                    bgra[o] = c; bgra[o + 1] = c; bgra[o + 2] = c; bgra[o + 3] = 255;
                }
            }

            Bitmap bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb);
            BitmapData bd = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
            try
            {
                Marshal.Copy(bgra, 0, bd.Scan0, bgra.Length);
            }
            finally
            {
                bmp.UnlockBits(bd);
            }
            return bmp;
        }
        catch
        {
            return null;
        }
    }

    private static string NextPbmToken(byte[] data, ref int pos)
    {
        int n = data.Length;
        while (pos < n)
        {
            byte b = data[pos];
            if (b == '#')
            {
                while (pos < n && data[pos] != '\n') pos++;
            }
            else if (b == ' ' || b == '\t' || b == '\r' || b == '\n')
            {
                pos++;
            }
            else break;
        }
        if (pos >= n) return null;
        StringBuilder sb = new StringBuilder();
        while (pos < n)
        {
            byte b = data[pos];
            if (b == '#' || b == ' ' || b == '\t' || b == '\r' || b == '\n') break;
            sb.Append((char)b);
            pos++;
        }
        return sb.ToString();
    }
}
'@

$script:HasHelper = $false
try {
    Add-Type -TypeDefinition $csharpHelper -ReferencedAssemblies 'System.Drawing' -ErrorAction Stop
    $script:HasHelper = $true
} catch {
    $script:HasHelper = $false
    Write-Host "[WARN] Native helper fallback active: $($_.Exception.Message)"
}

$workDir = $env:WORK_DIR
$action  = $env:ACTION
$arg1    = $env:ARG1
$arg2    = $env:ARG2

$nativeExts = @(
    '.png', '.jpg', '.jpeg', '.jfif', '.jpe',
    '.bmp', '.dib', '.rle',
    '.gif',
    '.tif', '.tiff',
    '.wdp', '.hdp', '.jxr',
    '.emf', '.wmf',
    '.tga', '.ppm', '.pgm', '.pbm', '.cur'
)
$codecExts = @(
    '.webp', '.avif', '.heic', '.heif',
    '.dds', '.psd', '.svg',
    '.dng', '.cr2', '.nef', '.arw', '.orf', '.rw2', '.pef', '.sr2', '.raw'
)
$imgExts = $nativeExts + $codecExts

$icoPref  = @('folder', 'icon')
$imgPref  = @('folder', 'poster', 'cover', 'icon', 'thumb')
$skipDirs = @('$RECYCLE.BIN', 'System Volume Information', 'Recovery', 'Config.Msi', 'MSOCache')

function Clean-Path($p) {
    if (-not $p) { return '' }
    return $p.Trim().Trim('"').Trim()
}

function Get-SubFolders($root) {
    $result = @()
    foreach ($d in @([IO.Directory]::GetDirectories($root))) {
        $name = [IO.Path]::GetFileName($d)
        if ($name.StartsWith('$') -or $name.StartsWith('.')) { continue }
        if ($skipDirs -contains $name) { continue }
        $result += $d
    }
    return @($result | Sort-Object)
}

function Find-CandidateFiles($dir, $exts, $preferred) {
    $files = @([IO.Directory]::GetFiles($dir))
    $matched = @()
    foreach ($f in $files) {
        $ext = [IO.Path]::GetExtension($f).ToLowerInvariant()
        if ($exts -contains $ext) { $matched += $f }
    }
    if ($matched.Count -eq 0) { return @() }

    $ranked = @()
    foreach ($f in $matched) {
        $base = [IO.Path]::GetFileNameWithoutExtension($f).ToLowerInvariant()
        $ext  = [IO.Path]::GetExtension($f).ToLowerInvariant()
        $pIdx = [Array]::IndexOf($preferred, $base)
        if ($pIdx -lt 0) { $pIdx = 999 }
        $cRank = if ($nativeExts -contains $ext -or $ext -eq '.ico') { 0 } else { 1 }
        $ranked += New-Object PSObject -Property @{
            Path = $f
            Key  = ('{0:D3}_{1}_{2}' -f $pIdx, $cRank, [IO.Path]::GetFileName($f).ToLowerInvariant())
        }
    }
    return @($ranked | Sort-Object Key | ForEach-Object { $_.Path })
}

function Test-FolderHasIcon($dirPath) {
    $iniPath = [IO.Path]::Combine($dirPath, 'desktop.ini')
    if (-not [IO.File]::Exists($iniPath)) { return $false }

    try {
        $lines = [IO.File]::ReadAllLines($iniPath)
    } catch {
        return $false
    }

    $iconRef = $null
    foreach ($line in $lines) {
        if ($line -match '^\s*(IconResource|IconFile)\s*=\s*(.+)$') {
            $iconRef = $matches[2].Trim()
            break
        }
    }
    if (-not $iconRef) { return $false }

    $iconFile = ($iconRef -replace ',\s*-?\d+\s*$', '').Trim().Trim('"')
    $iconFile = [Environment]::ExpandEnvironmentVariables($iconFile)
    if (-not $iconFile) { return $false }

    $resolved = $null
    if ([IO.Path]::IsPathRooted($iconFile)) {
        if ([IO.File]::Exists($iconFile)) { $resolved = $iconFile }
    } else {
        try {
            $relFull = [IO.Path]::GetFullPath([IO.Path]::Combine($dirPath, $iconFile))
            if ([IO.File]::Exists($relFull)) { $resolved = $relFull }
        } catch {}
        if (-not $resolved) {
            $sysFull = [IO.Path]::Combine([IO.Path]::Combine($env:SystemRoot, 'System32'), $iconFile)
            if ([IO.File]::Exists($sysFull)) { $resolved = $sysFull }
        }
    }

    if (-not $resolved) { return $false }

    try {
        $fi = New-Object IO.FileInfo($resolved)
        if ($fi.Length -le 22) { return $false }
    } catch {
        return $false
    }

    try {
        $dirAttr = [int][IO.File]::GetAttributes($dirPath)
        $hasFlag = (($dirAttr -band [int][IO.FileAttributes]::ReadOnly) -ne 0) -or (($dirAttr -band [int][IO.FileAttributes]::System) -ne 0)
        if (-not $hasFlag) {
            [IO.File]::SetAttributes($dirPath, [IO.FileAttributes]($dirAttr -bor [int][IO.FileAttributes]::ReadOnly))
        }
    } catch {}

    return $true
}

function Load-WithWicStream($stream) {
    if (-not $script:HasWic) { return $null }
    $ms = $null; $tmp = $null; $cg = $null
    try {
        $decoder = [System.Windows.Media.Imaging.BitmapDecoder]::Create(
            $stream,
            [System.Windows.Media.Imaging.BitmapCreateOptions]::None,
            [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
        )
        if (-not $decoder -or $decoder.Frames.Count -eq 0) { return $null }

        $bestFrame = $decoder.Frames[0]
        $bestArea  = $bestFrame.PixelWidth * $bestFrame.PixelHeight
        foreach ($fr in $decoder.Frames) {
            $area = $fr.PixelWidth * $fr.PixelHeight
            if ($area -gt $bestArea) {
                $bestFrame = $fr
                $bestArea  = $area
            }
        }

        $source = $bestFrame
        try {
            $meta = $bestFrame.Metadata
            if ($meta -is [System.Windows.Media.Imaging.BitmapMetadata]) {
                $ori = $null
                if ($meta.ContainsQuery('/app1/ifd/{ushort=274}')) {
                    $ori = [int]$meta.GetQuery('/app1/ifd/{ushort=274}')
                } elseif ($meta.ContainsQuery('/xmp/tiff:Orientation')) {
                    $ori = [int]$meta.GetQuery('/xmp/tiff:Orientation')
                }
                if ($ori -eq 3 -or $ori -eq 6 -or $ori -eq 8) {
                    $angle = 0
                    if ($ori -eq 3) { $angle = 180 }
                    elseif ($ori -eq 6) { $angle = 90 }
                    elseif ($ori -eq 8) { $angle = 270 }
                    $tb = New-Object System.Windows.Media.Imaging.TransformedBitmap
                    $tb.BeginInit()
                    $tb.Source = $source
                    $tb.Transform = New-Object System.Windows.Media.RotateTransform($angle)
                    $tb.EndInit()
                    $source = $tb
                }
            }
        } catch {}

        $conv = New-Object System.Windows.Media.Imaging.FormatConvertedBitmap
        $conv.BeginInit()
        $conv.Source = $source
        $conv.DestinationFormat = [System.Windows.Media.PixelFormats]::Bgra32
        $conv.EndInit()

        $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
        $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($conv))
        $ms = New-Object IO.MemoryStream
        $enc.Save($ms)
        $ms.Position = 0

        $tmp = New-Object System.Drawing.Bitmap($ms)
        $copy = New-Object System.Drawing.Bitmap($tmp.Width, $tmp.Height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $cg = [System.Drawing.Graphics]::FromImage($copy)
        $cg.DrawImage($tmp, 0, 0, $tmp.Width, $tmp.Height)
        return $copy
    } catch {
        return $null
    } finally {
        if ($cg)  { $cg.Dispose() }
        if ($tmp) { $tmp.Dispose() }
        if ($ms)  { $ms.Dispose() }
    }
}

function Load-WithWic($srcPath) {
    if (-not $script:HasWic) { return $null }
    $fs = $null
    try {
        $fs = New-Object IO.FileStream($srcPath, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        return (Load-WithWicStream $fs)
    } catch {
        return $null
    } finally {
        if ($fs) { $fs.Close() }
    }
}

function Load-CurFile($srcPath) {
    $ms = $null
    try {
        $bytes = [IO.File]::ReadAllBytes($srcPath)
        if ($bytes.Length -lt 22) { return $null }
        if ($bytes[0] -ne 0 -or $bytes[1] -ne 0 -or $bytes[2] -ne 2 -or $bytes[3] -ne 0) { return $null }
        $bytes[2] = 1
        $ms = New-Object IO.MemoryStream(,$bytes)
        $bmp = Load-WithWicStream $ms
        if ($bmp) { return $bmp }
        $ms.Position = 0
        $ic = New-Object System.Drawing.Icon($ms)
        try { return $ic.ToBitmap() } finally { $ic.Dispose() }
    } catch {
        return $null
    } finally {
        if ($ms) { $ms.Dispose() }
    }
}

function Load-WithGdiPlus($srcPath) {
    $ms = $null; $img = $null; $cg = $null
    try {
        $bytes = [IO.File]::ReadAllBytes($srcPath)
        $ms = New-Object IO.MemoryStream(,$bytes)
        $img = [System.Drawing.Image]::FromStream($ms, $false, $false)
        try {
            if ($img.PropertyIdList -contains 0x0112) {
                $prop = $img.GetPropertyItem(0x0112)
                $ori = [BitConverter]::ToUInt16($prop.Value, 0)
                switch ($ori) {
                    2 { $img.RotateFlip([System.Drawing.RotateFlipType]::RotateNoneFlipX) }
                    3 { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate180FlipNone) }
                    4 { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate180FlipX) }
                    5 { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate90FlipX) }
                    6 { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate90FlipNone) }
                    7 { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate270FlipX) }
                    8 { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate270FlipNone) }
                }
            }
        } catch {}
        $copy = New-Object System.Drawing.Bitmap($img.Width, $img.Height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $cg = [System.Drawing.Graphics]::FromImage($copy)
        $cg.DrawImage($img, 0, 0, $img.Width, $img.Height)
        return $copy
    } catch {
        return $null
    } finally {
        if ($cg)  { $cg.Dispose() }
        if ($img) { $img.Dispose() }
        if ($ms)  { $ms.Dispose() }
    }
}

function Get-FormatHint($srcPath) {
    try {
        $fs = New-Object IO.FileStream($srcPath, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        try {
            $buf = New-Object byte[] 64
            $n = $fs.Read($buf, 0, $buf.Length)
        } finally {
            $fs.Close()
        }
        $ascii = [Text.Encoding]::ASCII.GetString($buf, 0, $n)
        if ($n -ge 12 -and $ascii.Substring(0, 4) -eq 'RIFF' -and $ascii.Substring(8, 4) -eq 'WEBP') {
            return 'File is WebP (not built into Windows 7; install WebP WIC Codec or save as PNG/JPG)'
        }
        if ($n -ge 12 -and $ascii.Substring(4, 4) -eq 'ftyp') {
            $brand = $ascii.Substring(8, 4).ToLowerInvariant()
            if ($brand -match 'avif|avis') { return 'File is AVIF (not supported natively on Windows 7)' }
            if ($brand -match 'heic|heix|mif1|msf1') { return 'File is HEIC/HEIF (not supported natively on Windows 7)' }
        }
        if ($ascii -match '<svg|<!DOCTYPE\s+svg') {
            return 'File is SVG vector (not supported natively on Windows 7)'
        }
        if ($n -ge 4 -and $ascii.Substring(0, 4) -eq '8BPS') {
            return 'File is PSD (requires a Windows 7 PSD codec or thumbnail handler)'
        }
    } catch {}
    $ext = [IO.Path]::GetExtension($srcPath).ToLowerInvariant()
    return "Unsupported or corrupted image file ($ext)"
}

function Load-AnyImage($srcPath) {
    $ext = [IO.Path]::GetExtension($srcPath).ToLowerInvariant()
    $img = $null

    if (($ext -eq '.exe' -or $ext -eq '.dll') -and $script:HasHelper) {
        $img = [FolderIconHelper]::ExtractModuleIcon($srcPath)
        if ($img) { return $img }
    }
    if ($ext -eq '.cur') {
        $img = Load-CurFile $srcPath
        if ($img) { return $img }
    }
    if ($ext -eq '.tga' -and $script:HasHelper) {
        $img = [FolderIconHelper]::LoadTga($srcPath)
        if ($img) { return $img }
    }
    if (($ext -eq '.ppm' -or $ext -eq '.pgm' -or $ext -eq '.pbm') -and $script:HasHelper) {
        $img = [FolderIconHelper]::LoadNetpbm($srcPath)
        if ($img) { return $img }
    }
    if ($ext -eq '.emf' -or $ext -eq '.wmf') {
        $img = Load-WithGdiPlus $srcPath
        if ($img) { return $img }
    }

    $img = Load-WithWic $srcPath
    if ($img) { return $img }

    $img = Load-WithGdiPlus $srcPath
    if ($img) { return $img }

    $img = Load-CurFile $srcPath
    if ($img) { return $img }
    if ($script:HasHelper) {
        $img = [FolderIconHelper]::LoadNetpbm($srcPath)
        if ($img) { return $img }
        $img = [FolderIconHelper]::LoadTga($srcPath)
        if ($img) { return $img }

        $img = [FolderIconHelper]::GetShellThumbnail($srcPath, 256)
        if ($img) { return $img }
    }

    throw (Get-FormatHint $srcPath)
}

function Convert-ImageToIco($srcPath, $icoPath) {
    if ([IO.File]::Exists($icoPath)) {
        [IO.File]::SetAttributes($icoPath, [IO.FileAttributes]::Normal)
    }

    $img = $null; $bmp = $null; $g = $null; $ms = $null; $fs = $null; $bw = $null
    try {
        $img = Load-AnyImage $srcPath
        if ($script:HasHelper) {
            [FolderIconHelper]::WriteMultiSizeIco($img, $icoPath)
        } else {
            $size = 256
            $ratio = [Math]::Min($size / $img.Width, $size / $img.Height)
            $newW = [Math]::Max(1, [int][Math]::Round($img.Width * $ratio))
            $newH = [Math]::Max(1, [int][Math]::Round($img.Height * $ratio))
            $posX = [int][Math]::Floor(($size - $newW) / 2)
            $posY = [int][Math]::Floor(($size - $newH) / 2)

            $bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
            $g = [System.Drawing.Graphics]::FromImage($bmp)
            $g.Clear([System.Drawing.Color]::Transparent)
            $g.InterpolationMode  = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $g.SmoothingMode      = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
            $g.PixelOffsetMode    = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
            $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
            $dstRect = New-Object System.Drawing.Rectangle($posX, $posY, $newW, $newH)
            $g.DrawImage($img, $dstRect, 0, 0, $img.Width, $img.Height, [System.Drawing.GraphicsUnit]::Pixel)

            $ms = New-Object IO.MemoryStream
            $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
            $pngBytes = $ms.ToArray()

            $fs = New-Object IO.FileStream($icoPath, [IO.FileMode]::Create, [IO.FileAccess]::Write)
            $bw = New-Object IO.BinaryWriter($fs)
            $bw.Write([UInt16]0)
            $bw.Write([UInt16]1)
            $bw.Write([UInt16]1)
            $bw.Write([Byte]0)
            $bw.Write([Byte]0)
            $bw.Write([Byte]0)
            $bw.Write([Byte]0)
            $bw.Write([UInt16]1)
            $bw.Write([UInt16]32)
            $bw.Write([UInt32]$pngBytes.Length)
            $bw.Write([UInt32]22)
            $bw.Write($pngBytes)
        }
    } finally {
        if ($bw)  { $bw.Close() }
        if ($fs)  { $fs.Close() }
        if ($ms)  { $ms.Dispose() }
        if ($g)   { $g.Dispose() }
        if ($bmp) { $bmp.Dispose() }
        if ($img) { $img.Dispose() }
    }
    [IO.File]::SetAttributes($icoPath, [IO.FileAttributes]::Hidden)
}

function Apply-DesktopIni($dirPath, $icoFileName) {
    # Commas in an .ico filename break desktop.ini IconResource parsing
    if ($icoFileName.Contains(',')) {
        $srcIco  = [IO.Path]::Combine($dirPath, $icoFileName)
        $safeIco = [IO.Path]::Combine($dirPath, 'folder.ico')
        if ([IO.File]::Exists($safeIco)) {
            [IO.File]::SetAttributes($safeIco, [IO.FileAttributes]::Normal)
        }
        [IO.File]::Copy($srcIco, $safeIco, $true)
        [IO.File]::SetAttributes($safeIco, [IO.FileAttributes]::Hidden)
        $icoFileName = 'folder.ico'
    }

    $iniPath = [IO.Path]::Combine($dirPath, 'desktop.ini')
    if ([IO.File]::Exists($iniPath)) {
        [IO.File]::SetAttributes($iniPath, [IO.FileAttributes]::Normal)
    }

    $relIcon = ".\$icoFileName"
    $usedApi = $false
    if ($script:HasHelper) {
        $usedApi = [FolderIconHelper]::SetFolderIcon($dirPath, $relIcon, 0)
    }

    $needWrite = (-not $usedApi) -or (-not [IO.File]::Exists($iniPath))
    if (-not $needWrite) {
        try {
            $txt = [IO.File]::ReadAllText($iniPath)
            if ($txt -notmatch [Regex]::Escape($relIcon)) { $needWrite = $true }
        } catch {
            $needWrite = $true
        }
    }

    if ($needWrite) {
        if ([IO.File]::Exists($iniPath)) {
            [IO.File]::SetAttributes($iniPath, [IO.FileAttributes]::Normal)
        }
        $content = "[.ShellClassInfo]`r`nIconResource=$relIcon,0`r`n"
        [IO.File]::WriteAllText($iniPath, $content, [Text.Encoding]::Unicode)
        [IO.File]::SetAttributes($iniPath, [IO.FileAttributes]([int][IO.FileAttributes]::Hidden -bor [int][IO.FileAttributes]::System))
    }

    $dirAttr = [int][IO.File]::GetAttributes($dirPath)
    if (($dirAttr -band [int][IO.FileAttributes]::ReadOnly) -eq 0) {
        [IO.File]::SetAttributes($dirPath, [IO.FileAttributes]($dirAttr -bor [int][IO.FileAttributes]::ReadOnly))
    }

    if ($script:HasHelper) {
        [FolderIconHelper]::NotifyPathChanged($dirPath)
    }
}

function Notify-Shell($rootDir) {
    if ($script:HasHelper) {
        if ($rootDir) {
            [FolderIconHelper]::NotifyPathChanged($rootDir)
        }
        try { [FolderIconHelper]::SHChangeNotify(0x08000000, 0, [IntPtr]::Zero, [IntPtr]::Zero) } catch {}
    }
}

function Try-ConvertCandidates($dirPath, $candidates) {
    $lastErr = ''
    foreach ($img in @($candidates)) {
        try {
            $outIco = [IO.Path]::Combine($dirPath, 'folder.ico')
            Convert-ImageToIco $img $outIco
            Apply-DesktopIni $dirPath 'folder.ico'
            return @{ Ok = $true; File = [IO.Path]::GetFileName($img); Error = '' }
        } catch {
            $lastErr = "$([IO.Path]::GetFileName($img)): $($_.Exception.Message)"
        }
    }
    return @{ Ok = $false; File = ''; Error = $lastErr }
}

$updated = 0; $kept = 0; $skipped = 0; $errors = 0

switch ($action) {
    'AUTO' {
        $dirs = @(Get-SubFolders $workDir)
        if ($dirs.Count -eq 0) { Write-Host 'No subfolders found in this directory.'; break }

        foreach ($d in $dirs) {
            $name = [IO.Path]::GetFileName($d)
            try {
                if (Test-FolderHasIcon $d) {
                    Write-Host "[KEEP] $name  (already has icon)"
                    $kept++
                    continue
                }

                $icos = @(Find-CandidateFiles $d @('.ico') $icoPref)
                if ($icos.Count -gt 0) {
                    $icoName = [IO.Path]::GetFileName($icos[0])
                    Apply-DesktopIni $d $icoName
                    Write-Host "[OK]   $name  <-  $icoName"
                    $updated++
                } else {
                    $imgs = @(Find-CandidateFiles $d $imgExts $imgPref)
                    if ($imgs.Count -gt 0) {
                        $res = Try-ConvertCandidates $d $imgs
                        if ($res.Ok) {
                            Write-Host "[CONV] $name  <-  $($res.File)"
                            $updated++
                        } else {
                            Write-Host "[ERR]  $name  -  $($res.Error)"
                            $errors++
                        }
                    } else {
                        Write-Host "[SKIP] $name  (no .ico or image found)"
                        $skipped++
                    }
                }
            } catch {
                Write-Host "[ERR]  $name  -  $($_.Exception.Message)"
                $errors++
            }
        }
        Notify-Shell $workDir
        Write-Host "`nDone! Updated: $updated | Kept Existing: $kept | Skipped: $skipped | Errors: $errors"
        Write-Host "Press F5 in Explorer if icons don't update immediately."
    }

    'REBUILD' {
        $dirs = @(Get-SubFolders $workDir)
        if ($dirs.Count -eq 0) { Write-Host 'No subfolders found in this directory.'; break }

        foreach ($d in $dirs) {
            $name = [IO.Path]::GetFileName($d)
            try {
                $imgs = @(Find-CandidateFiles $d $imgExts $imgPref)
                if ($imgs.Count -gt 0) {
                    $res = Try-ConvertCandidates $d $imgs
                    if ($res.Ok) {
                        Write-Host "[CONV] $name  <-  $($res.File)"
                        $updated++
                    } else {
                        Write-Host "[ERR]  $name  -  $($res.Error)"
                        $errors++
                    }
                } else {
                    Write-Host "[SKIP] $name  (no image found)"
                    $skipped++
                }
            } catch {
                Write-Host "[ERR]  $name  -  $($_.Exception.Message)"
                $errors++
            }
        }
        Notify-Shell $workDir
        Write-Host "`nDone! Rebuilt: $updated | Skipped: $skipped | Errors: $errors"
    }

    'SINGLE' {
        $targetInput = Clean-Path $arg1
        $fileInput   = Clean-Path $arg2

        $targetDir = $null
        if ([IO.Directory]::Exists($targetInput)) {
            $targetDir = [IO.Path]::GetFullPath($targetInput)
        } elseif ([IO.Directory]::Exists([IO.Path]::Combine($workDir, $targetInput))) {
            $targetDir = [IO.Path]::GetFullPath([IO.Path]::Combine($workDir, $targetInput))
        } else {
            Write-Host "[ERROR] Folder not found: $targetInput"
            break
        }

        $srcFile = $null
        if ([IO.File]::Exists($fileInput)) {
            $srcFile = [IO.Path]::GetFullPath($fileInput)
        } elseif ([IO.File]::Exists([IO.Path]::Combine($workDir, $fileInput))) {
            $srcFile = [IO.Path]::GetFullPath([IO.Path]::Combine($workDir, $fileInput))
        } elseif ([IO.File]::Exists([IO.Path]::Combine($targetDir, $fileInput))) {
            $srcFile = [IO.Path]::GetFullPath([IO.Path]::Combine($targetDir, $fileInput))
        } else {
            Write-Host "[ERROR] Icon/image file not found: $fileInput"
            break
        }

        try {
            $ext = [IO.Path]::GetExtension($srcFile).ToLowerInvariant()
            if ($ext -eq '.ico') {
                $srcParent = [IO.Path]::GetFullPath([IO.Path]::GetDirectoryName($srcFile))
                if ($srcParent -ieq $targetDir) {
                    Apply-DesktopIni $targetDir ([IO.Path]::GetFileName($srcFile))
                } else {
                    $dstIco = [IO.Path]::Combine($targetDir, 'folder.ico')
                    if ([IO.File]::Exists($dstIco)) {
                        [IO.File]::SetAttributes($dstIco, [IO.FileAttributes]::Normal)
                    }
                    [IO.File]::Copy($srcFile, $dstIco, $true)
                    [IO.File]::SetAttributes($dstIco, [IO.FileAttributes]::Hidden)
                    Apply-DesktopIni $targetDir 'folder.ico'
                }
                Write-Host "[OK] Applied icon to: $targetDir"
            } else {
                $dstIco = [IO.Path]::Combine($targetDir, 'folder.ico')
                Convert-ImageToIco $srcFile $dstIco
                Apply-DesktopIni $targetDir 'folder.ico'
                Write-Host "[OK] Converted and applied icon to: $targetDir"
            }
            Notify-Shell ([IO.Path]::GetDirectoryName($targetDir))
        } catch {
            Write-Host "[ERROR] $($_.Exception.Message)"
        }
    }

    'APPLY_ALL' {
        $fileInput = Clean-Path $arg1
        $srcFile = $null
        if ([IO.File]::Exists($fileInput)) {
            $srcFile = [IO.Path]::GetFullPath($fileInput)
        } elseif ([IO.File]::Exists([IO.Path]::Combine($workDir, $fileInput))) {
            $srcFile = [IO.Path]::GetFullPath([IO.Path]::Combine($workDir, $fileInput))
        } else {
            Write-Host "[ERROR] File not found: $fileInput"
            break
        }

        $dirs = @(Get-SubFolders $workDir)
        if ($dirs.Count -eq 0) { Write-Host 'No subfolders found in this directory.'; break }

        $ext = [IO.Path]::GetExtension($srcFile).ToLowerInvariant()
        $tempIco = $null
        $icoSource = $null
        try {
            if ($ext -eq '.ico') {
                $icoSource = $srcFile
            } else {
                $tempIco = [IO.Path]::Combine($env:TEMP, 'fic_shared_temp.ico')
                Convert-ImageToIco $srcFile $tempIco
                $icoSource = $tempIco
            }

            foreach ($d in $dirs) {
                $name = [IO.Path]::GetFileName($d)
                try {
                    $dstIco = [IO.Path]::Combine($d, 'folder.ico')
                    if ([IO.File]::Exists($dstIco)) {
                        [IO.File]::SetAttributes($dstIco, [IO.FileAttributes]::Normal)
                    }
                    [IO.File]::Copy($icoSource, $dstIco, $true)
                    [IO.File]::SetAttributes($dstIco, [IO.FileAttributes]::Hidden)
                    Apply-DesktopIni $d 'folder.ico'
                    Write-Host "[OK]  $name"
                    $updated++
                } catch {
                    Write-Host "[ERR] $name - $($_.Exception.Message)"
                    $errors++
                }
            }
            Notify-Shell $workDir
            Write-Host "`nDone! Updated: $updated | Errors: $errors"
        } catch {
            Write-Host "[ERROR] $($_.Exception.Message)"
        } finally {
            if ($tempIco -and [IO.File]::Exists($tempIco)) {
                [IO.File]::SetAttributes($tempIco, [IO.FileAttributes]::Normal)
                [IO.File]::Delete($tempIco)
            }
        }
    }

    'CLEAR' {
        $delIco = ((Clean-Path $arg1).ToUpperInvariant() -eq 'Y')
        $dirs = @(Get-SubFolders $workDir)
        if ($dirs.Count -eq 0) { Write-Host 'No subfolders found in this directory.'; break }

        foreach ($d in $dirs) {
            $name = [IO.Path]::GetFileName($d)
            try {
                $changed = $false
                $dirAttr = [int][IO.File]::GetAttributes($d)
                $cleanAttr = $dirAttr -band (-bnot [int][IO.FileAttributes]::ReadOnly) -band (-bnot [int][IO.FileAttributes]::System)
                if ($cleanAttr -ne $dirAttr) {
                    [IO.File]::SetAttributes($d, [IO.FileAttributes]$cleanAttr)
                    $changed = $true
                }

                $iniPath = [IO.Path]::Combine($d, 'desktop.ini')
                if ([IO.File]::Exists($iniPath)) {
                    [IO.File]::SetAttributes($iniPath, [IO.FileAttributes]::Normal)
                    [IO.File]::Delete($iniPath)
                    $changed = $true
                }

                if ($delIco) {
                    $icoPath = [IO.Path]::Combine($d, 'folder.ico')
                    if ([IO.File]::Exists($icoPath)) {
                        [IO.File]::SetAttributes($icoPath, [IO.FileAttributes]::Normal)
                        [IO.File]::Delete($icoPath)
                        $changed = $true
                    }
                }

                if ($changed) {
                    if ($script:HasHelper) { [FolderIconHelper]::NotifyPathChanged($d) }
                    Write-Host "[RESET] $name"
                    $updated++
                } else {
                    Write-Host "[NONE]  $name  (already default)"
                    $skipped++
                }
            } catch {
                Write-Host "[ERR]   $name - $($_.Exception.Message)"
                $errors++
            }
        }
        Notify-Shell $workDir
        Write-Host "`nDone! Reset: $updated | Already Default: $skipped | Errors: $errors"
    }
}