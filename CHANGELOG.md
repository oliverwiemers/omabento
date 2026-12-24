# Changes

## 0.5.4

- What was still being typed when the shell ended no longer replaces what an editor or
  another program has written to the same file since, however close together. Both are
  kept: a note a second time, anything else as a copy the box points to.
- The same goes while the shell is running.
- What can't be saved at one start waits for the next, also when more comes after it.

## 0.5.3

- What is still being typed when the shell ends is private from the moment it is written,
  too, also where a link leads to a folder others can look into.
- Nothing is saved in a folder that isn't yours or that others can write to. The box says
  which one it is, and what you typed stays there until it can be saved.
- A file is only replaced once all of it has arrived, and never by half of it.
- A note opened in the editor or put in the trash right after typing is saved first.

## 0.5.2

- Cleaning up deletes nothing from a cache or trash folder that a link leads to, that
  belongs to someone else, or that also holds your settings or data. It also stops when
  the system doesn't say which drives are mounted.
- Settings, snippets, notes, the shelf and the clock are kept in files and folders only
  you can read, and so is the file for espanso, from the moment it is made. Those that
  are there already are closed when Omabento starts.

## 0.5.1

- Removing the keys of Tap and hold no longer leaves keyd listed as a failed service.

## 0.5.0

The first version for everyone.

- A switch in the settings links the `omabento` command into `~/.local/bin`.
- Covers and the shelf's previews are made outside the shell, with little memory and
  time: a picture made for it could keep the shell busy for good.
- Uninstalling stops if more or less would go by now than was shown, and locks every
  package if Omarchy's own list can't be read.
- Ports asks the system whose a port is, not the name a program gave itself.
- Changing keys in Tap and hold runs no shell as root any more.
- What is on its way to the lyrics server is no longer visible in the list of
  processes, and a server that never finishes is given up on.
- Lyrics are asked for in Omabento's name, with its version and address, as lrclib.net
  wishes.
- Keys and the close guard are given back even while Omabento is being removed.
- `omabento run` does what is listed by `omabento actions` or opens a tool. Commands
  and key presses of your own are for keys and the radial menu only.
- Long answers from other programs, long notes and long texts no longer hold up the
  shell. A note of more than 100 kB opens in the editor.

## 0.4.0

- Music, with cover, level and lyrics, in the bar if you like.
- Tap and hold, through keyd; abbreviations for snippets, through espanso.
- What is under way shows beside the icon.

## 0.3.0

- Keys, radial menu, window switcher, close guard and cleaning mode.

## 0.2.0

- Shelf, downloads, clean up, uninstall, audio and accessories.

## 0.1.0

- Timer, notes, snippets, links, processes and ports.
