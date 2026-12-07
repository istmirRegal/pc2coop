# Netzwerk und Nachrichten

Alle Nachrichten sind Text, Felder mit `|` getrennt. Transport: Steam Networking Messages
(zuverlässig) über die DLL. Es gibt drei Ebenen:

1. **DLL-Befehle** (Lua → DLL, `Diagnostic.NetCommand`) und **DLL-Ereignisse** (DLL → Lua,
   `Diagnostic.NetPoll`).
2. **Spieler-Nachrichten** zwischen Gast und Host (in DLL `send`/`msg`). Gäste reden nur mit
   dem Host; der Host verteilt (Stern, ADR-002).
3. **sync-Zeilen** zwischen `sync.lua`/`replay.lua`/`rides.lua` und `session.lua` (im Spiel, kein Netz).

Jede neue Nachricht muss hier eingetragen werden; `tools/check_docs.py` vergleicht diese
Datei mit dem Code. Sicherheitsregel: keine Nachricht wird als Code ausgeführt; Felder werden
geprüft (`clean`, `cleanText`, `validGid`, `validRideKey`, `Figure.ParseLook` …).

## Gast → Host

| Nachricht | Felder | Zweck | Funktion |
|---|---|---|---|
| `hello` | name, baseline, mode, version, game, dlc, mods | Anmelden; mode = lobby/needpark/loaded/live | FEAT-025, FEAT-029 |
| `up` | Teil-Zustand mit Größe, optional DLC-Maske und Aussehen | Szenerie neu/geändert. Bei vorhandenem Aussehen steht immer die DLC-Maske davor, auch bei 0. | FEAT-060 |
| `del` | gid, … | Szenerie-Teil gelöscht | FEAT-060 |
| `cmd` | Batch, dlc (seit 2.3.1, nur wenn > 0) | abgespielte Editor-Aufrufe; dlc = DLC-Bits der Fahrgeschäfte darin, der Host gibt nichts weiter, was einem Spieler fehlt | FEAT-065, FEAT-038 |
| `ride` | key alt, key neu, Datei, dlc (seit 2.3.1, nur wenn > 0), seit 2.4.0 `live` (dann dlc immer) | Bahn als Bauplan-Datei; dlc wie bei `cmd`; `live`: Zwischenstand aus dem offenen Streckeneditor | FEAT-072, FEAT-038, FEAT-250 |
| `base` | Anzahl | Baseline nach dem Laden | FEAT-030 |
| `pres` | Kamera, Blickpunkt, Aktivität, Fokus | Anwesenheit (mehrmals pro Sekunde) | FEAT-090–099 |
| `hold` | label, gids, items | Objekt in der Hand (leer = losgelassen) | FEAT-062 |
| `staff` | `hire`, prefab, x, y, z, entity / `move`, ref, x, y, z, raw / `fire`, ref, raw | Personal oder Maskottchen eingestellt, verschoben, entlassen (seit 2.4.0); ref = Kennung des Hosts oder `n:<Rohname>` | FEAT-083 |
| `ping` | x, y, z, gid (leer oder Teil-Id, seit 2.0.0) | Ping | FEAT-095 |
| `who` | gid | Urheber erfragen | FEAT-098 |
| `time` | paused, index | Pause/Tempo | FEAT-078 |
| `board` | add/set/del … | Brett ändern | FEAT-130–135 |
| `comp-rate` | id, ziel, design, technik | Wettbewerb bewerten | FEAT-147 |
| `take-ask` | sid | Übernahme anfragen | FEAT-137 |
| `ride-invite` | key, name | Testfahrt-Einladung | FEAT-138 |
| `vote-answer` | id, 0/1 | Abstimmung | FEAT-141 |
| `emote` | kind | Emote | FEAT-168 |
| `rate` | key, sterne, name, text | Bewertung | FEAT-167 |
| `buy` | shop-gid, item-index | Kauf | FEAT-169 |
| `look` | Aussehen (Figure.LookText) | Aussehen der Figur | FEAT-162 |
| `chat` | text | Chat | FEAT-035 |
| `info` | dlc, mods | Inhalte für den Vergleich | FEAT-037 |
| `desync` | grund (`dlc-missing …`: ein Fahrgeschäft aus einem fehlenden DLC ausgelassen) | nicht übernehmbar; seit 2.4.0 bei Szenerie erst, wenn die Selbstheilung aufgibt | FEAT-076, FEAT-038, FEAT-085 |
| `fix` | gid,gid,… (höchstens 48) | Stand dieser Objekte vom Host holen: Änderung ging hier nicht (S1) oder Prüfsumme weicht ab (S2), seit 2.4.0 | FEAT-085, FEAT-086 |
| `cells` | runde, feld,feld,… (höchstens 16, Feld `x_z` in 64 m) | diese Felder weichen hier ab: Objektliste schicken (S2), seit 2.4.0 | FEAT-086 |
| `diag` | Text (≤ 300 Zeichen, lange Zahlen → `<id>`) | Sync-Fehler, Lua-Fehler, Gesundheitszeile und `lastrun …` des Mitspielers für das Log des Hosts (S5), seit 2.4.0 | FEAT-087 |
| `ridefix` | key, `missing`/`extra` | ein Fahrgeschäft fehlt hier oder gibt es nur hier, acht Zustandsbilder lang: Host schickt seins nur an diesen Spieler oder entfernt es überall (S2 Fahrgeschäfte), seit 2.4.0 | FEAT-089 |
| `crewfix` | Kennung (`w…`) | ein in dieser Sitzung eingestelltes Mitglied fehlt hier: Host schickt dessen `W` noch einmal (S2 Personal), seit 2.4.0 | FEAT-089 |
| `showfix` | gid des Sequenzers | der Fingerabdruck dieser Show weicht in zwei Zustandsbildern ab: Host schickt seine Show (`show`), seit 2.4.0 | FEAT-254 |
| `showset` | gid, Fingerabdruck, i, n, Einträge | der Spieler hat diese Show geändert: Host prüft sie und schreibt sie in seinen Sequenzer, das nächste Bild gibt sie weiter | FEAT-254 |
| `showplay` | gid, `1`/`0` | Abspielen/Stopp im Fenster des Sequenzers: Host spielt oder stoppt seine Show | FEAT-254 |
| `sbset` | `key=b1`/`key=n<zahl>`,… | der Spieler hat Sandkasten-Einstellungen im Pausenmenü geändert: Host übernimmt sie, das nächste Bild gibt sie weiter, seit 2.4.0 | FEAT-258 |
| `loadfailed` | – | Park ließ sich nicht laden | FEAT-031 |

