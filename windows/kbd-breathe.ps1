<#
.SYNOPSIS
    Turn the ASUS keyboard firmware "breathing" effect on or off, on Windows.

.DESCRIPTION
    Drives the embedded controller through PawnIO (a Microsoft-signed, HVCI-
    compatible kernel helper) plus the AsusEcMailbox module from this repo.
    It performs the exact same EC mailbox write the laptop firmware uses, so
    no Memory Integrity toggle and no blocklisted driver are involved.

    Run from an elevated PowerShell:
        .\kbd-breathe.ps1 on
        .\kbd-breathe.ps1 off
        .\kbd-breathe.ps1 toggle      (default)
        .\kbd-breathe.ps1 status

    Read windows/README.md first. This is experimental and unverified on
    Windows hardware; use at your own risk.

.NOTES
    Part of https://github.com/azhaarxd/asus-kbd-breathe
#>
[CmdletBinding()]
param([ValidateSet('on', 'off', 'toggle', 'status')][string]$Action = 'toggle')

$ErrorActionPreference = 'Stop'

# --- Tested hardware and EC addresses (must match your laptop) ----------------
$SupportedBoard = 'V3607VU'
$SupportedBios  = 'V3607VU.304'
$FlagsAddr      = 0x90C6      # lighting-effect flags byte in EC extended RAM
$PhaseAddr      = 0x90C7      # breathing-cycle position (0 when idle)
$PulseBit       = 0x08        # bit 3 = breathing
$ModuleName     = 'AsusEcMailbox.bin'

# --- Guard rails --------------------------------------------------------------
if (-not [Security.Principal.WindowsPrincipal]::new(
        [Security.Principal.WindowsIdentity]::GetCurrent()
    ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw "Run this from an elevated PowerShell (Run as administrator)."
}

$board = (Get-CimInstance Win32_BaseBoard).Product
$bios  = (Get-CimInstance Win32_BIOS).SMBIOSBIOSVersion
if ($board -ne $SupportedBoard -or $bios -notlike "*$SupportedBios*") {
    throw @"
This laptop is not on the tested list (board '$board', BIOS '$bios').
Supported: board '$SupportedBoard', BIOS containing '$SupportedBios'.
The EC addresses differ between models, so this script refuses to run here.
Open an issue with the two values above: https://github.com/azhaarxd/asus-kbd-breathe/issues
"@
}

$modulePath = Join-Path $PSScriptRoot "pawnio\$ModuleName"
if (-not (Test-Path $modulePath)) {
    throw @"
Missing $ModuleName. You need to build and (for Memory Integrity on) sign it.
See windows/README.md, section "Build the module". Expected at:
  $modulePath
"@
}

# --- PawnIO user-mode library bindings ----------------------------------------
if (-not ('AsusKbd.Pawn' -as [type])) {
    Add-Type -Namespace AsusKbd -Name Pawn -MemberDefinition @'
[DllImport("PawnIOLib.dll")] public static extern int pawnio_version(out uint version);
[DllImport("PawnIOLib.dll")] public static extern int pawnio_open(out System.IntPtr handle);
[DllImport("PawnIOLib.dll")] public static extern int pawnio_load(System.IntPtr handle, byte[] blob, System.UIntPtr size);
[DllImport("PawnIOLib.dll", CharSet = CharSet.Ansi)] public static extern int pawnio_execute(System.IntPtr handle, string name, long[] inBuf, System.UIntPtr inSize, long[] outBuf, System.UIntPtr outSize, out System.UIntPtr returnSize);
[DllImport("PawnIOLib.dll")] public static extern int pawnio_close(System.IntPtr handle);
'@
}

function Invoke-Pawn([IntPtr]$h, [string]$name, [long[]]$in, [int]$outCount) {
    $out = New-Object 'long[]' ([Math]::Max($outCount, 1))
    $rsize = [UIntPtr]::Zero
    $hr = [AsusKbd.Pawn]::pawnio_execute(
        $h, $name, $in, [UIntPtr]$in.Length, $out, [UIntPtr]$outCount, [ref]$rsize)
    if ($hr -ne 0) { throw ("{0} failed: HRESULT 0x{1:X8}" -f $name, $hr) }
    return $out
}

function Read-Ec([IntPtr]$h, [int]$addr) {
    (Invoke-Pawn $h 'ioctl_read_ec' @([long]$addr) 1)[0] -band 0xFF
}

function Write-Ec([IntPtr]$h, [int]$addr, [int]$value) {
    [void](Invoke-Pawn $h 'ioctl_write_ec' @([long]$addr, [long]$value) 0)
}

# --- Main ---------------------------------------------------------------------
$handle = [IntPtr]::Zero
$mutex  = New-Object System.Threading.Mutex($false, 'Global\Access_EC')
$held   = $false
try {
    # Coordinate with other EC tools (HWiNFO, LibreHardwareMonitor, FanControl).
    $held = $mutex.WaitOne(2000)
    if (-not $held) { throw "Another tool is holding the EC lock (Access_EC); try again." }

    if ([AsusKbd.Pawn]::pawnio_open([ref]$handle) -ne 0 -or $handle -eq [IntPtr]::Zero) {
        throw "Could not open PawnIO. Is it installed? See windows/README.md."
    }
    $blob = [IO.File]::ReadAllBytes($modulePath)
    if ([AsusKbd.Pawn]::pawnio_load($handle, $blob, [UIntPtr]$blob.Length) -ne 0) {
        throw "PawnIO refused to load $ModuleName (unsigned module needs the Unrestricted Edition; see README)."
    }

    $flags = Read-Ec $handle $FlagsAddr
    $isOn  = [bool]($flags -band $PulseBit)

    switch ($Action) {
        'status' {
            $phase = Read-Ec $handle $PhaseAddr
            "Breathing: {0}" -f ($(if ($isOn) { 'on' } else { 'off' }))
            "Flags:     0x{0:X2}   Phase: {1}" -f $flags, $phase
            return
        }
        'on'     { if ($isOn) { 'Already on.'; return }; $target = $true }
        'off'    { if (-not $isOn) { 'Already off.'; return }; $target = $false }
        'toggle' { $target = -not $isOn }
    }

    if ($target) {
        $phase = Read-Ec $handle $PhaseAddr
        if (($flags -band (-bnot $PulseBit) -band 0xFF) -ne 0 -or $phase -ne 0) {
            throw ("Firmware is busy with its own light effect (flags 0x{0:X2}, phase {1}). Try again in a few seconds." -f $flags, $phase)
        }
        Write-Ec $handle $FlagsAddr ($flags -bor $PulseBit)
    } else {
        Write-Ec $handle $FlagsAddr ($flags -band (-bnot $PulseBit) -band 0xFF)
    }

    Start-Sleep -Milliseconds 120
    $now = Read-Ec $handle $FlagsAddr
    if ([bool]($now -band $PulseBit) -ne $target) {
        throw ("The firmware did not keep the new setting (flags now 0x{0:X2})." -f $now)
    }
    "Breathing {0}." -f ($(if ($target) { 'on' } else { 'off' }))
}
finally {
    if ($handle -ne [IntPtr]::Zero) { [void][AsusKbd.Pawn]::pawnio_close($handle) }
    if ($held) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
