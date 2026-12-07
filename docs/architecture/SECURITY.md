# Sicherheit und Stabilität

Stand 2.0.0 (Prüfung 2026-11-21). Was die Mod aus dem Netz annimmt, was sie damit tut, was
bei Fehlern passiert und wie das geprüft wird. Netzformat: `NETWORKING.md`, Grundsätze: ADR-003
(Host-Autorität), ADR-005 (nichts aus dem Netz wird ausgeführt).

## Wem die Mod vertraut

| Wer | darf | darf nicht |
|---|---|---|
| Steam | sagt, wer wer ist; Lobby nur für Steam-Freunde des Hosts | – |
| Host | bestimmt den Park (Datei wird geladen wie ein Workshop-Park), Reihenfolge, Regeln, Texte der Sitzung | Code ausführen, Dateien außer den festen Namen schreiben |
| Mitspieler | bauen und abreißen (gewollt; Regel „erst fragen“), chatten, markieren, bewerten | Dateien anderer überschreiben, Code ausführen, die anderen fluten |
| Fremde (keine Lobby-Mitglieder) | nichts: die DLL nimmt ihre Verbindung nicht an | – |
| der eigene PC | wer im Spielordner schreiben darf, kann jede Mod ersetzen – wie bei jeder Mod | – |

Spieler-Text dazu in `README.md` („Lade nur Leute ein, denen du deinen Park
anvertraust“).

## Was aus dem Netz kommt

