# Task 17.1: can the new cluster take a server now? When it cannot, no old server is given up: it would stand empty, and the VMs would live on
# fewer servers than before. T-11 are the lines of task 18.1, read here. T-12 is the image file: a server joins only with the version that the
# cluster runs, so the file must be known to be the one that a server of the cluster was installed from, and the cluster must still run the
# version that it was formed with. A file is known by the note of step 14, or by the word of a person. Its name proves nothing.

# The least size of an image file that holds a system.
$script:DownCheckImageLeast = 4GB

# Why a new cluster of one server without a storage network cannot get one, or '': storage takes two ports with a link that nothing uses
# (task 18.4 makes the network on them).
function Get-DownCheckPortsWhy {
    param($New)
    $free = @($New.Ports | Where-Object { $_ -and $_.Up -and @($_.Use).Count -eq 0 })
    if ($free.Count -ge 2) { return '' }
    return "it has no storage network, and $($free.Count) free port(s) with a link: storage takes two"
}

# T-11. A line of task 18.1 that is open is named with what was read. The missing storage network of a cluster of one server is no reason
# as long as task 18.4 can make it.
function Get-DownCheckTakesLine {
    param($Look)
    $new = $Look.New
    $do = 'Task 18.1 shows these lines, each with what gives it. For storage, cable two more ports to its switches, or put a card in.'
    if ($new.Why) { return (Get-DownCheckLine -Id 'T-11' -Open "$($new.Name) could not be read: $($new.Why)" -Do 'One of its servers must answer.') }
    $alone = Test-JoinNoStorageNetwork -Cluster $new.Facts
    $lines = @($new.Facts.Lines | Where-Object { $_.Result -ne 'OK' -and -not ($alone -and $_.Id -eq 'C-6') })
    $wrong = @($lines | Where-Object { $_.Result -eq 'MISSING' } | ForEach-Object { "$($_.Id): $($_.Found)" })
    $open = @($lines | Where-Object { $_.Result -ne 'MISSING' } | ForEach-Object { "$($_.Id): $($_.Found)" })
    if ($alone -and $new.PortsWhy) { $open += "which of its ports are free could not be read ($($new.PortsWhy))" }
    if ($alone -and -not $new.PortsWhy) { $wrong += Get-DownCheckPortsWhy -New $new }
    $good = "$($new.Name) can take one more: every line of task 18.1 is OK"
    if ($alone) { $good = "$($new.Name) can take one more. It has no storage network yet, and two free ports for it: task 18.4 makes it first" }
    return (Get-DownCheckLine -Id 'T-11' -Wrong $wrong -Open $open -Good $good -Do $do)
}

# The image file that the parameters name, as it lies here now: @{ Path; Bytes; Written; Wrong; Open }.
function Get-DownCheckImageFile {
    param($Look)
    $file = @{ Path = "$($Look.Files.Sections.cluster.installImage)"; Bytes = [long]0; Written = ''; Wrong = ''; Open = '' }
    if (-not $file.Path) { $file.Wrong = 'the parameters file names no image file'; return $file }
    try { $item = Get-Item -LiteralPath $file.Path -ErrorAction Stop }
    catch [System.Management.Automation.ItemNotFoundException] { $file.Wrong = "the image file $($file.Path) is not there"; return $file }
    catch { $file.Open = "the image file $($file.Path) could not be read ($(Get-GuardProblem -Problem $_))"; return $file }
    $file.Bytes = [long]$item.Length
    $file.Written = ([DateTime]$item.LastWriteTimeUtc).ToString('yyyy-MM-ddTHH:mm:ssZ')
    if ($file.Bytes -lt $script:DownCheckImageLeast) { $file.Wrong = "$($file.Path) is too small for an image of a system" }
    return $file
}

# The notes of step 14 that say from which file a server of the new cluster was installed: @{ Server; File; Sha } each. A server is found in
# the parameters by its service tag, and a note counts only when it is of the system that runs there: by the time of its install.
function Get-DownCheckImageNotes {
    param($Look)
    foreach ($server in @($Look.New.Servers | Where-Object { $_.Read -and $_.Tag })) {
        $plan = @($Look.Files.Sections.servers | Where-Object { $_ -and "$($_.serviceTag)" -eq $server.Tag })[0]
        if (-not $plan) { continue }
        $note = $Look.Files.Sections.install.image."$($plan.order)"
        if (-not "$($note.sha256)" -or -not (Test-JoinNote -At "$($note.at)" -Installed $server.Installed)) { continue }
        @{ Server = $server.Name; File = "$($note.file)"; Sha = "$($note.sha256)" }
    }
}

# The SHA-256 of the image file. It takes about a minute to read, so it is kept for this run, as long as the file stays the same.
function Get-DownCheckImageHash {
    param($Check, $File)
    $same = $Check.Hash -and $Check.Hash.Path -eq $File.Path -and $Check.Hash.Bytes -eq $File.Bytes -and $Check.Hash.Written -eq $File.Written
    if (-not $same) {
        $Check.Hash = $null
        $sha = "$((Get-InstallImageFacts -Path $File.Path).sha256)"
        $Check.Hash = @{ Path = $File.Path; Bytes = $File.Bytes; Written = $File.Written; Sha = $sha }
    }
    return $Check.Hash.Sha
}

