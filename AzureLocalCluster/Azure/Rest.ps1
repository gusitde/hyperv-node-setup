# One read of Azure through its own interface. Some answers have no command of Microsoft's modules that gives them the
# same way in every version (a role with its rights, the roles that hold for an account): they are read here, with the
# sign-in of this window. It only reads: the request is a GET, or a question that Azure only answers.

# What Azure answers to one read, as an object. $Path: the path of the read, from /subscriptions on, with its version.
# Throws when Azure does not answer with 200: a read that failed is never taken for an empty answer.
function Get-ChapterTwoAzureJson {
    param([string]$Path)
    $answer = Invoke-AzRestMethod -Method GET -Path $Path -ErrorAction Stop
    if ([int]$answer.StatusCode -ne 200) { throw "Azure answered $($answer.StatusCode) to a read of $((($Path -split '\?')[0] -split '/')[-1])" }
    return ("$($answer.Content)" | ConvertFrom-Json)
}

# One question that Azure only answers (is this name free?), as an object. Such a question is sent as a POST, and
# nothing is made by it. $Path as above; $Ask: the question, as a table. Returns $null when Azure answers that the
# account may not ask it (403); throws at any other answer than 200.
function Get-ChapterTwoAzureAnswer {
    param([string]$Path, $Ask)
    $answer = Invoke-AzRestMethod -Method POST -Path $Path -Payload ($Ask | ConvertTo-Json -Depth 6 -Compress) -ErrorAction Stop
    if ([int]$answer.StatusCode -eq 403) { return $null }
    if ([int]$answer.StatusCode -ne 200) { throw "Azure answered $($answer.StatusCode) to a question about $((($Path -split '\?')[0] -split '/')[-1])" }
    return ("$($answer.Content)" | ConvertFrom-Json)
}

# True when Azure has the resource at that path, false when Azure answers that it is not there (404). Any other
# answer throws: a read that failed is never taken for "not there".
function Test-ChapterTwoAzureThere {
    param([string]$Path)
    $answer = Invoke-AzRestMethod -Method GET -Path $Path -ErrorAction Stop
    if ([int]$answer.StatusCode -eq 200) { return $true }
    if ([int]$answer.StatusCode -eq 404) { return $false }
    throw "Azure answered $($answer.StatusCode) to a read of $((($Path -split '\?')[0] -split '/')[-1])"
}
