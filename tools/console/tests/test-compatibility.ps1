$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../desktop-common.ps1')
$work=Join-Path $script:ConsoleRoot ('.build/compatibility-tests/'+[Guid]::NewGuid().ToString('N'))
$null=[IO.Directory]::CreateDirectory($work)
$script:checks=0
function Assert($Condition,[string]$Message) { if(-not $Condition) { throw $Message }; $script:checks++ }
function Analyze([string]$Code,[string]$Target='go') {
    $path=Join-Path $work 'game.bas'
    [IO.File]::WriteAllText($path,$Code)
    Invoke-SfdControlAnalysis $path $Target
}
$r=Analyze @'
' SHELL "example"
REM DECLARE DYNAMIC LIBRARY "user32"
PRINT "_glBegin: INP(1): $CONSOLE:ONLY"
DATA SHELL, _glBegin, _WINDOWHANDLE
100 DATA CHAIN, OUT
DIM n AS _INTEGER64, u AS _UNSIGNED _INTEGER64, d AS DOUBLE
DIM p AS _OFFSET, m AS _MEM
n = 9223372036854775807&&
p = _OFFSET(n)
m = _MEM(n)
_MEMPUT m, m.OFFSET, n
_MEMFREE m
_GLOW = 1
shellCount = 1
'@
Assert ($r.Compatibility.Count -eq 0) 'Valid types, ordinary memory, names, strings or comments became compatibility errors.'
$r=Analyze @'
DECLARE DYNAMIC LIBRARY "user32"
END DECLARE
_glBegin 1
$CONSOLE:ONLY
IF ready THEN SHELL "cmd.exe": RUN "other.exe"
x = INP(1)
CALL ABSOLUTE(ptr)
handle = _WINDOWHANDLE
ptr&& = _OFFSET(data)
n = CLNG(_OFFSET(data))
_MEMGET m, m.OFFSET + 8, n
'@
foreach($code in @('NATIVE-LIBRARY','DESKTOP-OPENGL','CONSOLE-ONLY','EXTERNAL-PROGRAM','LEGACY-HARDWARE','DESKTOP-API','POINTER-WIDTH','POINTER-LAYOUT')) {
    Assert ($code -in $r.Compatibility.Code) "Missing compatibility rule: $code"
}
Assert (@($r.Compatibility | Where-Object { -not $_.File -or -not $_.Line -or -not $_.Evidence -or -not $_.Message }).Count -eq 0) 'Findings need actionable source evidence.'
Assert ((Get-SfdCompatibilityText $r) -match 'WARNING \[NATIVE-LIBRARY\].*game.bas:1') 'Log output lost source location or warning marker.'
[IO.File]::WriteAllText((Join-Path $work 'native.bi'),"DECLARE LIBRARY`nEND DECLARE")
$branchCode = @'
$IF WINDOWS THEN
SHELL "Windows-only"
$ELSE
'$INCLUDE:'native.bi'
$END-IF
$IF 64BIT THEN ' Selected by target, not host
_glBegin 1
$END IF
PRINT "done"
'@
$r=Analyze $branchCode
Assert ($r.Compatibility.Count -eq 1 -and $r.Compatibility[0].File.EndsWith('native.bi') -and $r.Compatibility[0].Line -eq 1) 'Inactive target branches or include locations are wrong.'
$r=Analyze $branchCode iircade
Assert ('DESKTOP-OPENGL' -in $r.Compatibility.Code -and @($r.Compatibility | Where-Object PossibleBranch).Count -eq 1 -and $r.AuditNotes.Count -eq 0) 'Android bitness branches must retain genuine findings without incomplete-audit noise.'
$r=Analyze $branchCode chromecast
Assert ('DESKTOP-OPENGL' -in $r.Compatibility.Code) 'Chromecast audit is missing.'
$r=Analyze @'
$IF CUSTOM_FLAG THEN
'$INCLUDE:'native.bi'
$ELSE
SHELL "possible"
$END IF
'@
Assert ($r.Compatibility.Count -eq 2 -and @($r.Compatibility | Where-Object { -not $_.PossibleBranch }).Count -eq 0) 'Conditional uncertainty did not propagate into includes.'
Assert ((Get-SfdCompatibilityText $r) -match 'possible conditional branch') 'Possible branches must be explained in the log.'
Assert ($r.AuditNotes.Count -gt 0) 'Unresolved custom conditions must still warn.'
$r=Analyze @'
DECLARE _
DYNAMIC LIBRARY "native"
END DECLARE
'@
Assert ($r.Compatibility.Count -eq 1 -and $r.Compatibility[0].Line -eq 1) 'Continuation source line was lost.'
$r=Analyze "'`$INCLUDE:'missing.bi'"
Assert ((Get-SfdCompatibilityText $r) -match 'WARNING \[AUDIT-INCOMPLETE\].*missing') 'Missing includes cannot be reported as a clean audit.'
[IO.File]::WriteAllText((Join-Path $work 'cycle.bi'),"'`$INCLUDE:'cycle.bi'")
$r=Analyze "'`$INCLUDE:'cycle.bi'"
Assert (($r.AuditNotes -join ' ') -match 'cycle') 'Include cycles must mark the audit incomplete.'
$r=Analyze ((1..510 | ForEach-Object { 'SHELL "x"' }) -join "`n")
Assert ($r.Compatibility.Count -eq 500 -and ($r.AuditNotes -join ' ') -match 'finding limit') 'Large diagnostic output must be bounded and disclosed.'
$roundTrip=$r | ConvertTo-Json -Depth 12 | ConvertFrom-Json
Assert ($roundTrip.Compatibility.Count -eq 500 -and (Get-SfdCompatibilityText $roundTrip) -match 'EXTERNAL-PROGRAM') 'Worker serialization lost compatibility findings.'
foreach($target in @('go','iircade','chromecast')) {
    foreach($relative in @('demos/wav-raiders/wav-raiders.bas','demos/langtons-ants/ants-console.bas','demos/snake/snake.bas','demos/nishikihebi/nishikihebi.bas','demos/box-zombies/box-zombies.bas','smoke.bas','chromecast-smoke.bas')) {
        $r=Invoke-SfdControlAnalysis (Join-Path $script:ConsoleRoot "tools/console/$relative") $target
        Assert ($r.Compatibility.Count -eq 0 -and $r.AuditNotes.Count -eq 0) "Bundled demo has unexpected compatibility warnings: $relative ($target)"
    }
    $r=Invoke-SfdControlAnalysis (Join-Path $script:ConsoleRoot 'tools/console/demos/snake/upstream/SnakeGameCopy.bas') $target
    Assert ($r.Compatibility.Count -eq 1 -and $r.Compatibility[0].Code -eq 'EXTERNAL-PROGRAM' -and $r.Compatibility[0].Line -eq 114) "Original Snake's Windows browser command must still be flagged ($target)."
}
Write-Output "Compatibility audit passed $script:checks checks."
