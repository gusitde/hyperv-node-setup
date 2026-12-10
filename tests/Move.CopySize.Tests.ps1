# Phase 5, the move by copy: the size of a file is what was read from it, not what its folder lists, and a configuration file that
# Hyper-V wrote meanwhile is copied again (S-COPYSIZE-1 to S-COPYSIZE-5), one case each, named after its id. Given is the set-up, When
# the action, Then and As measured by the assertions. The files are real files in the temp folder of the test
# (Helpers/Extra.MoveKeep.ps1); what Hyper-V does to a file is done at the end of a read (the progress bar's last call). In
# S-COPYSIZE-4 the copy itself is a stand-in: a destination that kept fewer bytes than were read.
# Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')

    # One file of a copy list: a real file of the node with $Bytes bytes, and where its copy goes on this server.
    function New-HVSizeFile {
        param([string]$Leaf, [string]$Kind, [int]$Bytes)
        $from = Add-HVKeepFile -Path "C:\ClusterStorage\Volume1\APP-VM-01\$Leaf" -Fqdn $global:HVKeepNode -Bytes $Bytes
        return @{ From = $from; To = (Get-HVKeepOpen -Path "V:\Hyper-V\APP-VM-01\$Leaf"); Kind = $Kind; Leaf = $Leaf }
    }

    # The SHA-256 of a real file, as hex.
    function Get-HVSizeHash {
        param([string]$Path)
        $sha = [System.Security.Cryptography.SHA256]::Create()
        return ([System.BitConverter]::ToString($sha.ComputeHash([System.IO.File]::ReadAllBytes($Path))) -replace '-', '')
    }

    # Stands for a program that writes a file at the moment a read of the copy ends: $global:HVSizeWrite is run then, with the count
    # of the reads that ended so far.
    function Install-HVSizeWriter {
        $global:HVSizeEnded = 0
        $ended = { $Completed -and "$Activity" -like 'Copying *' }
        Mock Write-Progress { $global:HVSizeEnded++; & $global:HVSizeWrite $global:HVSizeEnded "$Activity" } -ParameterFilter $ended
    }
    $script:Cfg = @{ CopyVerify = 'hash'; PollSeconds = 1; GuestStopMinutes = 1 }
}
AfterAll { Restore-HVEnvironment }

