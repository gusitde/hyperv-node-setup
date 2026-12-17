# The texts that are added to the install image of one server: the answer file of Windows Setup, the script that
# runs before Windows Setup, and the two scripts of the first start. Nobody stands at the server during the
# install, so every answer is in these texts.
# The system belongs on the mirror of the boot card (BOSS), and the installer numbers the disks in its own order:
# on a Dell server with an HBA its first disk is a data drive. So the answer file names the disk by the number
# that the old system of the server gave its boot mirror, and a script checks that number in the installer BY
# THE MODEL of the disk before anything is written: the wrong disk is refused, and nothing is changed.
# Windows Setup asks a question that no script can answer when the disk it installs to still holds a system, and
# no answer file takes that question away. So the script runs BEFORE Windows Setup (the installer's own start
# file names it), cleans the one disk that it has proven, and then starts Windows Setup itself.

# A text as it stands inside an XML file.
function ConvertTo-InstallXmlText {
    param([string]$Text)
    return [System.Security.SecurityElement]::Escape("$Text")
}

# The lines of the answer file that name the disk: Windows Setup makes the three partitions of a system on disk
# $Disk and on no other, and installs to the third.
function Get-InstallAnswerDiskLines {
    param([int]$Disk)
    $add = '<CreatePartition wcm:action="add">'
    $change = '<ModifyPartition wcm:action="add">'
    return @('      <DiskConfiguration>', '        <Disk wcm:action="add">', "          <DiskID>$Disk</DiskID><WillWipeDisk>true</WillWipeDisk>",
        '          <CreatePartitions>', "            $add<Order>1</Order><Type>EFI</Type><Size>500</Size></CreatePartition>",
        "            $add<Order>2</Order><Type>MSR</Type><Size>128</Size></CreatePartition>",
        "            $add<Order>3</Order><Type>Primary</Type><Extend>true</Extend></CreatePartition>", '          </CreatePartitions>',
        '          <ModifyPartitions>',
        "            $change<Order>1</Order><PartitionID>1</PartitionID><Format>FAT32</Format><Label>System</Label></ModifyPartition>",
        "            $change<Order>2</Order><PartitionID>2</PartitionID></ModifyPartition>",
        "            $change<Order>3</Order><PartitionID>3</PartitionID><Format>NTFS</Format><Label>OS</Label><Letter>C</Letter></ModifyPartition>",
        '          </ModifyPartitions>', '        </Disk>', '      </DiskConfiguration>',
        "      <ImageInstall><OSImage><InstallTo><DiskID>$Disk</DiskID><PartitionID>3</PartitionID></InstallTo></OSImage></ImageInstall>")
}

