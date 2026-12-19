# Step 14 of chapter 2: the server that hands the install image to an iDRAC, run for real on this computer alone
# (S-INS-12). The two pieces of C# of the install are compiled, and the server answers requests on the loopback
# address: a whole file, a part of it, a wrong path, an address that is not allowed, a file that is not there, and
# the sign of life. No other computer is reached and no firewall rule is made. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # What one request gets: @{ Status; Bytes; Range }. A refusal is an answer too, not an error.
    function script:Get-ServeAnswer {
        param([string]$Url, [int]$From = -1, [int]$To = -1)
        $request = [System.Net.HttpWebRequest]::Create($Url)
        if ($From -ge 0) { $request.AddRange($From, $To) }
        try { $answer = $request.GetResponse() }
        catch {
            $failed = $_.Exception
            if ($failed.InnerException) { $failed = $failed.InnerException }
            return @{ Status = [int]$failed.Response.StatusCode; Bytes = @(); Range = '' }
        }
        $memory = New-Object System.IO.MemoryStream
        $answer.GetResponseStream().CopyTo($memory)
        $got = @{ Status = [int]$answer.StatusCode; Bytes = $memory.ToArray(); Range = "$($answer.Headers['Content-Range'])" }
        $answer.Close()
        return $got
    }
    function script:Get-ServePort {
        $probe = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, 0)
        $probe.Start()
        $port = $probe.LocalEndpoint.Port
        $probe.Stop()
        return $port
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Step 14: the server for the install image, for real on the loopback address' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    # Given the two pieces of C# of the install and a file of 4096 bytes; When they are compiled and the server is
    # asked on the loopback address for the whole file, for bytes 100 to 199, for a path without the word of the
    # run, by an address that is not allowed, for a file that is not there, and is called as a new system calls;
    # Then the file and the part come back to the byte with the right answer codes, every other request is refused
    # with its own code, the counts are right, and the call is kept with its name; So that an iDRAC can read the
    # image and nobody else can; As measured by the answers and the counts of the server.
    It 'S-INS-12: the server hands out the file and a part of it to an allowed address alone, and keeps the sign of life' {
        Initialize-MediaServer
        Initialize-IsoWriter
        ('HvnMediaServer' -as [type]) | Should -Not -BeNullOrEmpty
        ('HvnIsoWriter' -as [type]) | Should -Not -BeNullOrEmpty
        $file = Join-Path (Get-HVFolder) 'image.bin'
        [System.IO.File]::WriteAllBytes($file, [byte[]](0..4095 | ForEach-Object { $_ % 251 }))
        $port = Get-ServePort
        $base = "http://localhost:$port/word-of-the-run"
        $server = New-Object -TypeName HvnMediaServer -ArgumentList "http://localhost:$port/", $file, 'word-of-the-run', ([string[]]@('127.0.0.1', '::1'))
        $server.Start()
        try {
            $whole = Get-ServeAnswer -Url "$base/media.iso"
            $whole.Status | Should -Be 200
            $whole.Bytes.Length | Should -Be 4096
            $part = Get-ServeAnswer -Url "$base/media.iso" -From 100 -To 199
            $part.Status | Should -Be 206
            $part.Range | Should -Be 'bytes 100-199/4096'
            $part.Bytes.Length | Should -Be 100
            $part.Bytes[0] | Should -Be 100
            $part.Bytes[99] | Should -Be 199
            (Get-ServeAnswer -Url "http://localhost:$port/another-word/media.iso").Status | Should -Be 404
            (Get-ServeAnswer -Url "$base/media.iso" -From 5000 -To 6000).Status | Should -Be 416
            (Get-ServeAnswer -Url "$base/probe.iso").Status | Should -Be 404
            $server.Probed | Should -Be 1
            (Get-ServeAnswer -Url "$base/alive?host=AZN-01&ip=10.10.50.11").Status | Should -Be 200
            @($server.Signs).Count | Should -Be 1
            $server.Signs[0] | Should -Match '\?host=AZN-01&ip=10\.10\.50\.11\z'
            $server.Served | Should -Be 4196
            $server.Reached | Should -Be 4095
            $server.Refused | Should -Be 0
        }
        finally { $server.Stop() }
        $other = Get-ServePort
        $gone = Join-Path (Get-HVFolder) 'not-there.bin'
        $closed = New-Object -TypeName HvnMediaServer -ArgumentList "http://localhost:$other/", $gone, 'w', ([string[]]@('10.10.60.11'))
        $closed.Start()
        try {
            (Get-ServeAnswer -Url "http://localhost:$other/w/media.iso").Status | Should -Be 403
            (Get-ServeAnswer -Url "http://localhost:$other/w/probe.iso").Status | Should -Be 403
            $closed.Probed | Should -Be 0
            $closed.Refused | Should -Be 2
            $closed.LastRefused | Should -BeIn '127.0.0.1', '::1'
            $closed.Served | Should -Be 0
        }
        finally { $closed.Stop() }
        $empty = Get-ServePort
        $missing = New-Object -TypeName HvnMediaServer -ArgumentList "http://localhost:$empty/", $gone, 'w', ([string[]]@('127.0.0.1', '::1'))
        $missing.Start()
        try { (Get-ServeAnswer -Url "http://localhost:$empty/w/media.iso").Status | Should -Be 503 }
        finally { $missing.Stop() }
    }
}
