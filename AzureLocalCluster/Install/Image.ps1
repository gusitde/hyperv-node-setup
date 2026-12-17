# The install image of one server: the Azure Local image of Microsoft, with an answer file for this server and
# the scripts of the first start added to it, and with one change: its installer (sources\boot.wim) runs the
# script of the boot mirror before Windows Setup. An iDRAC offers a server one virtual drive, so everything the
# install needs is in one image. It is built with what Windows itself brings (IMAPI2 for the image, DISM for
# the installer): no other tool is needed on this server. The image holds the password of the local administrator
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
    $rules = New-Object System.Security.AccessControl.DirectorySecurity
    $rules.SetAccessRuleProtection($true, $false)
    foreach ($who in 'S-1-5-32-544', 'S-1-5-18') {
        $sid = New-Object System.Security.Principal.SecurityIdentifier($who)
        $all = @($sid, 'FullControl', 'ContainerInherit, ObjectInherit', 'None', 'Allow')
        $rules.AddAccessRule((New-Object -TypeName System.Security.AccessControl.FileSystemAccessRule -ArgumentList $all))
    }
    if ([System.IO.Directory]::Exists($folder)) { [System.IO.Directory]::SetAccessControl($folder, $rules) }
    else { $null = [System.IO.Directory]::CreateDirectory($folder, $rules) }
    return $folder
}

# Takes the folder of one server for this window of the wizard: a file in it is held open until the entry ends.
# Returns what holds it, or $null when another window holds it: two windows never work on one server, and a
# window never deletes what another one uses.
function Lock-ChapterTwoInstallFolder {
    param([string]$Folder)
    try { return [System.IO.File]::Open((Join-Path $Folder 'in-use'), 'OpenOrCreate', 'ReadWrite', 'None') }
    catch [System.IO.IOException] { return $null }
}

# Deletes the install files of one server: the image, the answer file, the scripts. The pictures of the screen
# stay: they hold no password.
function Reset-ChapterTwoInstallFiles {
    param([string]$Folder)
    $open = Join-Path $Folder 'stage\boot'
    $left = @()
    if ([System.IO.Directory]::Exists($open)) { $left = @(Get-WindowsImage -Mounted -ErrorAction SilentlyContinue | Where-Object { "$($_.Path)" -eq $open }) }
    if ($left.Count -gt 0) { try { $null = Dismount-WindowsImage -Path $open -Discard -ErrorAction Stop } catch { $null = $_ } }
    foreach ($name in 'media.iso', 'stage') {
        $path = Join-Path $Folder $name
        if ([System.IO.File]::Exists($path)) { [System.IO.File]::Delete($path) }
        if ([System.IO.Directory]::Exists($path)) { [System.IO.Directory]::Delete($path, $true) }
    }
}

# Deletes what a run left that was closed with its window: the image of a server, which holds a password, and
# the firewall rule of its port. A folder that another window of the wizard holds is in use, and is left alone.
function Reset-ChapterTwoInstallLeft {
    $top = Get-OutputPath 'HyperV-Node.install'
    if (-not [System.IO.Directory]::Exists($top)) { return }
    foreach ($folder in @([System.IO.Directory]::GetDirectories($top))) {
        $held = Lock-ChapterTwoInstallFolder -Folder $folder
        if (-not $held) { continue }
        try {
            $port = Join-Path $folder 'port'
            if ([System.IO.File]::Exists($port)) { Close-ChapterTwoMediaRule -Port ([int]([System.IO.File]::ReadAllText($port).Trim())) }
            Reset-ChapterTwoInstallFiles -Folder $folder
            if ([System.IO.File]::Exists($port)) { [System.IO.File]::Delete($port) }
        }
        finally {
            $held.Dispose()
            try { [System.IO.File]::Delete((Join-Path $folder 'in-use')) } catch { $null = $_ }
        }
    }
}

