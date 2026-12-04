<#
.SYNOPSIS
  Publish a new version of the FiniteSkies server resource pack.

.DESCRIPTION
  1. Stamps the version into pack\pack.mcmeta and zips the pack folder.
  2. Commits and pushes the pack files, then creates a GitHub release with the zip.
  3. Downloads the public "latest" link and checks it serves exactly this zip.
  4. Points both servers (Main and Sky Isles) at the link with the new sha1
     (server.properties is backed up first on the server).

  Players get the new pack after each server restarts. Use -Restart to restart
  each server automatically, but only if nobody is on it.

.EXAMPLE
  .\publish.ps1 -Version 1.10            # publish, update servers, restart later
  .\publish.ps1 -Version 1.10 -Restart   # also restart servers that are empty
  .\publish.ps1 -Version 1.10 -DryRun    # only build the zip and show its sha1
#>
param(
    [Parameter(Mandatory)][string]$Version,
    [switch]$Restart,
    [switch]$DryRun
)
$ErrorActionPreference = 'Stop'

$Repo  = 'weirtz/finiteskies-resource-pack'
$Asset = 'FiniteSkies-Server-Resources.zip'
$Url   = "https://github.com/$Repo/releases/latest/download/$Asset"
$Root  = $PSScriptRoot
$Pack  = Join-Path $Root 'pack'
$Dist  = Join-Path $Root 'dist'
$Tag   = "v$Version"

if ($Version -notmatch '^\d+(\.\d+)*$') { throw "Version must look like 1.10 (got '$Version')." }

if (-not $DryRun) {
    gh release view $Tag --repo $Repo *> $null
    if ($LASTEXITCODE -eq 0) { throw "Release $Tag already exists. Pick a new version number." }
}

# 1. Stamp the version (not in a dry run, so it changes no files) and build the zip.
if (-not $DryRun) {
    $metaPath = Join-Path $Pack 'pack.mcmeta'
    $meta = Get-Content $metaPath -Raw | ConvertFrom-Json
    $meta.pack.description = "FiniteSkies Server Resources v$Version"
    $meta | ConvertTo-Json -Depth 20 | Set-Content $metaPath -Encoding utf8NoBOM
}

New-Item -ItemType Directory -Force $Dist | Out-Null
$zip = Join-Path $Dist $Asset
Remove-Item $zip -ErrorAction SilentlyContinue
Add-Type -AssemblyName System.IO.Compression.FileSystem
[IO.Compression.ZipFile]::CreateFromDirectory($Pack, $zip, [IO.Compression.CompressionLevel]::Optimal, $false)
$sha = (Get-FileHash $zip -Algorithm SHA1).Hash.ToLower()
$mb = [math]::Round((Get-Item $zip).Length / 1MB, 1)
Write-Host "Built $Asset ($mb MB), sha1 $sha"

if ($DryRun) { Write-Host 'Dry run: nothing committed, published or changed on the servers.'; return }

# 2. Commit, push and release. gh is used as the git credential helper for this push only.
git -C $Root add -A
git -C $Root diff --cached --quiet
if ($LASTEXITCODE -ne 0) {
    git -C $Root commit -m "Pack v$Version"
    if ($LASTEXITCODE -ne 0) { throw 'git commit failed.' }
}
git -C $Root -c credential.helper= -c 'credential.helper=!gh auth git-credential' push origin HEAD
if ($LASTEXITCODE -ne 0) { throw 'git push failed.' }

gh release create $Tag $zip --repo $Repo --title "v$Version" --notes "sha1: $sha" --latest
if ($LASTEXITCODE -ne 0) { throw 'Creating the GitHub release failed.' }

# 3. Make sure the public link serves exactly this zip before touching the servers.
$tmp = New-TemporaryFile
try {
    $ok = $false
    foreach ($i in 1..5) {
        try {
            Invoke-WebRequest $Url -OutFile $tmp -MaximumRedirection 10
            if ((Get-FileHash $tmp -Algorithm SHA1).Hash.ToLower() -eq $sha) { $ok = $true; break }
        } catch { }
        Start-Sleep -Seconds 3
    }
} finally { Remove-Item $tmp -ErrorAction SilentlyContinue }
if (-not $ok) { throw "The download link does not serve the new zip yet. Servers were NOT changed. Re-run the server step later with: ssh minecraft `"~/Servers/Minecraft/set-resource-pack.sh '$Url' '$sha'`"" }
Write-Host 'Download link verified.'

# 4. Point both servers at it.
$restartArg = if ($Restart) { ' --restart-if-empty' } else { '' }
ssh minecraft "~/Servers/Minecraft/set-resource-pack.sh '$Url' '$sha'$restartArg"
if ($LASTEXITCODE -ne 0) { throw 'Updating the servers failed; see the output above.' }
Write-Host "Done: pack v$Version is live on GitHub and both servers are set to it."