# The answer file. $Plan: @{ Name; TimeZone; Disk }: Disk is the number of the boot mirror. The password stands in
# it in the form that an answer file takes (a form, not a protection: the wizard's own function for it is used):
# the image that holds it is kept where only administrators read it, and is deleted after the install.
function Get-InstallAnswerText {
    param($Plan, [System.Security.SecureString]$Password)
    $name = ConvertTo-InstallXmlText -Text "$($Plan.Name)"
    $zone = ConvertTo-InstallXmlText -Text "$($Plan.TimeZone)"
    $secret = Get-GuestSecretValue -Secret $Password
    $part = 'processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS"'
    $root = '<unattend xmlns="urn:schemas-microsoft-com:unattend" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State">'
    $lines = @('<?xml version="1.0" encoding="utf-8"?>', $root,
        '  <settings pass="windowsPE">', "    <component name=`"Microsoft-Windows-International-Core-WinPE`" $part>",
        '      <SetupUILanguage><UILanguage>en-US</UILanguage></SetupUILanguage>',
        '      <InputLocale>en-US</InputLocale><SystemLocale>en-US</SystemLocale><UILanguage>en-US</UILanguage><UserLocale>en-US</UserLocale>',
        '    </component>', "    <component name=`"Microsoft-Windows-Setup`" $part>")
    $lines += @(Get-InstallAnswerDiskLines -Disk ([int]$Plan.Disk))
    $lines += @('      <UserData><AcceptEula>true</AcceptEula><FullName>Administrator</FullName><Organization>Azure Local</Organization></UserData>',
        '    </component>', '  </settings>', '  <settings pass="specialize">', "    <component name=`"Microsoft-Windows-Shell-Setup`" $part>",
        "      <ComputerName>$name</ComputerName><TimeZone>$zone</TimeZone>", '    </component>', '  </settings>',
        '  <settings pass="oobeSystem">', "    <component name=`"Microsoft-Windows-Shell-Setup`" $part>",
        '      <OOBE><HideEULAPage>true</HideEULAPage><HideLocalAccountScreen>true</HideLocalAccountScreen>',
        '        <HideOnlineAccountScreens>true</HideOnlineAccountScreens><ProtectYourPC>3</ProtectYourPC>',
        '        <SkipMachineOOBE>true</SkipMachineOOBE><SkipUserOOBE>true</SkipUserOOBE></OOBE>',
        "      <UserAccounts><AdministratorPassword><Value>$secret</Value><PlainText>false</PlainText></AdministratorPassword></UserAccounts>",
        '    </component>', '  </settings>', '</unattend>', '')
    return ($lines -join "`r`n")
}

# The lines of the script that read one disk and say whether it is the mirror of a boot card: HIT is 1 then. A
# disk counts when its model line STARTS with DELLBOSS, DELL BOSS or NVMe Dell BOSS: that is how the mirror of
# every kind of boot card names itself (the cards with SATA drives, and the one with NVMe drives). The installer
# has no PowerShell and no findstr, so the test is of the plainest kind. Every line that writes a file starts
# with its target: a number that stands before a > would be taken for a handle.
function Get-InstallPickReadLines {
    param([string]$Disk, [string]$In = '')
    return @("$In>%TEMP%\azl-d.txt echo select disk $Disk", "$In>>%TEMP%\azl-d.txt echo detail disk",
        "$In>%TEMP%\azl-o.txt 2>&1 diskpart /s %TEMP%\azl-d.txt", "${In}set HIT=0",
        "${In}for /f `"usebackq delims=`" %%L in (`"%TEMP%\azl-o.txt`") do (", "$In  set `"LN=%%L`"",
        "$In  if /i `"!LN:~0,8!`"==`"DELLBOSS`" set HIT=1", "$In  if /i `"!LN:~0,9!`"==`"DELL BOSS`" set HIT=1",
        "$In  if /i `"!LN:~0,14!`"==`"NVMe Dell BOSS`" set HIT=1", "$In)")
}

# The script that runs before Windows Setup, in the installer. It proves that disk $Disk is the mirror of a boot
# card, cleans that disk and no other, and starts Windows Setup. A disk that is not one is refused: nothing is
# changed, the script names the disks that are one, and the install waits there, where the picture of the screen
# shows it. The script never ends: Windows Setup restarts the server itself, and an installer whose start
# script ends restarts in the middle of the install.
function Get-InstallPickText {
    param([int]$Disk)
    $lines = @('@echo off', 'setlocal enabledelayedexpansion', 'wpeinit', 'echo.',
        "echo === Azure Local install: disk $Disk must be the boot mirror, a disk whose model starts with DELLBOSS ===")
    $lines += @(Get-InstallPickReadLines -Disk "$Disk")
    $lines += @('if not "%HIT%"=="1" goto wrong', "echo === Disk $Disk is the boot mirror. It is cleaned. No other disk is touched. ===",
        "> %TEMP%\azl-p.txt echo select disk $Disk", '>> %TEMP%\azl-p.txt echo clean', 'diskpart /s %TEMP%\azl-p.txt', 'if errorlevel 1 goto failed',
        'echo === Windows Setup starts. ===', '%SYSTEMDRIVE%\setup.exe', 'goto wait',
        ':wrong', "echo REFUSING: disk $Disk is not the mirror of a boot card. Nothing was changed. Windows is not installed.",
        'echo The disks of this server that are the mirror of a boot card:', 'for /l %%d in (0,1,39) do (')
    $lines += @(Get-InstallPickReadLines -Disk '%%d' -In '  ')
    $lines += @('  if "!HIT!"=="1" echo   disk %%d', ')', 'goto park',
        ':failed', "echo REFUSING: disk $Disk could not be cleaned. Windows is not installed.",
        ':park', 'echo The install does not go on. Switch the server off from the wizard, or from its iDRAC.',
        ':wait', '> nul ping -n 30 127.0.0.1', 'goto wait', '')
    return ($lines -join "`r`n")
}

# The start file of the installer: it names the script above as what the installer runs, in the place of Windows
# Setup. The script starts Windows Setup when the disk is proven.
function Get-InstallShellText {
    return ("[LaunchApps]`r`n%SYSTEMDRIVE%\Windows\System32\azl-pick.cmd`r`n")
}

# The script that Windows Setup runs at the end of the install: it runs the script of the first start now and at
# every start until that one says it is done, and then the start script that Microsoft's own image brings, which
# makes the system ready for Azure Arc. Our file takes the place of the image's own, so the image's own command is
# run from here, with the name and the network ports left as the answer file and the wizard set them.
function Get-InstallCompleteText {
    $first = 'C:\Windows\Setup\Scripts\azl-first.ps1'
    $own = "C:\startupScriptsWrapper.ps1 'C:\BootstrapPackage\bootstrap\content\Bootstrap-Setup.ps1 -Install"
    $own += " -SkipSerialNumberDerivedHostname -SkipNetworkAdapterRename -SkipRestart'"
    $lines = @('@echo off',
        "schtasks /create /tn AzlFirstStart /tr `"powershell -NoProfile -ExecutionPolicy Bypass -File $first`" /sc onstart /ru SYSTEM /rl HIGHEST /f",
        "powershell -NoProfile -ExecutionPolicy Bypass -File $first",
        "if exist C:\startupScriptsWrapper.ps1 powershell.exe -ExecutionPolicy Unrestricted -Command `"$own`"",
        'if not exist C:\startupScriptsWrapper.ps1 >>C:\Windows\Temp\azl-first.log echo the start script of the image was not found',
        'exit /b 0', '')
    return ($lines -join "`r`n")
}