Describe 'The size of a copied file is what was read from it' {
    BeforeEach { Initialize-HVKeep }

    It 'S-COPYSIZE-1: a run state file that its folder lists with an old size is copied, and compared with the bytes that were read' {
        $file = New-HVSizeFile -Leaf "$global:HVKeepId.VMRS" -Kind 'configuration' -Bytes 36864
        $global:HVSizeListed = $file.From
        Mock Get-Item { [pscustomobject]@{ Length = [int64]49152 } } -ParameterFilter { "$LiteralPath" -eq $global:HVSizeListed }
        { Copy-MoveFiles -List @($file) -Cfg $script:Cfg } | Should -Not -Throw
        $file.Bytes | Should -Be 36864
        [System.IO.File]::ReadAllBytes($file.To).Length | Should -Be 36864
        (Get-HVSizeHash $file.To) | Should -Be (Get-HVSizeHash $file.From)
        @(Get-HVLineMatch '^INFO Copying the configuration .*\.VMRS \(36 KB\) \.\.\.$').Count | Should -Be 1
        @(Get-HVLineMatch '^OK .*\.VMRS: the copy is the same as the file \(SHA-256 ').Count | Should -Be 1
    }

    It 'S-COPYSIZE-2: a configuration file that was written while it was copied is copied again: the copy is the file as it is at the end' {
        $file = New-HVSizeFile -Leaf "$global:HVKeepId.vmgs" -Kind 'configuration' -Bytes 4096
        $global:HVSizeWrite = { param($n) if ($n -eq 1) { [System.IO.File]::WriteAllBytes($global:HVSizeListed, [byte[]](@(7) * 5000)) } }
        $global:HVSizeListed = $file.From
        Install-HVSizeWriter
        Copy-MoveFiles -List @($file) -Cfg $script:Cfg
        $file.Bytes | Should -Be 5000
        [System.IO.File]::ReadAllBytes($file.To).Length | Should -Be 5000
        (Get-HVSizeHash $file.To) | Should -Be (Get-HVSizeHash $file.From)
        @(Get-HVLineMatch '^INFO .*\.vmgs changed while it was copied \(Hyper-V still wrote it\): it is copied again\.$').Count | Should -Be 1
        @(Get-HVLineMatch '^OK .*\.vmgs: the copy is the same as the file \(SHA-256 ').Count | Should -Be 1
    }

    It 'S-COPYSIZE-3: a configuration file that keeps changing past the wait stops the copy, and the copy made so far can be removed' {
        $file = New-HVSizeFile -Leaf "$global:HVKeepId.vmgs" -Kind 'configuration' -Bytes 4096
        $global:HVSizeListed = $file.From
        $global:HVSizeWrite = { param($n) [System.IO.File]::WriteAllBytes($global:HVSizeListed, [byte[]](@(7) * (5000 + $n))) }
        Install-HVSizeWriter
        $cfg = @{ CopyVerify = 'hash'; PollSeconds = 1; GuestStopMinutes = 0 }
        { Copy-MoveFiles -List @($file) -Cfg $cfg } | Should -Throw '*.vmgs kept changing while it was copied: Hyper-V still writes it*'
        $file.Made | Should -BeTrue
        @(Remove-MoveCopies -List @($file)).Count | Should -Be 0
        [System.IO.File]::Exists($file.To) | Should -BeFalse
        @(Get-HVLineMatch '^OK ').Count | Should -Be 0
    }

    It 'S-COPYSIZE-4: a copy that holds fewer bytes than were read still stops the move' {
        $file = New-HVSizeFile -Leaf 'APP-VM-01.vhdx' -Kind 'disk' -Bytes 8192
        Mock Copy-MoveFile { [System.IO.File]::WriteAllBytes($File.To, [byte[]](@(1) * 100)); $File.Bytes = [int64]8192; $File.Made = $true; 'AB' * 32 }
        { Copy-MoveFiles -List @($file) -Cfg $script:Cfg } | Should -Throw '*the copy of APP-VM-01.vhdx has another size than the file*'
        $file.Bytes | Should -Be 8192
        @(Get-HVLineMatch '^OK ').Count | Should -Be 0
    }

    It 'S-COPYSIZE-5: a configuration file that was written during the copy of the disks is copied and compared again at the end' {
        $config = New-HVSizeFile -Leaf "$global:HVKeepId.vmcx" -Kind 'configuration' -Bytes 2048
        $disk = New-HVSizeFile -Leaf 'APP-VM-01.vhdx' -Kind 'disk' -Bytes 8192
        $global:HVSizeListed = $config.From
        $global:HVSizeWrite = { param($n, $what) if ($what -like '*.vhdx') { [System.IO.File]::WriteAllBytes($global:HVSizeListed, [byte[]](@(9) * 3000)) } }
        Install-HVSizeWriter
        Copy-MoveFiles -List @($config, $disk) -Cfg $script:Cfg
        $config.Bytes | Should -Be 3000
        (Get-HVSizeHash $config.To) | Should -Be (Get-HVSizeHash $config.From)
        (Get-HVSizeHash $disk.To) | Should -Be (Get-HVSizeHash $disk.From)
        @(Get-HVLineMatch '^INFO .*\.vmcx was written by Hyper-V during the copy of the disks: it is copied again\.$').Count | Should -Be 1
        @(Get-HVLineMatch '^OK .*\.vmcx: the copy is the same as the file \(SHA-256 ').Count | Should -Be 2
    }
}