## Host → Gast

| Nachricht | Felder | Zweck | Funktion |
|---|---|---|---|
| `stage` | lobby / park, token, name, guard | wo die Sitzung ist | FEAT-033 |
| `reject` | host-version / grund | Beitritt abgelehnt (Version) | FEAT-029 |
| `wait` / `welcome` / `denied` | farbe … | Beitrittsfreigabe | FEAT-027 |
| `park` | beschreibung | Park kommt | FEAT-030 |
| `ops` | Zeilen | geordnete Änderungen (Block) | FEAT-061, FEAT-064 |
| `roster` | spieler; statistik; konflikte; zahlen; stage; wahl | Spielerliste (alle 30 Frames), 15. Spielerfeld = Aussehen | FEAT-043, FEAT-079, FEAT-162 |
| `feed` | text | Verlaufszeile | FEAT-044 |
| `p` | sid, fokus, aktivität, kamera | Anwesenheit eines anderen | FEAT-091–099 |
| `h` | sid, label, gids, items | was ein anderer hält | FEAT-062 |
| `deny` | name, gid | dein Halten abgelehnt (gid für die Meldung am Objekt) | FEAT-062, FEAT-082 |
| `time` | paused, index | Pause/Tempo | FEAT-078 |
| `note` | x, y, z, text | Park-Meldung mit Ort | FEAT-140 |
| `pg` | sid, x, y, z, gid | Ping eines anderen (gid: Objekt zum Umranden) | FEAT-095 |
| `who` | gid, creator, last | Urheber-Antwort | FEAT-098 |
| `em` | sid, kind, [q] | Emote/Essen (q = ohne Toast) | FEAT-168, FEAT-170 |
| `sold` | ok/no, kind/grund, name, preis | Antwort auf `buy` | FEAT-169 |
| `rt` | sid, key, sterne, name, wer, text, neu | Bewertung | FEAT-167 |
| `bd` / `bd-` | Brettzeile / Löschung | Brett | FEAT-130–135 |
| `rules` | werte, label | Regeln | FEAT-142 |
| `ruledeny` | text | Regel verbietet das | FEAT-143 |
| `cp` | id, modus, phase, rest, thema, namen, wertungen | Wettbewerb | FEAT-145–147 |
| `tk` | name, label | Übernahme-Bitte | FEAT-137 |
| `iv` | name, key, bahn | Testfahrt-Einladung | FEAT-138 |
| `since` | text | seit dem letzten Besuch | FEAT-139 |
| `vote` | id, art, text … | Abstimmung | FEAT-141 |
| `content` | dlc, namen | nicht gebaut / nicht weitergegeben: Objekt oder Fahrgeschäft aus einem DLC, das diesen Spielern fehlt | FEAT-038 |
| `resync` | – | Park neu holen | FEAT-040, FEAT-041 |
| `sum` | runde, i, n, `feld=a:b`,… | Prüfsummen der Szenerie je 64-m-Feld, alle 30 s, in Teilen ≤ 3600 Zeichen (S2), seit 2.4.0 | FEAT-086 |
| `list` | runde, feld, i, n, `gid=a:b`,… | Objekte eines Feldes mit ihrem Hash, Antwort auf `cells` (S2), seit 2.4.0 | FEAT-086 |
| `outside` | gid,gid,… | Antwort auf `fix`: liegt beim Host außerhalb der Parkgrenze, wird nicht abgeglichen (FEAT-084), seit 2.4.0 | FEAT-086 |
| `st` | pausiert 0/1, Tempo 1–3, Park offen 0/1, Stunde, Tag, Gäste, Jahr, Monat, Tag im Monat, Anteil des Tages | Zustandsbild des Hosts alle 2 s (S4), seit 2.4.0 | FEAT-088 |
| `fs` | i, n, `gid:<offen 0/1>`,… | Einrichtungen (Läden, Toiletten …) des Zustandsbilds, Teile ≤ 3600 Zeichen (Phase C) | FEAT-088 |
| `ps` | i, n, `W<x>_<y>_<z>:<offen 0/1>`,… | Pools des Zustandsbilds, nach Ort benannt (Phase D) | FEAT-252 |
| `sb` | `key=b1`/`key=n<zahl>`,… (≤ 120, ≤ 3400 Zeichen) | Sandkasten-Einstellungen des Hosts im Zustandsbild; ohne `nGuestCap` und die einmaligen `…Confirm`-Schalter, seit 2.4.0 | FEAT-258 |
| `ts` | runde, i, n, `feld=summe`,… | Summe der Geländehöhen je 64-m-Feld, jede Minute (Phase D) | FEAT-253 |
| `rs` | i, n, `key:<o/c/t><kaputt 0/1>:<Zustand 0–100>`,… | Fahrgeschäfte des Zustandsbilds, Teile ≤ 3600 Zeichen (S4) | FEAT-088 |
| `crew` | runde, i, n, `ref=rohname`,… | Personal des Hosts alle 30 s (S2 Personal), seit 2.4.0 | FEAT-089 |
| `ss` | i, n, `gid:<läuft 0/1>:<Zeit s>:<Fingerabdruck a-b oder ->`,… | Sequenzer des Zustandsbilds: läuft die Show, an welcher Stelle, welche Show | FEAT-254 |
| `show` | gid, Fingerabdruck, i, n, Einträge (`m:` Aktivierung, `h:` Uhrzeit, `t:` Spur, `e:` Effekt, bei Farbwechsel mit Überblendung und `Slot=RGB`; siehe `show.lua`) | Antwort auf `showfix`: Show und Aktivierung eines Sequenzers, in Teilen ≤ 3600 Zeichen, höchstens 16 | FEAT-254 |
| `chat` | name, farbe, text | Chat | FEAT-035 |

