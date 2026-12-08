<div align="center">

# 🎢 PC2Coop

### Planet Coaster 2 – zusammen bauen, live

[![Version](https://img.shields.io/github/v/release/istmirRegal/pc2coop?label=Version&color=ff9933)](../../releases/latest)
[![Spiel](https://img.shields.io/badge/Planet%20Coaster%202-Mod-4c8bf5)](https://www.nexusmods.com/planetcoaster2/mods/72)
[![Plattform](https://img.shields.io/badge/Windows%20%7C%20Linux%20(Proton)-grey)](#-installieren)
[![Lizenz](https://img.shields.io/badge/Lizenz-MIT-green)](LICENSE)

**Bis zu acht Freunde, ein Park, alle bauen gleichzeitig.**<br>
Über Steam-Einladungen – kein Server, keine Portfreigabe, kein Zusatzprogramm.

[**⬇️ Download**](../../releases/latest) · [Nexus Mods](https://www.nexusmods.com/planetcoaster2/mods/72) · [Changelog](docs/changelog/CHANGELOG.md) · [Problem melden](../../issues) · [English](#english)

</div>

---

## ✨ Neu in 2.4.0

Fast alles, was im Park passiert, ist jetzt bei allen gleich – und häufige Abstürze sind weg.

- 🎆 **Feuerwerk und Shows** laufen bei allen gleichzeitig, mit Programm, Farben und Abspielknopf.
- 🎢 **Achterbahnen live:** Die anderen sehen die Bahn wachsen, während du im Streckeneditor baust.
- 🛠️ **Ein Park für alle:** Pannen, Reparaturen, Pause, Tempo, Öffnen und Schließen folgen dem Host.
- 🎛️ **Fenster-Einstellungen für alle:** Fahrgeschäfte, Personal mit Dienstplänen, Läden, Namen,
  besondere Deko, Lautsprecher und die Sandkasten-Einstellungen.
- 🛡️ **Weniger Abstürze:** Objekte, die ein Mitspieler nicht hat, werden bei ihm ausgelassen statt
  sein Spiel zu beenden.
- 🔄 **Synchron ohne Neuladen:** Kommt etwas nicht an, holt dein Spiel nur dieses eine Objekt neu.
  Nach einem Verbindungsabbruch tritt es von selbst wieder bei.

Alles im Detail: [Changelog](docs/changelog/CHANGELOG.md).

## 📦 Installieren

Du brauchst eine eigene Steam-Version von Planet Coaster 2 und den Mod-Loader
[ACSE](https://www.nexusmods.com/planetcoaster2/mods/1). Alle Mitspieler brauchen dieselbe
PC2Coop-Version – die Lobby sagt, wer aktualisieren muss.

| Weg | So geht's |
|---|---|
| 🪟 **Setup** (empfohlen) | [`PC2Coop-Setup.exe`](../../releases/latest) laden, doppelklicken, „Installieren“. Setup findet das Spiel, holt die Mod, prüft sie und sucht später Updates („Nach Update suchen“). Fragt Windows „Der Computer wurde durch Windows geschützt“: „Weitere Informationen“ → „Trotzdem ausführen“ (Setup ist nur nicht signiert). |
| 🧩 **Vortex** | Auf [Nexus Mods](https://www.nexusmods.com/planetcoaster2/mods/72) „Mod Manager Download“, dann „Deploy“. |
| 🐧 **Linux** (Steam/Proton) | `PC2Coop-Linux-install.sh` aus den [Releases](../../releases/latest) laden und `bash PC2Coop-Linux-install.sh` starten. `--uninstall` entfernt die Mod wieder. |
| ✋ **Von Hand** | Die ZIP laden und den Ordner `Mod\PC2CoopProbe` nach `<Spielordner>\Win64\ovldata` kopieren. |

## 🎮 Spielen

**Hosten:** Hauptmenü → **Multiplayer** → **Sitzung starten**, Freunde einladen, Park wählen
(gespeichert, neuer Sandkasten-Park oder Franchise). Der Park geht automatisch an alle.<br>
**Beitreten:** Steam-Einladung annehmen – oder unter Multiplayer der Sitzung eines Freundes beitreten.

| Taste | Was passiert |
|---|---|
| **F7** oder runder Knopf links oben | Multiplayer-Fenster: Spieler, Planen, Verlauf, Einstellungen |
| **Mittlere Maustaste** | Stelle für alle markieren – mit Menü für Testfahrt, Kommentar, Bauvorschlag, Treffpunkt … |
| **Enter** | Chat |
| **Strg+Z** | Macht nur *deinen* letzten Schritt rückgängig |
| **Besuchen** (unten im Fenster) | Als Gast durch den Park laufen, mitfahren, Emotes – **Tab** zurück zum Bauen |

Die Texte der Mod folgen der Sprache des Spiels (Deutsch oder Englisch). Lade nur Leute ein, denen
du deinen Park anvertraust: Mitspieler können bauen und abreißen.

## 🤝 Was zwischen Spielern geteilt wird

| Bereich | Geteilt |
|---|---|
| 🏗️ Bauen | Deko (auch Workshop, Farben, Schildtexte), Wege, Treppen, Warteschlangen, Gelände, Wasser, Pools, Rutschen, Stromkabel |
| 🎡 Fahrgeschäfte | Setzen und Bauen, Achterbahnen live aus dem Streckeneditor, offen/zu/Test, Pannen und Reparaturen, Preise, Namen, Musik, Farben, Wartezeit- und Abfahrtsregeln, Züge und Wagen |
| 🧑‍🔧 Personal | Einstellen, Versetzen, Entlassen, Gehalt, Schulung, Namen, Uniformfarben, Dienstpläne, Posten; Maskottchen |
| 🍔 Läden | Offen/zu, Waren, Preise, Warennamen, Priority Pass, Souvenir-Auslagen, Radio; Arcade-Automaten |
| 💡 Besondere Deko | Heizungen, Wasserpumpen, Sicherheitskameras, Bildschirme, Lichtmuster, animierte Deko, Wartezeit-Tafeln, Aussichtspunkte, Lautsprecher, Lichter und Nachtmodus |
| 🎆 Shows | Feuerwerk und Sequenzer-Shows: Programm, Farben, Überblendungen, Zeitpunkt, Abspielknopf |
| 🏞️ Park | Name, Eintrittspreise, Öffnen und Schließen, Beleuchtungszeiten, Kredite, Forschung, Pause, Tempo, Parkuhr, Sandkasten-Einstellungen |
| 💬 Zusammen | Chat, Markierungen, gemeinsames Brett mit Aufgaben und Abstimmungen, Verlauf mit Sicherungspunkten, Bauduell, Besuchsmodus |

### 🚧 Noch nicht geteilt

Parkzonen · Hotels · Bilder auf Billboards · Zeitmaschine · Musik und Kameras von Shows ·
Wasserrutschen-Plattformen umbenennen · das Wetter selbst (das Spiel kann es nicht auslesen) ·
einzelne Gäste (jeder PC rechnet seine eigenen) · Karriere und Szenarien.
Änderst du so etwas, siehst nur du es – „Neu synchronisieren“ holt den Stand des Hosts.

### 🧪 Wie getestet wird

Jede Version läuft vor dem Release durch rund 600 automatische Tests und wird im Spiel mit
nachgestellten Mitspielern geprüft. **Mit mehreren echten PCs ist noch nicht alles getestet** –
Rückmeldungen aus echten Runden helfen am meisten.

## 🐞 Etwas klappt nicht?

Multiplayer-Fenster → **Einstellungen** → **Problembericht erstellen**. Die Datei landet auf dem
Desktop – schick sie als [Issue](../../issues) oder per Discord. Steam-IDs und Namen sind darin
ersetzt, Chat steht nie drin. Sicherheitslücke gefunden? Bitte als Issue melden, ohne Logs mit
fremden Steam-IDs.

## 🛠️ Für Entwickler

Lua-Mod über [ACSE](https://github.com/OpenNaja/ACSE), eine Oberfläche in der Gameface-UI des
Spiels und eine kleine DLL für Steam. Der Host ist maßgeblich: Er ordnet alle Änderungen, schickt
beim Beitritt seinen Park und regelmäßig ein Zustandsbild; Prüfsummen finden Abweichungen, und
Mitspieler heilen sich Objekt für Objekt. Bauänderungen werden aus den Editor-Aufrufen des Spiels
mitgeschnitten und bei den anderen genauso abgespielt; aus dem Netz wird nie Code ausgeführt.

Einstieg: [docs/README.md](docs/README.md) · Regeln für Menschen und KI, die mitarbeiten:
[CLAUDE.md](CLAUDE.md) · Bauen und Release: [docs/development/RELEASE.md](docs/development/RELEASE.md) ·
Offene Punkte: [docs/project/ROADMAP.md](docs/project/ROADMAP.md)

## 📜 Lizenz und Dank

MIT ([LICENSE](LICENSE)). [ACSE](https://www.nexusmods.com/planetcoaster2/mods/1) von ilodev ist
der Mod-Loader, auf dem PC2Coop läuft – nicht enthalten, eigenes Projekt, GPL-3.
`PC2CoopDiagnostic.dll` ist nicht signiert; manche Virenscanner warnen deshalb, der Quellcode
liegt hier. Mit Hilfe von KI-Werkzeugen entstanden.

---

<a name="english"></a>

## 🇬🇧 English

**Up to eight friends, one park, everyone builds at the same time** – over Steam invites, no
server, no port forwarding, no extra program.

### ✨ New in 2.4.0

Almost everything in the park is now the same for everyone, and common crashes are gone.
Fireworks and shows run for everyone; coasters grow live while someone builds in the track
editor; breakdowns, repairs, pause, speed and opening follow the host; ride, staff, shop, name,
special-scenery, speaker and sandbox settings are shared. Objects a player does not have are left
out instead of crashing their game, and a change that did not arrive is fetched again on its own
instead of reloading the park. Details: [changelog](docs/changelog/CHANGELOG.md) (German).

### 📦 Install

You need your own Steam copy of Planet Coaster 2 and the mod loader
[ACSE](https://www.nexusmods.com/planetcoaster2/mods/1). Every player needs the same PC2Coop version.

| Way | How |
|---|---|
| 🪟 **Setup** (recommended) | Download [`PC2Coop-Setup.exe`](../../releases/latest), double-click, "Install". It finds the game, fetches and checks the mod and looks for updates later. If Windows says "Windows protected your PC": "More info" → "Run anyway". |
| 🧩 **Vortex** | On [Nexus Mods](https://www.nexusmods.com/planetcoaster2/mods/72): "Mod Manager Download", then "Deploy". |
| 🐧 **Linux** (Steam/Proton) | Download `PC2Coop-Linux-install.sh` from [Releases](../../releases/latest) and run `bash PC2Coop-Linux-install.sh`. |
| ✋ **By hand** | Copy `Mod\PC2CoopProbe` from the ZIP into `<game folder>\Win64\ovldata`. |

### 🎮 Play

**Host:** main menu → **Multiplayer** → **Start session**, invite friends, pick a park – it is sent
to everyone. **Join:** accept the Steam invite, or join a friend's session under Multiplayer.
**F7** opens the multiplayer window, **middle click** pings a spot for everyone, **Enter** opens the
chat, **Ctrl+Z** undoes only your own step, **Visit** (bottom of the window) walks the park as a guest, **Tab** goes back to building. The mod speaks English
when the game is not set to German.

### 🤝 Shared · 🚧 Not shared yet

**Shared:** building (scenery incl. Workshop, paths, terrain, water, pools, slides, power cables),
rides and coasters (live from the track editor, status, breakdowns, prices, names, music, colours,
queue rules, trains), staff and mascots (schedules, posts, uniforms), shops and arcades, special
scenery and speakers, fireworks and shows, park settings, sandbox settings, chat, pings, the shared
board, checkpoints, build duels and visitor mode.<br>
**Not shared yet:** park zones, hotels, billboard images, time machine, show music and cameras,
renaming slide platforms, the weather itself, individual guests, career and scenarios.

**Testing:** about 600 automated tests and in-game checks with simulated players before every
release; not everything has been tested with several real PCs yet.

### 🐞 Problems?

Multiplayer window → **Settings** → **Create problem report** puts a file on your desktop – send it
as an [issue](../../issues) or via Discord. Steam IDs and names are replaced, chat is never in it.

MIT licence. ACSE by ilodev is a separate download (GPL-3). Made with the help of AI tools.
