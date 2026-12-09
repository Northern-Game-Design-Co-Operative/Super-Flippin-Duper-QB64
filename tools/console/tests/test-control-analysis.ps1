$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../desktop-common.ps1')
$work=Join-Path $script:ConsoleRoot ('.build/analysis-tests/'+[Guid]::NewGuid().ToString('N'))
$null=[IO.Directory]::CreateDirectory($work)
$script:checks=0
function Assert($Condition,[string]$Message) { if(-not $Condition) { throw $Message }; $script:checks++ }
function Analyze([string]$Code,[string]$Target='go') {
    $path=Join-Path $work 'game.bas'
    [IO.File]::WriteAllText($path,$Code)
    Invoke-SfdControlAnalysis $path $Target
}
$r=Analyze @'
' IF _KEYDOWN(122) THEN PRINT "comment"
REM _KEYDOWN(120)
PRINT "_KEYDOWN(99): INKEY$"
CONST FIRE = &H20, LEFTKEY = 75 * 256
IF _KEYDOWN(LEFTKEY) THEN x=x-1
IF _KEYDOWN(ASC("d")) THEN x=x+1
IF _KEYDOWN(FIRE) THEN fire=1
'@
Assert ($r.Findings.Count -eq 3 -and $r.Mapping.Left -eq 'left' -and $r.Mapping.A -eq 'space') 'Lexing, constants, arithmetic, ASC or comments failed.'
Assert (@($r.Findings.Key | Where-Object { $_ -in @('z','x','c') }).Count -eq 0) 'Comments/string literals became inputs.'
$r=Analyze @'
k$=INKEY$
SELECT CASE UCASE$(k$)
CASE "W", CHR$(0)+"H": y=y-1
CASE "Z": fire=1
CASE CHR$(27): SYSTEM
END SELECT
IF _KEYHIT=-ASC("X") THEN released=1
'@
Assert ('w' -cin $r.Findings.Key -and 'up' -cin $r.Findings.Key -and 'z' -cin $r.Findings.Key -and 'upper_x' -cin $r.Findings.Key) 'INKEY normalization, extended keys, SELECT CASE or releases failed.'
Assert (@(Get-SfdControlCoverage $r $r.Mapping go).Count -eq 0) 'Equivalent keys were not covered.'
$r=Analyze @'
IF _KEYDOWN(119) OR _KEYDOWN(87) OR _KEYDOWN(18432) THEN y=y-1
IF _KEYDOWN(97) AND _KEYDOWN(100) THEN special=1
IF _KEYDOWN(100304) AND _KEYDOWN(32) THEN charge=1
'@
Assert ($r.Mapping.Up -eq 'up' -and $r.Mapping.Left -eq 'a' -and $r.Mapping.Right -eq 'd') 'Direction and equivalent-key policy failed.'
Assert ('lshift' -cin @($r.Mapping.Values) -and 'space' -cin @($r.Mapping.Values)) 'A simultaneous combination lost one of its keys.'
Assert ($r.Combinations.Count -eq 2 -and 'd' -cin @($r.Mapping.A,$r.Mapping.B,$r.Mapping.X,$r.Mapping.Y)) 'Opposite D-pad chords require a duplicate action-button binding.'
$r=Analyze @'
k&=_KEYHIT
IF k& >= 49 AND k& <= 51 THEN difficulty=k&-48
SELECT CASE k&
CASE 52 TO 54: choice=k&
END SELECT
'@
foreach($n in 1..6) { Assert ($r.Mapping["Keypad$n"] -eq [string]$n) "Menu range key $n was lost." }
$r=Analyze @'
IF _KEYDOWN( _
 ASC("Z")) THEN fire=1
IF _KEYDOWN(ASC("z")) THEN jump=1
'@
Assert ('upper_z' -cin @($r.Mapping.Values) -and 'z' -cin @($r.Mapping.Values)) 'Case-sensitive keys/continuations collapsed.'
$r=Analyze @'
DO
 k$=INKEY$
