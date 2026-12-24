# Task 1.9, the answers: what Windows would ask at its first start is written into an answer file
# on the disk of the VM (the computer name, the time zone, the language, the password of its
# administrator), so that nothing is typed inside the VM. The password is typed at the console of
# this server, twice, and not shown. It is not saved and not logged; on the disk of the VM it stands
# in the answer file until Windows has used it at its first start, and Windows removes it then.

# The computer name a VM gets when none was given: the name of the VM, in capitals, without what a
# computer name cannot hold, 15 characters at most.
function Get-GuestDefaultName {
    param([string]$VMName)
    $name = ("$VMName".ToUpperInvariant() -replace '[^A-Z0-9-]', '').Trim('-')
    if ($name.Length -gt 15) { $name = $name.Substring(0, 15).Trim('-') }
    if (-not $name -or $name -match '\A\d+\z') { return 'TESTVM' }
    return $name
}

# A SecureString as text, for the moment it is needed. The caller lets go of it at once.
function ConvertFrom-GuestSecret {
    param([System.Security.SecureString]$Secret)
    $ptr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secret)
    try { return [System.Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) }
    finally { [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) }
}

# The way back: a text that is a secret, as a SecureString. The text comes in a table, @{ Text = ... }, and is taken
# out of it. Windows can be told to write down what every command and function of PowerShell is given (module
# logging): a secret that is given as text would stand in that log, of a table only its kind stands there. So no
# command and no function of the wizard is given a secret as text (tests/Security.SecretText.Tests.ps1).
function ConvertTo-GuestSecret {
    param([hashtable]$Held)
    $secret = [System.Security.SecureString]::new()
    foreach ($sign in "$($Held.Text)".ToCharArray()) { $secret.AppendChar($sign) }
    $Held.Text = $null
    return $secret
}

# Why Windows would refuse a password for its administrator, or '': it wants 8 characters or more,
# and three of the four kinds (capital letters, small letters, digits, other signs).
function Get-GuestSecretProblem {
    param([System.Security.SecureString]$Secret)
    $text = ConvertFrom-GuestSecret -Secret $Secret
    $kinds = @(($text -cmatch '[A-Z]'), ($text -cmatch '[a-z]'), ($text -match '\d'), ($text -match '[^A-Za-z0-9]')) | Where-Object { $_ }
    $short = ($text.Length -lt 8)
    $text = $null
    if ($short) { return 'it is shorter than 8 characters' }
    if (@($kinds).Count -lt 3) { return 'it needs three of: capital letters, small letters, digits, other signs' }
    return ''
}

# True when two typed passwords are the same.
function Test-GuestSecretSame {
    param([System.Security.SecureString]$One, [System.Security.SecureString]$Other)
    return ((ConvertFrom-GuestSecret -Secret $One) -ceq (ConvertFrom-GuestSecret -Secret $Other))
}

# One password prompt that does not show what is typed. $null when the console cannot take it. The
# detail log gets the prompt and "(not shown)": never the password, never its length.
function Read-GuestSecret {
    param([string]$Prompt)
    Write-DetailLog -Kind 'ASK' -Text $Prompt.Trim()
    if (-not (Test-CanAsk)) { Write-DetailLog -Kind 'ANSWER' -Text 'nobody can answer'; return $null }
    Clear-PendingInput
    try { $secret = Read-Host -Prompt $Prompt -AsSecureString }
    catch { Write-DetailLog -Kind 'ANSWER' -Text 'nobody can answer'; return $null }
    Write-DetailLog -Kind 'ANSWER' -Text '(not shown)'
    return $secret
}

# The password of the VM's administrator: typed twice, three tries. Returns it, or $null.
function Read-GuestPassword {
    param($Cfg)
    Write-Host ''
    Write-Host "  Password for the administrator ($($Cfg.VMAdminUser)) of the VM $($Cfg.VMName)" -ForegroundColor White
    Write-Explain @('Typed twice; it is not shown, not written to the log and not saved. Keep it: you sign in to the VM with it.',
        'Windows wants 8 characters or more, with three of: capital letters, small letters, digits, other signs.')
    for ($try = 1; $try -le 3; $try++) {
        $one = Read-GuestSecret -Prompt '  Password (it is not shown)'
        if (-not $one -or $one.Length -eq 0) { return $null }
        $why = Get-GuestSecretProblem -Secret $one
        if ($why) { Write-Line 'WARN' "Windows would refuse this password: $why."; continue }
        $two = Read-GuestSecret -Prompt '  The same password again'
        if ($two -and (Test-GuestSecretSame -One $one -Other $two)) { return $one }
        Write-Line 'WARN' 'The two passwords are not the same.'
    }
    return $null
}

