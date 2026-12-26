param(
  [string]$Godot = $env:GODOT,
  [switch]$Capture,
  [switch]$RosterOnly,
  [switch]$HudOnly
)
$ErrorActionPreference = 'Stop'
if (-not $Godot) {
  $installed = Get-Command godot -CommandType Application -ErrorAction SilentlyContinue
  if ($installed) { $Godot = $installed.Source }
  elseif (Test-Path 'E:\Godot\Godot_v4.9-dev1_win64.exe') { $Godot = 'E:\Godot\Godot_v4.9-dev1_win64.exe' }
  else { throw 'Specify a Godot 4 executable using -Godot or $env:GODOT.' }
}
$projectRoot = Split-Path -Parent $PSScriptRoot
$stamp = [Guid]::NewGuid().ToString('N').Substring(0, 10)
$verificationRoot = Join-Path ([IO.Path]::GetTempPath()) "opencode\cafe-acceptance-$stamp"
New-Item -ItemType Directory -Path $verificationRoot | Out-Null
$source = Join-Path $projectRoot 'godot-game'
Copy-Item (Join-Path $source 'scripts') $verificationRoot -Recurse
Copy-Item (Join-Path $source 'tests') $verificationRoot -Recurse
Copy-Item (Join-Path $source 'assets') $verificationRoot -Recurse
Copy-Item (Join-Path $source 'main.tscn') $verificationRoot
$projectText = [IO.File]::ReadAllText((Join-Path $source 'project.godot'))
# Godot derives user:// from the project name. The test scene also checks the resolved path.
$testName = "CafeAcceptance-$stamp"
if ($RosterOnly) { $testName = "cat-roster-test-$stamp" }
if ($HudOnly) { $testName = "hud-test-$stamp" }
$projectText = $projectText -replace '(?m)^config/name=.*$', "config/name=`"$testName`""
if (-not $projectText.Contains("config/name=`"$testName`"") -or $projectText.Contains('config/use_custom_user_dir=true')) {
  throw 'Could not isolate the test project save directory.'
}
[IO.File]::WriteAllText((Join-Path $verificationRoot 'project.godot'), $projectText, (New-Object Text.UTF8Encoding($false)))

function Invoke-GodotCheck {
  param([string]$Phase, [string[]]$GodotArguments, [int]$MaxSeconds = 45)
  $outPath = Join-Path $verificationRoot "$Phase.out.log"
  $errPath = Join-Path $verificationRoot "$Phase.err.log"
  $info = New-Object Diagnostics.ProcessStartInfo
  $info.FileName = $Godot
  $info.Arguments = (($GodotArguments | ForEach-Object { '"' + $_ + '"' }) -join ' ')
  $info.UseShellExecute = $false
  $info.CreateNoWindow = $true
  $info.RedirectStandardOutput = $true
  $info.RedirectStandardError = $true
  $info.StandardOutputEncoding = [Text.Encoding]::UTF8
  $info.StandardErrorEncoding = [Text.Encoding]::UTF8
  $process = New-Object Diagnostics.Process
  $process.StartInfo = $info
  $null = $process.Start()
  $outputTask = $process.StandardOutput.ReadToEndAsync()
  $errorTask = $process.StandardError.ReadToEndAsync()
  if (-not $process.WaitForExit($MaxSeconds * 1000)) {
    & taskkill.exe /PID $process.Id /T /F | Out-Null
    throw "$Phase timed out. Only this verification process was stopped. Logs: $verificationRoot"
  }
  $standardOutput = $outputTask.Result
  $standardError = $errorTask.Result
  [IO.File]::WriteAllText($outPath, $standardOutput)
  [IO.File]::WriteAllText($errPath, $standardError)
  $output = $standardOutput + $standardError
  if ($Phase -ne 'import') { Write-Output $output }
  if ($process.ExitCode -ne 0 -or $output -match 'SCRIPT ERROR|Parse Error|Compile Error|^FAIL |(?m)^ERROR:') {
    if ($Phase -eq 'import') { Write-Output $output }
    throw "$Phase failed (exit $($process.ExitCode)). Logs: $verificationRoot"
  }
  if ($Phase -in @('rules', 'restart', 'recovery') -and $output -notmatch 'GODOT_CAFE_ACCEPTANCE checks=[1-9]\d* failures=0') {
    throw "$Phase did not produce a passing acceptance result. Logs: $verificationRoot"
  }
  if ($Phase -eq 'roster' -and $output -notmatch 'GODOT_CAT_ROSTER_ACCEPTANCE checks=[1-9]\d* failures=0') {
    throw "Roster acceptance did not complete. Logs: $verificationRoot"
  }
  if ($Phase -eq 'hud' -and $output -notmatch 'GODOT_SCENE_HUD_ACCEPTANCE checks=[1-9]\d* failures=0') {
    throw "HUD acceptance did not complete. Logs: $verificationRoot"
  }
}

Write-Output "Isolated Godot project: $verificationRoot"
Invoke-GodotCheck -Phase 'import' -GodotArguments @('--headless', '--path', $verificationRoot, '--editor', '--import', '--quit')
if ($HudOnly) {
  Invoke-GodotCheck -Phase 'hud' -GodotArguments @('--headless', '--path', $verificationRoot, '--fixed-fps', '30', '--quit-after', '1500', 'res://tests/scene_hud_acceptance.tscn')
  return
}
if ($RosterOnly) {
  Invoke-GodotCheck -Phase 'roster' -GodotArguments @('--headless', '--path', $verificationRoot, '--fixed-fps', '30', '--quit-after', '300', 'res://tests/cat_roster_acceptance.tscn')
  return
}
Invoke-GodotCheck -Phase 'rules' -GodotArguments @('--headless', '--path', $verificationRoot, '--fixed-fps', '60', '--quit-after', '3600', 'res://tests/cafe_acceptance.tscn')
foreach ($phase in @('restart', 'recovery')) {
  $uiArguments = @('--path', $verificationRoot, '--fixed-fps', '15', '--quit-after', '1200', 'res://tests/cafe_acceptance.tscn')
  if ($Capture) {
    $uiArguments += @('--rendering-method', 'gl_compatibility', '--disable-vsync', '--resolution', '432x768', '--', "--$phase", "--capture-dir=$verificationRoot")
  } else {
    $uiArguments = @('--headless') + $uiArguments + @('--', "--$phase")
  }
  Invoke-GodotCheck -Phase $phase -GodotArguments $uiArguments
}
Invoke-GodotCheck -Phase 'main-scene' -GodotArguments @('--headless', '--path', $verificationRoot, '--fixed-fps', '60', '--quit-after', '1800', 'res://main.tscn')
Write-Output "ALL GODOT CHECKS PASSED. Logs and optional screenshots: $verificationRoot"
