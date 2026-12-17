# The install image of one server: the Azure Local image of Microsoft as it is, with an answer file for this
# server, the script that finds the boot mirror, and the scripts of the first start added to it. An iDRAC offers a
# server one virtual drive, so everything the install needs is in one image. It is built with what Windows itself
# brings (IMAPI2): no other tool is needed on this server. The image holds the password of the local administrator
# of the new system, so it lies in a folder that only administrators can read, and is deleted after the install.

# Writing the image to a file, in C#: PowerShell cannot read the stream that Windows hands back.
$script:IsoWriterSource = @'
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;
public static class HvnIsoWriter
{
    [DllImport("shlwapi.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
    private static extern int SHCreateStreamOnFileEx(string file, uint mode, uint attributes, bool create, IStream template, out IStream stream);

    public static IStream Open(string file)
    {
        IStream stream;
        int result = SHCreateStreamOnFileEx(file, 0x20, 0x80, false, null, out stream);
        if (result != 0) { throw new IOException("the file could not be opened (" + result + "): " + file); }
        return stream;
    }
    public static long Write(string path, object image, int blockSize, int blocks)
    {
        IStream source = (IStream)image;
        long total = (long)blockSize * (uint)blocks;
        byte[] buffer = new byte[blockSize * 1024];
        IntPtr got = Marshal.AllocHGlobal(4);
        long written = 0;
        try
        {
            using (FileStream target = new FileStream(path, FileMode.Create, FileAccess.Write, FileShare.None))
            {
                while (written < total)
                {
                    int want = (int)Math.Min((long)buffer.Length, total - written);
                    source.Read(buffer, want, got);
                    int read = Marshal.ReadInt32(got);
                    if (read <= 0) { break; }
                    target.Write(buffer, 0, read);
                    written += read;
                }
            }
        }
        finally { Marshal.FreeHGlobal(got); }
        return written;
    }
}
'@

# Loads the writer, once in a session of PowerShell.
function Initialize-IsoWriter {
    if ('HvnIsoWriter' -as [type]) { return }
    try { Add-Type -TypeDefinition $script:IsoWriterSource -Language CSharp -ErrorAction Stop }
    catch { throw "the writer of the install image could not be loaded on this server ($(("$($_.Exception.Message)" -split "`r?`n")[0]))" }
}

# The folder of the install files of one server, next to the script, by its service tag. Only administrators and
# the system can read it: what lies in it holds a password. It is made when it is not there.
function Get-ChapterTwoInstallFolder {
    param([string]$Tag)
    $folder = Join-Path (Get-OutputPath 'HyperV-Node.install') $Tag
    if ([System.IO.Directory]::Exists($folder)) { return $folder }
    $rules = New-Object System.Security.AccessControl.DirectorySecurity
    $rules.SetAccessRuleProtection($true, $false)
    foreach ($who in 'S-1-5-32-544', 'S-1-5-18') {
        $sid = New-Object System.Security.Principal.SecurityIdentifier($who)
        $all = @($sid, 'FullControl', 'ContainerInherit, ObjectInherit', 'None', 'Allow')
        $rules.AddAccessRule((New-Object -TypeName System.Security.AccessControl.FileSystemAccessRule -ArgumentList $all))
    }
    $null = [System.IO.Directory]::CreateDirectory($folder, $rules)
    return $folder
}

# Deletes the install files of one server: the image, the answer file, the scripts. The pictures of the screen
# stay: they hold no password.
function Reset-ChapterTwoInstallFiles {
    param([string]$Folder)
    foreach ($name in 'media.iso', 'stage') {
        $path = Join-Path $Folder $name
        if ([System.IO.File]::Exists($path)) { [System.IO.File]::Delete($path) }
        if ([System.IO.Directory]::Exists($path)) { [System.IO.Directory]::Delete($path, $true) }
    }
}

# Deletes the install files of every server: what a run left that was closed with its window. An image holds a
# password, so none stays from one run to the next.
function Reset-ChapterTwoInstallLeft {
    $top = Get-OutputPath 'HyperV-Node.install'
    if (-not [System.IO.Directory]::Exists($top)) { return }
    foreach ($folder in @([System.IO.Directory]::GetDirectories($top))) { Reset-ChapterTwoInstallFiles -Folder $folder }
}

# Writes what is added to the image into a folder: the answer file and the script of the boot mirror at the top,
# and the scripts of the first start where Windows Setup takes them from. $Texts: @{ Answer; Pick; Complete; First }.
function Write-ChapterTwoInstallStage {
    param([string]$Folder, $Texts)
    $stage = Join-Path $Folder 'stage'
    $scripts = Join-Path $stage 'oem\$OEM$\$$\Setup\Scripts'
    foreach ($path in (Join-Path $stage 'top\azl'), $scripts) { $null = [System.IO.Directory]::CreateDirectory($path) }
    $plain = New-Object System.Text.UTF8Encoding($false)
    $ascii = [System.Text.Encoding]::ASCII
    [System.IO.File]::WriteAllText((Join-Path $stage 'top\autounattend.xml'), "$($Texts.Answer)", $plain)
    [System.IO.File]::WriteAllText((Join-Path $stage 'top\azl\pick.cmd'), "$($Texts.Pick)", $ascii)
    [System.IO.File]::WriteAllText((Join-Path $scripts 'SetupComplete.cmd'), "$($Texts.Complete)", $ascii)
    [System.IO.File]::WriteAllText((Join-Path $scripts 'azl-first.ps1'), "$($Texts.First)", $plain)
    return $stage
}

# Builds the image from the files of Microsoft's image ($Source: the top of the opened image, like F:\) and the
# staged files. The image starts without asking for a key. Returns the bytes that were written.
function Write-ChapterTwoInstallImage {
    param([string]$Source, [string]$Stage, [string]$Out, [string]$Label)
    Initialize-IsoWriter
    $start = Join-Path $Source 'efi\microsoft\boot\efisys_noprompt.bin'
    if (-not [System.IO.File]::Exists($start)) { throw "the image has no start file for an unattended install ($start)" }
    $boot = New-Object -ComObject IMAPI2FS.BootOptions
    $boot.AssignBootImage([HvnIsoWriter]::Open($start))
    $boot.Emulation = 0
    $boot.PlatformId = 0xEF
    $image = New-Object -ComObject IMAPI2FS.MsftFileSystemImage
    $image.FileSystemsToCreate = 4
    $image.UDFRevision = 0x102
    $image.VolumeName = $Label
    $image.FreeMediaBlocks = 8388608
    $image.BootImageOptions = $boot
    $image.Root.AddTree($Source, $false)
    $image.Root.AddTree((Join-Path $Stage 'top'), $false)
    $image.Root.Item('sources').AddTree((Join-Path $Stage 'oem\$OEM$'), $true)
    $result = $image.CreateResultImage()
    return [HvnIsoWriter]::Write($Out, $result.ImageStream, [int]$result.BlockSize, [int]$result.TotalBlocks)
}

# Opens Microsoft's image as a drive of this server, builds the install image from it, and closes it again.
# Returns the bytes of the new image.
function Build-ChapterTwoInstallImage {
    param([string]$Iso, [string]$Stage, [string]$Out, [string]$Label)
    $opened = Mount-DiskImage -ImagePath $Iso -PassThru -ErrorAction Stop
    try {
        $letter = "$(($opened | Get-Volume -ErrorAction Stop).DriveLetter)"
        if (-not $letter) { throw "Windows gave the opened image $Iso no drive letter" }
        return (Write-ChapterTwoInstallImage -Source "${letter}:\" -Stage $Stage -Out $Out -Label $Label)
    }
    finally { $null = Dismount-DiskImage -ImagePath $Iso -ErrorAction SilentlyContinue }
}
