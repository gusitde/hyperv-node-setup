# Step 11 and 12 of chapter 2: what Microsoft's module of the VM placement (Moc) draws on the screen (S-DRN-14).
# Seen at the console on 22 December 2026: the module opens a progress box for every command and leaves it open, and
# the box came back over the page when chapter 2 was left. Measured on a real remote session: the setting that keeps
# such a box away works only inside the script that runs on the node, not on the server of the wizard. The real script
# texts run here in a PowerShell of their own, as on a node, against a stand-in of the module. No test reaches a
# server. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # A module Moc whose commands open a box and leave it open, and a folder of modules that holds it alone.
    function script:Set-BoxModule {
        $folder = Join-Path $TestDrive 'modules/Moc'
        $null = [System.IO.Directory]::CreateDirectory($folder)
        $text = @(
            "function Show-Box { Write-Progress -Activity 'Invoke-MocCommand' -Status 'Moc - Executing Moc command' }"
            "function Get-MocConfig { [pscustomobject]@{ cloudLocation = 'MocLocation' } }"
            "function Get-MocNode { param([string]`$Location) Show-Box; [pscustomobject]@{ Name = 'RUN-N2' } }"
            'function Remove-MocPhysicalNode { [CmdletBinding()] param([string]$nodeName) Show-Box }'
            'function New-MocPhysicalNode { [CmdletBinding()] param([string]$nodeName) Show-Box }'
        )
        [System.IO.File]::WriteAllLines((Join-Path $folder 'Moc.psm1'), [string[]]$text)
        return (Join-Path $TestDrive 'modules')
    }
    # Runs a script as a node runs it: its text, in a PowerShell of its own. Counts the boxes that are left open.
    function script:Invoke-BoxNode {
        param([string]$Text, [object[]]$With)
        $node = [powershell]::Create()
        try {
            $null = $node.AddScript($Text)
            foreach ($one in $With) { $null = $node.AddArgument($one) }
            $said = @($node.Invoke())
            $script:Boxes += @($node.Streams.Progress | Where-Object { $_.Activity -eq 'Invoke-MocCommand' }).Count
            return $said
        }
        finally { $node.Dispose() }
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'The VM placement: no box of Microsoft''s module is left on the page' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:Boxes = 0
        $script:ModulesWere = $env:PSModulePath
        $env:PSModulePath = "$(Set-BoxModule)$([System.IO.Path]::PathSeparator)$env:PSModulePath"
        Mock Invoke-ChapterTwoOnServer { Invoke-BoxNode -Text "$Script" -With @($Arguments) }
    }
    AfterEach { $env:PSModulePath = $script:ModulesWere }

    # Given a node whose module Moc opens a progress box with every command and never closes it; When the placement is
    # read, a node is taken out of it, and a node is put back into it; Then each answer is the list of the placement,
    # and no box reaches the screen; So that no command line of a Microsoft module stands over the wizard's page;
    # As measured by the answers and by the number of boxes that the three scripts leave open.
    It 'S-DRN-14: reading the VM placement, taking a node out and putting it back leave no progress box on the page' {
        $read = Get-ChapterTwoDrainPlacement -Node 'RUN-N1'
        "$($read.Known)|$($read.Nodes -join ',')" | Should -Be 'True|RUN-N2'
        @(Invoke-ChapterTwoPlacementOut -Via 'RUN-N2' -Node 'RUN-N1') | Should -Be @('RUN-N2')
        @(Invoke-ChapterTwoPlacementIn -Via 'RUN-N2' -Node 'RUN-N1') | Should -Be @('RUN-N2')
        $script:Boxes | Should -Be 0
    }
}