## Zeilen in `ops` (Host → Spiel, über `Sync.Receive`)

Der Host schickt Änderungen als `ops\n<Zeile>\n<Zeile>…`. Beim Empfänger nummeriert
`toGame` jede Zeile (`<Art>|<Folge-Nr.>|…`), `Sync.Tick` arbeitet sie in Reihenfolge ab.

| Zeile | Felder | Bedeutung |
|---|---|---|
| `U` | gid, owner, rev, res, x, y, z, qx, qy, qz, qw, scale | Teil anlegen oder setzen |
| `D` | gid, wer, rev | Teil löschen |
| `M` | gid, part, rev | eigene Änderung angenommen (rev 0 = eigenes Löschen) |
| `A` | gid, part, rev | Alias aus dem Park-Manifest nach dem Laden |
| `R` | gid, grund, wer | eigene Änderung abgelehnt (`veraltet`, `geloescht`, `fremd`, `gesperrt`, `unbekannt`); wer = wer zuletzt geändert hat oder hält (FEAT-082) |
| `Y` | alt, neu, datei[, `live`] | Bahn gegen Bauplan tauschen; `live`: scheitert er, wird er nur ausgelassen (`ride-live-skip`), die endgültige Fassung folgt (FEAT-250) |
| `K` | batch | abgespielte Editor-Aufrufe |
| `W` | gid, prefab, x, y, z | Personal/Maskottchen hier einstellen (seit 2.4.0, crew.lua) |
| `E` | gid, entity | die eigene Einstellung hat diese Kennung |
| `V` | ref, x, y, z, raw | Personal verschoben |
| `F` | ref, raw | Personal entlassen |