# Writes what is added to the image into a folder: the answer file for the top of the image, the script of the
# boot mirror and the start file that names it for the installer, and the scripts of the first start where Windows
# Setup takes them from. $Texts: @{ Answer; Pick; Shell; Complete; First }.
function Write-ChapterTwoInstallStage {
    param([string]$Folder, $Texts)
    $stage = Join-Path $Folder 'stage'
    $scripts = Join-Path $stage 'oem\$OEM$\$$\Setup\Scripts'
    foreach ($path in (Join-Path $stage 'top'), (Join-Path $stage 'pe'), $scripts) { $null = [System.IO.Directory]::CreateDirectory($path) }
    $plain = New-Object System.Text.UTF8Encoding($false)
    $ascii = [System.Text.Encoding]::ASCII
    [System.IO.File]::WriteAllText((Join-Path $stage 'top\autounattend.xml'), "$($Texts.Answer)", $plain)
    [System.IO.File]::WriteAllText((Join-Path $stage 'pe\azl-pick.cmd'), "$($Texts.Pick)", $ascii)
    [System.IO.File]::WriteAllText((Join-Path $stage 'pe\winpeshl.ini'), "$($Texts.Shell)", $ascii)
    [System.IO.File]::WriteAllText((Join-Path $scripts 'SetupComplete.cmd'), "$($Texts.Complete)", $ascii)
    [System.IO.File]::WriteAllText((Join-Path $scripts 'azl-first.ps1'), "$($Texts.First)", $plain)
    return $stage
}

# Makes the installer run the script of the boot mirror before Windows Setup. A copy of the installer of
# Microsoft's image (sources\boot.wim; of its images, the one of Windows Setup) is opened as a folder, the script
# and the start file that names it are put into it, and it is closed with the change. A copy that could not be
# changed is closed without it, and the build fails. Returns the path of the changed copy.
function Write-ChapterTwoInstallBoot {
    param([string]$Source, [string]$Stage)
    $wim = Join-Path $Stage 'boot.wim'
    $open = Join-Path $Stage 'boot'
    [System.IO.File]::Copy((Join-Path $Source 'sources\boot.wim'), $wim, $true)
    [System.IO.File]::SetAttributes($wim, [System.IO.FileAttributes]::Normal)
    $null = [System.IO.Directory]::CreateDirectory($open)
    $images = @(Get-WindowsImage -ImagePath $wim -ErrorAction Stop)
    $setup = @($images | Where-Object { "$($_.ImageName)" -like '*Setup*' })[0]
    if (-not $setup) { $setup = $images[-1] }
    $null = Mount-WindowsImage -ImagePath $wim -Index ([int]$setup.ImageIndex) -Path $open -ErrorAction Stop
    $done = $false
    try {
        $inside = Join-Path $open 'Windows\System32'
        foreach ($name in 'azl-pick.cmd', 'winpeshl.ini') { [System.IO.File]::Copy((Join-Path $Stage "pe\$name"), (Join-Path $inside $name), $true) }
        $done = $true
    }
    finally {
        if ($done) { $null = Dismount-WindowsImage -Path $open -Save -ErrorAction Stop }
        else { $null = Dismount-WindowsImage -Path $open -Discard -ErrorAction SilentlyContinue }
    }
    return $wim
}

# How the image starts on a server with UEFI: from the start file of Microsoft's image that asks for no key.
function Get-InstallImageStart {
    param([string]$Source)
    $start = Join-Path $Source 'efi\microsoft\boot\efisys_noprompt.bin'
    if (-not [System.IO.File]::Exists($start)) { throw "the image has no start file for an unattended install ($start)" }
    $boot = New-Object -ComObject IMAPI2FS.BootOptions
    $boot.AssignBootImage([HvnIsoWriter]::Open($start))
    $boot.Emulation = 0
    $boot.PlatformId = 0xEF
    return $boot
}