# What Windows is told at its first start, in one place: the edition, the computer name, the time
# zone and the keyboard of this host, and the password. Language is filled in from the image.
function New-GuestPlan {
    param($Cfg, [System.Security.SecureString]$Secret)
    $name = "$($Cfg.VMComputerName)"
    if (-not $name) { $name = Get-GuestDefaultName -VMName $Cfg.VMName }
    return @{ Image = "$($Cfg.VMImageName)"; ComputerName = $name; TimeZone = "$((Get-TimeZone).Id)"; Locale = "$((Get-Culture).Name)"
        Language = ''; Secret = $Secret }
}

# The password as an answer file holds it: with the word AdministratorPassword behind it, as
# UTF-16, in base64. That is a form, not a protection.
function Get-GuestSecretValue {
    param([System.Security.SecureString]$Secret)
    $bytes = [System.Text.Encoding]::Unicode.GetBytes((ConvertFrom-GuestSecret -Secret $Secret) + 'AdministratorPassword')
    try { return [Convert]::ToBase64String($bytes) }
    finally { [Array]::Clear($bytes, 0, $bytes.Length) }
}

# The answer file as text. Every value is written so that it cannot break the file.
function Get-GuestAnswerXml {
    param($Guest)
    $esc = { param($t) [System.Security.SecurityElement]::Escape("$t") }
    $language = "$($Guest.Language)"
    if (-not $language) { $language = "$($Guest.Locale)" }
    $attrs = 'processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS"'
    $lines = @('<?xml version="1.0" encoding="utf-8"?>', '<unattend xmlns="urn:schemas-microsoft-com:unattend">', '<settings pass="specialize">',
        "<component name=`"Microsoft-Windows-Shell-Setup`" $attrs>",
        "<ComputerName>$(& $esc $Guest.ComputerName)</ComputerName><TimeZone>$(& $esc $Guest.TimeZone)</TimeZone>", '</component>', '</settings>',
        '<settings pass="oobeSystem">', "<component name=`"Microsoft-Windows-International-Core`" $attrs>",
        "<InputLocale>$(& $esc $Guest.Locale)</InputLocale><SystemLocale>$(& $esc $Guest.Locale)</SystemLocale>",
        "<UILanguage>$(& $esc $language)</UILanguage><UserLocale>$(& $esc $Guest.Locale)</UserLocale>", '</component>',
        "<component name=`"Microsoft-Windows-Shell-Setup`" $attrs>",
        '<OOBE><HideEULAPage>true</HideEULAPage><HideLocalAccountScreen>true</HideLocalAccountScreen>',
        '<HideOnlineAccountScreens>true</HideOnlineAccountScreens><HideWirelessSetupInOOBE>true</HideWirelessSetupInOOBE>',
        '<ProtectYourPC>3</ProtectYourPC></OOBE>',
        "<UserAccounts><AdministratorPassword><Value>$(Get-GuestSecretValue -Secret $Guest.Secret)</Value><PlainText>false</PlainText>",
        '</AdministratorPassword></UserAccounts>', '</component>', '</settings>', '</unattend>')
    return ($lines -join "`r`n")
}

# Writes the answer file where Windows looks for it at its first start: \Windows\Panther on the
# Windows partition of the VM disk.
function Save-GuestAnswer {
    param([string]$Windows, $Guest)
    $dir = "$Windows`:\Windows\Panther"
    if (-not (Test-Path -LiteralPath $dir)) { $null = New-Item -ItemType Directory -Path $dir -Force }
    [System.IO.File]::WriteAllText((Join-Path $dir 'unattend.xml'), (Get-GuestAnswerXml -Guest $Guest), (New-Object System.Text.UTF8Encoding($false)))
}