Steuerzeilen ohne Nummer: `S|<name>` (Synchronisation starten), `X` (stoppen), `C|…` (Kamera setzen).

Antworten auf `fix` sind gewöhnliche `U`- bzw. `D`-Zeilen (`D|<gid>|host|0`, wenn der Host das
Objekt nicht hat) und gehen nur an den Fragenden (`Session._StateLine`, FEAT-085).

`M`, `A` und `R` ändern kein Teil der Welt: Seit 2.3.1 wendet `Sync.Tick` sie sofort an, bis zu 200
pro Frame zusammen, ohne die Vorschau des Spielers abzubrechen (Log `applied|<seq>|<anzahl>`). Nur
`U`, `D`, `Y`, `K` laufen als Aufgabe, die eine gehaltene Vorschau kurz abbricht und neu anlegt
(`preview-resumed`). Vorher tat das jede Zeile: Ein Bauplan mit 532 Teilen brachte dem Host 532
`M`-Zeilen, das gehaltene Restaurant wurde 532-mal neu angelegt (Ruckeln, Absturz in
`GetCommitFailReasons`, DEVLOG 2026-11-25).

## DLL-Befehle (Lua → DLL)

| Befehl | Zweck | Funktion |
|---|---|---|
| `status` | Netzstatus | FEAT-190 |
| `host` | Lobby erstellen | FEAT-020 |
| `join` | Lobby beitreten | FEAT-025 |
| `leave` | Lobby verlassen | FEAT-042 |
| `send` | Nachricht an einen Spieler | FEAT-190 |
| `all` | Nachricht an alle | FEAT-190 |
| `file` | Datei senden | FEAT-191 |
| `del` | Bahn-Datei löschen | FEAT-199 |
| `kv` | Wert merken | FEAT-193 |
| `note-read` / `note-write` / `note-append` | Notizdatei | FEAT-192 |
| `friends` | Freundesliste | FEAT-024 |
| `invite` | Steam-Overlay-Einladung | FEAT-023 |
| `invite_user` | Freund einladen | FEAT-023 |
| `avatar` | Profilbild holen | FEAT-036 |
| `mods` | Mod-Ordner | FEAT-037 |
| `visitor` | Tasten/Maus im Besucher-Modus | FEAT-195 |
| `now` | Echtzeit | FEAT-197 |
| `report` | Problembericht auf den Desktop (geht auch ohne Steam) | FEAT-223 |
| `lastrun` | wie der vorige Spielstart endete (geht auch ohne Steam), seit 2.4.0 | FEAT-087 |

## DLL-Ereignisse (DLL → Lua)

| Ereignis | Funktion |
|---|---|
| `net:ready`, `net:error`, `net:refused`, `net:peer-stalled` | FEAT-190, FEAT-040 |
| `lobby:created`, `lobby:entered`, `lobby:left`, `lobby:join-failed`, `lobby:error` | FEAT-020, FEAT-025 |
| `member:join`, `member:leave` | FEAT-027 |
| `msg` | FEAT-190 |
| `invite:accepted` (Einladung im Steam-Overlay angenommen), `invite:sent`, `invite:failed` (Antwort auf `invite_user`) | FEAT-023, FEAT-025 |
| `friends:begin`, `friend`, `friends:end` | FEAT-024 |
| `avatar`, `mods` | FEAT-036, FEAT-037 |
| `file:queued`, `file:sending`, `file:progress`, `file:sent`, `file:done`, `file:error` | FEAT-191 |
| `note:data`, `note:end`, `note:error` | FEAT-192 |
| `kv` | FEAT-193 |
| `key:v`, `mouse` | FEAT-195 |
| `key:mdown`, `key:mup`, `key:menu`, `key:dev`, `key:chat` | FEAT-196 (`key:dev` nur mit Dev-Flag) |
| `key:ping` | nur noch Lua-Zweig, DLL sendet es nicht mehr (FEAT-095) |
| `now` | FEAT-197 |
| `report:done`, `report:error` | FEAT-223 |
| `lastrun` (`lastrun|<min>|clean/unloaded/abrupt|<Mod-Version>|<Absturz-Notizen>` oder `lastrun|none`) | FEAT-087 |