| Weg | Prüfung |
|---|---|
| Verbindung | `on_session_request`: nur Lobby-Mitglieder (`is_member`); Nachrichten anderer verwirft die DLL. |
| Nachrichten | Clients glauben nur dem Host (`from == hostId`), der Host nur Spielern der Sitzung. Unbekannte Arten werden ignoriert. Texte ohne Trennzeichen und Zeilenumbrüche, gekürzt (Namen 32, Chat 200, Brett 60/160, Kommentare 120 Bytes, UTF-8-sicher). Zahlen endlich und begrenzt (`numbers`, `Session._Finite`, Brett `number`). Mengenlimits je Spieler und Art (`Session.RATE_LIMITS`). |
| Bau-Befehle (Replay) | Nur registrierte Bau-Methoden (`raw[name]`) und vier Objekt-Methoden; Argumente getypt: Zahlen endlich < 1e7 (auch in Vektoren), Wörter `[%w_]`, Text als Hex ≤ 128 Bytes, Objekte nur über geteilte Ids. Kein `load`, kein Lua-Code. |
| Dateien (DLL) | Namen nur `pc2coop-…` aus `[A-Za-z0-9._-]`, ≤ 64 Zeichen, kein Pfad (`safe_name`). Park: nur vom Lobby-Besitzer, nur `pc2coop-join.bin/.trn`, ≤ 256 MB, nicht während des Ladens. Baupläne: nur `pc2coop-ride-<Absender-Id>-<n>.blueprint` (beim Host), ≤ 16 MB, ≤ 400 je Spieler und Spielstart. Notizen: nur feste Namen, ≤ 2 MB. Löschen nur `pc2coop-…`. |
| Oberfläche | Preact-Textknoten, kein `innerHTML`/`eval`; Chat und Brett gehen durch `keep()` (nicht übersetzt, als Text). Spiel-Komponenten bekommen `literal()` ohne `|[]`. Chat kann also kein HTML/JavaScript einschleusen. |
| Entwicklerkanal (QA) | Nur mit `pc2coop-dev.flag` neben der DLL; die Pakete enthalten sie nicht, das Netz kann sie nicht anlegen (Dateinamen). F8 nur damit. |
| Updates | PC2Coop-Setup.exe (auch ohne Paket daneben: Erstinstallation von dort, ADR-024) fragt nur `releases/latest` des eigenen Repositorys, nimmt nur dessen Download-Links, prüft die SHA-256-Datei und entpackt nur `PC2Coop/payload-manifest.json` und `PC2Coop/Mod/PC2CoopProbe/<Datei>` (`..`, `:` oder andere Wurzel → Abbruch); jede Mod-Datei wird gegen das Manifest geprüft. Ein heruntergeladenes Programm wird nie gestartet (ADR-023). |
| Sync-Abgleich (seit 2.4.0) | `fix`, `cells`, `list`, `outside`: Kennungen nur `[%w_.-]`, ≤ 64 Zeichen (`validGid`), höchstens 48 Objekte bzw. 16 Felder je Nachricht, Felder nur `-?\d+_-?\d+`, Teile `i/n` ganzzahlig und ≤ 64; Hashes nur `\d+:\d+`. Der Host antwortet nur mit seinem eigenen Stand (U/D aus `objects` oder der Welt), nie mit etwas aus der Anfrage. `diag` landet nur im Log des Hosts, Steuerzeichen raus, lange Zahlen (Steam-IDs) → `<id>`, ≤ 300 Zeichen. `lastrun` liest nur Logs im Ordner der DLL. Phase B: `st` nur Zahlen in festen Grenzen, `rs` nur `F<x>_<y>_<z>` (≤ 40 Zeichen), Status `o/c/t`, Zustand 0–100, höchstens 400 Fahrgeschäfte; `crew` nur Kennungen nach `Crew.CleanRef`; `ridefix` nur gültige Fahrgeschäft-Kennungen, entfernt wird nur, was der Host selbst nicht hat; `crewfix` schickt nur eine Einstellung, die der Host selbst gemacht hat. Phase C: `fs` nur Kennungen `[%w_.-]` ≤ 64 Zeichen und 0/1, höchstens 600; Uhrzeit nur Ganzzahlen in Grenzen und ein Anteil 0–1; die Gästegrenze ist aus der Zahl des Hosts berechnet (mindestens 50). Eine Fahrgeschäft-Liste, die der Host nicht lesen kann, wird nie als „leer“ geschickt, und ohne lesbare eigene Liste entfernt der Host nichts. Phase D: Ein Objektname aus dem Netz wird nur gebaut, wenn das Spiel ihn kennt (`Sync.KnownResource`, sonst hätte ein unbekannter Name das Spiel beendet); `ps` nur `W`-Orte; `ts` nur Felder `-?\d+_-?\d+` mit Zahlen, höchstens 64. |
| Fenster der Fahrgeschäfte (seit 2.4.0) | Nur die aufgeführten Aufrufe (`IMMEDIATE_METHODS`, `TRACK_METHODS`); ein Track-Holder (`o<gid>`) wird nur für eine Bahn geholt (`F…` und `rides:IsRide`), Edit-Tokens (`q`, `j`) holt der Empfänger selbst. |
| Namen, Dienstpläne, Laden-Extras (seit 2.4.0, FEAT-256) | Nur die aufgeführten Aufrufe; Texte höchstens 128 Byte. Eine Teilnummer (`p<gid>`) wird zur Teilnummer des eigenen Objekts und muss existieren. Warteschlangen-Tafeln, Aussichtspunkte, animierte Deko und Gebäudegruppen prüft der Empfänger wie die Fenster des Spiels (`GUARDS`), bevor er aufruft; sonst `replay:refused`. Eigene Musik und eigene Bilder (Dateien eines PCs) werden nicht weitergegeben. |
| Einstellungen besonderer Deko (seit 2.4.0, FEAT-257) | Felder `+key=wert` im Aussehen: nur bekannte Schlüssel, jeder Wert nach eigenem Muster geprüft (sonst wird das ganze Aussehen verworfen). Lese- und Schreibaufrufe nur für Teile der passenden Art, bestimmt mit den Prüfungen, mit denen das Spiel das Fenster wählt (`InfoPopUpComponent`, `IsPathExtraPart`/`IsWaterPump`, `IsTriggerTargetPropData` …). Lichtmuster, Schrift und Animationsschleife nur aus den Listen dieses Spiels, Station und Blickziel nur als vorhandenes Objekt; sonst bleibt der Wert (`sync:setting-refused`). Lautsprecher (`gameaudio.SetSpeaker…`) nur für einen Lautsprecher beim Empfänger; eigene Musik eines PCs (`bIsUserAudio`) wird abgelehnt. |
| Sandkasten-Einstellungen (seit 2.4.0, FEAT-258) | `sb`, `sbset`: Schlüssel nur `[%a][%w_]*` bis 48 Zeichen, Werte nur wahr/falsch oder endliche Zahlen unter 1e9, höchstens 120; nur Schlüssel, die dieses Spiel schon hat, mit gleicher Art. Nie weitergegeben: die Gästegrenze und die einmaligen `…Confirm`-Schalter (Geld, Forschung, Kredite zurücksetzen). `sbset` nur vom Mitspieler an den Host, 10/10 s. |
| Shows (seit 2.4.0) | `ss`, `show`, `showset`, `showplay`: Kennungen wie oben, Zahlen endlich (Zeiten 0–3600 s, Tagesanteile 0–1, Ereignisart 0–10, Monatsbits ≤ 65535), höchstens 100 Spuren, 400 Effekte, 24 Uhrzeiten, 16 Teile; Farben nur bei Farbwechsel-Effekten, Slotnamen `[%w_]` ≤ 32 Zeichen, höchstens 8, Farbwerte ≤ 16777215; der Fingerabdruck muss zum Inhalt passen. Nur Text, kein Code; Ziele nur über geteilte Kennungen, Teile werden direkt vor jeder Bearbeitung auf Existenz geprüft (eine fehlende Teil-Nummer beendete die Testkopie). |
| Problembericht | Nur lokal: die DLL schreibt eine Datei auf den Desktop, nichts wird verschickt. Steam-IDs, Lobby-IDs, Namen der Mitspieler und der Windows-Benutzername sind ersetzt; einen anderen Ordner gibt es nur mit Dev-Flag. Der Befehl kommt nur von der eigenen Oberfläche, nicht aus dem Netz. |

