# Step 14 of chapter 2: from which install image a server was installed (S-IMG-1 to S-IMG-3; AzureLocalCluster/Install/ImageNote.ps1).
# Step 18 compares these notes before a server joins a cluster. The stand-in of the install is Helpers/Extra.Install.ps1. Fictional
# names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The whole install of the first server of the plan (tasks 14.1, 14.3, 14.4 and 14.5), with the answers of the person.
    function script:Invoke-ImgRun {
        $global:HVAnswers.Clear()
        return (Invoke-HVEntryRun -Key 14 -Ids '14.1', '14.3', '14.4', '14.5' -Answers 'y', 'root', 'ABC1231', 'y', '1', '', 'ABC1231')
    }
    function script:Reset-ImgWorld { Set-HVIdrac; Set-HVInstall }
    # The note as it stands in the file, under the service tag of the server.
    function script:Get-ImgNote {
        param([string]$Tag = 'ABC1231')
        return (Get-Content -LiteralPath (Get-ChapterTwoParametersPath) -Raw | ConvertFrom-Json).install.image.$Tag
    }
    # The first server of the plan was installed by a version before this one: that is noted, and no image. The image file of
    # the parameters holds the text 'abc'. $File: the time of the file, $Done: the time of the install.
    function script:Set-ImgOlder {
        param([string]$File, [string]$Done)
        $path = Join-Path (Get-HVFolder) 'azl-example.iso'
        [System.IO.File]::WriteAllText($path, 'abc')
        [System.IO.File]::SetCreationTimeUtc($path, [DateTime]$File)
        [System.IO.File]::SetLastWriteTimeUtc($path, [DateTime]$File)
        $cluster = (Read-ChapterTwoParameters).cluster
        $cluster.installImage = $path
        $sections = [ordered]@{ cluster = $cluster; install = [ordered]@{ done = [ordered]@{ '1' = $Done } } }
        Save-ChapterTwoParameters -Sections $sections
        return $path
    }
    $script:Abc = 'BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD'
}
AfterAll {
    Remove-Variable -Name HVWho, HVIdrac, HVInstall, HVServers, HVServerReads -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 14: the install notes from which image a server was installed' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVPlanFile -Servers 1
        Set-HVIdrac
        Install-HVIdracMocks
        Set-HVServers
        Install-HVServerMocks
        Set-HVInstall
        Install-HVInstallMocks
        Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = [ordered]@{ namesToday = [ordered]@{ '1' = 'OLD-N1' } } })
    }

    # Given a server and an install image; When tasks 14.4 and 14.5 install it; Then the parameters file holds the name, the size and
    # the SHA-256 of that image under the service tag of the server, with the time; So that step 18 can prove that two servers
    # were installed from the same image; As measured by the note in the file, and by the image that was read: once, the one of the build.
    It 'S-IMG-1: an install notes the name, the size and the SHA-256 of its image under the service tag of the server' {
        (Invoke-ImgRun).Exit | Should -Be 0
        $note = Get-ImgNote
        $note.file | Should -Be 'azl-example.iso'
        $note.bytes | Should -Be 7516192768
        $note.sha256 | Should -Be ('AB' * 32)
        $note.at | Should -Match '\A\d{4}-\d\d-\d\d \d\d:\d\d UTC\z'
        $global:HVInstall.Source | Should -Be 'C:\Images\azl-example.iso'
        Should -Invoke Get-InstallImageFacts -Times 1 -Exactly -ParameterFilter { $Path -eq 'C:\Images\azl-example.iso' }
        (Get-InstallImageNote -Index '1').sha256 | Should -Be ('AB' * 32)
    }

    # Given a server with the note of an earlier image; When an install from another image never begins, when one breaks off after
    # it has begun, and when one begins of which no image is known; Then the first leaves the note, the second puts its own in
    # its place, and the third takes it away; So that the note names what can be on the server, and never an image that is no longer
    # there; As measured by the note after each of the three.
    It 'S-IMG-2: the note changes when the install has begun, not before, and an old one never stays after that' {
        (Invoke-ImgRun).Exit | Should -Be 0
        Mock Get-InstallImageFacts { [ordered]@{ file = 'azl-other.iso'; bytes = [long]5; sha256 = 'CD' * 32 } }
        Mock Test-InstallAnswers { $false }
        Reset-ImgWorld
        $global:HVInstall.ReadsFrom = 0
        $global:HVInstall.SignAt = 0
        (Invoke-ImgRun).Exit | Should -Be 3
        (Get-ImgNote).sha256 | Should -Be ('AB' * 32)
        Reset-ImgWorld
        $global:HVInstall.SignAt = 0
        (Invoke-ImgRun).Exit | Should -Be 3
        (Read-ChapterTwoParameters).install.started.'1' | Should -Not -BeNullOrEmpty
        (Get-ImgNote).file | Should -Be 'azl-other.iso'
        (Get-ImgNote).sha256 | Should -Be ('CD' * 32)
        Save-InstallServerStarted -Index '1'
        Get-ImgNote | Should -BeNullOrEmpty
    }
}

