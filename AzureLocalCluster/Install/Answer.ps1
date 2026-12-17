# The texts that are added to the install image of one server: the answer file of Windows Setup, the script that
# finds the boot mirror in the installer, and the two scripts of the first start. Nobody stands at the server
# during the install, so every answer is in these texts.
# The system drive is found BY ITS MODEL, in the installer itself: on a Dell server the system belongs on the
# mirror of the boot card (BOSS), and the installer numbers the disks in its own order, in which the first disk
# is often a data drive. The script looks at every disk, takes the one disk whose model says that it is the
# mirror of a boot card, prepares that disk and no other, and Windows Setup installs to the place that was
# prepared. With no such disk, or with more than one, it refuses: the install stops, and nothing is written.

# A text as it stands inside an XML file.
function ConvertTo-InstallXmlText {
    param([string]$Text)
    return [System.Security.SecurityElement]::Escape("$Text")
}

# The answer file. The disk is not named in it: the script of the boot mirror prepares the disk first, and Windows
# Setup then installs to the one place that is ready. $Plan: @{ Name; TimeZone }. The password stands in it in the
# form that an answer file takes (a form, not a protection: the wizard's own function for it is used): the image
# that holds it is kept where only administrators read it, and is deleted after the install.
function Get-InstallAnswerText {
    param($Plan, [System.Security.SecureString]$Password)
    $name = ConvertTo-InstallXmlText -Text "$($Plan.Name)"
    $zone = ConvertTo-InstallXmlText -Text "$($Plan.TimeZone)"
    $secret = Get-GuestSecretValue -Secret $Password
    $part = 'processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS"'
    $pick = 'cmd /c for %i in (C D E F G H I J K L M N O P Q R S T U V W Y Z) do if exist %i:\azl\pick.cmd call %i:\azl\pick.cmd'
    $root = '<unattend xmlns="urn:schemas-microsoft-com:unattend" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State">'
    $lines = @('<?xml version="1.0" encoding="utf-8"?>', $root,
        '  <settings pass="windowsPE">', "    <component name=`"Microsoft-Windows-International-Core-WinPE`" $part>",
        '      <SetupUILanguage><UILanguage>en-US</UILanguage></SetupUILanguage>',
        '      <InputLocale>en-US</InputLocale><SystemLocale>en-US</SystemLocale><UILanguage>en-US</UILanguage><UserLocale>en-US</UserLocale>',
        '    </component>', "    <component name=`"Microsoft-Windows-Setup`" $part>",
        '      <RunSynchronous><RunSynchronousCommand wcm:action="add"><Order>1</Order>', "        <Path>$pick</Path>",
        '        <Description>find and prepare the boot mirror</Description></RunSynchronousCommand></RunSynchronous>',
        '      <ImageInstall><OSImage><InstallToAvailablePartition>true</InstallToAvailablePartition></OSImage></ImageInstall>',
        '      <UserData><AcceptEula>true</AcceptEula><FullName>Administrator</FullName><Organization>Azure Local</Organization></UserData>',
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

# The script that finds and prepares the boot mirror, for the installer: it has no PowerShell, so the script is of
# the plainest kind. A disk counts when the first words of its model are DELLBOSS or DELL BOSS: that is how the
# mirror of every kind of boot card names itself. A script that refuses never ends: the install waits there, and
# the picture of the screen shows why.
function Get-InstallPickText {
    $lines = @('@echo off', 'setlocal enabledelayedexpansion', 'echo.',
        'echo === Looking for the boot mirror: the one disk whose model starts with DELLBOSS or DELL BOSS ===',
        'set FOUND=', 'set MANY=0', 'for /l %%d in (0,1,39) do (', '  echo select disk %%d> %TEMP%\azl-d.txt', '  echo detail disk>> %TEMP%\azl-d.txt',
        '  diskpart /s %TEMP%\azl-d.txt > %TEMP%\azl-o.txt 2>&1', '  set HIT=0', '  for /f "usebackq delims=" %%L in ("%TEMP%\azl-o.txt") do (',
        '    set "LN=%%L"', '    if /i "!LN:~0,8!"=="DELLBOSS" set HIT=1', '    if /i "!LN:~0,9!"=="DELL BOSS" set HIT=1', '  )',
        '  if "!HIT!"=="1" (', '    echo   disk %%d is a boot mirror', '    if defined FOUND (set MANY=1) else (set FOUND=%%d)', '  )', ')',
        'if not defined FOUND goto none', 'if "%MANY%"=="1" goto many',
        'echo === The boot mirror is disk %FOUND%. It is cleaned and prepared. No other disk is touched. ===',
        'echo select disk %FOUND%> %TEMP%\azl-p.txt', 'echo clean>> %TEMP%\azl-p.txt', 'echo convert gpt>> %TEMP%\azl-p.txt',
        'echo create partition efi size=500>> %TEMP%\azl-p.txt', 'echo format quick fs=fat32 label=System>> %TEMP%\azl-p.txt',
        'echo create partition msr size=128>> %TEMP%\azl-p.txt', 'echo create partition primary>> %TEMP%\azl-p.txt',
        'echo format quick fs=ntfs label=AZLOS>> %TEMP%\azl-p.txt', 'diskpart /s %TEMP%\azl-p.txt', 'if errorlevel 1 goto failed',
        'echo === The boot mirror is ready. Windows Setup installs to it. ===', 'exit /b 0',
        ':none', 'echo REFUSING: no disk of this server is the mirror of a boot card. Nothing was changed.', 'goto park',
        ':many', 'echo REFUSING: more than one disk says that it is the mirror of a boot card. Nothing was changed.', 'goto park',
        ':failed', 'echo REFUSING: the boot mirror could not be prepared. Windows is not installed.',
        ':park', 'echo The install does not go on. The wizard shows this screen. Switch the server off from the wizard.',
        ':wait', 'ping -n 30 127.0.0.1 > nul', 'goto wait', '')
    return ($lines -join "`r`n")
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
        "if exist C:\startupScriptsWrapper.ps1 powershell.exe -ExecutionPolicy Unrestricted -Command `"$own`"", 'exit /b 0', '')
    return ($lines -join "`r`n")
}
