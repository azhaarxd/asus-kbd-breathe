# Windows support (experimental)

> **Status: unverified on Windows hardware.** The author's test laptop runs Linux, so this Windows path was written from the firmware but not yet run on a real Windows install. Treat it as a careful, reviewable starting point, not a finished product. If you try it, please report back in an issue. Use at your own risk.

## The short version

Windows users **can** get the breathing effect, the safe way — no "disable Memory Integrity", no sketchy blocklisted driver. We use **[PawnIO](https://pawnio.eu/)**, a Microsoft‑signed, HVCI‑compatible kernel helper that other reputable tools (LibreHardwareMonitor, FanControl, OpenRGB) already use. We add one tiny PawnIO module that touches **only** your keyboard controller's mailbox, and a PowerShell script that flips the breathing switch through it.

Because the effect is a single firmware write, that's all it takes.

## Why it has to work this way (plain words)

To start breathing, something must write one byte into your laptop's embedded controller (the little chip that runs the keyboard). On Linux a small add‑on (`acpi_call`) lets us ask the firmware to do it. Windows has no built‑in equivalent, and the usual "poke the hardware" drivers are blocked by Windows for security.

PawnIO is the exception: it's signed, it runs with Memory Integrity **on**, and instead of giving unlimited hardware access it only runs small, reviewable modules. Our module maps **just the 128‑byte mailbox** of your keyboard controller and does the exact same handshake the firmware itself uses. It cannot read or write anything else.

> Technical note for your laptop: the Vivobook V3607VU reaches its EC through a *memory‑mapped* mailbox at physical `0xFE0D0700`, not the legacy EC ports. That's why we need a small custom PawnIO module (MMIO), rather than the ready‑made `LpcACPIEC` port module.

## What you need

1. **A supported laptop.** Right now: ASUS Vivobook 16 **V3607VU**, BIOS **V3607VU.304**. The script checks and refuses anything else, because the addresses differ per model.
2. **PawnIO installed.** Download from [pawnio.eu](https://pawnio.eu/).
3. **The compiled module** `pawnio\AsusEcMailbox.bin` (see next section).

## Build the module

The module source is [`pawnio/AsusEcMailbox.p`](pawnio/AsusEcMailbox.p). It must be compiled to `AsusEcMailbox.bin` with the PawnIO SDK compiler:

```
PawnIOCLI.exe compile AsusEcMailbox.p -o AsusEcMailbox.bin
```

Put the resulting `AsusEcMailbox.bin` next to the source, in `windows\pawnio\`.

**Loading it depends on which PawnIO edition you run:**

| Edition | Memory Integrity / Secure Boot | Loads unsigned modules? |
|---|---|---|
| **Official** (recommended, fully safe) | stays **ON** | No — a module must be signed by the PawnIO author |
| **Unrestricted** (for development / your own machine) | needs Secure Boot off / test‑signing | Yes |

So there are two honest routes:

- **Just for your own laptop, today:** use the **Unrestricted Edition** to load your freshly built `.bin`. This works immediately but loosens Secure Boot — the same kind of trade‑off as other EC tinkering, and still far more contained than a raw hardware driver.
- **For everyone, properly (the goal):** get the module **signed by PawnIO upstream** by submitting it to [`namazso/PawnIO.Modules`](https://github.com/namazso/PawnIO.Modules). Once it's signed, anyone can load it on the Official Edition with Memory Integrity left **on** — the genuinely safe end state. Help with this is very welcome (see the issue tracker).

## Use it

From an **elevated** PowerShell (Run as administrator), in the `windows` folder:

```powershell
.\kbd-breathe.ps1 on       # start breathing
.\kbd-breathe.ps1 off      # stop, back to steady
.\kbd-breathe.ps1 toggle   # flip (default)
.\kbd-breathe.ps1 status   # show current state
```

To make a desktop shortcut or hotkey, point it at:

```
powershell -NoProfile -ExecutionPolicy Bypass -File "C:\path\to\windows\kbd-breathe.ps1" toggle
```

## What it does, and its limits

- It reads the lighting‑flags byte, sets (or clears) the breathing bit, and verifies the change — mirroring the Linux version.
- It takes the shared `Access_EC` lock first, so it cooperates with HWiNFO / LibreHardwareMonitor / FanControl instead of fighting them.
- It fires **once per command** (no continuous polling), which keeps it clear of the firmware's own EC traffic.
- It **refuses** to start if the firmware is mid‑animation (e.g. during the shutdown fade).
- Like the Linux tool, the firmware controls the ~9‑second speed and the brightness; you can't change those.

## If something's wrong

- `Could not open PawnIO` — PawnIO isn't installed or its service isn't running.
- `PawnIO refused to load ... (unsigned module needs the Unrestricted Edition)` — either sign the module upstream, or use the Unrestricted Edition as above.
- `not on the tested list` — your board/BIOS differs; open an issue with the two values it prints.
- Nothing visible but no error — tell us your exact model; the EC addresses may differ even within the V3607 family.

## Help wanted

- Confirm this works on a real V3607VU running Windows.
- Get `AsusEcMailbox` signed into `namazso/PawnIO.Modules` so Memory Integrity can stay on for everyone.
- Add EC mailbox base + flag addresses for other ASUS models (see the main README's "Add your laptop").
