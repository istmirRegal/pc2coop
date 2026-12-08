# Development Log

Für Entwickler: interne Änderungen, Funde, Refactors, bekannte Probleme. Neueste zuerst.
Spieler-Änderungen: `docs/changelog/CHANGELOG.md`.

## 2026-12-08 – 2.4.0 fertig für Nexus

- Changelog 2.4.0 mit Datum; 2.3.1 als nicht öffentlich erschienen markiert (steckt in 2.4.0).
- Neu: `docs/release/nexus-page.de.bbcode` (deutsche Nexus-Beschreibung, gleicher Aufbau wie die
  englische) und `docs/release/nexus-changelog.txt` (Dateiname, Dateibeschreibung und Changelog je
  Zeile für das Hochladen, Deutsch und Englisch).
- Paket neu gebaut (Probe, UI, Setup); Spiel-Build 26494896 wie `TESTED_BUILD`. Die ZIP über
  `PC2Coop-Setup.exe --install --game <Testkopie> --source …` installiert: Init, `replay:installed|168`,
  `sync:ready`, Hosten mit nachgestelltem Mitspieler und ein Objekt von ihm gebaut; kein Fehler im
  Log, kein Absturzabbild.
- Auf Wunsch des Eigners veröffentlicht: Tag `v2.4.0`, GitHub-Release mit ZIP, `.sha256`, Setup und
  Linux-Skript. `PC2Coop-Setup.exe --check-update` meldet 2.4.0; `--install` ohne Paket lädt 2.4.0
  von GitHub, Prüfsumme stimmt, Dateien gleich der getesteten ZIP. Die Dateien des Releases 2.3.0
  sind noch da (Löschen wurde in dieser Sitzung von der Rechteprüfung blockiert). Nexus-Upload macht
  der Eigner.

## 2026-12-07 – 2.4.0: Besondere Deko, Lautsprecher, Sandkasten-Einstellungen (FEAT-257, FEAT-258)

- Fenster besonderer Deko (dekompiliert): Heizung, Pumpe, Kamera, Billboard, Lichtmuster, Schleife,
  Tafel und Blickziel ändern das Teil über ein Bearbeitungs-Objekt (`EditExistingPart`,
  `Set…(editObject)`, Commit). Darum Teil-Daten im Aussehen (`+key=wert`) statt Replay; die Art eines
  Teils mit den Prüfungen, mit denen `InfoPopUpComponent` das Fenster wählt, je Objektname gemerkt.
- Funde in der Testkopie: `WTR_WaterPump` ist ein Weg-Extra vom Typ `ModularScenery`
  (`pools:IsWaterPump`), nicht der Typ `WaterPump`; `PC_Signage_Billboard_*` sind keine
  Bild-Billboards (`Facility_BB_Screen_*` schon); Lichtmuster heißen klein geschrieben, „kein
  Muster“ ist `""`; die Lautstärke eines Lautsprechers geht als 0.300000012 über die Leitung.
- Sandkasten-Einstellungen über `ISandboxSettingsManager` (wie schon die Gästegrenze): eine Zeile im
  Zustandsbild, die Änderung eines Mitspielers erkennt `_OnSandbox` am Vergleich mit dem letzten Bild.
- Wetter: Die Wetter-Schnittstelle hat nur `RegenerateWeather`, `ActivateDefaultEvent`,
  `SetDefaultEvent`, Standardwerte, `GetExposedTemperature` und Schalter für Sandkasten-Folgen; das
  aktuelle Wetter lässt sich nicht lesen und also nicht abgleichen.
- Zwei Läufe der Testkopie (je etwa zwei Minuten), kein Absturz.

## 2026-12-07 – 2.4.0: Namen, Dienstpläne, Laden-Extras und kleine Fenster für alle (FEAT-256)

- Replay: 51 weitere Aufrufe (Namen, Personal und Dienstplan, Laden, Arcade, Aussichtspunkte,
  animierte Deko, Warteschlangen-Tafeln, Pool, Park-Aktionen), Argumentart `p<gid>` für
  Teilnummern, `GUARDS` mit den Typ-Prüfungen der Spielfenster (`replay:refused`).
- Testkopie: alle 51 eingehängt (`Replay.Raw`); 18 Aufrufe aufgezeichnet und eingespielt, Werte
  zurückgelesen; Fels als falsches Ziel abgelehnt. Details und Offenes im Feature-Abschnitt.
- Testhilfe: Objekte eines nachgestellten Mitspielers nur innerhalb der Parkgrenze setzen
  (`park:IsPositionWithinParkBoundary`, sonst `sync:fenced`); ein Getränkeladen auf unebenem
  Boden scheitert (`bIntersectingTerrain`), ein Pizza-Automat geht. Laufnummern nachgestellter
  Zeilen müssen über allen vorigen liegen (auch `W`), sonst verwirft `Sync.Receive` sie stumm.
- Ein Lauf der Testkopie endete nach etwa 2,5 Minuten im Leerlauf mit 0xFDEAD aus dem
  Hänger-Wächter des Spiels (Grafiklast vorher 0, alle Arbeits-Threads warteten, im Mod-Log
  nichts, kein Windows-Ereignis). Im nächsten Lauf mit demselben Build nicht wieder aufgetreten;
  Ursache unbekannt.

## 2026-12-07 – 2.4.0: Einstellungen der Fahrgeschäfte für alle (FEAT-255)