LOOP UNTIL k$<>""
'@
Assert ($r.AnyKey -and $r.Mapping.A -eq 'space' -and $r.Mapping.Start -eq 'return') 'Any-key menus must be operable.'
$r=Analyze @'
cursorX=_MOUSEX: cursorY=_MOUSEY
IF _MOUSEBUTTON(1) OR _KEYDOWN(32) THEN fire=1
IF _KEYDOWN(32) THEN cursorX=320
'@
Assert ($r.Mapping.A -eq 'mouse_left' -and $r.Mapping.B -eq 'space' -and $r.Mapping.TrackballMode -eq 'mouse') 'Aiming mouse click must survive a keyboard alternative with side effects.'
Assert ($r.Mapping.GoMode -eq 'keypad' -and $r.Mapping.SpinnerMode -eq 'disabled') 'Analysis must not silently disable the keypad for a spinner.'
$custom=Get-SfdControllerMapping $r.Mapping; $custom.A='none'
Assert (@(Get-SfdControlCoverage $r $custom go).Count -eq 0) 'Shared input-condition coverage failed.'
$custom.B='none'
Assert (@(Get-SfdControlCoverage $r $custom go).Count -gt 0) 'Missing mappings were not reported.'
$r=Analyze 'IF _KEYDOWN(49) THEN menu=1' iircade
Assert ($r.Mapping.A -eq '1') 'iiRcade cannot rely on the GSG keypad.'
$r=Analyze 'IF _KEYDOWN(49) THEN menu=1' chromecast
Assert ($r.Target -eq 'chromecast' -and $r.Mapping.A -eq '1') 'Chromecast must use gamepad buttons instead of a GSG keypad.'
Assert ((Get-SfdAnalysisText $r $r.Mapping chromecast) -match 'gamepad') 'Chromecast analysis must explain its gamepad mappings.'
$r=Analyze @'
IF _KEYDOWN(49) THEN menu=1
'@
$custom=Get-SfdControllerMapping $r.Mapping; $custom.GoMode='spinner'
Assert (@(Get-SfdControlCoverage $r $custom go).Count -eq 1) 'Disabled keypad still counted toward coverage.'
[IO.File]::WriteAllText((Join-Path $work 'keys.bi'),'CONST FIRE=32')
$r=Analyze @'
'$INCLUDE:'keys.bi'
$IF WIN THEN
IF _KEYDOWN(122) THEN PRINT "Windows only"
$ELSE
IF _KEYDOWN(FIRE) THEN fire=1
$END IF
$IF 64BIT THEN
IF _KEYDOWN(120) THEN PRINT "64-bit only"
$END IF
'@
Assert ($r.Files.Count -eq 2 -and $r.Findings.Count -eq 1 -and $r.Mapping.A -eq 'space') 'Include or target conditional selection failed.'
$r=Analyze @'
$IF MY_CUSTOM_FLAG THEN
IF _KEYDOWN(122) THEN fire=1
$ELSE
IF _KEYDOWN(120) THEN jump=1
$END IF
'@
Assert ('z' -cin $r.Findings.Key -and 'x' -cin $r.Findings.Key -and $r.Warnings.Count) 'Unknown compile branches must be retained and disclosed.'
[IO.File]::WriteAllText((Join-Path $work 'cycle.bi'),"'`$INCLUDE:'cycle.bi'")
$r=Analyze @'
'$INCLUDE:'cycle.bi'
'$INCLUDE:'missing.bi'
IF _KEYDOWN(variable%) THEN fire=1
IF _AXIS(1) THEN move=1
k$=INKEY$: IF ASC(RIGHT$(k$,1))=72 THEN move=1
'@
Assert (($r.Warnings -join ' ') -match 'cycle' -and ($r.Warnings -join ' ') -match 'missing' -and ($r.Warnings -join ' ') -match 'Computed' -and ($r.Warnings -join ' ') -match 'Raw device' -and ($r.Warnings -join ' ') -match 'transformed') 'Unresolved input/include diagnostics are incomplete.'
$r=Analyze 'IF _KEYDOWN(999999) THEN fire=1'
Assert (@(Get-SfdControlCoverage $r $r.Mapping go).Count -eq 1) 'Unsupported key must be reported as unassigned.'
$r=Analyze @'
k$=INKEY$
IF k$=" " THEN k$="x"
IF k$="x" THEN fire=1
k$=""
IF k$="z" THEN jump=1
'@
Assert ($r.Warnings.Count -eq 0 -and $r.Notes.Count -eq 2) 'Fixed substitution/reset should be explained without an unresolved-input warning.'
Assert ('space' -cin $r.Findings.Key -and 'x' -cin $r.Findings.Key -and 'z' -cin $r.Findings.Key) 'Fixed assignments must not remove possible physical input checks.'
Assert ((Get-SfdAnalysisText $r $r.Mapping go) -match 'INFO: .*Fixed input reset/substitution') 'Recognized input changes must remain visible in the report.'
$r=Analyze @'
k&=_KEYHIT
k&=0
IF k&=32 THEN fire=1
'@
Assert ($r.Warnings.Count -eq 0 -and $r.Notes.Count -eq 1 -and 'space' -cin $r.Findings.Key) 'Numeric input reset must preserve possible keys without warning.'
$r=Analyze @'
k&=_KEYHIT
IF k&>=49 AND k&<=51 THEN choice=k&-48
IF k&>=52 AND k&<=54 THEN
 choice=k&-48