# Whether a server of the new cluster is known to be installed from the file: @{ Good; Wrong; Ask }. Ask: nobody noted it, and only a person can say
# it. $Check.ImageOf: what a person said of this very file in this run. Two files can have one name: the SHA-256 tells them apart.
function Get-DownCheckImageKnown {
    param($Look, $Check, $File)
    $notes = @(Get-DownCheckImageNotes -Look $Look)
    $said = $Check.ImageOf
    if ($notes.Count -gt 0) {
        $sha = Get-DownCheckImageHash -Check $Check -File $File
        $same = @($notes | Where-Object { $_.Sha -eq $sha })[0]
        if ($same) { return @{ Good = "$($File.Path) is the file that $($same.Server) was installed from (step 14 noted it)"; Wrong = ''; Ask = $false } }
        $first = { param($hash) "$hash" -replace '(?<=\A.{12}).+\z', '' }
        $other = "$($File.Path) (SHA-256 $(& $first $sha)...) is not the file that $($notes[0].Server) was installed from: step 14 noted $($notes[0].File) " +
            "(SHA-256 $(& $first $notes[0].Sha)...)"
        return @{ Good = ''; Wrong = $other; Ask = $false }
    }
    if ($said -and $said.Path -eq $File.Path -and $said.Bytes -eq $File.Bytes -and $said.Written -eq $File.Written) {
        return @{ Good = "$($File.Path) is the file that $($said.Server) was installed from: $($said.By) said so at $($said.At)"; Wrong = ''; Ask = $false }
    }
    return @{ Good = ''; Wrong = ''; Ask = $true }
}

# What is known of the image: @{ File; Good; Wrong; Open; Ask; Old }. A person is asked only when the file could be the right one. Old: the cluster
# was updated since it was formed, so that no image of the version that runs now is known.
function Get-DownCheckImage {
    param($Look, $Check)
    $new = $Look.New; $system = $new.Facts.System
    $say = @{ File = (Get-DownCheckImageFile -Look $Look); Good = ''; Wrong = ''; Open = ''; Ask = $false; Old = $false }
    $why = "$($new.Why)$($new.Facts.Problems.System)"
    if ($why) { $say.Open = "the version of $($new.Name) could not be read ($why)"; return $say }
    $runs = "$($system.Version)"
    if (-not $runs) { $say.Wrong = "$($new.Name) is no Azure Local system"; return $say }
    $say.Wrong = $say.File.Wrong; $say.Open = $say.File.Open
    if ($say.Wrong -or $say.Open) { return $say }
    if (-not "$($system.Initial)") { $say.Open = "$($new.Name) runs version $runs, and does not say with which one it was formed"; return $say }
    if ("$($system.Initial)" -ne $runs) {
        $say.Old = $true
        $say.Open = "$($new.Name) was formed with version $($system.Initial) and runs $runs now: no server of it was installed from an image of that version"
        return $say
    }
    $known = Get-DownCheckImageKnown -Look $Look -Check $Check -File $say.File
    $say.Wrong = $known.Wrong; $say.Ask = $known.Ask
    if ($known.Good) { $say.Good = "$($known.Good), and $($new.Name) still runs the version that it was formed with, $runs" }
    if ($known.Ask) { $say.Open = "$($new.Name) runs version $runs, and nobody noted from which file its servers were installed" }
    return $say
}

# Asks whether a server of the new cluster was installed from the image file, when nobody noted it: the name of that server is typed. What was
# typed is kept for this run and for this file alone.
function Read-DownCheckImage {
    param($Look, $Check)
    $image = Get-DownCheckImage -Look $Look -Check $Check
    $server = @($Look.New.Servers | Where-Object { $_.Read })[0]
    if (-not $image.Ask -or -not $server) { return }
    Write-ChapterTwoWrapped -Status 'INFO' -Text "$($image.Open). The next servers are installed from $($image.File.Path), and join only with the same version."
    $ask = "Take it as known that $($server.Name) was installed from this very file?"
    if (-not (Read-TypedWord -Question $ask -Hint "the name of the server ($($server.Name))" -Word $server.Name)) { return }
    $Check.ImageOf = @{ Path = $image.File.Path; Bytes = $image.File.Bytes; Written = $image.File.Written; Server = $server.Name
        At = (Get-ChapterTwoDrainNow); By = (Get-CurrentAccount) }
}

# T-12.
function Get-DownCheckImageLine {
    param($Look, $Check)
    $image = Get-DownCheckImage -Look $Look -Check $Check
    $do = 'Put the file here that a server of the new cluster was installed from, and let step 9 name it. Do not update the new cluster before its last ' +
        'server has joined: without a known image no server joins, and no old one is released.'
    if ($image.Old) {
        $do = 'A server joins only with the version that runs. Ask Microsoft Support how a server gets that version before an old one is given up: this ' +
            'wizard releases none until then.'
    }
    return (Get-DownCheckLine -Id 'T-12' -Wrong $image.Wrong -Open $image.Open -Good $image.Good -Do $do)
}