- Rückmeldungen geprüft (GitHub #1–#4, Nexus): Stand in der Roadmap; alles Behobene liegt nur lokal.
- Fahrgeschäft-Fenster (dekompiliert): Wartezeiten über `rides:SetStationLoadRules` (flache
  Tabelle), Wartung `ridestation:Request…`, Namen/Musik ebener Fahrgeschäfte mit Edit-Token,
  Farben im Commit, Achterbahnen über `api.track` (ohne `self`, Track-Holder).
- Replay: neue Einträge, Ride-Token `j<gid>`, `TRACK_METHODS` mit Track-Holder `o<gid>` (nur für
  Bahnen geholt). Testkopie: Aufrufe wie das Fenster, Zeilen mitgeschnitten (`Session._NoteCommand`;
  `sync:cmd` steht absichtlich nicht im Log) und als `K` eingespielt – Teetassen und Achterbahn.
- Absturz der Testkopie in einer eigenen Probe: `GetBreakdownsDisabledForRideStation(<Station>)`.
- Gelernt: Python `write_text` schrieb CRLF in eine LF-Datei (Nexus-Text); behoben, nur noch `edit_lib`.

## 2026-12-07 – 2.4.0: Lückenprüfung der Spielfenster, Changelog für Spieler, Nexus-Seite

- 296 Fenster- und Hilfsskripte des Spiels dekompiliert, jeder ändernde Aufruf mit dem verglichen,
  was die Mod weitergibt: Liste in `SYNC_GRUNDLAGE.md` §12, Paket P13 in der Roadmap. Die
  Namensliste der Welt-Schnittstellen aus dem Spiel ist unvollständig (`rides:SetStationLoadRules`
  fehlte) – darum aus dem Quelltext der Skripte gesammelt, nicht aus der Liste.
- Changelog 2.4.0 nach Spieler-Sicht gegliedert (Neu im Multiplayer, Abstürze, Behobene Fehler,
  Bedienung, Technisches am Ende).
- Neue Beschreibung der Nexus-Seite: `docs/release/nexus-page.bbcode` (Installieren, Spielen,
  Tasten, was geteilt wird und was nicht, was getestet ist, Absturz-Hinweise).

## 2026-12-06 – 2.4.0: Shows – Farbwechsel mit Farben, Gruppen geklärt (FEAT-254)

- Gruppen: In den Skripten des Spiels (Disassembly, der Decompiler zeigte leere Funktionen) tun
  `AddGroup`, `_AddGroup`, `_DropItemInGroup` und `_OpenGroup` nichts außer Runden; `_AddItem_Group`
  ruft niemand auf. Der Knopf „Gruppe“ im Sequenzer legt in dieser Version also keine an.
- Farbwechsel (Testkopie, Bodenleuchte `AQ_Lighting_FloorLight_01`, Slots Primary/Secondary/
  Tertiary): `SetEventTypeWithItemID` gibt eine neue Effekt-Nummer zurück (0 → 1, 2 → 3) – vorher
  schrieb `Show.Write` Dauer und Stroboskop auf die alte (Fehler behoben). Danach
  `SetupFlexiColourEvent`, `GetAssignedSlotForSemanticTag`, `SetEventColourWithItemID`,
  `SetEventFadeToColour`, `SetEventFadeDurationWithItemID`; lesen mit
  `GetEventFlexiColoursWithItemID` (`{Slot = {{vColour, nUses}}}`) und `RGBVectorToInt`.
- Funde: Die Überblendung von Wechsel-und-zurück wird auf die halbe aktuelle Dauer geschnitten
  (Dauer vorher setzen); ein Farbwechsel auf einem trigger-gesteuerten Ziel beginnt mit allen
  Slots, sonst mit keinem (Ziele vorher markieren, wie der Editor).
- Gebaute Mod: Show mit Effekt-Düse, Farbwechsel, Wechsel-und-zurück und Stroboskop über die
  Sitzung in einen zweiten Sequenzer geschrieben – gleicher Fingerabdruck.

## 2026-12-06 – 2.4.0: Feuerwerk und Shows gebaut (FEAT-254)

- Skripte des Spiels entpackt (`extract_match.py`, nur Forschung): Das Fenster und der Editor
  holen das Show-Objekt mit `sequence:GetSequencerTriggerSequence(<Teil-Nummer>)`; damit sind
  Zustand, Dauer, Abspielen ab einer Startzeit, Stoppen, Lesen und Nachbauen sicher
  (Testkopie, jeder Aufruf einzeln mit Log davor). Die Abstürze vom Vormittag kamen von der
  Objekt-Nummer.
- Testkopie: Sequenzer + zwei `FX_Nozzle_Explosion` + `DLC1_Firework_Chrysanthemum` als
  Szenerie-Zeilen gesetzt, Show per Skript wie der Editor gebaut, gelesen, auf einem zweiten
  Sequenzer nachgebaut (Dauer, Art, Aktivierung „Schleife, stündlich“ gleich), ab 1,5 s gespielt.
  Fensterknopf: die Hülle auf dem Modul wird vom Fenster benutzt (`partID`, `play`).
- Eigener Fehler: Probe rief `EditExistingPart(nil)` auf, als ein Sequenzer nicht platziert war →
  Absturz der Testkopie. `show.lua` prüft Teile direkt vor jeder Bearbeitung.
- Feuerwerke heißen `DLC1_Firework_…` (Tabelle `FireworkEffects` der Szenerie-Datenbank), Vorlage
  `…_game` vorhanden: FEAT-251 lässt sie durch (geprüft, Feuerwerk gesetzt).
- Gebaut: `show.lua`, `ss` im Zustandsbild, `showfix`/`show`/`showset`/`showplay`; 13 neue Tests.
- Gebaute Mod in der Testkopie (Host): Lesen, `ss`-Zeile, Schreiben über `Session._ShowTick` in
  einen zweiten Sequenzer (gleicher Fingerabdruck), `Session._ShowCompare` spielt ab 1,5 s und
  stoppt im zweiten Bild, Fensterknopf spielt weiter. Zwei PCs offen.

## 2026-12-06 – 2.4.0: Feuerwerk erforscht, nicht gebaut

- Baupläne des Spiels lassen sich lesen (`[PlCo2BpSa][COMP]` + Deflate ab Byte 17): 16 enthalten
  einen Sequenzer, keiner ein Feuerwerk. Luftschleuse (`Blueprints_SciFi_Airlock`) in den Testpark
  gesetzt, Sequenzer über `placement:GetPartResourceName` gefunden.
- Fenster des Sequenzers per `InfoPopUpComponent:CreateAndOpenInfoPopUpForEntity`, Abspielknopf
  `PlayTriggerSequence` → `sequence:StopTriggerSequence(<Ablauf-Objekt>)`.
- `GetAllSequences` und `GetPartID` sicher; `GetIsTriggerSequenceRunningAndCurrentTime` und
  `GetDurationOfSequence` mit Sequenzer-Nummer: Absturz der Testkopie (dreimal, leer und
  programmiert). Kein Abgleich eingebaut; Stand in `SYNC_GRUNDLAGE.md` §11.

## 2026-12-04 – 2.4.0: Sync-Grundlage Phase D (Achterbahn live, Absturzschutz, Pools, Gelände)

- Baupläne des Spiels liegen im Spielordner (`Blueprints/…`), `/run/` ist der Spielordner: Pool
  und Achterbahn per `LoadBlueprintFromFile` + Composite + `SetTransform` in den Testpark gesetzt.
- Absturz gefunden: Szenerie-Zeile mit unbekanntem Namen → Zugriffsfehler in `CreateNewPart`
  (zweimal reproduziert). Schutz `Sync.KnownResource` (FEAT-251), danach kein Absturz.
- Pools: `GetAllPools/IsPool/GetIsPoolOpen/SetPoolOpen` sicher, keine Szenerie-Kennung →
  `W`-Orte (FEAT-252); vorher ging Pool auf/zu nie raus.
- Streckeneditor: `PlayerInteractionHandler:OpenTrackEditMode(ride)`; im Editor keine Vorschau
  ohne Ziehen, `SaveBlueprintToFile` geht → Live-Fassungen alle 5 s (FEAT-250), Empfang geprüft.
- Feuerwerk: Sequenzer heißt `FWK_Prop_Sequencer` (aus `fwk_prop_sequencer_game`), setzbar;
  `GetIsTriggerSequenceRunningAndCurrentTime` auf leerem Sequenzer: Absturz → nicht gebaut.
- Gelände: Höhensummen je Feld (FEAT-253), nur Meldung.

## 2026-12-04 – 2.4.0: Sync-Grundlage Phase C (Läden, Uhr, Gäste)

- Testkopie: Pizzastand (`Facility_Shops_Vending_PizzaPen`) als Szenerie-Zeile gesetzt –
  `facilities:IsOpen/CanBeOpened/SetOpen` sicher, `Sync.EntityToGid` liefert die Szenerie-Kennung.
  `park:GetTimeOfMonth()` mit `Year/Month/Day/Prop` sicher; kein Setzer für die Uhr,
  `park:UpdateTime` ruft das Spiel nicht aus Lua. `api.time.GetTimeScaleRate()` ohne Argumente:
  Absturz der Testkopie. Sandbox-Gästegrenze setzbar.
- Gebaut: `fs` im Zustandsbild, Uhr einholen mit einer Tempostufe mehr, Gästegrenze folgt dem
  Host; eine unlesbare Fahrgeschäft-Liste geht nie als leer raus (sonst würden Mitspieler ihre
  Fahrgeschäfte entfernen lassen).
- Nicht gebaut: Feuerwerk/Shows (keine Show im Testpark, Aufrufe ungeprüft), Pools im Bild,
  Gelände/Wasser in den Prüfsummen.

## 2026-12-03 – 2.4.0: Sync-Grundlage Phase B (Zustandsbild, Fahrgeschäfte, Personal)

- Forschung in der Testkopie: Lua-API-Listen (`package.loaded["game::luascript::api::…"]`),
  Teetassen per Platzier-Modus gesetzt (`_UpdateMoveObjectPosition` musste stillgelegt werden).
  `attractions:IsOpen`/Nachbarn lesen ließ die Testkopie abstürzen (Absturz-Notiz `0xC0000005`);
  einzeln geprüft sicher: `rides:IsOpen/IsTesting`, `ridestation:IsBrokenDown`,
  `GetMaintenanceLevel`, `RequestBreakdown`, `SetMaintenanceLevel` (beendet eine Panne).
  Pannen aus in der Sandbox → `RequestBreakdown` wirkungslos, Ausschalten repariert alles; daher
  beim Mitspieler an mit Häufigkeit 0.
- FEAT-088 (`state.lua`): Zustandsbild `st`/`rs` alle 2 s, Angleichen über die Originale aus
  `Replay.Raw` (keine `K`-Zeile); Park öffnen/schließen neu im Replay.
- FEAT-089: Fahrgeschäfte fehlend/zu viel (`ridefix`, `Rides.Resend`, nur an den Fragenden),
  Personal (`crew`, `crewfix`, `Crew.All/FireHere/Position`).
- FEAT-049: Der Fuzz-Test fand mit dem neuen Timing zwei alte Fehler beim Wiederverbinden
  (verlorenes „geladen“, Spieler hängt in der Lobby, den der Host nicht mehr kennt) → behoben.
  Fuzz-Test: Verzögerungen mit eigenem Zufallsstrom; nicht ruhig, solange der Host auf eine
  Ladung wartet. Mod-Namen nur ASCII (Fuzz fand halbe UTF-8-Zeichen in der Spielerliste).
- Testkopie: alle Aufrufe des Bildes an den Teetassen, Bild geht raus, Bauplan neu gesendet,
  Mechaniker anheuern/Position/entlassen; kein Fehler im Log. Zwei PCs offen.

## 2026-12-03 – 2.4.0: Sync-Grundlage Phase A (Selbstheilung, Prüfsummen, Host-Log)

- Auftrag des Eigners nach seiner Runde mit einem Freund: zuverlässig synchron, keine Abstürze,
  Oberfläche zweitrangig. Konzept: `docs/architecture/SYNC_GRUNDLAGE.md` (Befund aus Host-Log,
  Nexus, GitHub #2–#4; fünf Säulen; Phasen A–D).
- S1 (FEAT-085): Szenerie-Fehlschlag → `sync:heal` → `fix|gid` → Host antwortet mit seinem Stand
  (`Session._StateLine`); „nicht synchron“ erst nach 0/10/20/40 s. Host nimmt jetzt auch eine
  gescheiterte Löschung zurück (`Session._HostHeal`).
- S2 (FEAT-086): Prüfsummen je 64-m-Feld (`sum`, `cells`, `list`, `outside`), Reparatur erst
  nach zwei Runden, höchstens 64 je Runde, nach zwei Abgleichen ohne Erfolg Ruhe.
- S5/S3 (FEAT-087): `session:sync-health` jede Minute; Mitspieler → `diag` → `session:peer-diag`
  beim Host; DLL-Befehl `lastrun` (vorige Spielstart: Ende, Version, Absturz-Notizen);
  `sync:overlap`, wenn der Editor des Spielers in eine eingebaute fremde Änderung läuft.
- Fund in der Testkopie: Die Lua des Spiels rechnet mit 32-Bit-Gleitkommazahlen – die Summen eines
  32-Bit-Hashes hatten immer 4–15 Null-Bits unten. Hash jetzt zwei 19-Bit-Werte, jeder Schritt
  < 2^24 (`tests/test_cell_hash_float32.py` rechnet wie das Spiel).
- Testkopie: Park als Host gespeichert und über den laufenden Park geladen (wie ein Beitretender):
  868/870 Objekte gleich (Kennung, Feld, Hash), zwei Grenzbäume wechselten die Seite → Mitspieler
  überspringt eigene Grenzobjekte (`Sync.IsFenced`), Host antwortet `outside`. `lastrun` und
  `sync-health` im Log gesehen. DLL neu gebaut (/W4 /WX), `tools/verify_native.py` grün.
- Offen: echter Heil-Fall und S2-Reparatur im Spiel, Runde mit zwei PCs; Größe/Aussehen in S2;
  Phase B (Fahrgeschäfte, Wege, Personal, Zustandsbild S4).

## 2026-12-03 – 2.4.0: Oberfläche in der Testkopie durchgesehen (P5–P7)

- Testkopie, Host, zwei erfundene Mitspieler (einer mit langem Namen), Brett mit langen Einträgen,
  alle Reiter, Markierungsmenü auf einem Eintrag und „Ändern“ daraus, nur per QA-Skript und
  Screenshot (keine Maus/Tastatur).
- Funde und behoben: Titel im Brett und im Markierungsmenü waren hart abgeschnitten statt mit „…“
  (das „…“ stand an einem Element um ein `<span>` aus `keep()`; neu `keepLine`). Lange Namensschilder
  brachen in zwei Zeilen → einzeilig, Schrift nach Länge, sonst „…“. Namensschilder lagen über dem
  Markierungsmenü → aus, solange es offen ist. Danach erneut im Spiel geprüft. `tests/test_layout_js.py`.
- Ohne Befund: Reiter Spieler, Verlauf, Einstellungen, Spielerleiste, Formular „Eintrag ändern“.
- Kein Fehler: In der Testkopie (Fenster 960×540) sieht „·“ in manchen Zeilen wie „-“ aus. Das ist
  die Auflösung (der Punkt ist dort zwei Pixel breit), keine Schriftart-Frage.
- Offen: andere Auflösungen und UI-Skalierungen; Sichtbarkeit mit drei echten Spielern.

## 2026-11-25 – 2.4.0: Durchsicht nach Codex, Funde aus der Runde des Eigners

- Codex (b15613d, 603e624) hat ohne Spieltest weitergebaut: Kabel-Replay (#3), Aussehen von
  Workshop-Teilen (#4, `appearance.lua`), Geister-Slots, Rutschenplattform-Reihenfolge,
  Freundestest-ZIP. Sein unfertiger Stand (Dienstpläne `shift.lua`, Crew-Zeilen `I`/`J`, Version
  2.4.1, nirgends angeschlossen) liegt in `git stash` („Codex WIP 2.4.1“), nicht im Paket.
- Geprüft in der Testkopie (2.4.0 von Codex): lädt, `sync:ready` ohne Fehler; `Appearance.Read`
  über alle 976 Teile ohne Fehler; `GetPartScaleData` liefert bei 970 Teilen `nScale`, bei 6
  nichts – der Weg über `EditExistingPart` ohne Commit (`startScaleRead`) lief also nie.
- Rutschenplattform: zurück zur im Spiel geprüften Reihenfolge aus 1.10.0 (alte Plattform
  entfernen und committen, dann neuen Bauplan laden). Codex' Umstellung (neuen Bauplan setzen,
  während die alte noch steht) war ungetestet; ein Test hält die Reihenfolge fest.
- Runde des Eigners (2.3.1, Host und ein Freund, 17 Minuten): der Freund war viermal „nicht mehr
  synchron“. Ursache: Bäume außerhalb der Parkgrenze änderten sich beim Speichern für den
  Beitretenden → `sync:up` → beim anderen `bOutOfBounds` → Neuabgleich → wieder Speichern.
  Behoben mit FEAT-084 (im Spiel geprüft). Außerdem 653 weitergereichte Parkmeldungen → gefiltert
  (FEAT-079). Ein Fehler `bObstructed` nach dem Achterbahnbau des Freundes nahm der Host zurück
  (`_HostRefused`), ohne Neuladen.
- Kabel (#3): ein fehlendes Ende führt nach einem zweiten Versuch zu `utility-skip` statt Desync.
- `session.lua` steht an der Lua-Grenze von 200 lokalen Namen im Hauptteil: Neues als Feld an
  `Session` (`Session._NOTES`).

## 2026-11-25 – 2.4.0 (in Arbeit): Koop komplett, Paket P1 Weg 2

- Privater Testbuild 2.4.0. Die Empfängertests für GitHub #3 verbinden und trennen unterschiedlich nummerierte Endpunkte. Die Tests für #4 verwenden einen lokalen Grundbaustein, übertragen RGB und einen mehrsprachigen Schildtext mit Trennzeichen und prüfen einen erneuten Beitritt. Eine Gruppe mit 96 individuell skalierten Teilen wird in Etappen gelesen.
- Windows-Paketprüfung am 25.11.: 512 automatisierte Tests bestanden, Dokumentationsprüfung ohne Befund, beide Gameface-Dateien syntaktisch geprüft. Das Setup aus der entpackten Freunde-ZIP installierte seine benachbarten Dateien ohne Download in die Testkopie. Alle drei installierten Payload-Dateien stimmten per SHA-256 mit dem Paketmanifest überein.
- Der Start des abschließenden Builds in der isolierten Testsitzung erreichte innerhalb von 100 Sekunden das Mod-Frontend nicht. Beim interaktiven Start öffnete Steam die reguläre Installation. Damit fehlen für diesen Build eine bestätigte Spielrunde und eine Abnahme mit drei echten Konten.
- (Codex) Rutschenplattform zuerst prüfen, dann abreißen – zurückgenommen, siehe Eintrag darüber.
- Dreier-Simulation mit je 600 Aktionen und drei Netzprofilen, Seed 991. Alle drei erreichten nach der Erholung dieselbe geprüfte Sitzungsansicht. Im stärksten Störprofil gab es 44 simulierte Ausfälle und 277 verlorene Nachrichten. Geprüft wird die Sitzungsebene. GPU, Steam-Verbindungen und Spielphysik sind darin nicht enthalten.
- P5 Pings (FEAT-136): Menü an der Markierung kennt den Brett-Eintrag dort (`item`), „Merken“,
  Ändern von Titel und Notiz (`board_edit`), Haken für alle Arten. Lua-Seite mit Unit-Test, Oberfläche
  und Menüfoto aus Lauf AD. Die vollständige visuelle Abnahme des Bearbeitungsformulars bleibt offen.
- P3 Einstellungen (FEAT-071): Setter der Info-Fenster gegen `IMMEDIATE_METHODS` abgeglichen (aus den
  entschlüsselten Event-Handlern); neu: Laden-Waren, Warennamen, fairer Preis, `SetComponentOnState`,
  `SetNightLightState`, Entertainer-Spawner, Gehalt/Stufe/Schulung (Personal als `eC<ref>` über
  `Sync.EntityToGid`), `SetStationName` mit `q<gid>` (Token aus `made`). Nur Unit-Test; offen:
  Dienstpläne, Zonen, Musik (`SetMusicOnSpeaker` hat ein unbekanntes drittes Argument).
- P2 Personal und Maskottchen (FEAT-083, `crew.lua`): Haken an `StaffPlacementMode._CommitStaffMember`
  und `StaffUtils.Fire` → `sync:staff` → Host (`Session._HostStaff`, Kennung `w…`, `E`/`W`/`V`/`F`).
  Bereit-Signal gefunden: `GetIsStaffMember` ist im Frame nach dem Token noch falsch, ab dem
  nächsten wahr und stürzt nie ab; jeder andere Aufruf vorher liest hinter die Personal-Tabelle
  (Index −1, Absturz). Testkopie: Hausmeister und Chief Beef über `W` eingestellt, Maskottchen
  sofort per `F` (vorgemerkt) entlassen, Hausmeister per `V` verschoben und per `F` entlassen;
  Haken beim Laden installiert. Nicht geprüft: Einstellen mit der echten Maus (der Haken selbst)
  und zwei PCs. Beenden-Klick im Park braucht vorher eine Mausbewegung über dem Knopf (Hover).
- Auftrag des Eigners (Plan in `docs/project/ROADMAP.md`, Abschnitt 2.4.0). Grundlage: Bericht mit zwei
  echten PCs (Issue #2): Weg 2 (Editor-Aufrufe: Wege, Gelände, Pools, ebene Fahrgeschäfte) kam nicht an.
- Prüfaufbau in der Testkopie (QA-Skripte, nicht im Repo): die Testkopie ist Host, nimmt jede
  `sync:cmd`-Zeile mit (wie der Host sie als `K` weiterreicht), macht die Commits rückgängig und spielt
  die Batches über `sync.Receive("K|…")` wie ein Gast ein; Weltprobe vorher/rückgängig/nachgespielt.
- **Fund:** Drei Wege (`path-test`) → `sync:apply-error … replay.lua:747: unexpected preview marker`,
  dann `desync`: aufeinanderfolgende K-Batches teilen sich einen Commit, jeder Wege-Batch bringt aber
  seine eigene Live-Vorschau (`@preview`); die zweite scheiterte, und weil K-Läufe bei Fehlern nicht
  aufgeteilt wurden, ging der ganze Lauf verloren – kein Weg kam an.
- Neu: `Replay.Apply` schließt vor einem Batch mit eigener Vorschau den bisherigen Commit ab
  (`flush`) und meldet über `progress.done`, wie viele K-Zeilen schon committet sind. `Sync.Tick` teilt
  jetzt auch K-Läufe bei einem Fehler auf und überspringt dabei die schon committeten (nie doppelt).
- Testkopie danach: drei Wege rückgängig → nachgespielt: alle drei wieder da (Strahlprobe),
  Gelände (`terrain-stroke`: Höhe 0,44/0,30 genau wieder), ebenes Fahrgeschäft (`flatride-test`:
  Stationen 0 → 1). Nicht geprüft: Steam-Transport zwischen zwei PCs, Ein-/Ausgänge (ohne echte Maus
  nicht bestätigbar), Pinsel/Stempel/Pools.
- Personal (P2, Forschung): Einstellen = `staffAPI:GenerateRandomStaff(<prefab>, 0, token)`, sofort
  `SetStaffMemberSuspended(true)`, nach dem Token Position, `SetStaffMemberSuspended(false, pool)`,
  `SetStaffMemberParkZone`; Entlassen `FireStaffMember`; Prefabs „Janitor“, „Mechanic“, „Vendor“,
  „Lifeguard“, „RideAttendant“, „Security“ und Maskottchen („ChiefBeef“ …, manche mit DLC).
  `SetStaffUIName` direkt nach dem Erzeugen stürzte die Testkopie ab (`game+0x1151EFD`) – nicht benutzen.

## 2026-11-25 – 2.3.1: Namen im Problembericht, Absturz beim Beenden behoben (GitHub-Issue #2)

- Issue #2, zweiter Kommentar: Im Bericht des Hosts stand der Name des Mitspielers 79-mal
  (`session:content-refused|256|<Name>`, `session:feed|<Name> hat … gelöscht`). Ursache: `Session.Report`
  gibt nur die Namen der Spieler mit, die gerade in der Sitzung sind; der Mitspieler war schon
  weg, und der Bericht nimmt auch die Logs der zwei Starts davor. Neu: `session:player|<sid>|<Name>`
  (`Session._Saw`), die DLL lernt Namen aus `player`, `member` und `net-ready` in allen drei Logs
  (ganze Dateien, nicht nur Anfang und Ende). Testkopie: Bericht mit erfundenem, schon gegangenem
  Gast – 0 Namen, 0 Steam-IDs übrig. Restrisiko: Namen unter 3 Zeichen werden nie ersetzt (wie bisher).
- Absturz beim Beenden (Eigner seit 2.2.0, Testkopie): zwei Stellen, beide von der Mod. Die
  Abbilder des Absturzmelders (`%TEMP%\Frontier Developments\Planet Coaster 2\CrashDumps`, auch die
  des Eigners) zeigen seit 17.11. dieselben zwei: meist `game+0x190D433` (Lesen 0x1F0, danach
  `game+0x1785FF` im Absturzbehandler des Spiels), sonst `game+0x14FF2C2` (Lesen 0x10, Job-Faser).
  Stelle 2 kam immer dann, wenn Stelle 1 ausblieb (minimaler Build, umhüllte API, nach Fix 1).
  Ohne Mods aus dem Hauptmenü beendet: sauber.
  - **Stelle 1:** `game+0x776DB20` ist der `__gc` eines Lua-Objekts, das ein C++-Objekt freigibt;
    dessen Destruktor (Klasse „MetaThumb“, Vorschaubild eines Speicherstands, Konstruktor bei
    `game+0x190D34F`) meldet sich beim Speichersystem ab (Global `game+0x3388780`, beim Beenden 0).
    Lua räumte beim Schließen ein Speicherstand-Token auf. Gehalten über `shared` (hängt bis zum
    Beenden am `api`-Table): `onTime`, `onNotification`, `lackingDlc` der Park-Sitzung wurden nie
    entfernt und hielten die Sitzung mit ihrem `manager` (ParkLoadSaveManager, `cLastActiveParkSaveToken`).
    Neu: `Session.Release` (Park-Ende in `Manager.Shutdown`, Menü-Ende in `Frontend.Shutdown`)
    entfernt nur die eigenen Rückrufe und den Manager; `Sync.Stop` räumt `shared.dlcRefused`,
    `Menu.Shutdown` das Environment, `Manager.Shutdown` `shared.hud`. `parks.lua` merkt sich
    `api.save.GetSaveIdentifier` (eine Zahl) statt Token, `Parks.Load` sucht das Token neu
    (`Parks._Find`; Testkopie: 1 Park gelistet, 1 wiedergefunden). Nicht die Ursache: Sichten-Liste,
    DataStore-Kontext, Replay-Hüllen, Garbage-Collection, `shared.hud` allein (je ein Lauf).
  - **Stelle 2:** Beim Beenden baut eine Registry mit Namensschlüsseln (Global `game+0x3398900`,
    `game+0xE6E3730` → `game+0x5DC3C0`) ab und meldet jeden Eintrag bei der String-Tabelle
    (Global `game+0x33AB148`, schon 0) ab. Unser Gameface-Paket „PC2CoopUI“ blieb eingebunden; das Spiel
    löst seine eigenen in `GameScript.Shutdown`. Von Hand vor dem Beenden gelöst: sauber. Neu:
    `LuaDB.Init` hüllt `api.ui2.UnmapResources` und löst unseres vor „UserInterfaceEssentials“
    (`ui-unmapped|true`). Ein Haken auf `Shutdown` von `game.gamescript` wird nie erreicht.
  - Testkopie mit beiden Korrekturen: Beenden aus dem Hauptmenü und aus dem Park ohne Absturz
    (`dll:detach|process-exit`, kein Abbild). Auf dem PC des Eigners noch nicht geprüft.
  - Werkzeuge (nur Scratchpad, nichts im Repo): Abbilder lesen, `dumpbin /DISASM`, Speicher der
    Testkopie lesen (ACSE-Hüllen der API → C-Funktion). Die Absturz-Notiz schreibt jetzt
    Zugriffsadresse und Aufrufweg mit Modulnamen. `-loadpark` lädt in der Release-Version keinen Park.
  - `tools/game_input.ps1` sendet nichts mehr, wenn das Spiel nicht im Vordergrund ist: Windows holt
    es nicht immer nach vorne, ein Klick landete so in einem anderen Fenster. Der erste Klick nach
    dem Holen wird vom Spiel oft nicht angenommen.
- Absturz beim Platzieren eines Restaurants (Eigner, 2.3.1-Testpaket, Host allein): Zugriff auf 0
  in `game+0x5699F4` = `api.undo.GetCommitFailReasons` (Code neben dem Namen registriert), aus Lua
  über unsere Hülle in `sync.lua`. Davor im Log 364 `sync:applied` mit 149 `preview-resumed`, ohne
  dass er baute: Ein Bauplan mit 532 Teilen (`session:actions|platziert|532`) brachte 532 `M`-Zeilen
  (Host bestätigt sich die eigene Änderung, `authorityUp`); jede lief als Aufgabe, die die gehaltene
  Vorschau abbrach und neu anlegte – das Restaurant 149-mal, beim Absturz standen noch ~165 aus.
  Neu: `M`, `A`, `R` ändern kein Teil der Welt und werden in `Sync.Tick` sofort angewendet, bis 200
  pro Frame, ohne Aufgabe (`applyMappings`, Log `sync:applied|<seq>|<anzahl>`). Testkopie, Host
  allein mit gehaltener Vorschau, 30 `M`-Zeilen: vorher 30 `preview-resumed` in 150 Frames, jetzt
  keins, eine Logzeile. Der genaue Weg zum Nullzeiger ist nicht belegt (vermutlich ein Token einer
  gerade abgebrochenen Vorschau); er kommt ohne die Schleife nicht mehr zustande. Auf dem PC des
  Eigners noch nicht geprüft.
- Testkopie, Stand 85ace36 geprüft: Fahrgeschäft mit Token-Abfrage für ein anderes dazwischen →
  Aufzeichnung mit `CreateFlatRideEditToken` und `AddFlatRide`, `replay-last` baut die Kopie
  (Stationen 2 → 3). Ride-Fenster (`RideUIUtils.ChangeRideStatus`): testing/open/closed senden
  `!attractions.TestAttraction`, `OpenAttraction`, `CloseAttraction`. Der Platzier-Modus selbst
  legte diesmal ohne echten Mauszeiger keine Vorschau an (`CanCommitPreview` blieb nil).
- Maskottchen sind Personal (`Characters/Staff/Entertainer/…`), keine Gäste; Einstellen von
  Personal steht nicht in den lesbaren Spielskripten. Weder Personal noch Maskottchen werden übertragen.
- `tests/native/test_outbox.cpp` baute nicht mehr (fehlende `pc2_developer_mode`,
  `pc2_write_report`); Stubs ergänzt. Neu: `test_report.cpp`, `test_crash_note.cpp`.

## 2026-11-24 – 2.3.1: Fahrgeschäfte aufzeichnen, Testbetrieb (GitHub-Issue #2, weitere Punkte)

- Testkopie, Fahrgeschäft über den Platzier-Modus des Spiels (`FlatRidePlacement`, eigener Commit,
  `FeaturePlaced`): gebaut, aber aufgezeichnet als `GetFlatRideEditToken(<anderes Fahrgeschäft>)`,
  Terrain-Flags, leerer Composite, Transform – `replay:skip|flatrides.AddFlatRide|unsupported
  argument userdata`. Zwischen `CreateFlatRideEditToken` und `AddFlatRide` fragte jemand nach dem
  Token eines anderen Fahrgeschäfts; `starts` an Token-Abfragen begann den Datensatz neu. Der
  Mitspieler hätte nur einen leeren Rahmen bekommen – passt zu „flat rides do not arrive“.
- Neu: Token-Abfragen und -Erzeuger (`token = true`) werden nur gemerkt (schwache Tabelle `made`,
  Gruppen-IDs als Zahlen nur an `groups`-Stellen) und mit `pullToken` aufgenommen, wenn ein
  aufgezeichneter Aufruf sie benutzt. `starts` sitzt an den ersten Bearbeitungs-Aufrufen und
  beginnt keinen neuen Datensatz, solange dieselbe Hierarchie bearbeitet wird
  (Mehrfach-Verschieben: vorher ging nur das letzte Fahrgeschäft raus).
- Ein- und Ausgänge: Die Fehlerzeile aus dem Issue kam aus `TransitionOut` (Kamera); im Tor-Modus
  fragt das Spiel den Stations-Token nur zweimal ab (gezählt). Ein Tor ließ sich ohne Maus nicht
  bestätigen (`bUnknown`, `bGeneric`), auch nicht nach `FlagStationForRezoning` (das tut
  `FeaturePlaced`, das Replay nicht) – FEAT-070 bleibt ungeprüft.
- Status des Fahrgeschäfts: Mit umhüllten API-Tabellen mitgeschrieben, was
  `RideUIUtils.ChangeRideStatus` aufruft: „closed“ `attractions.CloseAttraction`, „open“
  `OpenAttraction` (beide übertragen), „testing“ `attractions.TestAttraction` – fehlte, jetzt in
  `IMMEDIATE_METHODS` und als Setter in session.lua.
- Personal und Maskottchen: nicht gebaut (Spiel hat `Editors.Staff.StaffPlacementMode`).
- Unit-Tests: Token dazwischen, Mehrfach-Verschieben, Testbetrieb (Sync und Sitzung).
- Im Spiel noch nicht geprüft: der neue Build. Die Testkopie stand beim Bauen auf „Planet
  Coaster 2 beenden?“ (Klick darauf blieb ohne Wirkung, solange der Tor-Modus offen war).

## 2026-11-24 – 2.3.1: DLC-Schutz für Fahrgeschäfte (GitHub-Issue #2)

- Bericht eines Testers mit zwei echten PCs (2.3.0, Host mit allen DLC, Gast ohne Bit 256):
  Szenerie und Bahnen kommen an, ein DLC-Fahrgeschäft des Hosts lässt den Gast abstürzen; der
  Content Guard prüfte nur `scenery:GetRequiredDLCForPart`. Seine anderen Punkte (Weg 2 kommt
  nicht an, Ein-/Ausgänge, Testmodus, Personal) brauchen das Log des Gastes – offen.
- Das Spiel prüft DLC selbst in `SingleFeatureUndoablePlacementModeBase._CommitPreview`
  (`cMoveObject:GetRequiredDLC`, `api.content.GetUnownedMask`, `OpenDLCPopup`, `SetCancelMode`;
  entschlüsselte Skripte). `Object.class` kopiert Methoden beim Anlegen in die Klasse: jede
  Klasse (`dlc.lua` `MODES`, Namen aus gameeditormodes) wird einzeln ummantelt, die Bauplan-Klasse
  ruft die Basis auf (nur einmal geprüft). `rides:GetRequiredDLC(ride)` für Bahnen.
- Drei Stellen (ADR-025): Bauender (Spiel-Abbruch, unser Hinweis statt Shop-Fenster), Host
  (`cmd|…|dlc`, `ride|…|dlc`), Empfänger (`Dlc.AssertOwned` vor jedem Commit, Fehler
  `dlc-missing:<bits>`; in sync.lua nie wiederholt, ein Lauf von `K` wird dafür einzeln
  abgespielt).
- Gefunden: Die Gast-Seite nahm bei `ride` das letzte Feld als Datei; jetzt das dritte.
- session.lua ist an der Grenze von 200 lokalen Namen: neue Hilfen sind Felder von `Session`.
- Unit-Tests: `tests/test_dlc_lua.py` (Platzier-Modi nachgebaut wie im Spiel), Sitzung, Sync, Bahnen.
- Testkopie (Build 2.3.1 mit diesem Stand): `sync:dlc-checks|6` (alle sechs Modi ummantelt).
  `GetRequiredDLC` der Composite: FR_Teacups 0, FR_Ballista/FR_HorrorHeights 256 (PDLC6, das Bit
  aus dem Issue), FR_Strike/FR_Whirlpool 8 (PDLC1); `ContainsRides` wahr. Bits laut
  `api.content`: Preorder 2, Deluxe 4, PDLC1–6 = 8–256, `DLC_AllStoreContent` 510. Die Testkopie
  selbst besitzt kein DLC (`IsDLCOwned` überall falsch, UI-Maske 0) – deshalb für den Test
  „besitzt alles, nur Kim fehlt 256“ nachgestellt: Kim (nur Grundspiel) per `hello`, Platzier-Modus
  des Spiels mit FR_Ballista, `_CommitPreview` → `sync:dlc-refused|256|Kim`, Hinweis, Modus danach
  „Select“, keine Station gebaut, kein Shop-Fenster (Bild). Empfänger: Batch mit FR_Ballista bei
  „besitzt nichts“ → `dlc-missing:256`, nicht bestätigt; FR_Teacups geht durch.
- Fund: `/` rechnet im Lua des Spiels mit 32-Bit-Kommazahlen (`2147483647 / 2` = `1.073742e+09`);
  Ganzzahlen sind 64 Bit. `Dlc.Missing` zählt deshalb mit `//` und `%` (in der Testkopie geprüft).
  `lacks` in session.lua rechnet noch mit `/` – für Masken bis 2^24 exakt, die Spielmasken haben 9 Bit.
- Nicht auf zwei PCs geprüft (der Eigner besitzt alle DLC, die Testkopie keins); der Absturz selbst
  ist die Meldung des Testers.
- Die Testkopie fragt nach `CloseMainWindow` „Planet Coaster 2 beenden?“ – ohne Maus nicht zu
  bestätigen; QA-Feld 17 (Beenden über das Hauptmenü) gibt es nicht mehr.

## 2026-11-22 – 2.3.1: Funde aus dem Test des Eigners (Besuch, Markierungen, Scrollen)

- Mauszeiger: Das Spiel zeichnet seinen Zeiger selbst; `ShowCursor` (Lua-Thread) und der
  `WM_SETCURSOR`-Haken der DLL (2.3.0) erreichten ihn nicht. Die Kamera des Spiels versteckt ihn
  mit `UIManagerAPI:CaptureCursor` (components.cameras.cameralogic, neu ausgelesen);
  `Interfaces.IUIManager` hat auch `HideCursor(priorität, text)`, das eine Anfrage mit
  `Release` liefert (in der Testkopie geprüft). visitor.lua hält sie, solange Maus-Look an ist.
  Der DLL-Code bleibt (schadet nicht).
- Ich-Sicht: In der Testkopie sind Tor (`bInputActive`), Maus-Fokus und `IsCameraMovementAllowed`
  in unserer und der Spiel-eigenen Ich-Sicht gleich offen, und mit umhülltem `GetKeyDown` läuft
  sie (auch auf Gras: `SnapPositionToNavPart` findet dort Teile). Beim Eigner nicht – Ursache
  offen. Abhilfe: Tor nach 0,5 s öffnen wie das Spiel, Zustand und „steckt fest“ ins Log.
- Wasser: Becken haben Navigationsteile auf dem Wasser (`IsWater`); unser `groundAt` nahm über
  `volumes:Raycast` diese Fläche als Boden. Jetzt Oberfläche nie als Boden, Boden über
  `Flag_Volume` unter dem Wasser, Seen über `Flag_Water` (Physik-Kennungen in der Testkopie
  gelistet). Der Testpark hat kein Wasser: nur Unit-Tests.
- Kollision: Physik-Kennungen gelistet (u. a. `Flag_Tree` 131072, `Flag_FlatRideScenery`,
  `Flag_TrackScenery`); `blocked` nimmt sie dazu und prüft mit fünf Strahlen.
- Markierungen: keine Lücke im Filter gefunden; Verdacht auf stehengebliebene Billboard-Schilder
  beim Schrumpfen der Liste (jetzt erst leeren). Log der Filter-Umschaltung und der gezeichneten
  Arten, damit der nächste Bericht zeigt, was übrig bleibt.
- Scrollen: `ScrollBox` maß nur nach eigenem Rendern; wuchs der Inhalt ohne das, blieb `max`
  alt und das Rad stand. Jetzt auch jede Sekunde und vor jedem Radschritt.
- Die Testkopie wurde während der Arbeit von außen geschlossen (Hauptmenü, dann Ende); erst nach
  über zehn Minuten ohne Eingabe am PC wieder gestartet. Geprüft mit dem Build 2.3.1: Zeiger
  versteckt und bei offenem Fenster frei, Figur 3,2 m/s auf freier Fläche, Ich-Sicht 4 m mit
  umhülltem `GetKeyDown`, `visitor:walk`-Zeile, Scrollen per QA-Rad (Bildvergleich), kurze
  Markierungen ausgeblendet ohne Namensreste, `marks:filter`-Zeile.

## 2026-11-22 – 2.3.0: Markierungen und Linux

- Ein GitHub-Issue brachte ein install.sh für Arch/CachyOS, umgeschrieben aus install.ps1 (bis
  2.0.0: Ordner `payload/`, alter Build-Hash, braucht jq). Neu geschrieben als
  `alpha-dist/install-linux.sh` für den heutigen Aufbau (`Mod/`, Manifest), ohne jq: unser
  Manifest und das Protokoll haben ein festes Format, `grep`/`awk` reichen (Paare "path" vor
  "sha256"; GitHub-Assets "name" vor "browser_download_url"). Lädt ohne Paket wie Setup das
  neueste Release, prüft SHA-256, entpackt nur die Mod-Dateien (unzip, sonst bsdtar oder
  python3). Getestet mit Git-Bash (nie WSL: `git --exec-path`) gegen nachgebaute Spielordner und
  einen GitHub-Ersatz, dazu echt gegen GitHub in die Testkopie. Fund dabei: der EXIT-Trap sah
  eine lokale Variable nicht mehr (`set -u`).
- Markierungen: Filter je Art (`shared.markHidden`, UI-Aktion `mark_filter`), Text als Tooltip
  an der Maus (`shared.pointed`, CoopLayer `PointedTip`), Namen kurzer Markierungen ohne
  „hier!“ und gestapelt. Die Punktkreise behalten eine gemeinsame Farbe: Hervorhebungskanal 3
  hat genau eine Farbe; die Namen tragen die Spielerfarbe.

## 2026-11-22 – 2.2.0: Funde aus dem Test des Eigners

- Absturz beim Beenden (jede Version): Das Log des Eigners (2.1.0, mit der neuen
  Absturz-Notiz) zeigt zwei Zugriffsfehler im Spiel kurz nach dem Schließen des Hauptmenüs.
  Lua gibt Bibliotheken aus `package.loadlib` beim Schließen eines Lua-Zustands frei
  (FreeLibrary); Steam hält aber unsere Callback-Objekte und Windows unseren Exception
  Handler. Die DLL pinnt sich jetzt (`GET_MODULE_HANDLE_EX_FLAG_PIN`) und schreibt beim
  Entladen `dll:detach|…` ins Log. Nachstellen ging nicht: die Rückfrage „beenden?“ liegt in
  einer eigenen Gameface-Ansicht, die unsere Ebene nicht erreicht (QA-Klick fand 0 Knöpfe).
  Ob der Absturz weg ist, zeigt erst das nächste echte Beenden.
- „… hat X bearbeitet“: kam auch für Änderungen, die das Spiel selbst macht; nur noch
  `session:actions|<Verb>|<Anzahl>` im Log.
- Mittelklick-Menü: wurde bei offenem Fenster nicht gezeigt; nach einem Eintrag aus dem Menü
  blieb das Fenster offen → kein Menü mehr. Jetzt immer, und das Fenster schließt wieder.
- Emotes: das Rad wählt über die Mausbewegung im Maus-Blick, der beim offenen Rad aus war (der
  Test schrieb genau das fest und simulierte die Bewegung trotzdem).
- Mauszeiger: `ShowCursor` zählt nur für den aufrufenden Thread (Lua-Thread ≠ Fenster-Thread);
  jetzt Fensterprozedur des Spielfensters für `WM_SETCURSOR`.
- Q/E: `CameraModeManager:GetKeyBindings()` ist dieselbe Tabelle wie `tKeyBindings`; ein nicht
  belegter Name liefert bei `InputManager:GetKeyDown` einfach false (Testkopie).
- Leertaste: das Spiel pausiert über `ChangeSimulationSpeedSettings`; der Haken in world.lua
  lässt das während des Besuchs als Figur weg (Testkopie: pausiert blieb false).
- Nexus nimmt keine .exe an (Eigner): ADR-024. Setup 2.1.0 kann weiter aktualisieren, weil der
  ZIP-Aufbau gleich bleibt (nur die EXE fehlt). Setup ohne Paket daneben holt das neueste
  Release (geprüft gegen das echte GitHub: 2.1.0 geladen und installiert).
- Offen, braucht echte Eingabe: Wasser (keine Wasser-Schnittstelle in den World-APIs gefunden),
  Umsehen in der Fahrt (die Ride-Kamera dreht nur mit `bInputActive` beim Ziehen), V in der
  Fahrt, Laufen in der Ich-Sicht.

## 2026-11-22 – 2.1.0: Setup.exe, eine ZIP, Problembericht

- Wunsch des Eigners: eine Datei, die auch Leute ohne Erfahrung installieren können, auf GitHub
  und Nexus gleich; Vortex soll gehen; bei Problemen soll ein Log genügen.
- Vortex beim Eigner (nur gelesen): PC2Coop 1.13.0 lag richtig im Staging, aber keine
  `vortex.deployment*.json` im Spielordner – Vortex hatte nie eingespielt; der ACSE-Eintrag war
  leer. Die PC2-Erweiterung (`game-planetcoaster2`) wählt Installer nach Ordnernamen: „Win64“ →
  Root-Installer, der alles unter dem obersten Ordner in den Spielordner legt; Ordner mit
  `Main.ovl` → „ACSE Mod“ nach `ovldata`. Daher `Mod/PC2CoopProbe` im ZIP (ADR-023).
- Setup in C# 5, weil csc.exe bei Windows dabei ist (keine neue Software). Fallstricke: eine
  WinExe schreibt auf stdout in der Konsolen-Codepage → Tests lasen `None`; jetzt UTF-8 über
  `Console.OpenStandardOutput`. Ohne Manifest würde Windows eine EXE mit „Setup“ im Namen als
  Installer erkennen und nach Administratorrechten fragen → `asInvoker`.
- Altes UPDATE.cmd bricht bei 2.1.0 ab (install.ps1 fehlt), die alte Version bleibt. Bewusst:
  Skripte im Paket lösen bei Nexus die Quarantäne aus (ADR-010).
- ACSE: GPL-3 (OpenNaja/ACSE) erlaubt das Mitliefern mit Lizenz und Quelle; der Eigner fragt das
  ACSE-Team zuerst, bis dahin bietet Setup die Nexus-Seite an.
- Diagnose: `guard.lua` statt nackter `pcall` an den Tick-Stellen – vorher stand ein Fehler,
  der jedes Frame kam, 60-mal pro Sekunde im Log und ohne Zeile. `xpcall` mit Argumenten geht,
  weil das Spiel Lua ≥ 5.2 hat (`table.unpack`). Der Fuzz-Orakel sucht „error“ in jeder Zeile,
  daher heißt der Zähler im Schnappschuss `faults`.
- DLL: `report.cpp` (Bericht, Systemzeile), Vectored Exception Handler in `diagnostic.cpp`
  ohne Loader-Lock (Bildbereiche beim Start gemerkt, TryAcquire). Bauen braucht jetzt
  `shell32.lib`, `ole32.lib`, `version.lib`.
- Feature-IDs: FEAT-138/139 waren vergeben → FEAT-222/223; Setup FEAT-011, ZIP FEAT-012.
- Fund in der Testkopie: `PlanetCoaster2.exe` liegt im Hauptordner des Spiels, nicht in `Win64`
  (Steam-Installation geprüft, nur gelesen). Setup verlangte zuerst `Win64\PlanetCoaster2.exe`
  und hätte das Spiel nirgends erkannt; die nachgebauten Spielordner der Tests hatten denselben
  Fehler. Jetzt beides erlaubt (wie install.ps1), Tests mit der echten Lage. Die Systemzeile
  sucht `appmanifest_2688950.acf` deshalb einige Ordner aufwärts.

## 2026-11-21 – Version 2.0.0 statt 1.14.0

- Wunsch des Eigners: Der Umfang seit 1.13.0 (UX-Overhaul, Englisch, Sicherheit und
  Stabilität, 37 Commits) rechtfertigt eine neue erste Zahl. Nichts davon war veröffentlicht;
  1.14.0 war nur ein Vorabpaket für den Test des Eigners. Alle Stellen aus `RELEASE.md`
  umgestellt, „seit 1.14.0“ in der Doku heißt jetzt „seit 2.0.0“; Einträge über den Test des
  Vorabpakets nennen weiter 1.14.0. `update.ps1` vergleicht mit `[version]`, 2.0.0 > 1.13.0.
- Dabei gefunden: `install.ps1` hatte Hash und Build des Spiels von vor dem Update am
  2026-11-17 fest im Skript (26255360) und warnte deshalb jeden Spieler mit dem aktuellen Build.
  Jetzt liest es beides aus `payload-manifest.json` (`package_release.py`: `EXE_HASH`,
  `TESTED_BUILD`); Test test_installer_ps1.py (seit 2.1.0 entfernt, Setup ersetzt das Skript).

## 2026-11-21 – Sicherheit und Stabilität geprüft (coop-anything-Methoden)

- Auftrag des Eigners: Zusammenspiel übers Netz, Abstürze, Out of Sync, Edge Cases und
  IT-Sicherheit (DLL, Dateien, Chat/JavaScript) prüfen, mit dem Repo coop-anything als Hilfe.
  Dessen Werkzeuge (fuzz, chaos, flight) sind für C++-Mods mit eigener UDP-Verbindung gebaut;
  PC2Coop läuft über Steam und Lua. Übernommen wurden Methode und Profile:
  `tests/test_fuzz_session_lua.py` (Sitzungen aus Seeds über ein gestörtes Netz, Orakel,
  Neustart der Lua-Module bei jedem Parkladen) und über 5000 bösartige Nachrichten.
- Funde des Fuzzers, behoben: zweimal kurz nacheinander geladen → kein Brett, keine Regeln
  (`Session._SendTeam` nach jedem Laden); Park-Übertragung unterwegs verloren → Spieler wartete
  ewig (`Session._CheckParkArrives`: nach 20 s ohne Fortschritt neu anfragen, 3×, dann
  „Erneut versuchen“; der Host startet eine hängende Übertragung nach 30 s neu).
- Sicherheitsfunde, behoben: keine Mengenlimits (Chat, Brett, Einladungen, Bewertungen – auch
  Brett- und Bewertungsdatei liefen voll) → `Session.RATE_LIMITS`; `pres` nahm ∞ an →
  `Session._Finite`; Replay-Vektoren nahmen ∞ an → Grenze wie bei Zahlen; Baupläne: ein
  Mitspieler konnte Dateien anderer überschreiben und unbegrenzt viele schicken → DLL nimmt nur
  `pc2coop-ride-<Absender>-…`, ≤ 400 je Spieler und Spielstart (DLL neu gebaut).
- Ohne Befund: Verbindungen nur von Lobby-Mitgliedern, Dateinamen nur `pc2coop-…`, kein
  `innerHTML`/`eval` in der Oberfläche (Chat ist Text), kein `load` auf Netzdaten,
  Replay nur über die Liste der Bau-Methoden, Entwicklerkanal nur mit Flag-Datei.
- Übersicht: `docs/architecture/SECURITY.md`.

## 2026-11-21 – Markierung ohne Verdecken, Restpunkte aus dem UX-Konzept

- Wunsch des Eigners: die Markierung darf keine Spielelemente verdecken, nur unterstützen
  (halb durchsichtig, Umrisse o. Ä.). Umsetzung mit dem, was das Spiel schon kann: der
  Highlight-Kanal 3 (wie gesperrte Objekte) blinkt auf dem markierten Objekt; gefunden wird es
  am Maus-Strahl (`Sync.PartOnRay`, der Boden-Strahl ging durch Objekte hindurch), die Id geht
  mit `ping`/`pg`. Ohne Objekt: zehn kleine Punkte im Kreis am Boden. Baugebiete waren eine
  Scheibe mit dem Durchmesser des Gebiets über allem darin – jetzt ein Punktring. Keine
  schwebenden Scheiben mehr. `spawn` ohne Entität bricht die Schleife ab (sonst hinge sie).
- Schilder in der Welt (Ping „hier!“, Brett, Park-Meldungen) über `Lang.World` auf Englisch.
- TP-32: Schalter „Chat unten links einblenden“ (FEAT-122). Das alte mittige Fenster des
  Hauptmenüs (Rückfall mit dem Look vor dem Overhaul) und `renderBody`/`renderPlayers`/
  `renderPlace`/`renderChat`/`renderFriends` sind entfernt; `pendingPage` öffnet die Seite nach.
- `tests/test_alpha.py`: `wait_for` 15 s statt 4 s (scheiterte unter Last), Inbox-Lesen über
  `wait_for`.
- Fehlende englische Muster: „… kauft … (…)“, „Gekauft: …“.

## 2026-11-21 – Englisch nach der Sprache des Spiels (FEAT-121, ADR-022)

- Wunsch eines englischsprachigen Testers, vom Eigner freigegeben. Die Texte bleiben im Code
  Deutsch; `Texts.js` übersetzt beim Anzeigen (`EXACT` ~330 Einträge, ~110 `PATTERNS` für Texte
  mit Namen/Zahlen aus JS und Lua, „ · “-Teile einzeln). `tr()` hängt in `h()` und `literal()`,
  also an jedem Text der Ebene; Texte von Spielern gehen durch `keep()` („Super“ im Chat bliebe
  sonst nicht „Super“).
- Sprache: `System.getLanguage()` des Spiels (`Language.German` = 2), sonst Englisch;
  `import('./Texts.js')` nur dann (fehlt die Datei, bleibt alles Deutsch). Lua bekommt die
  Sprache über die UI-Aktion `lang` (für die Schilder an Objekten, `lang.lua`), der Zustand
  spiegelt sie zurück, damit die Ebene sie erneut schickt, falls Lua am Anfang nicht zuhörte.
- Die Hinweiszeile (`setPrompts`) wurde einmal beim Laden gebaut; jetzt `buildPrompts()`.
- Tests: `tests/test_texts_js.py` (Node, Beispiele aus Oberfläche und Lua; keine Umlaute in der
  englischen Spalte), `tests/test_lang_lua.py`, `lang` in `tests/test_ui_lua.py`.
- Nebenbei: weitere Textregeln in Lua (kein „bitte“, kein „oben rechts anklicken“, „Sie können“
  → kurzer Satz, „abreissen“ → „abreißen“).
- Testkopie auf Build 26494896 gebracht (robocopy aus der Installation des Eigners, nur lesen;
  Mod-Ordner, ACSE und Testdateien ausgenommen; 124 Dateien, 2,2 GB). Dort geprüft (QA-Feld 6):
  Hauptmenü-Seite und Fenster im Park auf Englisch, „Enter Chat“/„Mark“ in der Hinweiszeile,
  Meldungen aus Lua („Undone: …“, „Vici placed 3 objects“), „Super“ im Chat bleibt. Log ohne
  NUL-Byte, Stringroutine bei RVA `0x1e2d910` wie beim Tester. Fund dabei: Zurück auf Deutsch
  blieb „Mark“ stehen – `promptsShown` wird beim Sprachwechsel `null`, damit die Zeile neu gesetzt
  oder geleert wird. Komponenten des Spiels (Schalter „Ein“, Brotkrumen) folgen dessen Sprache.

## 2026-11-21 – UX-Overhaul gegen das Konzept geprüft

- Auftrag des Eigners: prüfen, ob das UX-Overhaul wirklich richtig umgesetzt ist. Code gegen
  `UX_OVERHAUL.md` (TP-Ziele, §5 Zustände, §6 Orte, §7 Textregeln, P0-Kriterien) gelesen.
  P0-Kriterien halten (keine festen Farben außer Spielerfarben und neutralem Weiß, kein `px` außer
  gemessenen Positionen). Funde und Behebung stehen in `UX_OVERHAUL.md` §9 „Prüfung 2026-11-21“:
  13 Lua-Texte ohne Umlaute, Bedienwege („Multiplayer > Sitzung“, „unten im Baumenue oder F7“),
  „Ping“, Übernahme-Frage als Toast statt Anfrage-Karte (jetzt `Session.TakeAsk`, `take_ok`).
- Werte auf dem Netz bleiben ASCII-Codes (`laedt`, `geloescht`, `empfaengt`); nur Anzeigetexte
  haben Umlaute. `cut()` kürzt UTF-8-sicher.
- Der Hauptblock von `session.lua` ist am Limit von 200 Locals; neue Werte als Modulfelder
  (`Session._takeAsk`, `Session.TAKE_ASK_FRAMES`, `Session._AskedToTake`).

## 2026-11-21 – „unknown park“ bei Testern (1.13.0)

- Ein Tester konnte in 1.13.0 keinen gespeicherten Park über „Park öffnen“ laden, neue schon
  (Meldung „Der Park konnte nicht geöffnet werden (unknown park)“). Ohne Log gefunden: das
  `require` des Hauptmenüs cached keine Module (wie in `shared.lua` beschrieben). `refreshParks`
  und `start` holten sich je eine eigene `parks.lua`; die Speicher-Token aus `Parks.List` waren
  beim `Parks.Load` weg. Trifft jeden gespeicherten Park, immer. Die Unit-Tests hatten ein
  Park-Modul ohne Zustand und sahen es nicht; der neue Test lädt das echte `parks.lua` mit einem
  `require` wie im Menü und zeigt vor dem Fix genau `ui:start|save|false|unknown park`.
- „Liste kommt nicht sofort“: `refreshParks` lief nur beim Öffnen des Fensters, wenn die Lobby
  schon stand; sonst erst nach „aktualisieren“.
- 2.0.0 hat keinen Knopf mehr dafür (Park über die Seiten des Spiels), `ui.lua` hält trotzdem
  jetzt eine Instanz. Ausweg für 1.13.0: Lobby öffnen, Park über das Lade-Menü des Spiels öffnen.

## 2026-11-21 – Log-Datei ohne NUL-Byte

- Fremde Tester sollen ihr Log schicken; der Eigner sah beim Öffnen nur chinesische Zeichen.
  Ursache: die Kanal-Testzeile am Anfang (`pc2coopprobeluadatabase.lua`) schrieb absichtlich ein
  NUL-Byte. Eine Datei ohne BOM mit NUL hält der Windows-Editor für UTF-16. Die Zeile hat jetzt
  kein NUL mehr; NUL durch den Kanal prüft weiter `tools/verify_native.py`.
- Chat-Texte stehen nicht im Log, Bewertungskommentare schon (`session:feed`), dazu Steam-Namen
  und Steam-IDs. Logs bleiben außerhalb des Repositorys.
- Erstes Tester-Log (1.13.0, Solo-Park ohne Sitzung, kein Fehler): drei Viertel der Zeilen waren
  `replay:skip|ridestation.GetRideStationEditToken|… object not shared`. Das Spiel fragt das
  Token immer wieder ab, solange das Menü einer Fahrt offen ist; ohne Sitzung ist nichts geteilt.
  `replay.lua` schreibt jeden Grund jetzt beim 1., 10., 100. und jedem 1000. Mal (`|x<n>`),
  höchstens 200 verschiedene Gründe. Die Datei hat ein Limit von 4 MB.
- Bekannt: Steam hat PC2 am 2026-11-17 auf Build 26494896 aktualisiert; die Testkopie ist noch
  26255360. Die Mod findet im neuen Build alles (Tester-Log: Stringroutine bei RVA `0x1e2d910`,
  Prüfung bestanden, Hooks installiert). Mehrspieler auf dem neuen Build ist noch nicht geprüft.

## 2026-11-21 – P6: Funde aus dem ersten Test des Eigners

- Eigner testete das Vorabpaket 1.14.0 (heute 2.0.0, Nexus-Paket) auf einem PC; 14 Funde (UX_OVERHAUL.md, Tabelle P6).
- Scrollen: Gameface scrollt nicht von selbst; `ScrollBox` hält den Versatz selbst und zeigt die
  Scrollleiste des Spiels (`ScrollPanePres`). Kinder brauchen `flexShrink: 0`, sonst schrumpfen sie
  auf die Höhe des Kastens. QA-Mausrad: Gameface kennt kein `WheelEvent`, `MouseEvent('wheel')`
  mit `deltaY` geht.
- Einstieg: runder Knopf in der `ManagementMenu`-Spalte (ADR-021), Fenster darunter; der Knopf
  erschien erst nach einem Neuzeichnen der Spalte, daher ein Anstoß, solange er fehlt.
- Hinweise: `ButtonPromptUtil.ButtonPromptHelper` des Spiels; Taste als Kind des `ButtonPrompt`
  (das Spiel kennt keinen Eingabenamen für Enter), Maus als `InputIcon_imageIcon` (ein
  `ButtonPrompt_icon` zeigte sie grau). Im Besuch eine Zeile mit den Klassen der Spielzeile; das
  Ausblenden der Spielzeile traf zuerst auch unsere (gleiche Klasse).
- Sitzungsleiste: `Button_root alt` wie der Newsletter-Kasten, Kanten gemessen.
- Marker: Ping-Ring 1–1,5 statt 2–6, drei statt sechs Scheiben, Größe nach Kameraabstand
  (`sizeAt`, Abstand/25 zwischen 0,5 und 3; bei Abstand/60 war er aus 45 m nicht mehr zu sehen),
  Füllung 0,45 statt 0,6. Wirklich durchsichtig wird die Grundform des Spiels nicht.
- Testkopie: runder Knopf, Hinweiszeile (Enter, Maus Mitte weiß), Scrollen per QA-Mausrad im
  Fenster und auf der Seite, Sitzungsleiste, Hinweis auf der Sandbox-Seite, „Freund wählen →“,
  Besuchs-Hinweise in der Spielzeile, Rad ohne Zahlen, Ping aus 35 m und 70 m fotografiert.
- Besuch: Geschwindigkeit und Blickrichtung folgen den Tasten weich (`ACCEL`, `DECEL`, `TURN`),
  Gang nach echter Geschwindigkeit mit Spielraum; Eingänge/Läden über einen Fächer aus Richtungen
  (`lookYaws`); Zahlentasten aus; Zeiger aus (`set_cursor_hidden`, `cursor: none`).

## 2026-11-21 – TP-29: Tooltips an gesperrten Spielknöpfen

- `patchStatusControls` wie beim Pausemenü (`Focusable.decorateEx`, `nodeName` ist die echte
  Klasse); `wrapStatusTooltips` umhüllt die Tooltip-Funktionen der Instanz einmal und ändert nur
  `attributes.label`, die Taste im Tooltip bleibt. Entscheidet beim Darüberfahren (`statusLockText`).
- QA-Look-Feld 14 schreibt die Texte ins Log. „Nur der Host ändert das Spieltempo“ mit Umlaut.

## 2026-11-21 – Spielerleiste weicht Fenstern des Spiels aus

- Fund: Die Spielerleiste lag über dem Szeneriepinsel-Fenster. `trackRightPanels` (in `poll()`)
  misst `Panel_panel` außerhalb unserer Ebene am rechten Rand; `PlayerBar` rückt links daneben.
- Testkopie: Gelände-Werkzeug per QA geöffnet (`BaseEditMode` "Terrain",
  `GamefaceBaseUIMode` "GamefaceTerrain"), Leiste rückt aus, nach "Select" wieder am Rand.

## 2026-11-21 – UX-Overhaul P5, Schritt 3: ohne Steam, leere Listen, Zurückholen

- `Session.NetProblem` (`dll`/`steam`), `net:error` setzt `Session._netError` und macht
  `Session.Available` falsch; UI-Feld `netProblem`. `NET_PROBLEM` für Kachel, Seite, Statuszeile.
- `onlineFriends`, `noFriendsText`, `INVITED_TIP`; `RestoreConfirm` (QA-Look-Feld 13).
- Abstimmungstext „zurücksetzen“ mit Umlaut.

## 2026-11-21 – UX-Overhaul P5, Schritt 2: Beitritt, Start, Einladungen

- `joinSteps` mit Spiel-`ProgressSteps` (`hideLabels`; auf der Seite `scale(0.8)` und absolut
  gesetzt, sonst lief es links aus dem Kasten) und eigenem Balken (die Spiel-`ProgressBar` zeichnete
  nichts); auf der Seite statt der Plätze, sonst `JoinProgress`. „Abbrechen“ → `cancel_join`; `Session.DismissJoin` merkt die
  Lobby (`Session._dropLobby`), ein späteres `lobby:entered` dafür wird verlassen.
- `Session._starting` (Phase `starting`), gelöscht bei `lobby:entered`; `lobby:error|create-failed`
  und 1800 Frames ohne Antwort → `failJoin`. `hostButton`, `spinner` (Spiel-`LoadingSpinner`,
  per `transform: scale` verkleinert).
- Freunde tragen `asked` (Frame der Einladung); JS merkt die Zeit (`invitesSeen`), nach 2 Minuten
  „keine Antwort“. Fehlertexte ohne Doppelpunkt, mit Umlauten.

## 2026-11-21 – UX-Overhaul P5, Schritt 1: Verbindung und Sitzungsende

- `ConnectionPill` mit Zeit (`trackConnection`, Uhr in JS: Lua sagt nur `silent`), „Verlassen“,
  grüner Moment; `ConnectionDialog` nach 30 s und für „Host im Hauptmenü“; `SessionEnded`.
- `session.lua`: Phase `ended` (`Session._ended` als Feld: der Hauptteil hatte die 200 lokalen
  Variablen von Lua erreicht), `Session.DismissEnded`, UI-Aktion `ended_ok`; Toasts „Keine
  Verbindung …“, „… wieder da“, „Host ist zurück im Hauptmenü …“ entfallen; der Desync-Toast
  nur noch beim Host (Mitspieler haben die Pille mit dem Knopf). Logzeilen `host-gone`,
  `host-in-menu`.
- Zurück ins Hauptmenü über `Engine.sendEvent('ExitToMainMenu')` wie im Pausemenü des Spiels.

## 2026-11-20 – UX-Overhaul P4, Schritt 2: Emote-Rad und Sterne

- `EmoteWheel` wie `ContextMenu`: Kreise auf einem Ring (7 rem), Icons
  `guestThoughts/guest_bubble_mood_happy`, `…_mood_excited`, `…_emotionFunny`, `…_like`,
  `…_dislike`, `…_sick` (farbig, ohne Filter), Taste als `keyCap`, Mitte „T loslassen“.
- `VisitorRides`: Durchschnitt als Spiel-`Stars`; eigene Wertung als fünf `star`/`starOutline`
  mit neuem Paletten-Eintrag `accent-filter` (wie `--accent-filter` der Spiel-Sterne).
- Testkopie: T und Maus als Ereignisse eingespielt (`key:v|t|1`, `mouse|40|25`), Rad fotografiert,
  danach „<Name> lacht“ im Verlauf; Panel mit vorgetäuschten Bahnen und einer Wertung.

## 2026-11-20 – UX-Overhaul P4, Schritt 1: Besuch ohne Leiste oben

- `VisitorBar` ersetzt durch `VisitorHud` (Tastenhinweise, E-Hinweis, Kauf-Panel) und
  `VisitorRides` (Panel links). `syncVisitHud` blendet `BrowserModule_root` und `HUD_promptsList`
  des Spiels im Besuch aus und danach wieder ein (Prototyp „Bauleiste im Besuch aus“).
- Fund: Ein `div` ohne Größe als Wurzel – `bottom` und `top: 58%` der Kinder rechneten von einem
  Kasten der Höhe 0 oben am Bild: Hinweise unsichtbar, E-Hinweis oben. Jetzt `100vw × 100vh`.
- F: DLL `poll_visitor` mit 11 Tasten (`'F'` → `f`), `Visitor.OnKey` → `list`,
  `Visitor.SetList`/`ListOpen` (Maus-Look aus, solange offen), `ui.lua` liest die Liste von dort
  (`visitorList` entfällt). Test `test_f_opens_the_rides_and_frees_the_mouse`.
- QA-Sicherheit: Maus-Look im QA-Skript abgeschaltet (TESTING.md), die DLL hätte sonst den
  Zeiger des Eigners in die Mitte der Testkopie gezogen.

## 2026-11-20 – UX-Overhaul P3, Schritt 2: Anfrage im Platz, „öffnet einen Park“, „Alle sind da“

- TP-06: `places` setzt Anfragen als Karte zwischen Spieler und Eingeladene (Icon-Knöpfe `tick`,
  `close`); der gestrichelte Rand allein war in Gameface nicht zu sehen, daher `accentFaint`.
- TP-08: `FrontEndNav.onChange` auf `LoadPark`/`SettingUpSpinner` beim Host in der Lobby →
  UI-Aktion `opening` (`ui.lua`: `SetChoice("game", "einen Park")`, `MarkStarting`); die Wahl
  geht mit der Roster-Zeile an alle. In der Testkopie kamen `close` und `opening` beim Anlegen
  des Testparks aus dem Hauptmenü an.
- „Alle sind da“: Beobachter in der HUD-Ansicht (`allHere`): erst jemand mit Lade-Tätigkeit
  (`-`, `laedt`, `holt…`, `lobby`), dann niemand mehr → 5 s Pille unter den Spielern, einmal je
  Park-Ansicht. Test `test_host_opening_a_park_on_the_game_pages`.

## 2026-11-20 – UX-Overhaul P3, Schritt 1: Multiplayer-Seite im Hauptmenü

- Prototyp: `FrontEndNavData.screens` ist ein offenes Objekt. `pageReady` trägt `MultiplayerPage`
  als Seite 900 ein (Eltern Hauptmenü, `claimDefaultInputs`); `FrontEndModule` zeichnet sie samt
  Kopf, Brotkrumen und Esc. `ScreenID[900] = 'MainMenu'`, damit die Engine bei
  `FrontEndModeChange` einen bekannten Namen hört.
- Fenster-Zustand ↔ Seite: Öffnen (Kachel, F7, Leiste) navigiert zur Seite; Esc, Brotkrumen oder
  eine Spielseite schicken `close` (`FrontEndNav.onChange`); Schließen aus Lua geht ins Hauptmenü.
  Ohne Seite bleibt das alte Fenster (`lobbyFallback`).
- Absturz in der Testkopie beim ersten Öffnen: `openPage` rief alle Zustands-Beobachter direkt auf,
  darunter den, der `openPage` aufruft – Rekursion bis zum Stapelüberlauf, das Spiel beendete sich
  ohne Fehlermeldung. Jetzt `setTimeout`, und der Beobachter merkt sich den Zustand vorher.
- Entfernt: `renderChooser`, `MODES`, `BIOMES`, `openScreen` (Mod-Parkliste, UX-A6). Neu
  `openGamePage` wie die Spiel-Kacheln (Sandbox-Seite; Franchise über `FrontEndFranchiseSelected`,
  wie die Kachel des Spiels, statt direkt zu navigieren).
- Sitzungsleiste: bei 5.2 rem lag sie über dem Newsletter-Kasten, jetzt 10.8 rem. Der Chat-Bereich
  unten links blendet sich auf der Seite aus (sie hat ihren eigenen Chat). Chat-Zeilen in einer
  Reihe (in Gameface stand der Text sonst unter dem Namen).
- Prüfung: Node-Rendertest (ohne Sitzung, Host, Gast, Einladen, Leiste, Rückfall-Fenster);
  Testkopie im Hauptmenü (Bot-Schritt `inspect:qa:frontend=true`, QA-Skripte über
  `pc2coop.frontend`): Seite ohne und mit Sitzung, Schließen, Leiste auf Hauptmenü und
  Sandbox-Seite. Kein Klick im Hauptmenü.

## 2026-11-20 – Brett: eigene Stimme falsch angezeigt

- `ui.lua` `teamState`: `myVote = mine == nil and false or (…)` ergab ohne Stimme "0" (in Lua
  ist `a and false or b` nie `false`), der Daumen „Dagegen“ war bei jedem Vorschlag gewählt.
  Gefunden auf den Bildern von P2. Test `test_board_vote_of_this_player` (scheitert ohne die
  Korrektur). Im Spiel nicht erneut fotografiert.

## 2026-11-20 – Wackliger Test `test_alpha`

- `BridgeTests.test_pid_bound_inbox_explicit_newpark_ack_and_error_stop` scheiterte etwa jeden
  sechsten Lauf mit `PermissionError`: Unter Windows lässt sich die Inbox-Datei nicht öffnen, während
  die Bridge sie schreibt. `wait_for` wertet das jetzt als „noch nicht“. Danach 10 Läufe
  `test_alpha` und 6 volle Läufe grün.

## 2026-11-20 – UX-Overhaul P2, Schritt 4: Planen, Verlauf, Pausemenü

- TP-17: `BOARD_ICON` je Art; `iconButton('footerGuests', …)` → `board_assign` reihum (die
  UI-Aktion gab es schon, nur keinen Knopf: UX-C3). Formular: Art, Zuständig, Größe als
  `ListStepperRow` (`AREA_SIZES`) statt Pillen und „Wechseln“. `infoTip` für Erklärungen.
- TP-18: Meldungen des Parks als Zeilen (Icon `notifications_warning`, „Hinbringen“,
  „Ausblenden“ über `state.dismissed`). `Session._ShowSince`: Meldung (200 Zeichen) und Zeile im
  eigenen Feed, nicht über `addFeed` (der Host hätte seine an alle geschickt). Der Host bekam
  bisher gar keine Meldung. „Fahrgeschaefte“ → „Fahrgeschäfte“.
- TP-30: `patchMenuClass` setzt in einer Sitzung „Sitzung verlassen“/„Sitzung beenden“ vor
  „Beenden“ des Spiels (`endOrAsk`).
- Namensschilder: `DebugToolImports.js` nimmt den Punkt bei allen Mod-Schildern ab. Versuch mit
  `nowrap`: das Schild wurde abgeschnitten. Die Schilder sind Zellen eines Atlas
  (`CoasterLabels_cellItem`), sie können nicht breiter werden, also bleibt der Umbruch.
- Prüfung: neuer Lua-Test (since als Meldung und im Feed); Node-Rendertest Planen mit Formular,
  Verlauf mit ausgeblendeter Meldung, Pausemenü ohne/mit Sitzung; Testkopie: Planen, Verlauf,
  Schilder.

## 2026-11-20 – UX-Overhaul P2, Schritt 3: Einstellungen als Spielzeilen, Nachfrage beim Beenden

- TP-20: `renderSession` mit `ToggleRow` und `ListStepperRow` des Spiels, `focusable: false`
  (kein Fokus beim Darüberfahren). Regeln haben ihren Tooltip in `RULES` (4. Feld); Schnellwahl
  aus `PRESETS` (wie `rule_preset` in `ui.lua`), „Eigene“ nur solange keine passt. Mitspieler:
  `disabled` + Tooltip `LOCKED`. „Locker zusammen bauen“ war in der Auswahl abgeschnitten → „Locker“.
- „Deine Rolle“ und „Abwesenheit“ entfallen als Abschnitte: Rolle als Tooltip am Info-Icon
  (`HoverTip`), Gehen als Tooltip an „Beenden“/„Verlassen“ (`buttons()` kann jetzt `tip`).
- TP-30: `endOrAsk` → `EndConfirm` (Spiel-`Dialog`) beim Host mit Mitspielern, im Park und im
  Hauptmenü. Der Dialog dunkelt das Spiel ab, unser Fenster bleibt hell (es liegt darüber).
- Fund: Alle Spiel-Tooltips (auch Reiter, Icon-Knöpfe) lagen unter unserer Ebene: die
  `LayerCollection` des Spiels hat keinen z-index, unsere Wurzel 10000. `raiseTooltips` (in `poll`
  und beim Darüberfahren) setzt nur die Tooltip-Ebene auf 10001.
- Prüfung: Node-Rendertest (Host/Gast, Regeln passend/„Eigene“); Testkopie: Einstellungen mit
  Tooltip über dem Fenster, „Eigene“ + Besucher-Modus aus, Dialog, Spielerleiste.

## 2026-11-20 – UX-Overhaul P2, Schritt 2: Spielerleiste und Namensschilder

- TP-13: `PlayerBar` zeigt `stateIcon` (Spiel-Icons `building`, `camera`, `move`,
  `downloadArrow`, `clock`, `eye`) statt der abgeschnittenen Tätigkeit. Die Tätigkeit und
  „Klicken zum Folgen“ stehen im Tooltip: neue Klasse `HoverTip` mit dem `TooltipContainer` des
  Spiels, Anker links neben der Pille (`TIP_LEFT`), Modifikator `wide` wie bei den Reitern des
  Spiels. Der Standard-Anker (oben, mittig) lief in der Ecke über den rechten Rand. Die Pillen sind
  gleich breit (`alignItems: stretch`): Gameface zeichnet unsere Ebene über die Tooltip-Ebene, ein
  Tooltip neben einer schmalen Pille lag sonst unter der breiteren darüber. Kein Doppelpunkt im
  Tooltip: `literal()` macht daraus einen Strich.
- TP-14: Spieler-Schilder sind nur der Name in der Spielerfarbe. `labels.lua` schreibt
  „•#rrggbb Name“ (`Labels._Text`), `DebugToolImports.js` nimmt Punkt und Farbe ab, ändert dafür
  nur `nodeValue` des Textknotens (die Ansicht des Spiels besitzt ihn) und merkt sich den Text.
  Ping und Ablehnung am Objekt tragen jetzt auch die Spielerfarbe.
- Abweichung: Tätigkeit beim Darüberfahren am Schild selbst geht nicht, die Coaster-Labels haben
  keine Maus-Eingabe.
- QA: `_QaLook` hat ein 5. Feld (1–8 Spieler im Cluster, 9 erster Reiter): löst `mouseenter`
  aus. Für Spiel-Komponenten (`Tab`) wirkt das nicht, `ButtonBehaviour` prüft die
  Eingabemethode (ohne echte Maus nicht „Maus und Tastatur“).
- Prüfung: `tests/test_labels_lua.py`; Node-Rendertest der Spielerleiste; Testkopie: Schilder
  und Tooltip fotografiert.

## 2026-11-20 – UX-Overhaul P2, Schritt 1: Fenster im Park links

- Prototyp: Die Komponente `Panel` des Spiels ist fokussierbar und legt Eingabe-Kontexte an (Tab,
  Esc, mit `focusable: false` sogar global für die Reiter). Ohne echte Tastatur nicht prüfbar, ob
  sie dem Bauen Tasten wegnimmt. Gebaut deshalb aus den CSS-Klassen (`Panel_*`, `TabBar_*`, per
  `loadCSS`) mit Spiel-`Tab` und `CloseButton` (beide wie `Button`, den wir schon nutzen).
- `renderParkPanel`: links, 23.5 rem, ab 7.6 rem (unter den runden Knöpfen des Spiels), Inhalt
  26 rem. Kein Hintergrund mehr, `pointerEvents` nur auf dem Fenster. Chat rückt bei offenem
  Fenster nach rechts.
- Reiter Spieler (Anfragen, Spielerzeilen mit `iconButton`, „+ Einladen“ klappt Freunde auf),
  Planen (Brett mit Icon-Knöpfen, Formular hinter „+ Neuer Eintrag“), Verlauf, Einstellungen
  (Für dich, Regeln, Inhalte, Wettbewerb). Entfallen: Park des Hosts, Chat im Fenster, Reiter
  Besuchen (Steuerungstext, „Ich-Sicht“, „Alle einladen“).
- „Besuchen“ zuerst als zweiter Reiter in der Bauleiste: bei UI-Skalierung 1.0 verdeckte er die
  Icon-Knöpfe am Ende der Bauleiste. Jetzt im Fuß des Fensters.
- Gameface-Fund: Knopfreihen in schmalen Spalten quetschen ihren Text, statt umzubrechen. Abhilfe:
  `flexShrink: 0` je Knopf, `buttons(items, wide)`, lange Knöpfe untereinander.
- Prüfung: Node-Rendertest mit Platzhaltern für die Spiel-Module (alle Reiter, Host/Gast/ohne
  Sitzung, Hauptmenü); Testkopie: alle Reiter fotografiert, eigene Skalierung und 1.0, Fenster zu.
- Nicht geprüft: Bauen mit echter Maus bei offenem Fenster, Tooltips der Reiter, „+ Einladen“
  aufgeklappt (braucht einen Klick).

## 2026-11-20 – UX-Overhaul P0: Abnahme-Bilder

- Fund: Einstellungen und Spielstände der Testkopie sind die des Eigners (Windows-Profil, Steam
  Cloud). Nicht umgestellt; stattdessen `Ui._QaLook` (ruft `ThemeConfig.setAccentIndex`,
  `setThemeIndex`, `UIScale.setUserScale` des Spiels nur in der HUD-Ansicht). Danach geprüft:
  die Config-Dateien des Eigners sind unverändert (zuletzt 18.11.).
- Fund: Die Testkopie schreibt `Saves\player` und Autosaves (`*.prkauto2`) in den Spielstand-
  Ordner des Eigners (heute 12:34 und 13:55). Nicht angefasst. Der Eigner ist damit
  einverstanden (2026-11-20).
- Bilder: Akzent Standard, Orange, Lila; Protanopie, Tritanopie; UI-Skalierung 0.7 und 1.0,
  je HUD und Fenster. Behoben:
  - `refreshPalette` lief nur alle 10 Abfragen (3 s) und löste kein Neuzeichnen aus. Direkt nach
    dem Klassenwechsel liefert `getComputedStyle` noch die alten Werte. Jetzt alle 3 Abfragen,
    Neuzeichnen bei Änderung.
  - Meldungsstreifen: feste Lua-Farben → `noticeColor`.
  - Krone im Fenster: weißes SVG auf weißer Karte → `filter` mit `--accentText-filter` wie im Spiel.
  - Spieler-Karte: „Hinbringen“/„Folgen“ in eigener Zeile (liefen aus der Spalte).
- 25 `px`-Linien und -Abstände → `rem`. 1440p/4K nicht fotografierbar (Bildschirm 1080p).
- Bauleiste bei UI-Skalierung 1.0: „Ebene Fahrgeschäfte“ bricht um, auch ohne unseren Reiter.
- Tests: `test_ui_lua.py` (1 neu).

## 2026-11-20 – UX-Overhaul P0, Schritt 3: Akzentfarbe, Bausteine, Lobby-Texte, F8

- JS: `HUD_BG` liest `--accentPanelBackground-triplet`, neu `ACCENT_A` für
  `--accent-triplet` (15 Stellen mit festem `rgba(0, 138, 204, …)` und eine mit
  `rgba(0, 160, 216, …)` ersetzt). Ungültige Tripel fallen auf den Standard zurück.
- Bausteine: `hudPill`, `hudCard`, `keyHint`, `hintBar` (benutzt in Uhr, Meldungen, Chat,
  Mini-Sitzungskarte, Beitrittskarte, `MarkHint`, Chat-Hinweisen).
- Lua: vier Meldungen sagen „Sitzung“ statt „Lobby“; Test angepasst.
- DLL: F8 (`key:dev`) nur mit `pc2coop-dev.flag` (`pc2_developer_mode`). DLL neu gebaut.
- „Für dich“ im Reiter Sitzung: „Mitspieler in der Welt zeigen“ (UI-Aktion `labels`). Fund:
  Der alte Schalter „Namensschilder“ blendet auch Bodenmarke, Sichtkegel, Geist und
  Sperr-Färbung aus; der Text sagt das jetzt.
- Testkopie (1080p, Standard-Akzent): HUD, Meldungskarten, Reiter Sitzung, Schalter aus/an
  fotografiert. Nicht geprüft: F8 ohne Dev-Flag (die Testkopie braucht das Flag für die
  QA-Befehle), andere Akzentfarbe, Farbenblind-Modus, andere Auflösungen.
- Tests: `test_ui_lua.py` (1 neu), `test_session_lua.py` (1 angepasst).

## 2026-11-20 – UX-Overhaul P1, Schritt 4: Ablehnung am Objekt (TP-16)

- Netz: `R|gid|grund|wer` und `deny|name|gid`. Der Host nennt, wer im Weg war (`restore`:
  letzter Bearbeiter, `refuseLocked`/`hostHold`: wer hält). Alte Zeilen ohne `wer` gehen
  weiter („Ein Mitspieler“).
- sync.lua: `sync:rejected|gid|grund|wer`, `sync:hold-denied|name|gid`,
  `sync:hold-lost|wer|gid`; `touchesHeld` gibt die gewinnende Zeile zurück.
- session.lua: `markConflict`, `checkMarks`, `Session.Conflicts`. Eine Marke lebt 5 s. Findet
  `Sync.GidToEntity` das Objekt nicht binnen 0,5 s (z. B. gelöscht), wird eine Karte daraus.
- pc2coopqa.lua: Schild über `labels.lua`, Blinken über `locked` und Kanal-3-Farbe.
- Test in der Testkopie (1080p, Vici nachgestellt, Testkopie mit Watchdog):
  - Vici hält einen Stein, der Host ändert ihn: `sync:rejected|P988|gesperrt|Vici`, Schild
    „Vici baut hier gerade“, Blinken in Vicis Blau sichtbar.
  - Vici verschiebt den Stein, der Host schickt eine veraltete Änderung: „Vici war schneller“.
  - Ohne auffindbares Objekt (gid `nil`): Karte statt Schild.
  - Testaufbau-Fund, kein Fehler der Mod: Ein per API nach dem Sync-Start gesetzter Stein
    hat keine gid-Zuordnung; ein `U` für `P<part>` legt dann einen zweiten Stein an. Im Spiel
    deckt der Start-Abgleich den ganzen Park ab (6 km), neue Objekte laufen über die Hooks.
- Nicht geprüft: echtes Aufnehmen mit der Maus (Werkzeug-Reset), Schild-Höhe bei großen
  Objekten, zwei echte PCs.
- Tests: `tests/test_conflict_lua.py` (6), `test_editor_sync_lua.py` (1 neu, 2 angepasst),
  `test_coop_play_lua.py` (3 angepasst).

## 2026-11-20 – UX-Overhaul P1, Schritt 3: Chat unten links mit Enter

- DLL: `poll_key(VK_RETURN, …, "key:chat")` (nur im Spielfenster, wie F7/F8). DLL neu gebaut.
- Lua:
  - `toast(text, color, loc, kind)` markiert `chat`, `event` (Feed, Emotes, Markierungen,
    Bewertungen) und `notice`.
  - `key:chat` → `Session.OnChatKey` → `Ui.ChatKey` (Zähler `chatKey`).
  - `Session.SetTyping`: Während die Eingabe offen ist, werden `key:v`-Drücke verworfen.
- JS: `ChatArea` ersetzt `Toasts`. Die Eingabe ist das `InputField` des Spiels und wird per
  `focus()` gestartet. Schutz gegen doppeltes Enter (0,8 s nach Senden) und gegen Enter in
  einem Textfeld des Spiels (`document.activeElement`). `MarkHint` zeigt auch „Enter Chat“.
- Fund im UI-Code des Spiels: `InputFieldBase` hört selbst auf `keydown` (Enter/Esc), aber nur
  im Bearbeiten-Modus. Ob Tasten ohne Fokus im HUD ankommen, ist nicht belegt, daher die DLL.
- Tests: `tests/test_chat_lua.py` (3), `test_ui_lua.py` (1).

## 2026-11-20 – UX-Overhaul P1, Schritt 2: Markieren-Radialmenü, Tastenhinweis

- `ContextMenu` ist ein Radialmenü:
  - Einträge `MARK_ITEMS` auf einem Kreis (7 rem) um den Mauspunkt
  - Titel in Akzentfarbe, Mitte schließt
  - am Bildrand eingerückt (11 rem)
- Die Bilder des Spiel-Radialmenüs (Segment-Grafiken) sind nicht nachgebaut, nur seine
  Bildsprache übernommen.
- `MarkHint`: Tastenhinweis im Stil von `InputHintsItem` über der Bauleiste rechts (UX-C1).
- Test in der Testkopie (1080p):
  - QA-Skript ruft `_onNet("key:mdown")` + `Session._MiddleUp(100, 0)` mit festem
    `World.CursorPoint` auf (keine echte Maus).
  - Radialmenü und Hinweis fotografiert.
  - Ohne Mausbewegung öffnet das Menü in der Bildmitte.

## 2026-11-20 – UX-Overhaul P1, Schritt 1: Sitzungs-Cluster, Anfrage-Karte, Verbindungs-Pille

- `VoteBanner`, `InviteBanner` und `CompBanner` sind entfernt. An ihre Stelle treten:
  - `RequestCard` (`pendingRequests`, eine Karte mit Zähler)
  - `ConnectionPill` (`silent`, Desync des Mitspielers, `hostlobby`)
  - die Uhr in `PlayerBar`
- `JoinProgress` zeigt `silent` nicht mehr; das übernimmt die Pille. Beim Mitfahren zeigt
  `PlayerBar` nur die Avatare. `buttons()` gibt `modifiers` an den Spiel-`Button` weiter
  (z. B. `positive`).
- Lua-Toast bei Beitrittsanfrage ohne Bedienweg: „X möchte beitreten.“
- Fund: Das `Icon` des Spiels ignoriert `style` und hat ohne CSS-Klasse die Größe 0. Die Krone
  war deshalb nie zu sehen. Neu ist `glyph()`: ein `div` mit Hintergrundbild, fester Größe und
  `filter: brightness(0) invert(1)` für dunkle Gründe. Im Spiel geprüft.
- Testkopie (1080p) fotografiert:
  - Anfrage-Karte mit Beitrittsanfrage („Zulassen“ grün)
  - Uhr im Cluster, Krone, Uhr- und Multiplayer-Icon
- Die Pille ist nicht im Spiel ausgelöst; dafür fehlt ein Desync bzw. Verbindungsabbruch.

## 2026-11-20 – UX-Overhaul P0, Schritt 2: Schrift und Texte

- Die Schriftgrößen folgen der Skala des Spiels: 0.9, 1, 1.1 und 1.2 rem. Vorher waren es
  zehn Größen von 13 bis 28 px.
- JS-Texte folgen §3/§7 aus `UX_OVERHAUL.md`. UX-A3, UX-A4 und UX-B3 sind für die Mod-Oberfläche
  erledigt. Die Lua-Verlaufstexte mit „Lobby“ und der F8-Dialog sind noch offen.
- Umlaute in 26 Lua-Meldungszeilen (UX-B1). Geändert wurden nur Texte in
  `toast`/`addFeed`/`failJoin`/`_RefuseJoin` und in den Beitrittsgründen. Protokoll-Codes wie
  `laedt` sind unverändert. Ein Test ist angepasst (`tests/test_coop_play_lua.py`).
- Testkopie (1080p) mit offenem und mit geschlossenem Fenster fotografiert: nichts läuft über.
- Fallstrick: `sed -i` stellt hier CRLF auf LF um. Nach jeder Textersetzung
  `git diff --stat` mit und ohne `--ignore-cr-at-eol` vergleichen (ADR-017).

## 2026-11-20 – UX-Overhaul P0, Schritt 1: Farben und Einheiten

- `CoopLayer.js` hat keine festen Farben mehr (außer Spielerfarben). Alle Farben kommen über
  `C(name)` aus den CSS-Variablen des Spiels.
- Alle Größen sind `rem` (`px / 20`). Die Mauskoordinaten des Kontextmenüs bleiben in Pixeln,
  der Abstand zum Rand ist über `remPx()` umgerechnet.
- Abschnittstitel sind fett statt in Großbuchstaben.
- Fund: Gameface ignoriert `var(--…)` im Inline-`background`. Die Mod liest die Werte deshalb
  wie die Bible des Spiels per `getComputedStyle` aus.
- Testkopie (1080p): Fenster, Toasts und Spielerleiste fotografiert, alles lesbar.
- Hinweis zum Bild: Bei offenem Fenster liegt die Spielerleiste unter dem abgedunkelten
  Hintergrund. Das war vorher genauso.
- Noch nicht geprüft: andere Auflösungen, UI-Skalierung, Akzentfarbe, Farbenblind-Modus.

## 2026-11-20 – UX-Overhaul: Analyse und Konzept

- UI-Code des Spiels (entpackt, nur lokal) ausgewertet: `docs/ui-ux/NATIVE_UI.md`. Kernfunde:
  - Das Spiel skaliert über `rem` (1 rem = 20 px bei 1080p × Auto- × Nutzer-Skalierung).
  - Alle Farben sind CSS-Variablen mit 9 Akzentfarben und 3 Farbenblind-Modi.
  - Fertige Bausteine: `Panel`, `DataRow`, Einstellungszeilen, Tooltips, Tastenhinweise,
    Radialmenü, 1234 Icons.
- Befund zur Mod: feste `px` (zehn Schriftgrößen, 13–28 px), 25 Hex-Farben, 4 von vielen
  Spiel-Komponenten genutzt.
- Konzept `docs/ui-ux/UX_OVERHAUL.md`:
  - 32 Berührungspunkte bewertet
  - Zustandsmatrix
  - Ortsregeln
  - Textregeln
  - Machbarkeit
  - Phasen P0–P6
- Dazu ADR-020 (vorgeschlagen) und Ziel-Teil in `DESIGN_SYSTEM.md`. Code unverändert.
- Gefunden: Endet der Host die Sitzung, bekommt der Mitspieler nur eine Verlaufszeile und
  bleibt ohne Hinweis im Park (TP-09/TP-30).

## 2026-11-20 – Dokumentationssystem

- `docs/` neu gegliedert: `project/` (Registry, Überblick, Roadmap, Glossar), `features/`
  (eine Datei pro Bereich, jede Funktion mit `### FEAT-nnn`), `architecture/`, `ui-ux/`,
  `decisions/` (ADR-001–019, nachträglich aus Code und Commits), `development/`, `changelog/`.
- `CLAUDE.md` als Einstieg; Pflicht-Ablauf in `docs/development/AI_WORKFLOW.md`.
- `tools/check_docs.py` + `tests/test_docs.py` (FEAT-221).
- Ältere Dateien `docs/KONZEPT.md`, `NEXT.md`, `COOP_DESIGN.md`, `BRIDGE.md`, `RESEARCH.md`,
  `VALIDATION.md` bleiben als Hintergrund (im Index verlinkt).
- LIESMICH: „Dinge kaufen“ aus „Noch nicht“ entfernt (gibt es seit 1.13.0).

## Bekannte Probleme und Aufräum-Kandidaten

| Was | Wo | Notiz |
|---|---|---|
| Zweig `key:ping` wird nie ausgelöst | `session.lua` | DLL sendet es seit 1.9.0 nicht mehr (Ping per Mittelklick); entfernen |
| Kopfkommentar nennt `['pc2coop'].request` | `CoopLayer.js` Zeile 7–8 | Anfragen gehen über `Engine.sendEvent('PC2Coop_Request')`; Kommentar korrigieren |
| UI-Aktionen ohne Knopf | `ui.lua` `ping`, `board_assign`, `shopclose` | bewusst (Mittelklick, E/Tab) bzw. UX-C3 |
| Legacy-Python und `START.cmd` | `pc2coop/`, `alpha-dist/START.cmd`, `alpha-dist/start.ps1` | FEAT-010, FEAT-218; Entfernen braucht Entscheidung |
| Lua-Texte ohne Umlaute | `session.lua`, `menu.lua` | UX-B1 |
| Besuchen-Reiter „Steuerung“ veraltet | `CoopLayer.js` `renderVisit` | UX-A1 |
| Nicht mit zwei PCs geprüft | alles nach 1.5.0 | siehe ROADMAP |

## 2026-11-19 – 1.13.0

- `figure.lua`: Gast-Figur per `CompilePrefab` (ADR-011); Statue als Rückfall.
- `shop.lua`, Kaufen über den Host (ADR-015); Essen beim Gehen (ADR-016).
- G (Gast-Kamera) gebaut und wieder entfernt (ADR-014).
- Fund: Nach `VisitorCamera` setzt das Spiel die Kamera zurück → Kamera erst später anfordern (`toFigure`).
- Fund: Look darf erst nach Beitritts-Zustimmung gesendet werden (Join-Security-Test).
- Fund: Look-Nachrichten außerhalb der Park-Stage ignorierte der Host → Behandlung auf msg-Ebene.
- Fund: Lokalisierungs-Schlüssel in `span` werden nicht übersetzt → `shown()`.
- 333 Tests.

## 2026-11-19 – 1.12.3 und Pakete

- `replay.lua` `chunkAt` geht zu dem Elternteil mit eigener Volume-ID (Treffer ist ein Chunk-Kind).
- Pakete ohne ACSE (ADR-009), Nexus ohne Skripte, DLL-VERSIONINFO (ADR-010).
- Alle älteren Release-Dateien gelöscht (Wunsch des Eigners).

## 2026-11-18 – 1.10.0 bis 1.12.2

- Bahnen als Baupläne (ADR-006); Lua-Skript-Kanal für QA; `game_watchdog.ps1` nach einem
  Einfrieren des PCs beim Test.
- 1.12.1/1.12.2: Reiter in der TabBar sperrte die HUD → neben die TabBar (ADR-007).
- Avatar-Prefab des Startbildschirms stürzt im Park ab (ADR-012).

## 2026-11-14 bis 2026-11-17 – 1.4.1 bis 1.9.1

- 1.4.2: String-Routine per Byte-Muster statt fester Adresse (FEAT-009, `tools/scan_exe.py`).
- 1.4.3: geordneter Ausgang pro Spieler in der DLL (Steam-Code 25 bei vollem Puffer),
  `tests/native/test_outbox.cpp`.
- 1.5.0: aus dem ersten echten Zwei-Spieler-Test – doppelte Lobby-Meldung von Steam, Park
  doppelt übertragen; Bündeln von Bauplan-Änderungen.
- 1.6.1: Sicherheits-Durchgang (Dateien nur vom Host, Freundes-Prüfung, Dev-Flag für QA).
- 1.9.0: Manifest beim Speichern der Park-Kopie (Aliase), Setter gehen an den Autor zurück.
