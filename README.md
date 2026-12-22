# Omabento

A bento box of small tools behind one icon in the [Omarchy](https://omarchy.org)
bar. Pick the compartments you want; the rest stays switched off and isn't
loaded.

![Omabento's box, a pomodoro, the shelf, notes, keys, cleaning up and the radial menu's page](preview.png)

| Tool | What it does |
| --- | --- |
| **Timer** | Countdown with a name (`10 Tea`, `1h30`, `4:30`), pomodoro and stopwatch. The time left shows in the bar, and a running clock survives a restart of the shell. |
| **Notes** | Quick notes that save themselves, one Markdown file each. |
| **Snippets** | Text you paste again and again, with `{date}`, `{time}`, `{datetime}`, `{clipboard}` and formats such as `{date:yyyy-MM-dd}`. Your clipboard is put back afterwards. |
| **Links** | Takes tracking parameters and redirects off web links: once, or on every link you copy. |
| **Shelf** | Put files, links and text down on the way from one window to another. Drag them onto the bar icon and out again, one or all at once. |
| **Downloads** | What is in your downloads folder and what is still on its way, with a count in the bar. Drag files straight out of the list. |
| **Processes** | Find a process by name, PID or command, and end it, alone or with its children. |
| **Ports** | What listens on which port and who can reach it; open it in the browser or end it. |
| **Clean up** | Trash, caches, old package versions, packages nothing needs and old logs, with their size. |
| **Uninstall** | Removes a program with the packages only it needed, and offers what it left in your home folder. |
| **Audio** | Your speakers and microphones in the order you like them. The topmost one connected takes over, if you want. |
| **Accessories** | Battery of mice, keyboards, headsets and controllers, with a warning when one runs low. Can turn Bluetooth off while the computer sleeps. |
| **Keys** | Gives mouse buttons and key combinations an action: a tool, a window, volume and media, a command, other keys. Press the one you want; Omabento says who has it already. |
| **Radial menu** | Up to eight actions in a ring around the pointer. Hold its key, point, let go, or click. |
| **Windows** | Every window as a live picture, the last one first, like Alt+Tab elsewhere. Its page is the same as a list to search. |
| **Close guard** | The key that closes windows has to be pressed twice or held, for the programs you pick or for all. |
| **Cleaning mode** | Black screens and a dead keyboard, mouse and touchscreen while you wipe them. Ends after a few minutes or when you hold Escape. |

Underneath are Omarchy's own clipboard history, screenshot, screen recording,
text and QR capture, color picker, stay awake and night light.

It follows the Omarchy theme and language (English and German) and works on
several monitors.

## Requirements

Omarchy 4.6 or later with the Omarchy shell. Everything Omabento calls comes
with Omarchy.

## Install

```bash
omarchy plugin add https://github.com/oliverwiemers/menu-bar.git --enable
```

After an update with `omarchy plugin update`, run `omarchy restart shell`: until
then the shell keeps running the version it has loaded.

For the `omabento` command, link it onto your `PATH`:

```bash
ln -s ~/.config/omarchy/plugins/io.github.oliverwiemers.omabento/bin/omabento ~/.local/bin/
```

## Keyboard

Everything works without the mouse. In the box, the arrow keys and Enter open a
tool, `1` to `9` open the first nine directly, and `S` opens the settings. In a
list, type to search; Enter opens or acts, Delete removes, and Escape goes back.
Ending and deleting always take a second press.

| Where | Keys |
| --- | --- |
| Timer | Space pauses, `+` and `-` change it by a minute, `N` skips, `S` stops |
| Notes | Ctrl+N writes a new one |
| Snippets | Ctrl+N new, Ctrl+E edit, Ctrl+S save |
| Shelf | Ctrl+V puts what you copied on it, Ctrl+O keeps it on screen |
| Audio | `+` and `-` move a device up and down |
| Keys | Ctrl+N gives a key something to do |
| Radial menu's page | `N` adds an action, `+` and `-` move one, Delete takes it out |
| The ring itself | `1` to `8`, or the arrow keys and Enter |
| Window switcher | The key that opened it, Tab or the arrow keys go on, Shift goes back, Delete closes a window, Escape leaves |

A right click on the bar icon pauses and resumes a running clock.

The radial menu and the window switcher have no key at first: choose one on their
page. The Keys tool can also open the box, any tool or the shelf. None of this
touches your Hyprland config. If you would rather have it there, add lines like
these to `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + ALT + B", "Omabento", "omabento toggle")
o.bind("SUPER + ALT + N", "New note", "omabento toggle notes")
o.bind("SUPER + ALT + S", "Shelf", "omabento shelf")
```

## Command

```bash
omabento toggle snippets      # open or close a tool
omabento timer 10 Tea         # also: pomodoro, stopwatch, pause, resume, skip, stop
omabento note "Buy tofu"      # or pipe text into it
omabento clean "https://example.org/?id=1&utm_source=x"
omabento snippet Signature    # paste it into the focused window
omabento shelf add *.pdf      # also: list, clear; alone, it shows or hides the shelf
omabento run radial           # what a key can do; omabento actions lists it all
omabento disable ports
omabento help
```

## Files

| Path | Holds |
| --- | --- |
| `~/.config/omabento/config.json` | Settings and which tools are on |
| `~/.config/omabento/snippets.json` | Snippets |
| `~/.local/share/omabento/notes/` | Notes |
| `~/.local/state/omabento/timer.json` | The running clock |
| `~/.local/state/omabento/shelf.json` | What is on the shelf: where files are, not the files |

All of them can be edited by hand; changes are picked up at once. A file that
can't be read is reported and left alone, never overwritten.

## Privacy and safety

- Omabento makes no network requests.
- It watches the clipboard only while "Clean every copied link" is on, and never
  reads what a password manager has marked as secret.
- A snippet passes through the clipboard marked as sensitive, so it stays out of
  the clipboard history.
- Ending a process checks that it is still the one you picked. Processes your
  session needs can't be ended from here, and another user's asks for your
  password.
- Deleted notes and downloads go to the trash.
- Cleaning up shows what would go, and deletes one row at a time, for good. In your
  home folder that is only the trash and folders directly in `~/.cache`. A cache
  that a running program uses can't be picked. The last two versions of every
  installed package and two weeks of logs stay.
- Uninstalling shows every package that would go. Omarchy's own and those the
  system needs to start are locked. Leftovers go to the trash, and only the ones
  you leave ticked; what may be your own data isn't ticked.
- Keys and the close guard live in Hyprland while Omabento runs, not in your
  config. A key that Omarchy or you already use is only taken over when you say so,
  and works as before once you remove it here or switch the tool off.
- The window switcher's pictures stay in memory for as long as it is open.
- The cleaning mode is a window over everything else. Should the shell ever stop,
  it is gone and keyboard and mouse are back.
- Removing packages, old package files and system logs asks for your password.
  Omabento installs nothing that runs as root.

## Known limits

- Snippets are picked from a list, not expanded while typing. Wayland doesn't let
  a program read other windows' keys; [espanso](https://espanso.org) does that
  with a service of its own.
- The close guard is for the key. A program's own close button or menu still closes
  at once.
- The left and right mouse buttons can't be given away, and neither can a key you
  type with unless you hold Super, Ctrl or Alt.
- During the cleaning mode, holding the power button still turns the computer off,
  and touchpad gestures still switch workspaces, unseen behind the black.
- Another user's ports show the service's name but not its process.
- Files, Omarchy's file manager, moves what you drop into it. Omabento can't ask for
  a copy, so what you drag off the shelf leaves its old place.
- Uninstall lists packages. Web apps and terminal apps you added through Omarchy's
  menu are removed there.
- Leftovers are found by name. A program that calls its folder something else
  leaves it behind.

## Remove

```bash
omarchy plugin remove io.github.oliverwiemers.omabento
rm ~/.local/bin/omabento
```

Your notes and settings stay until you delete the folders above.

## Development

```bash
tests/run                     # every check, in parallel
dev/look timer notes          # draw pages into ./look without touching the shell
```

`dev/look` puts stand-ins in place of the clipboard, notifications and everything
else that would reach your desktop. A tool is a folder in `tools/` and an entry in
`core/Registry.js`. Its logic lives in `Model.js`, without QML, so it can be
tested with Node.

To try your edits in the bar, link the folder there once. The shell keeps the code
it has loaded, so restart it after each change:

```bash
ln -sfn "$PWD" ~/.config/omarchy/plugins/io.github.oliverwiemers.omabento
omarchy restart shell
```

## Credits

The idea of one icon with many small tools comes from
[Vorssaint](https://vorssaint.com), a toolkit for macOS. Omabento is written from
scratch for Omarchy and shares no code with it, nor is it affiliated.

## License

[MIT](LICENSE)
