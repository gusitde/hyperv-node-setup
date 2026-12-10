# The entry L of the first page (HyperVNode/Log/SupportZip.ps1): one zip for support, next to the script. It holds the logs and
# the wizard's files without a VM list; the files with the VM list of the site only after a yes. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    # The names of the files in a zip, in name order.
    function global:Get-HVZipNames {
        param([string]$Path)
        $zip = [System.IO.Compression.ZipFile]::OpenRead($Path)
        try { return @($zip.Entries | ForEach-Object { $_.Name } | Sort-Object) } finally { $zip.Dispose() }
    }
}
AfterAll {
    Close-DetailLog
    Remove-Item -Path function:global:Get-HVZipNames -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The first page: the zip of the logs for support' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Close-DetailLog
    }

    It 'S-LOG-7: L, with no and then with yes: the zip holds the logs and the state files; the VM-list files only after the yes' {
        # Given: the folder of the script holds the logs of a run, files of the wizard with and without the VM list, and a file of its own
        $folder = Get-HVFolder
        $logs = @('HyperV-Node_20260131-101500.log', 'HyperV-Node_20260131-101500.detail.log', 'HyperV-Node_20260131-101500.events.csv')
        $state = @('HyperV-Node.answers.json', 'HyperV-Node.moves.json', 'HyperV-Node.port-names.json', 'HyperV-Node.delegation-commands.txt')
        $list = @('HyperV-Node.scan.json', 'HyperV-Node.vms.csv', 'HyperV-Node.report.html')
        foreach ($name in @($logs + $state + $list + 'notes-of-the-admin.txt')) {
            [System.IO.File]::WriteAllText([System.IO.Path]::Combine($folder, $name), "content of $name")
        }
        Set-HVAnswers @('L', 'n', '', 'L', 'y', '', '10')
        # When: the entry is chosen twice, the first time with no, the second with yes; then Exit
        Invoke-FirstPage -Cfg (New-HVCfg) | Should -Be 0
        # Then: two zips; the first holds the logs and the state files, the second the VM-list files as well; never the other file
        $written = @(Get-HVLineMatch '^OK Written: ')
        $written.Count | Should -Be 2
        $paths = @($written | ForEach-Object { ($_ -replace '^OK Written: ', '') -replace ' \(.*$', '' })
        $paths | ForEach-Object { Split-Path -Leaf $_ } | Should -Match '^HyperV-Node-support_\d{8}-\d{6}(-\d+)?\.zip$'
        Split-Path -Parent $paths[0] | Should -Be $folder
        Get-HVZipNames -Path $paths[0] | Should -Be @($logs + $state | Sort-Object)
        Get-HVZipNames -Path $paths[1] | Should -Be @($logs + $state + $list | Sort-Object)
        # Then, as measured by the printed lines: the path, the size and the number of files, and what a reader sees
        for ($i = 0; $i -lt 2; $i++) {
            $null = $written[$i] -match '\((\d+\.\d) MB, ([\d,]+) bytes, (\d+) files\)\.$'
            [long]($Matches[2] -replace ',', '') | Should -Be (New-Object System.IO.FileInfo($paths[$i])).Length
            [int]$Matches[3] | Should -Be (@(Get-HVZipNames -Path $paths[$i])).Count
        }
        $said = @(Get-HVLineMatch '^INFO A reader of the zip sees ')
        $said.Count | Should -Be 2
        $said[0] | Should -Not -Match 'VM list'
        $said[1] | Should -Match 'the VM list of both sides'
        @($said | Where-Object { $_ -match 'It holds no password\.$' }).Count | Should -Be 2
    }
}