## sync-Zeilen (sync.lua → session.lua, `sync:<art>|…`)

| Zeile | Bedeutung |
|---|---|
| `ready`, `started`, `stopped`, `not-ready`, `baseline` | Zustand der Synchronisation |
| `hooks-installed`, `hook-error` | Editor-Hooks installiert / Fehler darin (FEAT-060) |
| `pres` | eigene Anwesenheit (Kamera, Blickpunkt; nicht im Log) (FEAT-090) |
| `up`, `del` | lokaler Teil-Endzustand (FEAT-060) |
| `cmd` | lokaler Replay-Batch, dahinter die DLC-Bits seiner Fahrgeschäfte (FEAT-065, FEAT-038) |
| `ride`, `ridedel` | Bahn-Bauplan fertig (mit DLC-Bits) / Datei löschen (FEAT-072) |
| `dlc-checks`, `dlc-refused`, `dlc-kept`, `dlc-missing` | DLC von Fahrgeschäften (FEAT-038, seit 2.3.1, `dlc.lua`): Zahl der geprüften Platzier-Modi; eigene Platzierung abgebrochen (Bits, Namen); Bahn bleibt nur hier (Bits, Namen); fremdes Fahrgeschäft hier nicht gebaut, nie wiederholt (seq, Bits) |
| `staff` | eigenes Personal eingestellt, verschoben, entlassen (FEAT-083) |
| `crew:hired`, `crew:id`, `crew:moved`, `crew:fired`, `crew:unknown`, `crew:dlc-missing`, `crew:hire-failed`, `crew:hire-timeout`, `crew:bad-line` | Personal-Zeilen anwenden (FEAT-083) |
| `hold`, `hold-denied`, `hold-lost` | Halten (FEAT-062, FEAT-080); `hold-denied` mit Name und gid, `hold-lost` mit wer und gid (FEAT-082) |
| `applied`, `apply-error`, `read-error`, `run-split`, `preview-resumed`, `commit-refused` | Anwenden fremder Änderungen |
| `fenced` | Änderung an einem Objekt außerhalb der Parkgrenze ausgelassen (FEAT-084) |
| `content-unknown` | gid, Name[, `again`]: ein Objekt, das dieses Spiel nicht kennt (Workshop, Mod), nicht gebaut – es zu bauen hätte das Spiel beendet (FEAT-251) |
| `setting-refused` | gid, Anzahl: Einstellungen besonderer Deko, die dieses Spiel nicht anbietet (Lichtmuster, Schrift, Schleife, Station, Blickziel), bleiben hier wie sie sind (FEAT-257) |
| `ride-live-skip` | seq, Fehler: ein Zwischenstand einer Bahn ging hier nicht, die endgültige Fassung folgt (FEAT-250) |
| `utility-skip` | Kabel ausgelassen: ein Ende fehlt in diesem Spiel (FEAT-065) |
| `desync` | nicht übernehmbar (FEAT-076); seit 2.4.0 nur noch Editor-Aufrufe (`K`), Baupläne (`Y`) und Personal |
| `heal` | seq, gid, Fehler: eine Szenerie-Änderung (`U`/`D`) ging auch beim zweiten Versuch nicht – die Sitzung holt den Stand des Objekts (FEAT-085) |
| `healed` | gid: eine Zeile für ein Objekt, das geholt wurde (`heal` oder `Sync.Expect`), ging hinein (FEAT-085) |
| `overlap` | Aufruf (`preview`/`commit`/`cancel`), Zähler: der Editor des Spielers änderte die Vorschau, während eine fremde Änderung eingebaut wurde, aus Code, der nicht warten kann (S3, höchstens 30 je Park, FEAT-087) |
| `rejected` | beim Host abgelehnt, mit gid, Grund und wer (FEAT-075, FEAT-082) |
| `undo-blocked` | Rückgängig gesperrt (FEAT-074) |
| `unsupported` | nicht synchronisiertes Werkzeug (FEAT-077) |

