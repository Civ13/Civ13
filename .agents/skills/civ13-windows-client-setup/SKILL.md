---
name: civ13-windows-client-setup
description: Prepare BYOND and the required legacy x86 DirectX providers for native Civ13 client work on a disposable GitHub-hosted Windows runner.
---

## Standard Windows client setup

Use the **Tree refresh native preparation and reviewed execution** workflow on Civ13/Civ13. Select the reviewed master revision, mode **client-setup**, and its full commit SHA. The workflow performs the approved Microsoft DirectX installation automatically on the same disposable Windows VM as BYOND preparation. For example, substitute the reviewed master SHA:

    gh workflow run tree-refresh-native.yml -R Civ13/Civ13 --ref master -f mode=client-setup -f source_sha=<full-reviewed-master-sha>

The job calls `scripts/cloud_windows_client_setup.ps1`. It checks both x86 DLLs in SysWOW64, fetches the pinned June 2010 redistributable directly from Microsoft's Download Center, verifies the package SHA-256 and trusted Microsoft Authenticode signature, and runs DXSETUP with only its support files and the missing x86 component CABs. The maintainer approved setup and its terms on disposable GitHub-hosted Windows runners only. A second call verifies the no-install path. A changed digest, signature or installed provider requires investigation. Keep third-party packages and installed DLLs out of artifacts.

Microsoft's source is [Download Center 8109](https://www.microsoft.com/en-us/download/details.aspx?id=8109). The outer SHA-256 also appears in the [Winetricks package record](https://github.com/Winetricks/winetricks/blob/f3890f670867b5ffbc3938726db45c0f7d16c8ba/src/winetricks). Installed DLL hashes come from the [Civ13 rendering record](../../../docs/cloud-rendering.md).

Read the DirectX and BYOND receipts separately from gameplay results. Before a guest client test, require enforceable loopback-only game networking on that VM. Socket observations after process startup cannot establish this prerequisite. Use the dedicated hosted workflow for Windows; the saved Linux toolchain continues to use the setup in CODEX.md.
