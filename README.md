# Omabento

A bento box of small tools behind one icon in the [Omarchy](https://omarchy.org)
bar. Keep the compartments you want and switch off the rest in the settings; what
is off isn't loaded.

![Omabento's box, a pomodoro, music with its lyrics, the shelf, cleaning up and the radial menu's page](preview.png)

| Tool | What it does |
| --- | --- |
| **Timer** | Countdown with a name (`10 Tea`, `1h30`, `4:30`), pomodoro and stopwatch. The time left shows in the bar, and a running clock survives a restart of the shell. |
| **Notes** | Quick notes that save themselves, one Markdown file each. |
| **Snippets** | Text you paste again and again, with `{date}`, `{time}`, `{datetime}`, `{clipboard}` and formats such as `{date:yyyy-MM-dd}`. What you had copied is put back afterwards. With [espanso](https://espanso.org), an abbreviation expands while you type. |
| **Links** | Takes tracking parameters and redirects off web links: once, or on every link you copy. |
| **Shelf** | Put files, links and text down on the way from one window to another. Drag them onto the bar icon and out again, one or all at once. |
| **Downloads** | What is in your downloads folder and what is still on its way, with a count in the bar. Drag files straight out of the list. |
| **Processes** | Find a process by name, PID or command, and end it, alone or with its children. |
| **Ports** | What listens on which port and who can reach it; open it in the browser or end it. |
| **Clean up** | Trash, caches, old package versions, packages nothing needs and old logs, with their size. |
| **Uninstall** | Removes a program with the packages only it needed, and offers what it left in your home folder. |
| **Audio** | Your speakers and microphones in the order you like them. The topmost one connected takes over, if you want. |
| **Accessories** | Battery of mice, keyboards, headsets and controllers, with a warning when one runs low. Can turn Bluetooth off while the computer sleeps. |
| **Music** | What is playing, in whichever player or browser tab, with its cover and how loud it is. Fetches the lyrics and follows them, if you want. The line being sung or the level can show in the bar. |
| **Keys** | Gives mouse buttons and key combinations an action: a tool, a window, volume and media, a command, other keys. Press the one you want; Omabento says who has it already. |
| **Tap and hold** | Makes one key two: Caps Lock as Esc when tapped and Ctrl when held, swapped modifiers, a Hyper key. For every keyboard, through [keyd](https://github.com/rvaiya/keyd). |
| **Radial menu** | Up to eight actions in a ring around the pointer. Hold its key, point, let go, or click. |
| **Windows** | Every window as a live picture, the last one first, like Alt+Tab elsewhere. Its page is the same as a list to search. |
| **Close guard** | The key that closes windows has to be pressed twice or held, for the programs you pick or for all. |
| **Cleaning mode** | Black screens and a dead keyboard, mouse and touchscreen while you wipe them. Ends after a few minutes or when you hold Escape. |

Underneath are Omarchy's own clipboard history, screenshot, screen recording,
text and QR capture, color picker, stay awake and night light.

Whatever is under way shows beside the icon: a running clock, downloads, cleaning
up, uninstalling, and music if you choose so. A click opens its tool; a right click
pauses and resumes the clock or the music.

It follows the Omarchy theme and language (English and German) and works on
several monitors.

## Requirements

Omarchy 4.6 or later with the Omarchy shell. Everything Omabento calls comes
with Omarchy, but for two programs that two of its features need: keyd for Tap and
hold, espanso for expanding abbreviations. Their pages offer to install them, in a
terminal where you see what comes. keyd is one of Arch's packages; espanso comes from
the AUR, so have a look at its build file when `yay` offers to show it.

## Install

```bash
omarchy plugin add https://github.com/oliverwiemers/omabento.git --enable
```

A click on the new icon opens the box. The settings, `S` or the cog, also have a
switch for the `omabento` command: it links it into `~/.local/bin`.

After an update with `omarchy plugin update`, run `omarchy restart shell`: until
then the shell keeps running the version it has loaded.

## Keyboard

Everything works without the mouse. In the box, the arrow keys and Enter open a
tool, `1` to `9` open the first nine directly, and `S` opens the settings. In a
list, type to search; Enter opens or acts, Delete removes, and Escape goes back.
Ending a process and deleting anything take a second press. Taking something off the
shelf doesn't, as the file stays, and neither does closing a window in the switcher.

| Where | Keys |
| --- | --- |
| Timer | Space pauses, `+` and `-` change it by a minute, `N` skips, `S` stops |
| Notes | Ctrl+N writes a new one |
| Snippets | Ctrl+N new, Ctrl+E edit, Ctrl+S save |
| Shelf | Ctrl+V puts what you copied on it, Ctrl+O keeps it on screen |
| Music | Space plays and pauses, `N` and `P` change the song, Left and Right move by five seconds, Up and Down scroll the lyrics |
| Audio | `+` and `-` move a device up and down |
| Keys | Ctrl+N gives a key something to do |
| Tap and hold | The arrow keys and Enter pick what to change, Delete puts it back |
| Radial menu's page | `N` adds an action, `+` and `-` move one, Delete takes it out |
| The ring itself | `1` to `8`, or the arrow keys and Enter |
| Window switcher | The key that opened it, Tab or the arrow keys go on, Shift goes back, Delete closes a window, Escape leaves |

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

While `omabento note` hands a note over, other users of the computer could see its
text in the list of processes. In the box, a note goes straight into its file.

## Files

| Path | Holds |
| --- | --- |
| `~/.config/omabento/config.json` | Settings and which tools are on |
| `~/.config/omabento/snippets.json` | Snippets |
| `~/.local/share/omabento/notes/` | Notes |
| `~/.local/state/omabento/timer.json` | The running clock |
| `~/.local/state/omabento/shelf.json` | What is on the shelf: links, texts, and where files are, not the files |
| `~/.local/state/omabento/unsaved/` | What was still being written when the shell ended, until it is in its file, and copies as below |
| `~/.cache/omabento/lyrics/` | Lyrics fetched so far |
| `~/.config/espanso/match/omabento.yml` | Snippets with an abbreviation, for espanso; only while that is on |
| `/etc/keyd/omabento.conf` | The keys of Tap and hold; only once you applied some |
| `~/.local/bin/omabento` | A link to the command; only once you switched it on |

The first three can be edited by hand; changes are picked up at once. Settings or
snippets with a mistake in them are reported and left alone, never overwritten.

Settings, snippets, notes, the clock, the shelf, lyrics and the file for espanso can't be
read by other users of the computer. If one of Omabento's folders is a link you made, who
may look into the folder behind it is up to you; the files in it are private all the same.
In a folder that isn't yours, or that others can write to, nothing is saved, and the box
says so.

If something else changes a file while you are changing it in the box, neither gets lost.
A note is kept a second time, with a number behind its name. Of the other files, the one
that is there counts; yours goes to `unsaved/`, and the box says so until it is gone.

## Privacy and safety

- Omabento goes online for one thing only, the lyrics, and not before you switch
  them on. While the Music page is open or the bar shows the song, title, artist,
  album and length of what plays go to [lrclib.net](https://lrclib.net), videos in
  the browser included, along with Omabento's own name, version and address. What
  comes back is kept, so a song is asked for once, and one without lyrics again after
  a week.
- Covers are shown only when they are on this computer. ImageMagick makes them and the
  shelf's previews small, outside the shell and with little memory and time, as a
  picture can be made to choke whatever opens it.
- It watches the clipboard only while "Clean every copied link" is on, and never
  reads what a password manager has marked as secret.
- A snippet passes through the clipboard marked as sensitive, so it stays out of
  the clipboard history. What was there before comes back, unless a password manager
  had put it there.
- Ending a process checks that it is still the one you picked. Processes your
  session needs can't be ended from here, and another user's asks for your
  password.
- Deleted notes and downloads go to the trash.
- Cleaning up shows what would go, and deletes one row at a time, for good. In your
  home folder that is only the trash and folders directly in `~/.cache`. A cache in
  which a running program has a file open can't be picked. The last two versions of every
  installed package and two weeks of logs stay.
- A cache or trash folder that is really somewhere else, because it or a folder above it
  is a link, is left alone, and so is any drive mounted inside. To keep your cache on
  another drive and still clean it from here, set `XDG_CACHE_HOME` to its place.
- Uninstalling shows every package that would go, and stops if that has changed by the
  time you confirm. Omarchy's own and those the system needs to start are locked.
  Leftovers go to the trash, and only the ones you leave ticked; what may be your own
  data isn't ticked.
- Keys and the close guard live in Hyprland while Omabento runs, not in your
  config. A key that Omarchy or you already use is only taken over when you say so,
  and works as before once you remove it here or switch the tool off.
- keyd runs as root and espanso reads along on the keyboard; that is how they work.
  Omabento installs and starts neither by itself. It gives each one file of its own,
  leaves their other settings alone, and takes the file back when you switch espanso off
  or remove the keys.
- The level is measured only while music plays and the page or the bar shows it.
  Nothing is recorded.
- The window switcher's pictures stay in memory for as long as it is open.
- The cleaning mode is a window over everything else. Should the shell ever stop,
  it is gone and keyboard and mouse are back.
- Removing packages, old package files and system logs, and changing keys in Tap and
  hold, asks for your password. What then runs as root are Arch's own programs:
  `pacman`, `paccache`, `journalctl`, `kill`, and for keyd `systemd-run` with `install`
  or `rm` and `systemctl`. No file of Omabento's and no shell runs as root.
- Any program you run can use the `omabento` command, as it can use your files. So the
  command only does what a click in the box would. Running a command or pressing keys
  of your choice is for the keys and the radial menu, not for `omabento run`.

## Known limits

- Without espanso, snippets are picked from a list: Wayland doesn't let a program
  read other windows' keys. espanso has to be told about any keyboard layout but the
  American one; the Snippets page says which line it needs.
- Tap and hold stays in effect when its tool is switched off or Omabento is gone,
  until you remove it on its page. If `/etc/keyd` holds other settings already,
  Omabento changes nothing there.
- With keyd running, Hyprland sees one keyboard, keyd's. Settings for a single
  keyboard no longer apply, and on some laptops the touchpad isn't switched off while
  typing.
- The level is a loudness, not a spectrum, and of everything the speakers play.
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

First switch off, in the box, what reaches beyond it, if you use it: the keys of Tap
and hold and the abbreviations for espanso on their pages, the `omabento` command in
the settings. Then:

```bash
omarchy plugin remove io.github.oliverwiemers.omabento
```

What Omabento does while it runs ends with it: keys, the close guard, switching
Bluetooth off, watching the clipboard. Your notes, snippets, settings and the lyrics
stay until you delete the folders named under [Files](#files). keyd and espanso stay
installed, and espanso keeps starting with your session until you run
`espanso service unregister`.

If it is gone already, `/etc/keyd/omabento.conf` (then restart keyd),
`~/.config/espanso/match/omabento.yml` and `~/.local/bin/omabento` can simply be
deleted.

## Help with it

Found something wrong, or missing? [Open an issue](https://github.com/oliverwiemers/omabento/issues)
with your Omarchy version (`omarchy version`). Please report a security problem
[privately](https://github.com/oliverwiemers/omabento/security/advisories/new).

For another language, copy `i18n/en.json` to the language's code, such as
`da.json`, and translate the values; `tests/run` says what is missing. For a new
tool, open an issue first, so that nobody works in vain.

## Development

```bash
tests/run                     # every check, in parallel
dev/look timer notes          # draw pages into ./look without touching the shell
```

`dev/look` puts stand-ins in place of the clipboard, notifications, players, the
lyrics server and everything else that would reach your desktop. A tool is a folder
in `tools/` and an entry in `core/Registry.js`. Its logic lives in `Model.js`, without
QML, so it can be tested with Node. Why things are the way they are is written down in
[docs/PLAN.md](docs/PLAN.md), in German.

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
