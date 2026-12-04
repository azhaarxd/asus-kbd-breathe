# Right-sidebar toggle for illogical-impulse (end-4 dots, Quickshell)

Adds a **Keyboard breathing** button to the quick toggles in the right sidebar. It shows *On · Breathing* or *Off · Steady*. Clicking it starts or stops the effect. Fn+F4 keeps changing the brightness level.

Install asus-kbd-breathe first (see the main README), then follow these steps. They assume your shell config is in `~/.config/quickshell/ii`. If you use a renamed copy, use that folder instead.

**1. Copy the two files:**

```sh
cp KbdBreatheToggle.qml ~/.config/quickshell/ii/modules/common/models/quickToggles/
cp AndroidKbdBreatheToggle.qml ~/.config/quickshell/ii/modules/ii/sidebarRight/quickToggles/androidStyle/
```

**2. Add the toggle name to the list.** Open `~/.config/quickshell/ii/modules/ii/sidebarRight/quickToggles/AndroidQuickPanel.qml`. Find the line with `availableToggleTypes` and add `"kbdBreathe"` at the end of its list, inside the `]`:

```qml
readonly property list<string> availableToggleTypes: ["network", "bluetooth", /* … */, "kbdBreathe"]
```

**3. Tell the sidebar which button to draw.** Open `~/.config/quickshell/ii/modules/ii/sidebarRight/quickToggles/androidStyle/AndroidToggleDelegateChooser.qml`. Copy one complete `DelegateChoice { roleValue: "mic"; AndroidMicToggle { … } }` block and paste it below the original. In the copy, change two things:

- `"mic"` → `"kbdBreathe"`
- `AndroidMicToggle` → `AndroidKbdBreatheToggle`

**4. Add the button to the sidebar.** Quickshell reloads by itself. Open the right sidebar, click the edit (pencil) button under the toggles, and add **Keyboard breathing**.

If the button says *Not installed*, the service isn't installed yet. Run `sudo ./install.sh` from the main folder.
