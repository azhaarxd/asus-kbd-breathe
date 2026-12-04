# asus-kbd-breathe

**Make your ASUS laptop's keyboard light slowly "breathe" (fade in and out) on Linux, using the laptop's own hidden firmware animation.**

You know the slow glow your keyboard does when the laptop starts up or shuts down? That animation is built into the laptop. Normally you can't turn it on yourself. This tool lets you switch it on and off whenever you like, with one command or one button.

- It's the real firmware effect, not a script blinking the light. It's smooth and uses no CPU.
- **Fn+F4 still works as usual** to change the brightness level.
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

## Windows users

**Short answer: this tool does not work on Windows, and right now there is no safe way to get this effect on Windows that we can recommend.**

**Why not?** To start the breathing glow, the tool flips a tiny hidden switch inside the laptop's controller chip. On Linux, the free `acpi_call` add-on lets a program reach that switch. Windows has no safe built-in way to do the same:

- ASUS's own Windows driver (the one MyASUS and Armoury Crate use) only accepts a fixed list of commands, and this switch isn't one of them.
- The only other route is a low-level "poke anything in the hardware" tool. Windows blocks most of those drivers on purpose, because malware abuses them. Turning that protection off just to make a light breathe isn't worth the risk, so we don't recommend it.

**What you can do on Windows:**

1. **Check your ASUS app.** Open MyASUS or Armoury Crate and look for keyboard lighting options. If yours shows a "breathing" effect, use it. That's the official way.
2. **Enjoy it at startup and shutdown.** Your laptop already plays this exact animation every time it turns on or off.
3. **Dual-boot?** If you also have Linux installed on the same laptop, install this tool there.
4. **Are you a developer?** If you find a safe way to do this on Windows, please [open an issue](https://github.com/azhaarxd/asus-kbd-breathe/issues). The technical details are in [How it works](#how-it-works).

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

Files installed:

| File | What it is |
|---|---|
| `/usr/local/libexec/asus-kbd-breathe` | The root helper (Python) |
| `/usr/local/bin/kbd-breathe` | The command you use |
| `/etc/systemd/system/asus-kbd-breathe.service` | The service |
| `/etc/polkit-1/rules.d/50-asus-kbd-breathe.rules` | Allows starting and stopping the service without a password |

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