## Was bei Fehlern passiert

| Fall | Verhalten |
|---|---|
| Lua-Fehler | Jeder Spiel-API-Aufruf in `pcall`; Tick in `frontend.lua`/Manager und jedes DLL-Ereignis über `Guard.Call`: Fehler mit Datei, Zeile und Aufrufweg ins Log, sparsam (1., 10., 100. Mal …), das Spiel läuft weiter (FEAT-222). `viz.lua` schaltet sich bei einem Fehler ab und räumt seine Entitäten weg. |
| Absturz des Spiels | Die DLL schreibt die ersten schweren Ausnahmen mit Ort (Spiel/DLL + Versatz), seit 2.3.1 mit Zugriffsadresse und Aufrufweg (nur Modulnamen und Versätze), ins Log, bevor der Absturz-Dialog des Spiels kommt; der Problembericht nimmt auch die Logs der zwei Spielstarts davor mit. |
| JavaScript-Fehler | `render`/`poll` mit try/catch; die Ebene zeichnet dann nichts, die Oberfläche des Spiels bleibt. |
| DLL | Ausnahmen in Befehlen und Poll abgefangen (`net:error|command-exception`); verweigerte Sends warten in der Ausgangsschlange; nimmt ein Spieler 60 s nichts an: `net:peer-stalled`. |
| Spieler stürzt ab / geht | Der Host sieht ihn gehen, der Platz wird frei; er kann wieder beitreten (Dialog „Wieder beitreten?“). |
| Host stürzt ab / geht | Pille „Keine Verbindung zum Host · m:ss“, nach 30 s Frage „Warten/Verlassen“; „Die Sitzung ist beendet“; der Park bleibt beim Spieler offen. |
| Daten unterwegs verloren | Der Host markiert den Spieler, schickt beim nächsten Kontakt `resync`, der Park kommt neu. Seit 2.0.0: kommt der Park 20 s nicht voran, fragt der Spieler neu (3×), dann „Erneut versuchen“; nach jedem Laden schickt der Host Brett, Regeln, Bewertungen, Tempo, Wettbewerb und wer was hält (`Session._SendTeam`). |
| Nicht synchron | Seit 2.4.0 (FEAT-085/086): Lässt sich eine Szenerie-Änderung nicht anwenden, holt der Mitspieler den Stand des Objekts vom Host (sofort, nach 10, 20, 40 s); alle 30 s gleichen Prüfsummen je Feld ab, was sonst abweicht. Erst was danach noch nicht passt (und Editor-Aufrufe/Baupläne, die scheitern) setzt `desync`; Pille/Knopf „Neu synchronisieren“ lädt den Park des Hosts neu – freiwillig. |
| Nicht unterstütztes Werkzeug | Hinweis „… wird noch nicht übertragen“, die Änderung bleibt lokal (Abhilfe: Neu synchronisieren). |
| Unerwartetes | Unbekannte Nachrichten werden ignoriert, Werte außerhalb der Grenzen verworfen; ein Mitspieler über dem Limit wird gebremst, nicht getrennt. |

