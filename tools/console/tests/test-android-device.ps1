$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../desktop-common.ps1')
function Assert($condition,[string]$message) { if (-not $condition) { throw $message } }
function Reject([scriptblock]$action,[string]$pattern) {
    try { & $action | Out-Null } catch { Assert ($_.Exception.Message -match $pattern) "Unexpected error: $_"; return }
    throw "Expected rejection: $pattern"
}
$work=Join-Path $script:ConsoleRoot ('.build/adb-tests/'+[Guid]::NewGuid().ToString('N'))
$null=[IO.Directory]::CreateDirectory($work)
$fake=Join-Path $work 'fake adb.exe'
$source=@'
using System;
using System.IO;
public class FakeAdb {
  public static int Main(string[] args) {
    File.AppendAllText(Environment.GetEnvironmentVariable("SFD_TEST_ADB_LOG"), string.Join("\t",args)+"\n");
    string command=string.Join(" ",args);
    if (args[0]=="devices") { Console.WriteLine("List of devices attached\n192.0.2.1:45678\tdevice model:Chromecast\nother\tunauthorized"); return 0; }
    if (args[0]=="connect") { Console.WriteLine("connected to "+args[1]); return 0; }
    if (command.Contains("wait-for-device")) { return 0; }
    if (command.Contains("KEYCODE_WAKEUP")) { return 0; }
    if (command.Contains("get-state")) {
      if (Environment.GetEnvironmentVariable("SFD_TEST_ADB_MODE")=="offline") { Console.Error.WriteLine("device offline"); return 1; }
      Console.WriteLine("device"); return 0;
    }
    if (command.Contains("list features")) { Console.WriteLine(Environment.GetEnvironmentVariable("SFD_TEST_ADB_MODE")=="phone" ? "feature:android.hardware.telephony" : "feature:android.software.leanback"); return 0; }
    if (command.Contains("getprop")) { Console.WriteLine("ChromecastFixture"); return 0; }
    if (command.Contains("install")) {
      if (Environment.GetEnvironmentVariable("SFD_TEST_ADB_MODE")=="fail") { Console.WriteLine("Failure [INSTALL_FAILED_UPDATE_INCOMPATIBLE]"); return 1; }
      if (Environment.GetEnvironmentVariable("SFD_TEST_ADB_MODE")=="verifyfail") { Console.WriteLine("Failure [INSTALL_FAILED_VERIFICATION_FAILURE]"); return 1; }
      Console.WriteLine("Performing Streamed Install\nSuccess"); return 0;
    }
    if (command.Contains("am start")) { Console.WriteLine(Environment.GetEnvironmentVariable("SFD_TEST_ADB_MODE")=="launchfail" ? "Error: Activity does not exist" : "Status: ok"); return 0; }
    Console.Error.WriteLine("Unexpected invocation"); return 2;
  }
}
'@
Add-Type -TypeDefinition $source -OutputAssembly $fake -OutputType ConsoleApplication
$oldAdb=$env:QB64_ADB
try {
    $env:QB64_ADB=$fake; $env:SFD_TEST_ADB_LOG=Join-Path $work 'calls.txt'
    $devices=@(Get-SfdAndroidDevices)
    Assert ($devices.Count -eq 1 -and $devices[0] -eq '192.0.2.1:45678') 'Only authorized connected devices may be listed.'
    $apk=Join-Path $work 'My game & demo.apk'; [IO.File]::WriteAllText($apk,'fixture')
    $metadata=Join-Path $work 'android-build.json'
    [IO.File]::WriteAllText($metadata,'{"target":"chromecast","application_id":"com.example.test"}')
    $result=Install-SfdChromecast $apk $metadata '192.0.2.1:45678'
    Assert ($result.Model -eq 'ChromecastFixture' -and $result.ApplicationId -eq 'com.example.test') 'Deployment must report the selected device and installed app.'
    $calls=[IO.File]::ReadAllLines($env:SFD_TEST_ADB_LOG)
    Assert ($calls -contains ("-s`t192.0.2.1:45678`tinstall`t--no-incremental`t-r`t"+$apk)) 'Installation must target the explicit device, preserve data, and quote the exact APK path.'
    Assert ($calls -contains "-s`t192.0.2.1:45678`tshell`tinput`tkeyevent`tKEYCODE_WAKEUP") 'The TV must be awake for any app-verification prompt.'
    Assert (@($calls | Where-Object { $_ -match 'am\tstart\t-W\t-n\tcom.example.test/' }).Count -eq 1) 'Successful install must launch the built package.'
    $stable='adb-paired-test._adb-tls-connect._tcp'
    $result=Install-SfdChromecast $apk $metadata $stable
    $calls=[IO.File]::ReadAllLines($env:SFD_TEST_ADB_LOG)
    Assert ($result.Device -eq $stable -and $calls -contains ("-s`t"+$stable+"`twait-for-device")) 'Stable discovered identities must survive port changes and wait for server discovery.'
    foreach ($mode in @('fail','phone','launchfail','offline','verifyfail')) {
        $env:SFD_TEST_ADB_MODE=$mode; [IO.File]::WriteAllText($env:SFD_TEST_ADB_LOG,'')
        $expected=switch($mode) { fail {'INSTALL_FAILED'}; phone {'Android TV'}; launchfail {'installed, but Android could not launch'}; offline {'current connection IP:port'}; verifyfail {'Android declined app verification'} }
        Reject { Install-SfdChromecast $apk $metadata '192.0.2.1:45678' } $expected
        $calls=[IO.File]::ReadAllText($env:SFD_TEST_ADB_LOG)
        Assert ($calls -notmatch 'uninstall|\tclear\t') 'Failures must not erase existing games or saves.'
        if ($mode -ne 'launchfail') { Assert ($calls -notmatch 'am\tstart') 'A rejected device or failed install must not launch a game.' }
    }
    foreach ($bad in @('', '192.0.2.1', '-s', 'device;command', 'device name')) { Reject { Assert-SfdAndroidDevice $bad } 'device|port' }
    $bas=Join-Path $script:ConsoleRoot 'tools/console/smoke.bas'
    $plan=Get-ConsoleBuildPlan $bas -Target chromecast -Delivery device -Device '192.0.2.1:45678' -RequireOutput
    Assert ($plan.Destination -eq $plan.Package -and $plan.Device -eq '192.0.2.1:45678') 'Device delivery must retain the APK without requiring an output file.'
    Reject { Get-ConsoleBuildPlan $bas -Target go -Delivery device -Device '192.0.2.1:45678' } 'Chromecast only'
    Reject { Get-ConsoleBuildPlan $bas -Target chromecast -Device '192.0.2.1:45678' } 'delivery device'
    Write-Output 'Android deployment checks passed: device selection, native path quoting, retained APK, install/update/launch, failure propagation and save preservation.'
} finally {
    $env:QB64_ADB=$oldAdb
    Remove-Item Env:SFD_TEST_ADB_LOG,Env:SFD_TEST_ADB_MODE -ErrorAction SilentlyContinue
}