Describe 'Step 14: a server that was installed before the wizard noted images' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVPlanFile -Servers 2
    }

    # Given a server that an earlier version installed, and the image file of the parameters; When its note is asked for, once with a
    # file that lay there before that install, once with one that came later or while it ran, once with a file that is gone,
    # and once for a server that this wizard never installed; Then the first gets a note from the file, which stays, and the
    # others get none; So that an image is named only when nobody can have put another one in its place since; As measured by the
    # SHA-256 of the answer, the note in the file, and how often the file was read.
    It 'S-IMG-3: an older install gets its note from the image file only when that file is older than the install' {
        $path = Set-ImgOlder -File '2026-10-01 08:00' -Done '2026-10-02 09:00 UTC'
        $note = Get-InstallImageNote -Index '1'
        $note.sha256 | Should -Be $script:Abc
        $note.file | Should -Be 'azl-example.iso'
        $note.bytes | Should -Be 3
        $note.at | Should -Be '2026-10-02 09:00 UTC'
        (Get-ImgNote).sha256 | Should -Be $script:Abc
        [System.IO.File]::Delete($path)
        (Get-InstallImageNote -Index '1').sha256 | Should -Be $script:Abc
        @($global:HVLines | Where-Object { $_ -like 'INFO The SHA-256 of azl-example.iso is read*' }).Count | Should -Be 1
        Get-InstallImageNote -Index '2' | Should -BeNullOrEmpty
        Get-InstallImageNote -Index '' | Should -BeNullOrEmpty
    }
    It 'S-IMG-3: no note from <Why>' -ForEach @(
        @{ Why = 'a file that came after the install'; File = '2026-10-03 08:00'; Done = '2026-10-02 09:00 UTC' }
        @{ Why = 'a file that came while the install ran'; File = '2026-10-02 08:20'; Done = '2026-10-02 09:00 UTC' }
        @{ Why = 'an install whose time is not known'; File = '2026-10-01 08:00'; Done = 'some day' }) {
        $path = Set-ImgOlder -File $File -Done $Done
        Get-InstallImageNote -Index '1' | Should -BeNullOrEmpty
        Get-ImgNote | Should -BeNullOrEmpty
        @($global:HVLines | Where-Object { $_ -like '*SHA-256*' }) | Should -BeNullOrEmpty
        # a file that was written over keeps the time at which it was made
        if ($Done -notlike '2026-*') { return }
        [System.IO.File]::SetCreationTimeUtc($path, [DateTime]'2026-10-01 08:00')
        Get-InstallImageNote -Index '1' | Should -BeNullOrEmpty
        # and a file that was copied keeps the time at which it was last written
        [System.IO.File]::SetCreationTimeUtc($path, [DateTime]$File)
        [System.IO.File]::SetLastWriteTimeUtc($path, [DateTime]'2026-10-01 08:00')
        Get-InstallImageNote -Index '1' | Should -BeNullOrEmpty
    }
}
