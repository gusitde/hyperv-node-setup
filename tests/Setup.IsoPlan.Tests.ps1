# The dry-run line of step 1.7 (VM/VM.ps1, Write-IsoPlanLine): DONE when the ISO lies in its place already, TODO when it
# must be copied. Fictional names only. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Step 1.7 in the dry run' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:From = Join-Path $TestDrive 'share'
        $script:IsoDir = Join-Path $TestDrive 'data\ISO'
        foreach ($dir in @($script:From, $script:IsoDir)) { $null = [System.IO.Directory]::CreateDirectory($dir) }
        $script:Source = Join-Path $script:From 'server.iso'
        [System.IO.File]::WriteAllBytes($script:Source, [byte[]](1..64))
        $script:Cfg = New-HVCfg
        $script:Cfg.IsoPath = $script:Source
        $script:Cfg.IsoDir = $script:IsoDir
    }

    # S-ISO-1 The dry run of step 1.7 reads as done when the ISO lies in its place already.
    #   Given   the ISO is given from a share, and a file of its name lies in the ISO folder of the data volume,
    #   When    the dry run of phase 1 writes the line of step 1.7,
    #   Then    the line is DONE and names what was compared (the sizes, and that the step compares the content), when the
    #           sizes are equal; it is TODO "copy ... to ..." when the file is not there or its size differs; an ISO given
    #           at its place is DONE and used as it is,
    #   So that the dry run shows the work that is really left, as the step then does it,
    #   As measured by the one 1.7 line in each of the four cases.
    It 'S-ISO-1: the ISO in its place reads DONE with what was compared; a missing or other file reads TODO' {
        $kept = Join-Path $script:IsoDir 'server.iso'
        Write-IsoPlanLine -Cfg $script:Cfg
        @(Get-HVLineMatch '^(TODO|DONE) 1\.7 ') | Should -Be @("TODO 1.7 ISO: copy $($script:Source) to $($script:IsoDir)")

        [System.IO.File]::WriteAllBytes($kept, [byte[]](1..64))
        Clear-HVRun
        Write-IsoPlanLine -Cfg $script:Cfg
        $done = '^DONE 1\.7 ISO: {0} is there already, with the same size as {1} \(.+; only the sizes are compared here, the step compares ' +
            'the content before it keeps the file\)$'
        (Get-HVLineMatch ($done -f [regex]::Escape($kept), [regex]::Escape($script:Source))).Count | Should -Be 1

        [System.IO.File]::WriteAllBytes($kept, [byte[]](1..65))
        Clear-HVRun
        Write-IsoPlanLine -Cfg $script:Cfg
        (Get-HVLineMatch '^TODO 1\.7 ISO: copy ').Count | Should -Be 1 -Because 'another size is another file'

        $script:Cfg.IsoPath = $kept
        Clear-HVRun
        Write-IsoPlanLine -Cfg $script:Cfg
        @(Get-HVLineMatch '^(TODO|DONE) 1\.7 ') | Should -Be @("DONE 1.7 ISO: $kept is in its place already, and it is used as it is")
    }
}
