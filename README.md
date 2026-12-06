# asus-kbd-breathe

**Make your ASUS laptop's keyboard light slowly "breathe" (fade in and out) on Linux, using the laptop's own hidden firmware animation.**

You know the slow glow your keyboard does when the laptop starts up or shuts down? That animation is built into the laptop. Normally you can't turn it on yourself. This tool lets you switch it on and off whenever you like, with one command or one button.

- It's the real firmware effect, not a script blinking the light. It's smooth and uses no CPU.
- **Fn+F4 still works as usual** to change the brightness level, and it can **fade** smoothly between levels instead of jumping ([optional](#smooth-fnf4-fades-optional)).
- One full breath takes about 9 seconds.
- It switches itself off when the laptop sleeps or shuts down, so the normal startup and shutdown glow is untouched.

---

## Does it work on my laptop?

It currently works on these tested laptops:

| Laptop | Board | BIOS | EC firmware | Status |
|---|---|---|---|---|
| ASUS Vivobook 16 | V3607VU | V3607VU.304 | 3.19 | ✅ Works (Arch Linux, kernel 7.3) |

**How to check yours:** open a terminal and paste:

```sh
cat /sys/class/dmi/id/board_name /sys/class/dmi/id/bios_version /sys/class/dmi/id/ec_firmware_release
```

If the three lines match a row in the table, you're good to go.

**Not on the list?** The tool **won't change anything** on a laptop it doesn't know, so it's safe to try. It will just tell you it isn't supported yet. [Open an issue](https://github.com/azhaarxd/asus-kbd-breathe/issues) with those three lines, and see [Add your laptop](#add-your-laptop) below.

> Why so strict? The hidden switch sits at a different spot inside each laptop's controller chip. Flipping the wrong spot on an untested laptop could change some other setting, so the tool only acts where it has been tested.

---

## Install (Linux)

Step by step. Copy each line into a terminal and press Enter. You'll be asked for your password when a line starts with `sudo`.

**1. Install the helper module `acpi_call`.** It lets programs talk to the laptop's controller chip.

| Your system | Command |
|---|---|
| Arch Linux / CachyOS / EndeavourOS (normal kernel) | `sudo pacman -S acpi_call` |
| Arch-based, any other kernel (zen, lts, …) | `sudo pacman -S acpi_call-dkms` |
| Ubuntu / Debian / Linux Mint / Pop!_OS | `sudo apt install acpi-call-dkms` |
| Fedora / others | build it from [nix-community/acpi_call](https://github.com/nix-community/acpi_call) |

**2. Download this tool:**

```sh
git clone https://github.com/azhaarxd/asus-kbd-breathe.git
cd asus-kbd-breathe
```

**3. Install it:**

```sh
sudo ./install.sh
```

At the end it prints your laptop model and whether it's supported.

**4. Try it:**

```sh
kbd-breathe on
```

Your keyboard should start breathing within a second. To stop it:

```sh
kbd-breathe off
```

---

## How to use it

| Command | What it does |
|---|---|
| `kbd-breathe` | Switch between on and off |
| `kbd-breathe on` | Start breathing |
| `kbd-breathe off` | Stop breathing (back to your normal brightness) |
| `kbd-breathe status` | Prints `on` or `off` |

You don't need `sudo` for these.

### Put it on a button or shortcut

Make a shortcut or panel button that runs the command `kbd-breathe`. For example:

- **GNOME:** Settings → Keyboard → View and Customize Shortcuts → Custom Shortcuts → `+`. Name: *Keyboard breathing*, Command: `kbd-breathe`.
- **KDE Plasma:** System Settings → Keyboard → Shortcuts → Add New → Command or Script → `kbd-breathe`.
- **Hyprland** (`hyprland.conf`): `bind = SUPER, B, exec, kbd-breathe`
- **Waybar** (add to your config, then add `"custom/kbd-breathe"` to a module list):

  ```json
  "custom/kbd-breathe": {
      "exec": "kbd-breathe status",
      "interval": 5,
      "format": "⌨ {}",
      "on-click": "kbd-breathe toggle"
  }
  ```

- **illogical-impulse (end-4 dots, Quickshell) right sidebar toggle:** see [contrib/illogical-impulse](contrib/illogical-impulse/README.md).

---

## Smooth Fn+F4 fades (optional)

Normally each Fn+F4 press makes the keyboard light **jump** to the next level. With fades switched on, it **glides** there instead: off → dim → medium → bright fades up, and bright → off fades out. It uses the same firmware glow as the startup animation, so it looks just as smooth.

**Switch it on** (once; it stays on after a reboot):

```sh
sudo systemctl enable --now asus-kbd-fade
```

**Switch it off:**

```sh
sudo systemctl disable --now asus-kbd-fade
```

Good to know:

- Each level step takes about 0.75 s, so bright → off takes about 2 s. The firmware sets that speed.
- Press Fn+F4 again during a fade and it simply turns toward the new level from where it is.
- While breathing is on, Fn+F4 presses don't fade (the breathing keeps going). Turn breathing off and the light settles at the level you picked.
- It's very light: about 7.4 MB of RAM and practically no CPU (see [Does it slow down my laptop?](#questions)).
- To see what it's doing: `journalctl -u asus-kbd-fade -f`, then press Fn+F4.
- Want to check it on your laptop first? `sudo /usr/local/libexec/asus-kbd-breathe probe-fade` measures the timing and the glow curve (about 25 s; the light changes during it, then goes back to how it was).

---

## Windows users

**Short answer: there is an experimental Windows path — the safe way, with no security toggles — but it hasn't been verified on a real Windows machine yet. See [windows/README.md](windows/README.md).**

**How it works on Windows.** To start the glow, something has to flip a tiny switch inside the laptop's controller chip. On Linux the free `acpi_call` add-on reaches it. Windows has no built-in equivalent, and the usual "poke the hardware" drivers are blocked by Windows for good reason. The way around that is **[PawnIO](https://pawnio.eu/)** — a Microsoft‑signed, HVCI‑compatible kernel helper that LibreHardwareMonitor, FanControl and OpenRGB already rely on. It runs small, reviewable modules instead of giving unlimited access. We ship one such module that maps **only** the keyboard controller's mailbox and flips exactly that one switch, plus a PowerShell script to drive it. No "disable Memory Integrity", no blocklisted driver.

It's marked experimental because the author's test laptop runs Linux, so the Windows code was written from the firmware but not yet run on Windows. If you have a V3607VU on Windows, trying it and reporting back is the most useful help we could get.

**Also worth knowing on Windows:**

1. **Check your ASUS app.** MyASUS / Armoury Crate may already offer a "breathing" effect — the official, zero‑effort route if yours has it.
2. **It already plays at startup and shutdown.** Same animation, every power cycle.
3. **Dual‑boot?** If Linux is also installed on the laptop, the Linux tool above just works.

Full setup, the build/signing details, and the safety reasoning are in **[windows/README.md](windows/README.md)**.

---

## Uninstall

From the `asus-kbd-breathe` folder:

```sh
sudo ./install.sh uninstall
```

This removes everything the installer added. You can also remove `acpi_call` with your package manager if nothing else uses it.

---

## Questions

**Is it safe?** It only flips the same switch the laptop's own firmware uses for its startup and shutdown glow. It checks that the firmware isn't busy first, checks that the change worked, and turns the effect off again before sleep and shutdown. On laptops it doesn't know, it changes nothing. As with any low-level tool, use it at your own risk (see the license).

**Does it slow down my laptop or drain the battery?** No, you won't notice anything. Measured on the V3607VU (12 cores, 16 GB RAM):

| | Cost |
|---|---|
| Breathing effect | **0 % CPU.** The keyboard chip animates it by itself; nothing runs on your computer. |
| Fade service, idle (almost all the time) | **About 7.4 MB of RAM**, 0.002 % of one CPU core, one tiny wake-up per second. |
| Fade service, during a fade (about 1–2 s per Fn+F4 press) | About 30 ms of CPU time in total, roughly 2–3 % of one core while it runs. |
| Games, video, GPU | No effect. Nothing touches the graphics or the display. |
| Startup and sleep | No noticeable delay. |

If you don't want the fades, leave `asus-kbd-fade` switched off and nothing runs in the background at all.

**Can I change the speed or the brightness of the breathing?** No. The firmware decides both. One breath is about 9 seconds, from fully off to fully bright.

**Does it start by itself when I turn on the laptop?** No. Turn it on whenever you want it. After sleep, turn it on again.

**It says "the firmware is busy with its own light effect".** The laptop is in the middle of its own animation. Wait a few seconds and try again.

**It doesn't work. How do I see what went wrong?** Run `journalctl -u asus-kbd-breathe -n 10` and include the output when you open an issue.

---

## How it works

For the curious and for developers.

- The keyboard light is controlled by the **embedded controller (EC)**, a small chip with its own firmware.
- The EC firmware has a routine for the startup/shutdown glow. Every ~50 ms it checks a flags byte in EC memory. When **bit 3** is set, it moves a phase counter one step through a **180-step cycle** (wrapping back to 0). It then sets the keyboard light's brightness (PWM duty, 0–255) from a smooth curve. That's the breathing.
- On the V3607VU (BIOS 304, EC 3.19), the flags byte is EC RAM `0x90C6` and the phase counter is `0x90C7`. The normal brightness level (0–3) is at `0x9042`.
- The laptop's ACPI tables provide `\_SB.PC00.LPCB.EC0.RRAM` / `WRAM` methods that read and write EC RAM. The `acpi_call` kernel module lets root call them.
- `asus-kbd-breathe start` checks that the flags byte and phase are idle (0). It then sets bit 3 and confirms that the phase counter is moving. `stop` clears bit 3, leaves any other bits alone, and waits for the firmware to return to the normal level.
- A systemd service (`asus-kbd-breathe.service`) runs the helper as root. It's stopped automatically before sleep and shutdown. A polkit rule lets the person at the laptop start and stop **only this service**, without a password. That's how `kbd-breathe` and panel buttons work without `sudo`.
- **Fades.** Fn+F4 is handled by the kernel (`asus-wmi`), which writes the new level to `0x9042`; the EC then sets the light to 0, 85, 168 or 255. (The light is on EC pin A6: 85 and 168 run it as PWM with the duty at `0x1808`, while off and full switch it to a plain on/off output, pin mode `0x1616` = `0x40`, data bit 6 of `0x1601`.) The EC skips that step while breathing bit 3 is set, and the breathing curve passes through every brightness. So `asus-kbd-fade.service` waits for the kernel's key-press event (`brightness_hw_changed`), puts the phase counter at the old level's spot on the curve (rising half for brighter, falling half for darker), sets bit 3, and clears it again the moment the curve reaches the new level's brightness. It never writes the level or the PWM itself, so the kernel and the EC still agree on the level.
- On this board the EC isn't on the legacy 0x62/0x66 ports — `RRAM`/`WRAM` drive a memory‑mapped mailbox at physical `0xFE0D0700` (`CDT2`=addr low, `CDT1`=addr high, `CDT3`=data, `CMD1`=0x80 read / 0x81 write, `ESEM`=0x0F doorbell, result in `EDA1`). The Windows module in [`windows/`](windows/) replays that same mailbox handshake through PawnIO. See [windows/README.md](windows/README.md).

Files installed:

| File | What it is |
|---|---|
| `/usr/local/libexec/asus-kbd-breathe` | The root helper (Python) |
| `/usr/local/bin/kbd-breathe` | The command you use |
| `/etc/systemd/system/asus-kbd-breathe.service` | The service |
| `/etc/polkit-1/rules.d/50-asus-kbd-breathe.rules` | Allows starting and stopping the service without a password |
| `/etc/systemd/system/asus-kbd-fade.service` | The optional Fn+F4 fade service (off until you enable it) |
| `/usr/lib/systemd/system-sleep/asus-kbd-fade` | Lets a running fade finish before the laptop sleeps |

## Add your laptop

Support for a new laptop needs three things: the EC path for `RRAM`/`WRAM`, the flags and phase addresses, and the bit that starts breathing. You find them by reading your laptop's firmware:

1. Dump and decompile your ACPI tables (`sudo acpidump -b` and `iasl -d dsdt.dat`). Find the `RRAM`/`WRAM` methods and the keyboard-light method (on ASUS, the one called for WMI device `0x00050021`).
2. Find the EC firmware routine that animates the keyboard light at boot and shutdown. Look for a byte that gets tested for one bit, a counter that wraps at a fixed number of steps, and a write to the keyboard PWM.
3. Read those bytes while the laptop is idle (`asus-kbd-breathe` only reads in `status`) to confirm they're 0.
4. Add an entry to `MODELS` in `asus-kbd-breathe` and test it carefully. Then open a pull request with your results.

If you can't do the reverse engineering yourself, open an issue with your model info anyway. Someone with the same laptop may be able to help.

Run the logic tests (no hardware or root needed):

```sh
python3 -m unittest discover -s tests
```

## License

MIT. See [LICENSE](LICENSE). Not affiliated with ASUS.