END IF
'@
Assert ($r.Warnings.Count -eq 0 -and $r.Notes.Count -eq 2) 'Immediately bounded numeric menu decoding should be informational.'
foreach($digit in 1..6) { Assert ([string]$digit -cin $r.Findings.Key) "Bounded decoding lost digit $digit." }
foreach($code in @(
    'k&=_KEYHIT: choice=k&-48',
    'k&=_KEYHIT: IF k&>=49 AND k&<=51 THEN choice=k&-48 ELSE choice=k&-48',
    "k&=_KEYHIT`nIF k&>=49 AND k&<=51 THEN`n k&=_KEYHIT`n choice=k&-48`nEND IF",
    "k&=_KEYHIT`nIF k&>=49 AND k&<=51 THEN`n CALL ChangeKey(k&)`n choice=k&-48`nEND IF",
    "k&=_KEYHIT`nIF k&>=49 AND k&<=51 THEN`nELSE`n choice=k&-48`nEND IF",
    'k&=_KEYHIT: IF k&>=49 AND k&<=51 THEN k&=k&-48',
    'k&=_KEYHIT: IF k&>=49 AND k&<=51 THEN choice=Decode(k&-48)',
    'k&=_KEYHIT: IF k&>=49 AND k&<=51 THEN choice=k&-offset&',
    'k&=_KEYHIT: IF k&>=49 AND k&<=51 THEN choice=_KEYHIT-48'
)) {
    $r=Analyze $code
    Assert (($r.Warnings -join ' ') -match 'transformed|passed onward') "Unsafe decode was incorrectly quieted: $code"
}
foreach($code in @(
    'k$=INKEY$: k$=configuredKey$: IF k$="x" THEN fire=1',
    'k$=INKEY$: k$=Transform$(k$): IF k$="x" THEN fire=1',
    'k$=INKEY$: k$="quit": IF k$="quit" THEN SYSTEM',
    'k&=_KEYHIT: k&=999999: IF k&=32 THEN fire=1',
    'k$=INKEY$: k$=123: IF k$="x" THEN fire=1'
)) {
    $r=Analyze $code
    Assert (($r.Warnings -join ' ') -match 'reassigned.*unresolved or unsupported') "Unresolved/unsupported replacement was incorrectly quieted: $code"
}
$r=Analyze 'k$=INKEY$: k$=_KEYHIT: IF k$=32 THEN fire=1'
Assert (($r.Warnings -join ' ') -match 'changes type') 'Input source/type changes still require review.'
$r=Analyze 'k$=INKEY$: CALL HandleInput(k$)'
Assert (($r.Warnings -join ' ') -match 'passed onward') 'Opaque input calls still require review.'
$r=Analyze @'
CONST FIRE=32
SUB First
CONST FIRE=122
IF _KEYDOWN(FIRE) THEN fire=1
END SUB
SUB Second
IF _KEYDOWN(FIRE) THEN fire=1
END SUB
'@
Assert ('z' -cin $r.Findings.Key -and 'space' -cin $r.Findings.Key) 'A procedure-local constant leaked into another procedure.'
$code=(@(65..90 | ForEach-Object { "IF _KEYDOWN($_) THEN action=$_" }) -join "`n")
$r=Analyze $code iircade
Assert (@(Get-SfdControlCoverage $r $r.Mapping iircade).Count -gt 0) 'Too many actions must not be silently discarded.'
$a=Analyze $code iircade; $b=Analyze $code iircade
Assert (($a | ConvertTo-Json -Depth 10 -Compress) -ceq ($b | ConvertTo-Json -Depth 10 -Compress)) 'Analysis must be deterministic.'
foreach($game in @('wav-raiders/wav-raiders','snake/snake','nishikihebi/nishikihebi','box-zombies/box-zombies','desert-rally/desert-rally','langtons-ants/ants-console')) {
    $r=Invoke-SfdControlAnalysis (Join-Path $script:ConsoleRoot "tools/console/demos/$game.bas") go
    Assert (@(Get-SfdControlCoverage $r $r.Mapping go).Count -eq 0) "Demo has unmapped detected input: $game"
    Assert ($r.Warnings.Count -eq 0) "Demo has unnecessary control warnings: $game"
    if($game -match '^(box-zombies|desert-rally)/') {
        Assert ($r.Mapping.A -eq 'mouse_left' -and $r.Mapping.B -eq 'space' -and $r.Mapping.TrackballMode -eq 'mouse' -and $r.Mapping.SpinnerMode -eq 'disabled') "Trackball demo must aim and click without changing the crosshair: $game"
    }
    if($game -like 'snake/*') { Assert ($r.Mapping.Keypad1 -eq '1' -and $r.Mapping.Keypad2 -eq '2' -and $r.Mapping.Keypad3 -eq '3') 'Snake difficulty selection must remain accessible.' }
}
[IO.File]::WriteAllText((Join-Path $work 'large.bi'),(' ' * (2*1024*1024+1)))
$r=Analyze "'`$INCLUDE:'large.bi'"
Assert (($r.Warnings -join ' ') -match 'limit') 'Oversized includes need an explicit incomplete-analysis warning.'
Write-Output "Control analysis passed $script:checks checks: syntax, includes, targets, alternatives, combinations, ranges, pointer input, coverage, diagnostics, bounds and all demos."