## Wie es geprüft wird

- `tests/test_fuzz_session_lua.py` nach der Methode von coop-anything (dort tools/fuzz und
  tools/chaos, Playbooks *fuzzing-coop-sync*, *network-chaos-testing*): drei Lua-Runtimes,
  Sitzungen aus festen Seeds (Chat, Brett, Abstimmungen, Regeln, Markierungen, Emotes,
  Einladungen, Neu synchronisieren), Netzprofile `lan`, `bad_wifi`, `hell` (Verzögerung,
  Schwankung, Abbrüche mit Datenverlust wie der DLL-Stall); bei jedem Laden starten die
  Lua-Module neu wie im Spiel. Orakel: kein Lua-Fehler; Brett, Regeln und Spieler wie beim
  Host; nichts doppelt; Chat in der Reihenfolge des Hosts; nach dem Heilen Ruhe. Dazu über
  5000 bösartige Nachrichten an Host und Spieler: kein Fehler, keine Dateinamen außerhalb, alle
  Grenzen halten.
- `tests/test_sync_lua.py`: bösartige Bau-Befehle (fremde Funktionen, NaN/∞, falsche
  Referenzen) – nichts außerhalb der Liste wird aufgerufen.
- `tests/test_session_lua.py`: Fluten (Chat, Brett), kaputte Zahlen, Markierungs-Ids.
- Funde des Fuzzers (2026-11-21), behoben: (1) wer den Park zweimal kurz nacheinander lud,
  hatte danach kein Brett und keine Regeln; (2) ging die Park-Übertragung unterwegs verloren,
  wartete der Spieler für immer auf „Park kommt“.
- Nicht abgedeckt: echtes Steam (nur in der Abnahme mit zwei PCs), der Flugschreiber
  (coop-anything tools/flight, C++-Format; unser Log hat die Sitzungszeilen) – Kandidat für später. Das
  Chaos-Relay von coop-anything kann nicht zwischen zwei Steam-Spieler (Steam-Relay); die
  Störungen werden deshalb in den Lua-Tests nachgestellt.

## Bekannte Restrisiken

- Ein böswilliger Host kann alles, was eine Park-Datei kann (der Lader des Spiels liest sie
  wie einen Workshop-Park), und beliebige Texte zeigen. Nur Sitzungen von Leuten beitreten,
  denen man vertraut.
- Ein böswilliger Mitspieler kann abreißen (Regel „erst fragen“ hilft), innerhalb der Limits
  stören und erlaubte Bau-Funktionen mit großen, endlichen Werten aufrufen (der Host wird
  langsam). Nur vertrauenswürdige Freunde einladen.
- Steam-Namen, die mit „[“ beginnen, laufen im Verlauf durch die Textübersetzung des Spiels
  (`shown`) – nur Anzeige.
- Logs enthalten Steam-Namen und -IDs: nur privat weitergeben, nie ins Repository.
- DLL und Setup sind nicht signiert (SmartScreen fragt bei Setup); Integrität über die SHA-256
  des Releases und das Manifest. Wer das GitHub-Konto übernimmt, könnte ein Update verteilen –
  das Konto deshalb mit 2FA schützen.