## Werte innerhalb von Nachrichten

| Feld | Werte |
|---|---|
| Emote-Art (`emote`, `em`) | `wave`, `cheer`, `laugh`, `up`, `down`, `sick`; beim Kaufen zusätzlich `eat`, `drink` |
| Brett-Art (`board`, `bd`) | `task`, `area`, `proposal`, `comment`, `meet` |
| Abstimmungs-Art (`vote`) | `restore` (Sicherungspunkt zurückholen) |
| Argumente in `cmd`/`K` (Auszug) | `e<gid>` geteiltes Objekt (Teil, `S…`/`F…` Fahrgeschäft, `C<ref>` Personal seit 2.4.0), `q<gid>` Stations-Token dieses Objekts (seit 2.4.0), `j<gid>` Edit-Token eines ebenen Fahrgeschäfts, `o<gid>` Track-Holder einer Bahn (nur `F…`; Aufrufe `track.…` ohne `self`; seit 2.4.0, FEAT-255), `p<gid>` Teilnummer dieses Objekts (umbenannte Deko, Aussichtspunkte, Warteschlangen-Tafeln; seit 2.4.0, FEAT-256), `_` ein ausgelassener Wert |
| Aussehen eines Teils (`up`, `U`) | durch Komma getrennt: `<Kanal>=rrggbb` (Farben, höchstens 16), `~<hex>` (Schildtext), seit 2.4.0 Einstellungen besonderer Deko `+<key>=<wert>` (FEAT-257): `heat`, `cam`, `bb`, `mute`, `qon` (0/1), `pump` (Zahl, ≤ 1000), `loop` (0–99), `cookie` (Lichtmuster oder `-`), `qfont` (Schrift), `qst` (`<gid der Station>:<Prio 0/1>`), `focus` (gid oder `-`) |
| Ablehnungsgrund (`R`) | `veraltet`, `geloescht`, `fremd`, `gesperrt`, `unbekannt` |
| Beitritts-Modus (`hello`) | `lobby`, `needpark`, `loaded`, `live` |

## Sitzungs-Logzeilen (`session:<art>`)

`session:init`, `net-ready`, `lobby`, `lobby-created`, `member`, `player` (Steam-Id und Name
eines Mitspielers, einmal je Name; liest der Problembericht, seit 2.3.1), `hosting`, `joining`,
`joined`, `join-request`, `join-confirm`, `join-refused`, `join-failed`, `join-cancelled`, `awaiting-park`,
`loading-park`, `park-sent`, `park-note`, `peer-stalled`, `rejected-version`,
`content-refused`, `content-kept` (Bahn bleibt nur hier, seit 2.3.1), `ride-refused`, `resync`, `host-gone`, `host-in-menu`, `feed`, `error`,
`task-error`, `park-retry` (Park kam nicht, neu angefragt), `rate-limited` (ein Mitspieler über
dem Limit einer Nachrichtenart), seit 2.1.0 `code` (Sitzungscode), `snap` (Stand alle 30 s),
`recent` (letzte Netz-Ereignisse), `report`, `report-done`, `report-error`, `report-failed`
(FEAT-222, FEAT-223), `actions` (Anzahl Bauaktionen statt Zeilen im Verlauf, seit 2.1.1) und ohne Präfix `error|<wo>|x<n>|<Stapel>` aus guard.lua – Diagnose im Log
(FEAT-216), werden von QA-Werkzeugen als erwartete Zeilen benutzt.

