# The banner of the first page.

$script:ProductName = 'HYPER-V NODE SETUP'
$script:ProductTagline = 'Dell host to Hyper-V node, linked with Azure Local'
$script:ProductStages = @('set up', 'link', 'scan', 'report', 'move')

# A block or line character by its code, so that this file stays ASCII on disk.
function Get-Glyph {
    param([ValidateSet('Light', 'Medium', 'Dark', 'Full', 'Line')][string]$Name)
    $codes = @{ Light = 0x2591; Medium = 0x2592; Dark = 0x2593; Full = 0x2588; Line = 0x2500 }
    return [string][char]$codes[$Name]
}

function Write-Banner {
    $up = ((Get-Glyph Light) * 3) + ((Get-Glyph Medium) * 3) + ((Get-Glyph Dark) * 3) + ((Get-Glyph Full) * 3)
    $down = ((Get-Glyph Full) * 3) + ((Get-Glyph Dark) * 3) + ((Get-Glyph Medium) * 3) + ((Get-Glyph Light) * 3)
    $line = Get-Glyph Line
    Write-Host ''
    Write-Host ('  ' + $up) -NoNewline -ForegroundColor Cyan
    Write-Host " $script:ProductName " -NoNewline -ForegroundColor White
    Write-Host $down -ForegroundColor Cyan
    Write-Host "  $script:ProductTagline  " -NoNewline -ForegroundColor Cyan
    Write-Host "V $script:ScriptVersion" -ForegroundColor DarkGray
    Write-Host ('  ' + ($script:ProductStages -join " $line ")) -ForegroundColor DarkGray
    Write-Host '  Every run is logged next to the script  -  Ctrl+C exits at any time' -ForegroundColor DarkGray
    Write-Host ('  ' + ($line * 70)) -ForegroundColor DarkCyan
    Write-Host ''
    Write-Explain 'This walks you through one phase at a time. Nothing is changed without', 'showing you first and asking.'
}
