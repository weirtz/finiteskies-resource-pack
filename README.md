# FiniteSkies server resource pack

The resource pack the FiniteSkies Minecraft servers (Main and Sky Isles) send to players:
custom sounds plus invisible item frames.

Both servers download it from this link, which always points at the newest release:

```
https://github.com/weirtz/finiteskies-resource-pack/releases/latest/download/FiniteSkies-Server-Resources.zip
```

## Publishing a new version

1. Edit the files in `pack/`.
2. Run, from this folder in PowerShell 7:

   ```powershell
   .\publish.ps1 -Version 1.10
   ```

   This zips `pack/`, commits and pushes it, creates the GitHub release, checks the
   download link serves the new zip, and sets the new checksum on both servers.
   Add `-Restart` to also restart each server that has nobody on it; otherwise restart
   them later. Players get the new pack once a server has restarted.

`-DryRun` only builds the zip and prints its checksum.
