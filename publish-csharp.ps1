<#
.SYNOPSIS
    Pre-flight Release build/publish for a C# project (Windows only).

.DESCRIPTION
    Run this BEFORE set-version.ps1. It compiles and publishes the project in
    Release configuration on the local machine and fails loudly if the build
    breaks - so you catch a broken Release build *before* pushing a tag that
    would trigger (and fail) the CI release.

    This is a purely LOCAL action: it runs the .NET SDK and writes deployable
    output under bin\<Configuration>\...\publish\. It does not touch git, GitHub,
    or any remote. The authoritative release artifacts still come from CI; this
    is a verification gate (and, optionally, a local distributable build).

    Typical flow:
        .\publish-csharp.ps1                       # verify Release builds
        .\set-version.ps1 -version 1.2.3 -message "..."   # only if it passed

.PARAMETER Project
    Path to a .csproj or .sln. If omitted, a single .sln (preferred) or single
    .csproj in the current directory is used; ambiguity is an error.

.PARAMETER Configuration
    Build configuration. Default: Release.

.PARAMETER SelfContained
    Bundle the .NET runtime into the output (no runtime needed on the target).
    Implies a runtime identifier; defaults -Runtime to win-x64 if unset.

.PARAMETER Runtime
    Runtime identifier (RID), e.g. win-x64, win-arm64.

.PARAMETER SingleFile
    Produce a single-file executable (-p:PublishSingleFile=true). Implies a RID;
    defaults -Runtime to win-x64 if unset.

.PARAMETER Output
    Output directory (-o). Defaults to the SDK's bin\...\publish\ location.

.EXAMPLE
    .\publish-csharp.ps1
    Framework-dependent Release publish (smallest output; needs .NET on target).

.EXAMPLE
    .\publish-csharp.ps1 -SelfContained -SingleFile
    Self-contained single-file win-x64 build (runs without .NET installed).
#>
[CmdletBinding()]
param(
    [string]$Project,
    [string]$Configuration = 'Release',
    [switch]$SelfContained,
    [string]$Runtime,
    [switch]$SingleFile,
    [string]$Output
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# ── Require the .NET SDK ─────────────────────────────────────────────────────
if (-not (Get-Command dotnet -ErrorAction SilentlyContinue)) {
    Write-Error 'dotnet SDK not found on PATH. Install the .NET SDK and retry.'
    exit 1
}

# ── Resolve the build target (.csproj or .sln) ──────────────────────────────
if ($Project) {
    if (-not (Test-Path $Project)) { Write-Error "Not found: $Project"; exit 1 }
    $target = (Resolve-Path $Project).Path
}
else {
    $sln    = @(Get-ChildItem -Filter '*.sln'    -File)
    $csproj = @(Get-ChildItem -Filter '*.csproj' -File)
    if     ($sln.Count    -eq 1) { $target = $sln[0].FullName }
    elseif ($sln.Count    -gt 1) { Write-Error 'Multiple .sln files here; pass -Project.'; exit 1 }
    elseif ($csproj.Count -eq 1) { $target = $csproj[0].FullName }
    elseif ($csproj.Count -gt 1) { Write-Error 'Multiple .csproj files here; pass -Project.'; exit 1 }
    else { Write-Error "No .csproj or .sln in '$(Get-Location)'. cd into the project dir or pass -Project."; exit 1 }
}

# ── Self-contained / single-file imply a runtime identifier ─────────────────
if (($SelfContained -or $SingleFile) -and -not $Runtime) {
    $Runtime = 'win-x64'
    Write-Host "No -Runtime given; defaulting to $Runtime for self-contained/single-file build."
}

# ── Assemble the publish arguments ───────────────────────────────────────────
$publishArgs = @('publish', $target, '-c', $Configuration)
if ($Runtime) { $publishArgs += @('-r', $Runtime) }
if ($SelfContained)   { $publishArgs += '--self-contained' }
elseif ($Runtime)     { $publishArgs += @('--self-contained', 'false') }  # RID alone => still framework-dependent
if ($SingleFile)      { $publishArgs += '-p:PublishSingleFile=true' }
if ($Output)          { $publishArgs += @('-o', $Output) }

Write-Host "Target  : $target"
Write-Host "Command : dotnet $($publishArgs -join ' ')"
Write-Host ''

# ── Build (the pre-flight gate) ──────────────────────────────────────────────
& dotnet @publishArgs
if ($LASTEXITCODE -ne 0) {
    Write-Error 'Release publish FAILED - do NOT tag. Fix the build, then re-run.'
    exit 1
}

$pub = if ($Output) { $Output }
       elseif ($Runtime) { "bin\$Configuration\<tfm>\$Runtime\publish\" }
       else { "bin\$Configuration\<tfm>\publish\" }

Write-Host ''
Write-Host 'Release publish OK.'
Write-Host "Output  : $pub"
Write-Host 'Pre-flight passed - safe to run: .\set-version.ps1 -version <X.Y.Z> -message "<msg>"'
