$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$cmd=Join-Path $root '360Helper.cmd'
$body=([IO.File]::ReadAllText($cmd) -split '(?m)^# BEGIN-PS\r?$',2)[1]
$null=[scriptblock]::Create($body)
$defs=($body -split '# END-FUNCTIONS')[0]
if (!$env:LOCALAPPDATA) { $env:LOCALAPPDATA=[IO.Path]::GetTempPath() }
. ([scriptblock]::Create($defs))
function Expect($actual,$expected) {
    if ($actual -ne $expected) { throw "Expected $expected, got $actual" }
    Write-Host "PASS: $expected"
}
Expect (Get-CommandState '') Empty
Expect (Get-CommandState 'msiexec /x {test}') Unknown
Expect (Get-CommandState '\\server\share\file.exe') Unknown
Expect (Get-CommandState 'C:\Program Files\test.exe') Unknown
foreach ($case in 'None','Present','Unknown','Empty','Missing','ReadError') {
    $s=[pscustomobject]@{Apps=@();Errors=0;Folders=1}
    if ($case -eq 'ReadError') { $s.Errors=1 }
    elseif ($case -ne 'None') { $s.Apps=@([pscustomobject]@{State=$case;Version='1.0'}) }
    $expected=@{None=0;Present=2;Unknown=2;Empty=3;Missing=3;ReadError=4}
    Expect (Get-Result $s) $expected[$case]
    $report=(Format-Report $s -1) -join ' '
    Expect ($report -match '0xFFFFFFFF') $true
}
if ($env:OS -eq 'Windows_NT') {
    Expect (Get-CommandState ('"'+$env:SystemRoot+'\System32\cmd.exe" /?')) Present
    Expect (Get-CommandState ($env:SystemRoot+'\missing-360-test-93f3.exe')) Missing
    $folder=Join-Path $env:TEMP ('Тест & 360 '+[guid]::NewGuid())
    $null=New-Item $folder -ItemType Directory
    $copy=Join-Path $folder '360Helper.cmd'
    Copy-Item $cmd $copy
    & $copy /check
    Expect $LASTEXITCODE 0
}

$fixture=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
$null=[IO.Directory]::CreateDirectory($fixture)
try {
    Expect (Test-PlainPath $fixture) $true
    Expect (Test-PlainPath (Join-Path $fixture 'missing')) $true
    Expect (Test-Orphan (Join-Path $fixture 'other.lnk')) $false
    Expect (Test-Orphan (Join-Path $fixture '360 Total Security.lnk')) $false
} finally { [IO.Directory]::Delete($fixture,$false) }

function Get-Snapshot { [pscustomobject]@{Errors=$errCount;Apps=$mockApps;Folders=0} }
function Get-Leftovers { $script:scans++; [pscustomobject]@{Kind='Link';Path='example'} }
function Read-Host { return 'нет' }
$scans=0
$mockApps=@()
$errCount=1
Invoke-Tidy
Expect $scans 0
$errCount=0
$mockApps=@([pscustomobject]@{State='Missing'})
Invoke-Tidy
Expect $scans 0
$mockApps=@()
Invoke-Tidy
Expect $scans 1