Seit 2.4.0 (Sync-Grundlage, `docs/architecture/SYNC_GRUNDLAGE.md`): `heal-stuck` (ein Objekt passt
nach allen Versuchen nicht, FEAT-085), `sum` (`<runde>|cells=<n>|differ=<n>` oder `<runde>|busy`),
`sum-fix` (Objekt nach zwei Runden Abweichung geholt), `sum-ignored` (passt nach zwei Abgleichen
nicht, bleibt in Ruhe), `sum-outside` (beim Host außerhalb der Grenze, FEAT-086), `sync-health`
(jede Minute: `heal|healed|stuck|fixed|open|overlap|desync|sums|cells|found`), `last-run` (wie der
vorige Spielstart endete) und beim Host `peer-diag` (`peer-diag|<Name>|<Text>`: was ein Mitspieler meldet, FEAT-087).
Phase B: `state-fix` (`<schritt>|<key>|ok/Fehler`: Zeit, Park, Panne, Reparatur, Zustand, Status
an den Host angeglichen, FEAT-088), `state-error` (Host konnte sein Bild nicht lesen), `ride-fix`
(`<key>|missing/extra`, Spieler fragt), `ride-resend` und `ride-remove` (Host), `crew-fix`
(`fire|<ref>` oder `ask|<ref>`), `crew-missing` (ein gespeichertes Mitglied fehlt hier, nur
gemeldet) und `crew-resend` (Host, FEAT-089); `loaded-again` und `hello-again` (Spieler meldet
sich noch einmal, FEAT-049). `sync-health` hat dazu `state`, `clock` (Host/hier), `guests`
(Host/hier), `crew`, `rides` und `behind` (so viel eines Tages ist die Uhr hier hinter der des
Hosts). Phase C: `session:clock` (`catch-up|<Rückstand>` oder `even|<Rückstand>`: die Uhr holt
eine Tempostufe schneller auf bzw. ist nah genug), `state-fix|guests|<Grenze>` (Gästegrenze
folgt dem Host) und `state-fix|facility|<gid>` (Einrichtung auf/zu). Phase D: `state-fix|pool|<W-Ort>`
(Pool auf/zu, Schritt `pool`, FEAT-252), `terrain-differ` (`<Anzahl>|<Felder>`: Gelände weicht zwei Runden lang ab)
und `terrain-error` (FEAT-253); `sync-health` hat dazu `terrain`. Beim Spieler meldet der Sync
`content-unknown` (FEAT-251). Shows (FEAT-254): `show-play` (`<gid>|<Zeit>|ok/Fehler`: Show läuft hier
ab der Stelle des Hosts), `show-stop`, `show-fix` (Spieler fragt nach der Show), `show-send` (Host
schickt sie, `<gid>|<Name>|<Einträge>` oder `missing`/`too-big`), `show-written`
(`<gid>|<Effekte>|<ausgelassen>[|<Name>]`: Show geschrieben, beim Host mit dem Namen des Spielers), `show-write`
(Schreiben ging nicht), `show-refused` (`print` oder Grund aus `Show.Decode`), `show-offer`
(Spieler schickt seine geänderte Show), `show-press` (Spieler drückte Abspielen/Stopp),
`show-played` (Host spielte sie dafür) und `show-error` (Host konnte die Sequenzer nicht lesen);
`sync-health` hat dazu `shows`. Sandkasten-Einstellungen (FEAT-258): `state-fix|sandbox|<Anzahl>` (Spieler
übernimmt die des Hosts), `sandbox-sent` (`<Anzahl>`: Spieler schickt seine Änderung an den Host) und
`sandbox-set` (`<sid>|<Anzahl>|ok/Fehler`: Host übernimmt sie).

## Schutz gegen Fluten und kaputte Werte (seit 2.0.0)

Der Host nimmt je Mitspieler und Art höchstens so viele Nachrichten pro Zeitfenster an
(`Session.RATE_LIMITS`, Frames bei 60 fps): `chat` 8/5 s, `board` 20/5 s, `ride-invite`
2/10 s, `rate` 10/10 s, `time` 10/5 s, `who` 30/1 s, `take-ask` 6/5 s, `staff` 40/10 s, seit 2.4.0
`fix` 30/10 s, `diag` 20/10 s, `cells` 3/15 s, `crewfix` 10/10 s, `ridefix` 4/10 s, `showfix` 6/10 s,
`showset` 40 Teile/10 s, `showplay` 10/10 s, `sbset` 10/10 s. Was darüber liegt, wird
verworfen (einmal `session:rate-limited|<sid>|<art>` im Log). Der Host selbst ist nicht
begrenzt. Zahlen für Orte und Winkel (`pres`, `ping`, `pg`, Replay-Vektoren) müssen endlich und
höchstens 1e6 (Replay 1e7) groß sein. Bauplan-Dateien (`pc2coop-ride-<id>-<n>.blueprint`) nimmt
der Host nur mit der Steam-Id des Absenders an, höchstens 400 je Spieler und Spielstart (DLL).
Sicherheits- und Stabilitätsübersicht: `docs/architecture/SECURITY.md`.
