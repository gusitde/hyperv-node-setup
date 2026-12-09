# Waiting for something to finish: it is read again, at a pause, until it is as wanted or the time
# is over. How long, and how long the pause is, come from the settings; nothing is fixed here.

# Reads with $Read until $Done says that the value is as wanted, for at most $Seconds, with
# $PollSeconds between two readings (one second at least). Returns the last value read, as a list.
# The two script blocks are run here: they may use the variables of the function that calls this
# one, but not the names Read, Done, Seconds, PollSeconds, last and watch.
function Wait-ForValue {
    param([scriptblock]$Read, [scriptblock]$Done, [int]$Seconds, [int]$PollSeconds)
    $last = @(& $Read)
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    while (-not (& $Done $last) -and $watch.Elapsed.TotalSeconds -lt $Seconds) {
        Start-Sleep -Seconds ([math]::Max(1, $PollSeconds))
        $last = @(& $Read)
    }
    return $last
}
