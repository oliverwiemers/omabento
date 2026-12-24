# Omabento – Plan

Stand: 2026-12-22 · Status: Phase 0 bis 4 umgesetzt, Phase 5 vorbereitet
(Version 0.5.0). Bedienung und Aufbau stehen in der `README.md`.

## 1. Ziel

Ein Werkzeugkasten für Omarchy nach dem Vorbild von Vorssaint
(<https://github.com/vorssaint/vorssaint-utils>, macOS, Swift, GPL-3.0):
ein Icon in der Leiste, dahinter viele kleine Werkzeuge, von denen jeder nur
die einschaltet, die er braucht.

Kein Port. Vorssaint besteht aus rund 362.000 Zeilen Swift gegen macOS-APIs;
davon ist nichts wiederverwendbar. Es wird neu geschrieben, als Plugin für die
Omarchy-Shell. Es wird kein Code, kein Text und keine Grafik aus dem
Vorssaint-Repo übernommen (GPL-3.0, Name und Aussehen sind laut
`TRADEMARKS.md` geschützt).

## 2. Ausgangslage

Geprüft auf diesem Rechner: Omarchy 4.6.1, Hyprland 0.57.2, Quickshell 0.3.2,
Qt 6.12, Desktop-PC ohne Akku.

- Die Omarchy-Shell ist ein einziger Quickshell-Prozess. Leiste, Panels,
  Overlays, Menü und Dienste sind Plugins (`/usr/share/omarchy/shell/plugins/`).
- Fremde Plugins liegen in `~/.config/omarchy/plugins/<id>/` und werden mit
  `omarchy plugin add <git-url>` installiert.
- Ein Plugin hat pro Art (`bar-widget`, `service`, `panel`, `overlay`, `menu`)
  genau einen Einstiegspunkt. Ein Plugin kann also Leisten-Widget, Dienst und
  ein Overlay zugleich sein, aber nicht drei Overlays.
- Hyprland wird in Omarchy 4.6 über Lua konfiguriert (`o.bind(...)`).

Vieles aus Vorssaint gibt es in Omarchy schon. Das wird nicht nachgebaut,
sondern höchstens aus dem Hub verlinkt.

## 3. Abgleich der 76 Vorssaint-Funktionen

### 3.1 Schon in Omarchy vorhanden (nicht bauen)

| Vorssaint | Omarchy |
|---|---|
| Clipboard-Verlauf | `omarchy.clipboard` (Overlay) |
| Lautstärke pro App, Ausgang wechseln, Mikro stumm | Audio-Panel, `omarchy audio output switch`, `omarchy audio input mute` |
| Wach bleiben | `omarchy toggle idle`, Indikator in der Leiste |
| Displays, Helligkeit | Monitor-Panel, DDC und Apple-Displays |
| Screenshot, Aufnahme, OCR, QR | `omarchy capture screenshot/screenrecording/text/qr` |
| Farbpipette | Super+Druck (`hyprpicker`) |
| Hintergrundbild | `omarchy theme bg set/next`, Bildauswahl |
| Kalender, Benachrichtigungen, Wetter | Uhr-Panel, Notification-Dienst, Wetter-Panel |
| KI-Agenten | `omarchy.agents` (umfangreicher als das Vorbild) |
| Medien komprimieren | `omarchy transcode` |
| Updates, Paketverwaltung | Update-Widget, `omarchy update`, `omarchy pkg install/remove` |
| CPU, GPU, RAM, Netz, Platten, Strom, Lüfter-Anzeige | `omarchy system stats`; installiertes Plugin `crmne.omastats` |
| Befehlsleiste | Omarchy-Menü; installiertes Plugin `typecraft.omacast` |
| Fensterlayout, Fokus folgt Maus, Maximieren | Hyprland selbst |
| Scrollrichtung, Mausbeschleunigung | Hyprland-Eingabeeinstellungen |
| Seitentasten vor/zurück, Dateien ausschneiden, F2 umbenennen | unter Linux von Haus aus |
| Dock, Minimieren | `omarchy.dock` |
| Geschwindigkeitstest, Teilen | Netzwerk-Panel, `omarchy share` (LocalSend) |

### 3.2 Machbar und echte Lücke (Kandidaten für Omabento)

| Werkzeug | Umsetzung | Aufwand |
|---|---|---|
| Timer, Stoppuhr, Pomodoro | reines QML, Meldung über `omarchy notification send` | klein |
| Notizen (Vorbild: Scratchpad) | Panel, Dateien unter `~/.local/share/omabento/notes/` | klein |
| Prozesse beenden | Liste aus `ps`, eigene Prozesse direkt, fremde über `pkexec` | klein |
| Port-Manager | `ss -ltnp`, Beenden über das Prozess-Werkzeug | klein |
| Links säubern | Regelliste, manuell und automatisch über `wl-paste --watch` | klein |
| Textbausteine, Auswahl | Overlay-Liste, Einfügen über `omarchy clipboard paste text` | klein |
| Zubehör-Akkuwarnung | UPower-Geräte, einmalige Warnung bei 20 % | klein |
| Downloads-Anzeige | Ordner beobachten | klein |
| Bluetooth im Ruhezustand aus | logind-Signal `PrepareForSleep`, `bluetoothctl power off/on` | klein |
| Schließ-Schutz | Hyprland-Bind auf Super+W mit Halten oder Doppeldruck, pro App | mittel |
| Putzmodus | Vollbild-Overlay, Eingabegeräte über Hyprland zeitweise abschalten | mittel |
| Radialmenü | Overlay an der Zeigerposition | mittel |
| Ablage (Shelf) | Drag-and-drop in ein Shell-Fenster und wieder heraus | mittel |
| Aufräumen | Paket-Cache, verwaiste Pakete, `~/.cache`, Journal, Papierkorb | mittel |
| Deinstallieren mit Resten | `pacman -Rns` plus Suche in `~/.config`, `~/.local/share`, `~/.cache` | mittel |
| Audio-Geräte-Reihenfolge | sortierbare Liste; der Dienst schaltet um, wenn Geräte kommen oder gehen | mittel |
| Maustasten belegen | Hyprland-Binds auf `mouse:27x` erzeugen | mittel |
| Fensterwechsler mit Vorschau | Overlay mit Hyprland-Fensterliste, Vorschau über Screencopy | mittel bis groß, Spike nötig |

### 3.3 Nur mit Zusatzdienst (optional, spät)

Unter Wayland kann ein Programm fremde Tastatur- und Mauseingaben nicht
abfangen oder umschreiben. Auf dem Mac erlaubt das eine einzige
Bedienungshilfen-Freigabe. Unter Linux braucht es einen Dienst auf Ebene von
evdev und uinput, der mit Root-Rechten oder in der Gruppe `input` läuft.

| Werkzeug | Weg |
|---|---|
| Textbausteine beim Tippen ersetzen | espanso (Wayland-Variante) anbinden |
| Super-Taste (Tippen und Halten verschieden), Tasten-Entprellung | keyd oder kanata anbinden |
| Klick-Filter, seitlich scrollen mit Taste | derselbe Dienst; libinput entprellt Maustasten bereits |
| Lüftersteuerung | hwmon-PWM, stark hardwareabhängig, Root nötig. Nicht selbst bauen; allenfalls CoolerControl anbinden |
| Dock-Vorschau, Dock-Klicks | Änderung am mitgelieferten Dock: Klon oder Pull-Request an Omarchy |

### 3.4 Nicht übertragbar

- macOS-spezifisch: Disk-Image-Installer, Homebrew, grüner Maximieren-Knopf,
  Musik-App-Blocker, Spaces-Reihenfolge, Finder-Erweiterungen, XDR-Zusatzhelligkeit.
- Technisch nicht allgemein lösbar: systemweites weiches Scrollen (Scrollen
  glättet jedes Toolkit selbst), „Als Nächstes“-Warteschlange (MPRIS liefert
  sie nicht).
- Bewusst weggelassen: Companion-Figur, „Watch“ (Fensterausschnitt als
  Live-Aktivität), Dynamic Island als eigene Fläche. Omarchy hat keine
  Kamera-Kerbe und zeigt Laufendes schon über Leisten-Indikatoren. Denkbar ist
  später ein einzelnes Leisten-Widget für laufende Vorgänge.

## 4. Verbesserungswünsche beim Vorbild

Die Buy-Me-a-Coffee-Seite enthält keine: 0 Beiträge, keine Wunschliste, kein
Ziel, nur Dankesnachrichten. Die Wünsche liegen in den GitHub-Issues
(2.247 offen). Übertragbar und in der Planung berücksichtigt:

- Clipboard-Warteschlange: mehrere Dinge kopieren, der Reihe nach einfügen (#5193)
- Teilen aus dem Clipboard-Verlauf (#5230)
- Anzeige, welche Apps den Rechner wach halten (#5278)
- Monatsansicht im Kalender (#5162)
- Geplante automatische Paket-Updates (#5201)
- Tastenfolgen mit Leader-Taste (#5194)
- Anbindung an einen Launcher (#4795) – hier: Einträge für omacast und das Omarchy-Menü
- Kommandozeile für alle Funktionen (#5163, sinngemäß)

## 5. Name

Omarchy-Programme tragen die Vorsilbe „Oma“ (Omacut, Omacalc, Omawrite,
Omasnap, Omaview; aus der Community OmaStats, omacast, omaplug). Sie kommt von
„Omakase“.

Empfehlung: **Omabento**. Eine Bento-Box hat viele kleine Fächer in einer
Schachtel, und man isst, was man mag. Das trifft „ein Icon, viele Werkzeuge,
nur einschalten, was man braucht“ und bleibt im japanischen Bild von Omakase.
Auf GitHub und im AUR ist der Name frei (geprüft am 2026-12-21).

Ebenfalls frei: Omabelt, Omapocket. Vergeben: Omakit, Omadeck, Omabox,
Omabar, Omatools, Omadash.

Plugin-ID nach bisherigem Muster: `io.github.oliverwiemers.omabento`.

## 6. Architektur

1. **Ein Plugin, ein Repo.** Arten `bar-widget`, `service`, `overlay`.
   - Leisten-Widget: ein Glyph, öffnet den Hub (`KeyboardPanel` mit Kacheln).
   - Dienst: Hintergrundaufgaben. Er startet nur, was ein eingeschaltetes
     Werkzeug braucht; ohne aktive Werkzeuge läuft kein Timer und kein Prozess.
   - Overlay: eine Fläche mit Modi (Radialmenü, Ablage, Fensterwechsler,
     Putzmodus), weil nur ein Overlay-Einstiegspunkt erlaubt ist. Trägt das
     nicht, werden einzelne Werkzeuge eigene Plugins im selben Repo.
2. **Werkzeuge als Module.** Je Werkzeug ein Ordner `tools/<name>/` mit
   `Tool.qml`, `Model.js` (Logik ohne QML, testbar) und Texten. Ein Register
   beschreibt Name, Glyph, Abhängigkeiten und Einstiegspunkte. Der Hub lädt
   Module über `Loader` erst beim Öffnen.
3. **Ein- und Ausschalten.** Zustand in `~/.config/omabento/config.json`.
   Ausgeschaltete Werkzeuge werden nicht geladen und erscheinen nicht im Hub;
   ihre Einstellungen bleiben erhalten.
4. **Kommandozeile `omabento`.** Bash im Stil von `omarchy`, spricht die Shell
   über `omarchy shell <ziel> <methode>` an. Damit lässt sich jedes Werkzeug auf
   eine Hyprland-Taste legen und in omacast oder das Omarchy-Menü einhängen.
5. **Rechte.** Kein eigener Root-Dienst. Einzelne privilegierte Schritte laufen
   über `pkexec`. Zusatzdienste (keyd, espanso) werden nur angebunden, nie
   stillschweigend installiert.
6. **Omarchy-Konventionen.** Farben und Schrift aus dem Theme, Bewegung über
   `Style.duration`, Texte über `Translations` (Englisch und Deutsch von Anfang
   an), `textFormat: Text.PlainText` für alles Fremde, Netzwerkzugriff nur nach
   ausdrücklichem Einschalten.

## 7. Phasen

**Phase 0 – Grundlagen und Spikes** (fertig, Ergebnisse in Abschnitt 7a)
- Shell-Referenz lesen (`docs/omarchy-shell.md` im Omarchy-Repo), dazu die
  mitgelieferten Plugins `panels/clock`, `clipboard`, `menu` als Vorlage.
- Skills laden: `omarchy-make-plugin`, `omarchy`.
- Spikes, je mit kurzem Ergebnis: Overlay mit mehreren Modi; Drag-and-drop in
  ein Layer-Shell-Fenster und heraus; Fenstervorschau über Screencopy;
  Zeigerposition für das Radialmenü.
- Gerüst: Manifest, Hub, Modul-Register, Konfigurationsdatei, `omabento`-CLI,
  Tests (`omarchy plugin validate`, `omarchy agent look plugin`,
  Modell-Tests), CI.

**Phase 1 – Erste nutzbare Version** (fertig)
Hub mit Ein- und Ausschalten, dazu Timer/Stoppuhr/Pomodoro, Notizen, Prozesse
beenden, Port-Manager, Links säubern, Textbaustein-Auswahl, Kacheln für
vorhandene Omarchy-Funktionen.

**Phase 2 – Dateien und System** (fertig, Ergebnisse in Abschnitt 7b)
Ablage, Aufräumen, Deinstallieren mit Resten, Downloads-Anzeige,
Zubehör-Akkuwarnung, Bluetooth im Ruhezustand, Audio-Geräte-Reihenfolge.

**Phase 3 – Eingabe und Fenster** (fertig, Ergebnisse in Abschnitt 7c)
Maustasten belegen, Schließ-Schutz, Putzmodus, Radialmenü, Fensterwechsler.

**Phase 4 – Optional** (fertig, siehe 7d)
Anbindung von keyd und espanso, Leisten-Widget für laufende Vorgänge,
Liedtexte und Pegelanzeige. Die Dock-Vorschau entfällt.

**Phase 5 – Veröffentlichung** (vorbereitet, siehe 7e)
README mit Bildern, Installation über `omarchy plugin add`, Paket für die CLI,
einzelne Werkzeuge als Pull-Requests an Omarchy anbieten.

## 7a. Ergebnisse der Spikes

- **Overlay mit mehreren Modi:** geht. `qs.Ui/OverlayWindow.qml` bringt Ebene,
  Fokus und Schließen mit; der Modus kommt als JSON über `open(payloadJson)`.
- **Ziehen und Ablegen:** geht in beide Richtungen zwischen einem Fenster und
  einem Layer-Shell-Fenster (`DropArea`, `Drag.Automatic`), geprüft mit zwei
  getrennten Prozessen. Text kommt an. Dateipfade löst Qt 6.12 über das
  Portal (`application/vnd.portal.filetransfer`) auf; das fehlte in der
  Testsitzung. Mit dem Portal geht es auch mit Omarchys Dateimanager Folio
  (Omarchy 4.6 liefert kein Nautilus mehr), siehe 7b.
- **Fenstervorschau:** geht. `ScreencopyView` mit einem Eintrag aus
  `ToplevelManager.toplevels` liefert ein Bild, auch von Fenstern auf
  Arbeitsflächen, die gerade nicht zu sehen sind.
- **Zeigerposition:** `hyprctl cursorpos`, dazu Lage der Monitore aus
  `hyprctl monitors`.

Gelernt in Phase 1:

- Ein zweites Hyprland lässt sich auf einem laufenden Desktop nicht unsichtbar
  starten; es bricht ab und meldet einen Absturz. Tests, die einen Compositor
  brauchen, laufen in sway mit `WLR_BACKENDS=headless` (`tests/test_paste.sh`).
- Ein Ordner, den es beim Start noch nicht gibt, wird nicht beobachtet. Der
  Dienst legt `~/.config/omabento` deshalb zuerst an.
- Einmal geladenen Code behält die Shell bis zum Neustart. Den Link neu zu
  setzen genügt nur beim ersten Mal; danach braucht es `omarchy restart shell`
  (dauert rund 3 Sekunden).

## 7b. Entscheidungen und Ergebnisse aus Phase 2

- **Ablage:** Ziehen geht mit Folio in beide Richtungen, auch mit mehreren
  Dateien und Leerzeichen im Namen (`tests/test_drag.sh` prüft es zwischen
  eigenen Fenstern). Folio *verschiebt*, was man hineinzieht, egal was die Quelle
  anbietet. Deshalb nimmt die Ablage Herausgezogenes von sich herunter und zeigt
  fehlende Dateien als fehlend.
- **Ablage-Fenster:** gehört dem Dienst, nicht der Plugin-Art `overlay`. Die Shell
  öffnet über die Plugin-ID das Leisten-Panel, ein zweiter Einstieg käme sich
  damit in die Quere. Für die Overlays aus Phase 3 gilt dasselbe.
- **Zubehör:** Akkuwarnung und Bluetooth im Ruhezustand sind ein Werkzeug.
- **Bluetooth:** `bluetoothctl power off` statt `omarchy bluetooth off`. Dessen
  Sperre übersteht einen Neustart; wacht der Rechner nicht auf, fehlte danach die
  Tastatur.
- **Audio:** keine WirePlumber-Regeln. WirePlumber merkt sich die letzte Wahl und
  stellt sie über jede Priorität; eine Reihenfolge dort bliebe wirkungslos.
- **Aufräumen:** löscht endgültig, denn in den Papierkorb zu verschieben gibt
  keinen Platz frei. Dafür nur feste Orte (direkte Unterordner von `~/.cache`,
  Papierkorb, Paket-Cache, Journal, verwaiste Pakete), nie durch Links hindurch
  und nichts, was ein laufendes Programm offen hat.
- **Deinstallieren:** `pacman -Rs --print` liefert die Vorschau. Pakete aus
  Omarchys Grundausstattung und für den Start nötige sind gesperrt. Reste werden
  nur über genaue Namen gefunden und kommen in den Papierkorb.
- Omarchy lehnt Plugins ab, in deren Ordner ein Symlink liegt, auch in `tests/`.

## 7c. Entscheidungen und Ergebnisse aus Phase 3

- **Tasten statt nur Maustasten:** Beides läuft in Hyprland über denselben Weg,
  also ist es ein Werkzeug. Radialmenü und Fensterwechsler bekommen ihre Taste
  dort. Voreingestellt ist nichts belegt.
- **Nichts in `~/.config/hypr`:** `libexec/hyprland.lua` setzt die Belegungen zur
  Laufzeit über `hyprctl repl`. Ein Neuladen der Hyprland-Konfiguration vergisst
  sie, der Dienst setzt sie auf das Ereignis `configreloaded` hin neu. Eine
  verdrängte Belegung kennt nur die Konfiguration des Nutzers; sie kommt mit
  `hyprctl reload config-only` zurück.
- **Ein Weg für alles, was Hyprland meldet:** Drücken, Loslassen und Zeiger kommen
  als `custom`-Ereignisse. Über `GlobalShortcut` kam das Drücken manchmal erst nach
  dem Loslassen an.
- **Radialmenü:** Solange eine Maustaste unten ist, gehört jede Zeigerbewegung dem
  Fenster darunter. Hyprland meldet die Position deshalb selbst, nur für diese Zeit.
- **Fensterwechsler:** Die Vorschau kommt erst nach 120 ms Halten. Beim Schließen
  gibt Hyprland dem vorigen Fenster die Tastatur zurück, also wird erst nach
  `closelayer` gewechselt.
- **Schließ-Schutz:** läuft ganz in Hyprlands Lua und hält deshalb auch ohne Shell.
  Erfasst wird jede Taste, die ein Fenster schließt und sonst nichts tut.
- **Putzmodus:** ein Fenster über allem mit `ShortcutInhibitor` statt abgeschalteter
  Eingabegeräte. Stirbt die Shell, geht alles sofort wieder.
- Geprüft in der echten Sitzung mit Tasten, die es auf keiner Tastatur gibt.
  Automatisch prüfen es `tests/test_hyprland.lua` (nachgestelltes Hyprland) und
  `tests/test_overlays.sh` (sway).

## 7d. Entscheidungen und Ergebnisse aus Phase 4

- **Dock-Vorschau:** entfällt. In omacom/omarchy gibt es dafür schon den offenen
  Pull-Request #18712.
- **Laufende Vorgänge:** kein zweites Widget (ein Plugin hat genau eines), sondern
  Abschnitte neben dem Symbol. Jeder öffnet sein Werkzeug, die rechte Maustaste
  hält Uhr oder Musik an. Der Titel hat eine feste Breite, sonst rückten bei jeder
  Liedzeile alle Nachbarn.
- **Musik:** Player über MPRIS. Ein Player nennt seine Position nur auf Anfrage;
  gefragt wird, wenn die nächste Zeile fällig ist. Der Pegel ist der Spitzenwert der
  Ausgabe über die Zeit, kein Spektrum: Mehr gibt Quickshell nicht her.
- **Liedtexte:** `libexec/lyrics.py` ist das einzige Stück, das ins Netz geht, nur zu
  lrclib.net und ab Werk aus. Es fragt nur nach Liedern (mit Interpret, 30 Sekunden
  bis 20 Minuten), folgt keiner Umleitung und merkt sich die Antwort. Als User-Agent
  nennt es Name, Version und Adresse des Projekts, worum LRCLIB bittet.
- **espanso:** Omabento schreibt nur eine eigene Datei mit Treffern. Platzhalter
  werden zu espansos Variablen, Qt-Datumsformate zu denen von strftime. espanso
  kennt unter Wayland die Tastaturbelegung nicht; die Seite nennt die fehlende Zeile,
  trägt sie aber nicht ein.
- **keyd:** nur, was darüber hinausgeht, was schon als Pull-Request bei Omarchy liegt:
  Tippen und Halten sowie Tauschen einzelner Tasten. Aus der Oberfläche kommen nur
  Wörter aus einer festen Liste zum Schritt mit Passwort. Liegt in `/etc/keyd` schon
  eine Konfiguration, ändert Omabento nichts. Entprellen kann keyd nicht.
- Geprüft: jede mögliche Kombination mit `keyd check` und das Verhalten mit keyds
  eigenem Testprogramm ohne Geräte, die espanso-Datei mit einem YAML-Leser. **Nicht
  geprüft** sind beide Dienste im Betrieb: Sie sind auf diesem Rechner nicht
  installiert.

## 7e. Entscheidungen und Ergebnisse aus Phase 5

- **Marktplatz:** Neben `omarchy plugin add` gibt es einen offiziellen Marktplatz
  (`omacom/omarchy-plugin-marketplace`, omarchyplugins.com). Er prüft jedes Plugin
  auf Sicherheit, erst mit einem festen Prüfprogramm, dann durch Menschen und KI,
  immer für genau einen Commit. Das Prüfprogramm findet nichts Blockierendes und
  meldet `pkexec`, `pacman` und `systemctl` zur Ansicht.
- **Fremde Daten in der Shell:** Alles, was andere bestimmen, kommt nur noch begrenzt
  an. Cover und Vorschaubilder verkleinert ImageMagick über `libexec/picture.py`, denn
  ein präpariertes Bild konnte Qt endlos beschäftigen. Ausgaben anderer Programme
  gehen durch `libexec/capped.sh`. Textfelder halten 100 000 Zeichen, denn eine Million
  hielt die Shell an. `omabento run` nimmt keine freien Befehle und Tasten mehr.
- **Unabhängige Sicherheitsprüfung:** fand 14 Punkte, alle behoben oder in der README
  richtiggestellt. Die wichtigsten: Vorschaubilder, die Sperre für Omarchys Pakete fiel
  ohne deren Liste aus, eine Root-Shell für keyd (jetzt `systemd-run` mit festen
  Programmen), und beim Entfernen fehlten die Dateien zum Aufräumen in Hyprland.
- **Paket für die CLI:** kein eigenes Paket im AUR, sondern ein Schalter in den
  Einstellungen, der den Befehl nach `~/.local/bin` verlinkt. Was dort schon liegt,
  bleibt. So gehören Befehl und Plugin immer zur selben Version.
- **Installieren, Aktualisieren, Entfernen** laufen in `tests/test_install.sh` mit
  Omarchys eigenen Befehlen in einem abgeschirmten Home-Ordner.
- **Pull-Requests an Omarchy:** vorerst keine. Die Dock-Vorschau liegt dort schon als
  #18712, das Säubern von Links als #15232; der Rest gehört nicht in ein vorhandenes
  Panel.

- **Rückmeldung vom Marktplatz (0.5.2):** Die Prüfung durch Menschen fand zwei Punkte.
  Aufräumen folgte einem Link, wenn `~/.cache` oder der Papierkorb selbst einer war, und
  hielt eine unlesbare Liste der Laufwerke für eine leere. Jetzt öffnet `opened()` den
  Ordner, prüft den wirklichen Ort, und gelöscht wird nur von dort aus. Außerdem waren
  neue Dateien für andere Benutzer lesbar. Quickshell kann keine Dateirechte setzen,
  behält aber die vorhandener Dateien; deshalb legt `libexec/private.py` neue an und
  schließt beim Start, was schon da ist. `tests/test_pages.sh` prüft das auf jeder Seite.
- **Zweite Rückmeldung (0.5.3):** Beim Beenden schrieb noch Quickshell, und `chmod` kam
  danach; geschrieben wurde auch, wenn die Prüfung der Ordner gescheitert war. Jetzt
  schreibt nur noch `private.py`, und nur in Ordner, die dem Benutzer gehören und in die
  sonst niemand schreiben darf. Ein eigener Prozess überlebt das Ende der Shell aber nicht
  sicher. Deshalb legt Quickshell das Letzte in eine Datei in `unsaved/`, die beim Start
  schon privat angelegt wurde; `private.py` bringt es von dort an seinen Platz, spätestens
  beim nächsten Start.
- **Dritte Rückmeldung (0.5.4):** Beim Nachtragen entschied die Uhrzeit, ob eine Datei
  inzwischen anderswo geändert wurde, mit zwei Sekunden Spielraum. So konnte eine neuere
  Fassung überschrieben werden, oder das Beiseitegelegte fiel weg. Jetzt geht mit jedem
  Text mit, was in der Datei stand, als er begonnen wurde. `private.py` tauscht beide
  Dateien in einem Schritt (`renameat2`) und sieht nach, was herauskam; war es etwas
  anderes, tauscht es zurück und bewahrt beides auf. Das gilt für jedes Schreiben, nicht
  nur beim Beenden.

## 8. Risiken

- Die Plugin-Schnittstelle der Shell ist jung und ändert sich mit
  Omarchy-Updates. Gegenmittel: nur dokumentierte Bausteine aus `qs.Ui` und
  `qs.Commons` nutzen, Prüfung in der CI.
- Plugins laufen ohne Sandbox im Shell-Prozess. Ein Fehler trifft die ganze
  Oberfläche. Deshalb Logik in `Model.js`, externe Befehle mit Zeitlimit.
- Aufräumen und Deinstallieren löschen Daten. Immer Vorschau, Papierkorb vor
  endgültigem Löschen, nichts außerhalb einer festen Pfadliste.
- Die Listen in `libexec/system.py` (gesperrte Pakete, zu allgemeine
  Ordnernamen) müssen Omarchy-Updates folgen.

## 9. Entscheidungen

Getroffen am 2026-12-21:

1. Name: Omabento.
2. Umfang der ersten Version: Phase 0 und 1 wie oben.
3. Ziel der Integration: eigenständiges Community-Plugin; einzelne
   Pull-Requests an Omarchy nur für Dinge, die ins Dock oder in vorhandene
   Panels gehören.
4. Lizenz: MIT.

Getroffen am 2026-12-22:

5. Das Repo heißt `omabento` und ist öffentlich, mit der ganzen Historie; 0.5.0 ist
   die erste Version für alle.
6. Beim Marktplatz wurde Omabento mit 0.5.1 eingereicht
   (omacom/omarchy-plugin-marketplace#19365).