# Builds the image from the files of Microsoft's image ($Source: the top of the opened image, like F:\), the
# staged files, and the changed installer ($Installer), which takes the place of Microsoft's. The image starts
# without asking for a key. Returns the bytes that were written.
function Write-ChapterTwoInstallImage {
    param([string]$Source, [string]$Stage, [string]$Out, [string]$Label, [string]$Installer)
    Initialize-IsoWriter
    $boot = Get-InstallImageStart -Source $Source
    $image = New-Object -ComObject IMAPI2FS.MsftFileSystemImage
    $image.FileSystemsToCreate = 4
    $image.UDFRevision = 0x102
    $image.VolumeName = $Label
    $image.FreeMediaBlocks = 8388608
    $image.BootImageOptions = $boot
    $image.Root.AddTree($Source, $false)
    $image.Root.AddTree((Join-Path $Stage 'top'), $false)
    $sources = $image.Root.Item('sources')
    $sources.AddTree((Join-Path $Stage 'oem\$OEM$'), $true)
    $sources.Remove('boot.wim')
    $sources.AddFile('boot.wim', [HvnIsoWriter]::Open($Installer))
    $result = $image.CreateResultImage()
    $want = [long]$result.BlockSize * [long]$result.TotalBlocks
    $written = [HvnIsoWriter]::Write($Out, $result.ImageStream, [int]$result.BlockSize, [int]$result.TotalBlocks)
    # Windows lets go of the files that it read only when its objects are given back: the staged files are deleted next.
    foreach ($used in $result, $sources, $image, $boot) { $null = [System.Runtime.InteropServices.Marshal]::ReleaseComObject($used) }
    [System.GC]::Collect()
    [System.GC]::WaitForPendingFinalizers()
    if ($written -ne $want) { throw "the image was not written whole ($written of $want bytes)" }
    return $written
}

# Reads the image back that was built: it opens as a drive, holds the answer file, and its installer is the
# changed one: the two files have the same SHA-256. Throws when it is not so: an image with Microsoft's own
# installer would start Windows Setup without the proof of the disk.
function Test-ChapterTwoInstallImage {
    param([string]$Out, [string]$Installer)
    $opened = Mount-DiskImage -ImagePath $Out -PassThru -ErrorAction Stop
    try {
        $top = "$(($opened | Get-Volume -ErrorAction Stop).DriveLetter):\"
        $inside = Join-Path $top 'sources\boot.wim'
        if (-not [System.IO.File]::Exists((Join-Path $top 'autounattend.xml'))) { throw 'the image that was built holds no answer file' }
        if (-not [System.IO.File]::Exists($inside)) { throw 'the image that was built holds no installer' }
        $built = "$((Get-FileHash -LiteralPath $inside -Algorithm SHA256 -ErrorAction Stop).Hash)"
        $changed = "$((Get-FileHash -LiteralPath $Installer -Algorithm SHA256 -ErrorAction Stop).Hash)"
        if (-not $built -or $built -ne $changed) { throw 'the image that was built does not hold the changed installer' }
    }
    finally { $null = Dismount-DiskImage -ImagePath $Out -ErrorAction SilentlyContinue }
}

# Opens Microsoft's image as a drive of this server, builds the install image from it, and closes it again.
# Returns the bytes of the new image.
function Build-ChapterTwoInstallImage {
    param([string]$Iso, [string]$Stage, [string]$Out, [string]$Label)
    $opened = Mount-DiskImage -ImagePath $Iso -PassThru -ErrorAction Stop
    try {
        $letter = "$(($opened | Get-Volume -ErrorAction Stop).DriveLetter)"
        if (-not $letter) { throw "Windows gave the opened image $Iso no drive letter" }
        $installer = Write-ChapterTwoInstallBoot -Source "${letter}:\" -Stage $Stage
        $bytes = Write-ChapterTwoInstallImage -Source "${letter}:\" -Stage $Stage -Out $Out -Label $Label -Installer $installer
    }
    finally { $null = Dismount-DiskImage -ImagePath $Iso -ErrorAction SilentlyContinue }
    Test-ChapterTwoInstallImage -Out $Out -Installer $installer
    return $bytes
}
