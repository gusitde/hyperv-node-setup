# Installs the tools of chapter 2 that are missing on this server: PowerShell modules of Microsoft from the PowerShell
# Gallery, and Windows features that bring commands only. It runs as the action of step 20.1, after its yes, and nowhere else.

# The NuGet provider that Install-Module needs: installed when this server has none of the needed version.
function Install-ChapterTwoNuGet {
    $have = @(Get-PackageProvider -ListAvailable -Name NuGet -ErrorAction SilentlyContinue |
        Where-Object { $_.Version -ge [version]$script:ChapterTwoNuGet })
    if ($have.Count -gt 0) { return }
    Write-Line 'INFO' 'Installing the NuGet provider that Install-Module needs ...'
    $null = Install-PackageProvider -Name NuGet -MinimumVersion $script:ChapterTwoNuGet -Scope AllUsers -Force -ErrorAction Stop
}

# Installs the missing modules for all users of this server, one by one. Windows PowerShell 5.1 speaks TLS 1.2 to the
# gallery only when told to: this window is told.
function Install-ChapterTwoModules {
    param([string[]]$Names)
    if (@($Names).Count -eq 0) { return }
    $tls = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
    [System.Net.ServicePointManager]::SecurityProtocol = $tls
    Install-ChapterTwoNuGet
    foreach ($name in @($Names)) {
        Write-Line 'INFO' "Installing the module $name from the PowerShell Gallery ..."
        Install-Module -Name $name -Repository $script:ChapterTwoGallery -Scope AllUsers -Force -AllowClobber -ErrorAction Stop
    }
}

# Installs the missing Windows features. Returns $true when Windows asks for a restart, which these features are not
# expected to do.
function Install-ChapterTwoFeatures {
    param([string[]]$Names)
    if (@($Names).Count -eq 0) { return $false }
    Reset-WindowContext
    Write-Line 'INFO' "Installing the Windows feature(s) $(@($Names) -join ', ') ..."
    $result = Install-WindowsFeature -Name @($Names) -ErrorAction Stop
    if (-not $result.Success) { throw "Install-WindowsFeature $(@($Names) -join ', ') did not succeed." }
    return ("$($result.RestartNeeded)" -ne 'No')
}

# Installs what the state names as not there. Returns $true when Windows asks for a restart.
function Install-ChapterTwoTools {
    param([object[]]$State)
    $missing = @($State | Where-Object { $_.State -ne 'there' })
    Install-ChapterTwoModules -Names @($missing | Where-Object { $_.Tool.Kind -eq 'gallery' } | ForEach-Object { $_.Tool.Name })
    return (Install-ChapterTwoFeatures -Names @($missing | Where-Object { $_.Tool.Kind -eq 'feature' } | ForEach-Object { $_.Tool.Name }))
}
