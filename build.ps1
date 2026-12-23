# Ry Optimizer - build a flashable module ZIP (paths use "/" so Android accepts them)
# Usage:  powershell -ExecutionPolicy Bypass -File build.ps1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$ver  = (Select-String -Path "$root\module.prop" -Pattern '^version=(.+)$').Matches[0].Groups[1].Value
$out  = Join-Path $root "dist\Ry-Optimizer-$ver.zip"
New-Item -ItemType Directory -Force (Split-Path $out) | Out-Null
if (Test-Path $out) { Remove-Item $out -Force }

$include = @('META-INF', 'scripts', 'webroot', 'defaults', 'RyOptimizer.apk', 'module.prop', 'customize.sh', 'service.sh', 'action.sh', 'uninstall.sh', 'LICENSE')
$zip = [System.IO.Compression.ZipFile]::Open($out, 'Create')
try {
  foreach ($item in $include) {
    $path = Join-Path $root $item
    $files = if (Test-Path $path -PathType Container) { Get-ChildItem $path -Recurse -File } else { Get-Item $path }
    foreach ($f in $files) {
      $rel = $f.FullName.Substring($root.Length + 1).Replace('\', '/')
      $bytes = [System.IO.File]::ReadAllBytes($f.FullName)
      if ($f.Extension -in '.sh', '.prop', '.conf', '.txt', '.awk' -or $rel -like 'META-INF/*') {
        # Force LF line endings so scripts run on Android
        $text = [System.Text.Encoding]::UTF8.GetString($bytes) -replace "`r`n", "`n"
        $bytes = (New-Object System.Text.UTF8Encoding($false)).GetBytes($text)
      }
      $entry = $zip.CreateEntry($rel, 'Optimal')
      $s = $entry.Open(); $s.Write($bytes, 0, $bytes.Length); $s.Close()
    }
  }
} finally { $zip.Dispose() }
Write-Host "OK -> $out"
