# Bau-Synchronisation

Wie Bauänderungen eines Spielers bei allen ankommen. Drei Wege (ADR-004):
1. **Szenerie-Teile** werden nach jedem Commit als Endzustand gelesen (`up`/`del`).
2. **Editor-Aufrufe** (Gelände, Wege, Pools, ebene Fahrgeschäfte, Parkverwaltung) werden
   mitgeschnitten und bei den anderen wieder abgespielt (`cmd`).
3. **Strecken-Fahrgeschäfte** gehen als Bauplan-Datei (`ride`).

Code: `probe/PC2CoopProbe/Main/pc2coop/sync.lua`, `probe/PC2CoopProbe/Main/pc2coop/replay.lua`,
`probe/PC2CoopProbe/Main/pc2coop/rides.lua`, `probe/PC2CoopProbe/Main/pc2coop/capture.lua`,
Host-Logik in `probe/PC2CoopProbe/Main/pc2coop/session.lua`.

### FEAT-060 – Szenerie-Sync

Ab 2.4.0 liest die Mod Farben und Schildtext am platzierten Teil. Sie überträgt bis zu 16 Flexicolour-Kanäle als RGB und bis zu 768 UTF-8-Bytes Schildtext. Der Gast verwendet sein lokales Bauteil. Eigene Bilddateien, Schriften und fehlende DLC-Ressourcen werden dabei nicht mitgeliefert. Die Größe stammt aus dem Einzelteil oder seinem Editierobjekt. Große Auswahlen werden über mehrere Frames gelesen.

Strom- und Wasserverbindungen laufen über den Infrastruktur-Editor. Beide Versorger werden über die gemeinsame Objektkennung oder bei neu gesetzten Masten über Typ und Position gefunden. Findet ein Spiel ein Ende nicht oder mehrdeutig, versucht es das einmal nach 60 Frames erneut und lässt dann nur dieses Kabel aus (`utility-skip`), ohne Neuabgleich.
- **Status:** Implemented · **Seit:** 1.4.1 · **Hängt ab von:** FEAT-061
- **Funktion:** Deko, Szenerie, Gebäudeteile, Shops: platzieren, klonen, verschieben, drehen,
  Größe ändern, löschen – auch während jemand selbst etwas hält.
- **Technik:** `sync.lua` umhüllt `api.undo.CommitPreview` (Hooks `Handlers.BeforeCommit`,
  `Handlers.AfterCommit`). Nach einem lokalen Commit liest es alle synchronisierten Teile neu
  (verschoben/gelöscht) und sucht neue Teile per Kugelabfrage um den Platzierungspunkt.
  Ergebnis: Zeilen `sync:up|...` / `sync:del|...` an `Session.OnSyncLine`. Fremde Zustände
  kommen über `Sync.Receive` und werden im Editor nachgebaut (eine Vorschau zur Zeit,
  `Handlers.WaitForRemote`). Teile-IDs: `gid` (geteilte ID, `Sync.EntityToGid`,
  `Sync.GidToEntity`, `Sync.LocalPart`, `Sync.GidOfPart`); Größe über `Sync.NoteScale`.
- **Besonderheiten:** Das Spiel umgeht Wrapper auf Methoden der Change-List-Userdata bei
  `:`-Aufrufen; deshalb wird `CommitPreview` umhüllt (ADR-004).

### FEAT-061 – Host-Autorität und Reihenfolge
- **Status:** Implemented · **Seit:** 1.4.1
- **Funktion:** Der Host ordnet alle Änderungen, vergibt Revisionen und merkt Urheber.
- **Technik:** `session.lua`: lokale Funktionen `authorityUp`, `authorityDelete`, `deliver`,
  `toGame`; `objects`, `tombstones`, `seq`; Host verteilt `ops`-Blöcke. Gast-Nachrichten
  `up`, `del`, `cmd`, `ride` an den Host.

### FEAT-062 – Halten und Sperren beim Bearbeiten
- **Status:** Implemented · **Seit:** 1.6.0
- **Funktion:** Wer ein Objekt zuerst aufnimmt, hat es; andere sehen es eingefärbt und können
  es nicht nehmen (ihr Werkzeug wird zurückgesetzt, am Objekt steht, wer es bearbeitet).
- **Technik:** Nachricht `hold|label|gids|items` → `hostHold`; `locks`, `holds`,
  `Session.Holds`; `Sync.SetRemoteLocks`, `Sync.RemoteLocks`, `Sync.HeldParts`, `Sync._SetHeld`;
  `hold-denied|name|gid` → `Session._Denied`; `hold-lost`; Host antwortet `deny|name|gid`/`h`.
- **UI:** Sperr-Färbung (FEAT-094), „<Name> baut hier gerade“ am Objekt (FEAT-082).

### FEAT-063 – Konflikte: spätere Änderung wird zurückgenommen
- **Status:** Implemented · **Seit:** 1.6.0
- **Funktion:** Kommen zwei Änderungen am selben Objekt gleichzeitig an, gilt die Reihenfolge
  beim Host; die spätere wird zurückgenommen, der Spieler sieht am Objekt, wer schneller war
  (FEAT-082).
- **Technik:** Revisionen in `authorityUp`; `conflicts`-Zähler im Roster. Die Ablehnung
  `R|gid|grund|wer` nennt, wer das Objekt zuletzt geändert hat (`restore`) oder es hält
  (`refuseLocked`).

### FEAT-064 – Gebündelte Übernahme
- **Status:** Implemented · **Seit:** 1.5.0
- **Funktion:** Viele Änderungen kommen als Block an; der Verlauf fasst sie zu einer Zeile zusammen.
- **Technik:** `ops`-Nachrichten mit mehreren Zeilen; `bursts` (eine Logzeile pro Serie).

### FEAT-065 – Replay von Editor-Aufrufen (Gelände, Wege)
- **Status:** Implemented · **Seit:** 1.6.0
- **Funktion:** Gelände-Pinsel, Spline-Wege, Wege-Pinsel und -Radierer, Wege/Objekte unter
  dem Mauszeiger löschen.
- **Technik:** `replay.lua`: Listen `OPERATION_METHODS` (gameterrain-Pinsel), `OBJECT_METHODS`
  (volumes, flatrides, ridestation), `HIER_METHODS` (`RemoveVolume`,
  `AddVolumeChunkToCompositeObject`), `CHANGELIST_METHODS`. `Replay.Install` umhüllt sie;
  `Replay.OnPreview` sammelt, `Replay.OnCommit` liefert einen Batch (`;`-getrennte Aufrufe,
  Rückgaben als `@rN`); `Replay.Split` teilt lange Batches; `Replay.Apply` spielt fremde
  Batches in eine neue Change-List und committet. Volumen werden über den Strahl des Editors
  (`y`-Argument), Chunks über einen Abwärtsstrahl (`k`-Argument) adressiert.
- **Besonderheiten:** Nur Methoden aus den Listen werden abgespielt, Argumente geprüft;
  nichts aus dem Netz wird als Code ausgeführt (ADR-005).

### FEAT-066 – Stempel und Pools aus Formen
- **Status:** Implemented · **Seit:** 1.12.0
- **Technik:** `volumes.CreateMoveObjectForVolumeOutline` (`outline = true`) in `replay.lua`;
  die Platzierung (`SetPosition`, `SetTransform`) geht im Batch mit.
- **Besonderheiten:** In der Testkopie bestätigt (Kopie 30 m versetzt erscheint als eigenes Objekt).

### FEAT-067 – Löschen per Mehrfachauswahl
- **Status:** Implemented · **Seit:** 1.9.1 (Fahrgeschäfte), Wege/Pools korrekt seit 1.12.3
- **Funktion:** Mehrere Objekte, Fahrgeschäfte, Wege- und Pool-Stücke auf einmal löschen.
- **Technik:** `replay.lua` ummantelt `SceneryUtils.DeleteMultiSelection_Core` (`demolishing`,
  `rN=@demolish`) und `AddVolumeChunkToCompositeObject`. Lokale Funktion `chunkAt` geht vom
  getroffenen Kollisions-Objekt bis zum Elternteil mit eigener Volumen-ID hoch.
- **Besonderheiten:** Vor 1.12.3 ging das Löschen von Wegen/Pools per Mehrfachauswahl
  nicht an die Mitspieler („chunk without probe“). Test:
  `test_a_ray_hitting_the_collision_child_still_finds_the_chunk`.

### FEAT-068 – Seen und Wasserfälle
- **Status:** Implemented-Untested · **Seit:** 1.12.0
- **Technik:** `gameterrain.CreateLake`, `gameterrain.CreateWaterfall` in `CHANGELIST_METHODS`.
- **Besonderheiten:** Per Skript nicht sicher aufrufbar; nur von Hand prüfbar.

### FEAT-069 – Ebene Fahrgeschäfte platzieren und abreißen
- **Status:** Implemented · **Seit:** 1.9.1
- **Technik:** `flatrides.CreateFlatRideEditToken`, `AddFlatRide`, `GetFlatRideEditToken`,
  `RemoveFlatRide`; Abreißen über Menü oder Mehrfachauswahl. Fahrgeschäfte aus Bauplänen gehen
  als Bauplan-Datei (FEAT-072).
- **Seit 2.3.1 (GitHub-Issue 2):** Edit-Tokens (`CreateFlatRideEditToken`, `GetFlatRideEditToken`,
  `GetRideStationEditToken`, Tor-Tokens, Pfad-Gruppen-IDs) beginnen keinen neuen Datensatz mehr;
  `replay.lua` merkt sich nur, welcher Aufruf sie gemacht hat, und nimmt ihn auf, wenn ein
  aufgezeichneter Aufruf das Token benutzt (`pullToken`). Einen neuen Datensatz beginnt der erste
  Aufruf einer Bearbeitung (`AddFlatRide`, `MoveFlatRide`, `RemoveFlatRide`, `AddEntranceExit` …),
  außer er bearbeitet dieselbe Hierarchie (mehrere Fahrgeschäfte auf einmal verschoben). Vorher
  setzte jede Token-Abfrage dazwischen den Datensatz zurück: in der Testkopie fehlte einem über
  den Platzier-Modus des Spiels gebauten Fahrgeschäft `AddFlatRide` (der Mitspieler bekam nur
  einen leeren Rahmen); bei Mehrfach-Verschieben ging nur das letzte Fahrgeschäft raus.

### FEAT-070 – Ein- und Ausgänge von Fahrgeschäften
- **Status:** Implemented-Untested · **Seit:** 1.10.0
- **Technik:** `ridestation.GetRideStationEditToken`, `CreateEntranceExitEditToken`,
  `AddEntranceExit`, `MoveEntranceExit`, `RemoveEntranceExit`,
  `volumes.CreateMoveObjectPlatformGateJoin` (Gruppen-ID über `groups`, seit 2.3.1).
- **Offen (2026-11-24):** In der Testkopie ließ sich ohne echte Maus kein Tor bestätigen – weder
  über `gate-test` noch über den Tor-Modus des Spiels (`CanCommitPreview` falsch, `bUnknown`,
  `bGeneric`), an über das Replay wie über den Platzier-Modus gebauten Fahrgeschäften. Die
  Fehlerzeile `replay:skip|ridestation.GetEntranceExitEditToken` aus dem Issue kam aus
  `TransitionOut` (Kamera nach dem Platzieren) und ist seit 2.3.1 weg (Tokens nur gemerkt).

### FEAT-071 – Parkverwaltung
- **Status:** Implemented · **Seit:** 1.12.0 (Parkname seit 1.4.1)
- **Funktion:** Parkname, Eintrittspreis, Fast-Pass/Pool-Pass-Preise, Fahrgeschäfte und
  Shops öffnen/schließen, Shop-Preise, Kredite, Forschung, Beleuchtungszeiten.
- **Technik:** `IMMEDIATE_METHODS` in `replay.lua` (`facilities`, `pools`, `attractions`,
  `ridestation`, `park`, `techtree`, `money`): sofort gesendet als `!api.Method(args)`,
  Objekt-Argumente als geteilte IDs (`e<gid>`).
- **Besonderheiten:** Gleichzeitige Änderungen: Reihenfolge beim Host gilt. Kredite
  gleichzeitig können leicht auseinanderlaufen (bekannte Grenze). In der Testkopie
  bestätigt: Eintrittspreis, Parkname, Kredit, Öffnen/Schließen.
- **Seit 2.4.0:** Was ein Laden verkauft und eigene Warennamen (`SetShopItemSold`,
  `SetShopItemCustomName`), fairer Preis (`SetShopIsFairPrice`), Licht und andere Bauteile an/aus
  (`infrastructure.SetComponentOnState`), Nachtmodus von Lichtern (`park.SetNightLightState`),
  Maskottchen-Bühnen an Bahnen (`trackedrides.SetEntertainer…`), Gehalt, Gehaltsstufe und Schulung von
  Personal (`staff.…`, Personal als `eC<ref>`, crew.lua), Name eines Fahrgeschäfts
  (`ridestation.SetStationName`; das Stations-Token geht als `q<gid>`, der Empfänger holt sein eigenes).
  Nicht übertragen: Dienstpläne, Zonen-Zuweisung von Personal, Musik und Lautsprecher.
- **Seit 2.3.1:** Testbetrieb (`attractions.TestAttraction`): das Fahrgeschäft-Fenster des Spiels
  (`RideUIUtils.ChangeRideStatus`) ruft für „testing“ nur diese Funktion, für „open“/„closed“
  `OpenAttraction`/`CloseAttraction` (in der Testkopie mitgeschrieben). Wie Öffnen ein Setter:
  geht auch an den Urheber zurück.

### FEAT-072 – Achterbahnen und Schienenbahnen als Bauplan
- **Status:** Implemented · **Seit:** 1.10.0
- **Funktion:** Achterbahnen, Schienenfahrgeschäfte, Wasserrutschen (mit Plattform) und
  Fahrgeschäfte aus Bauplänen: neu bauen, ändern, abreißen. Die Bahn geht als kleine
  Bauplan-Datei, sobald der Streckeneditor verlassen wird.
- **Technik:** `rides.lua`: `Rides.Tick` erkennt geänderte Bahnen, speichert sie mit
  `SaveBlueprintToFile` als `pc2coop-ride-<n>-<m>.blueprint`, sendet sie (`ride`); die
  anderen tauschen ihre Kopie in einer Change-List (`Rides.Apply`). `Rides.ValidKey`,
  `Rides.ValidFile`, `Rides.FileReady`, `Rides.Baseline`, `Rides.Abandon`; `ridedel` löscht
  die Datei nach dem Einbau (DLL `del`). Schlüssel: `Sync.RideKey` (gerundete Position).
- **Besonderheiten:** Farben/Züge ohne Streckenänderung kommen erst mit der nächsten
  Streckenänderung (bekannte Lücke).

### FEAT-073 – Sperre der Bahn im Streckeneditor
- **Status:** Implemented · **Seit:** 1.10.0
- **Technik:** `Rides.Editing`; Halten wie FEAT-062.

### FEAT-074 – Rückgängig nur für eigene Schritte
- **Status:** Implemented · **Seit:** 1.6.0
- **Funktion:** Strg+Z nimmt nur den eigenen letzten Schritt zurück; stammt der neueste von
  einem Mitspieler, ist Rückgängig gesperrt.
- **Technik:** `Sync.MayUndo`, `Handlers.AfterUndo`; Ereignis `undo-blocked` → Toast.
- **UI:** In einer Sitzung mit Mitspielern sagt der Tooltip des Rückgängig-Knopfs des Spiels die
  Regel (`wrapStatusTooltips`, UX-Overhaul TP-29).

### FEAT-075 – Beim Host unmögliche Änderungen überall entfernen
- **Status:** Implemented · **Seit:** 1.6.0
- **Funktion:** Baut ein Gast etwas, das im Host-Park nicht geht (z. B. außerhalb der
  Parkgrenze), wird es bei allen entfernt und im Verlauf vermerkt.
- **Technik:** `Session._HostRefused`, `recent` (Zeile je Sequenz), `rejected`-Zeilen aus sync.

### FEAT-076 – Desync-Erkennung und Wiederholung
- **Status:** Implemented · **Seit:** 1.5.0
- **Funktion:** Kann eine fremde Änderung nicht übernommen werden, wird sie einmal wiederholt;
  sonst Hinweis und „Neu synchronisieren“ (FEAT-041).
- **Technik:** `sync:desync|...` → `Session.Desync`, `desync`; Gast meldet dem Host `desync`.
- **Seit 2.4.0:** Für Szenerie (`U`/`D`) gilt die Selbstheilung (FEAT-085); `desync` kommt dort
  erst, wenn sie aufgibt. Editor-Aufrufe (`K`), Baupläne (`Y`) und Personal melden weiter `desync`.

### FEAT-077 – Hinweis auf nicht synchronisierte Werkzeuge
- **Status:** Implemented · **Seit:** 1.6.0
- **Funktion:** „Wege mit Anfassern nachträglich bearbeiten“ wird nicht synchronisiert; der
  Spieler bekommt einen Hinweis.
- **Technik:** `OBJECT_METHODS.volumes.CreateMoveObjectsForSelection = {unsupported = ...}` →
  `sync:unsupported` → Toast (höchstens alle 600 Frames).

### FEAT-078 – Pause und Spieltempo für alle
- **Status:** Implemented · **Seit:** 1.6.0 · **Hängt ab von:** FEAT-142
- **Funktion:** Wer pausiert oder vorspult, tut es für alle (mit Hinweis wer).
  Regel „nur der Host“ möglich.
- **Technik:** `World.Time`, `World.SetTime`, `World.HookHUD`; Nachricht `time`;
  `Session._LocalTime`; `Sync.SetPaused`.
- **UI:** Bei der Regel „nur der Host“ sagen die Tooltips der Spielknöpfe Pause und Tempo beim
  Mitspieler den Grund (`wrapStatusTooltips`, UX-Overhaul TP-29).

### FEAT-079 – Zahlen und Meldungen des Host-Parks
- **Status:** Implemented · **Seit:** 1.6.0
- **Funktion:** Besucher und Geld des Host-Parks im Fenster; Meldungen des Host-Parks
  (defekt, Unfall, …) bei allen. Seit 2.4.0 nicht mehr die Bau-Hinweise, die jedes Spiel für
  seinen Park selbst zeigt (kein Weg, kein Strom, nicht getestet, nicht erreichbar, …), und
  höchstens eine Meldung derselben Art alle 30 Sekunden (`Session._NOTES`). In der Runde des
  Eigners (2026-11-25) kamen sonst 653 Meldungen in 17 Minuten, 528 davon „Laden nicht erreichbar“.
- **Technik:** `World.Numbers` (im Roster), `World.HookNotifications` → `Session._ParkNote`
  → `note|x|y|z|text` (Ort für FEAT-140).

### FEAT-080 – Schutz, wenn ein gehaltenes Objekt gelöscht wird
- **Status:** Implemented · **Seit:** 1.6.0
- **Funktion:** Löscht ein Mitspieler das Objekt, das man gerade hält, stürzt das Spiel nicht ab.
- **Technik:** Trifft eine fremde Änderung ein gehaltenes Teil, bricht `sync.lua` die eigene
  Vorschau ab (`sync:hold-lost|wer|gid`, Meldung am Objekt, FEAT-082) und verlässt das Werkzeug
  (`World.LeaveTool`), bevor
  die Änderung angewendet wird. QA-Befehl `held-delete-test`.

### FEAT-081 – Fahrgeschäfte verschieben
- **Status:** Implemented-Untested · **Seit:** 1.12.0
- **Technik:** `flatrides.MoveFlatRide` in `OBJECT_METHODS`.
- **Besonderheiten:** Per Skript nicht prüfbar: das Spiel lehnt jede Verschiebung ohne seine
  Gelände-Anpassung pro Frame ab (bIntersectingTerrain). Nur von Hand prüfbar.

### FEAT-082 – Ablehnung am Objekt
- **Status:** Implemented · **Seit:** unveröffentlicht · **Hängt ab von:** FEAT-062, FEAT-063,
  FEAT-080, FEAT-091
- **Funktion:** Wird eine eigene Änderung zurückgenommen, steht der Grund 5 s lang am Objekt,
  mit dem Namen des Mitspielers: „Vici baut hier gerade“ (Objekt gehalten, auch beim
  Aufnehmen), „Vici war schneller“ (spätere Änderung), „Vici hat das gerade geändert“
  (gehaltenes Objekt fremd geändert). Das Objekt blinkt 2 s in der Farbe des Mitspielers.
  Ist das Objekt in diesem Spiel nicht zu finden, kommt die Meldung als Karte unten links.
- **Technik:**
  - Host: `R|gid|grund|wer`, `deny|name|gid` (statt nur Grund bzw. Name).
  - sync: `sync:rejected|gid|grund|wer`, `sync:hold-denied|name|gid`, `sync:hold-lost|wer|gid`
    (`touchesHeld` gibt die Zeile zurück, die gewonnen hat).
  - session: `markConflict` legt eine Marke an (höchstens 4, eine je Objekt). `checkMarks`
    prüft jeden Frame mit `Sync.GidToEntity`, ob das Objekt da ist; nach 0,5 s ohne Objekt
    wird daraus eine Karte. `Session.Conflicts` liefert die sichtbaren Marken.
  - `pc2coopqa.lua`: Schild über die Coaster-Labels (wie FEAT-091, 4 m über dem Objekt),
    Blinken über die Sperr-Färbung (`locked`, Kanal 3, FEAT-094) alle 0,25 s.
- **UI:** Schild in der Welt, kein Toast (TP-16, UX-E2).
- **Besonderheiten:** Namen und gids aus dem Netz werden geprüft (`clean`, Muster). Ein
  Name „host“ (Löschung durch den Host) wird zu „Ein Mitspieler“. Grund `fremd` (Sitzungsregel)
  hat seine eigene Meldung und bekommt keine Marke. Geprüft in der Testkopie mit
  nachgestelltem Mitspieler (gehalten, schneller, Karte als Rückfall).

### FEAT-083 – Personal und Maskottchen
- **Status:** Implemented-Untested · **Seit:** 2.4.0 · **Hängt ab von:** FEAT-061, FEAT-038
- **Funktion:** Stellt ein Spieler Personal ein (Hausmeister, Mechaniker, Verkäufer, Rettungs-
  schwimmer, Fahrgeschäft-Personal, Sicherheit) oder ein Maskottchen, steht es bei allen an
  derselben Stelle. Verschieben und Entlassen gehen mit. Ein Maskottchen aus einem DLC, das ein
  Spieler nicht hat, wird nicht weitergegeben (der Einstellende bekommt den Hinweis).
- **Technik:** `probe/PC2CoopProbe/Main/pc2coop/crew.lua`. Haken (Datenbank) an
  `Editors.Staff.StaffPlacementMode._CommitStaffMember` (Einstellen, Verschieben) und
  `Helpers.StaffUtils.Fire`; sie melden über `shared.onStaff` an `sync.lua` → `sync:staff|…` →
  Host (`Session._HostStaff`): Kennung `w<sid>-<n>`, `E` an den Einstellenden, `W`/`V`/`F` an die
  anderen (NETWORKING). Empfänger: `Crew.Receive`, Einstellungen in eigener Warteschlange
  (`Crew.Tick`): `GenerateRandomStaff(prefab, 0, token)`, Token, warten bis `GetIsStaffMember`,
  30 Frames, dann Position, `SetStaffMemberSuspended(false)`, `SetStaffMemberParkZone`.
  Personal aus dem geladenen Park findet jedes Spiel über den Rohnamen (`GetStaffRawName`).
- **Besonderheiten:** Jeder andere Personal-Aufruf vor `GetIsStaffMember` liest im Spiel hinter
  die Personal-Tabelle und stürzt ab (Testkopie: `SetStaffMemberSuspended`, `HasStaffBrain`,
  `GetStaffMemberType`, Index −1); `SetStaffUIName` direkt nach dem Erzeugen ebenso. Neu
  eingestellte Leute heißen bei jedem Spieler anders (zufälliger Name des Spiels). Nicht
  übertragen: Gehalt, Schulung, Dienstplan, Zonen-Zuweisung danach. Geprüft: Einstellen,
  Verschieben, Entlassen per Skript in der Testkopie; nicht mit zwei PCs.

### FEAT-084 – Nichts außerhalb der Parkgrenze abgleichen
- **Status:** Implemented · **Seit:** 2.4.0 · **Hängt ab von:** FEAT-060
- **Funktion:** Die Bäume rund um den Park (außerhalb der Parkgrenze) werden weder gemeldet noch
  übernommen. Kommt trotzdem eine Änderung an so einem Objekt an, bleibt es, wie es ist, ohne
  Fehler und ohne Neuabgleich.
- **Technik:** `sync.lua`: `fenced(part)` fragt `park:CanEditEntityAgainstParkBoundary(entity)`
  (wie der Auswahl-Editor des Spiels), `outsideAt(op)` für neue Objekte
  `park:IsPositionWithinParkBoundary(pos)` (wie der Platzier-Modus). Baseline: Kennung `P<teil>`
  ja, beobachtet (`known`) nein. `report()` meldet nichts davon, auch kein Verschwinden;
  `applyUpsert(s)`/`applyDelete(s)` lassen es aus (`sync:fenced|<gid>`).
- **Besonderheiten:** Fund aus der Runde des Eigners mit einem Freund (2026-11-25, 2.3.1): Jedes
  Mal, wenn der Host den Park für einen Beitretenden speicherte, verschoben sich ein, zwei Bäume
  außerhalb der Grenze. Gemeldet, konnte sie kein PC übernehmen (`bOutOfBounds`), der Freund war
  „nicht mehr synchron“, lud den Park neu – und es ging von vorn los. Testkopie (neuer
  Sandbox-Park): 976 Objekte, 106 außerhalb nicht bearbeitbar (alles Bäume), 7 knapp außerhalb
  noch bearbeitbar (zählen weiter). Im Spiel geprüft: Baseline 870, eine Änderung an einem Baum
  außerhalb und ein neues Objekt außerhalb → `sync:fenced`, kein Fehler; ein neues Objekt
  innerhalb wird weiter gebaut.

### FEAT-085 – Selbstheilung statt Neuladen
- **Status:** Implemented · **Seit:** 2.4.0 · **Hängt ab von:** FEAT-060, FEAT-076
- **Funktion:** Kann ein Mitspieler eine Szenerie-Änderung auch beim zweiten Versuch nicht
  übernehmen, holt sein Spiel den aktuellen Stand genau dieses Objekts vom Host und baut ihn ein –
  sofort, sonst nach 10, 20 und 40 s. Erst wenn das alles nicht hilft, zeigt er „Nicht synchron“
  (und fragt alle 2 Minuten weiter; passt es dann, verschwindet der Hinweis). Kein Neuladen des
  ganzen Parks für ein Objekt (Sync-Grundlage S1, `docs/architecture/SYNC_GRUNDLAGE.md`).
- **Technik:** `sync.lua`: letzter Fehlschlag einer `U`/`D`-Zeile → `sync:heal|<seq>|<gid>|<Fehler>`
  statt `sync:desync`; `healing[gid]`, `healed(entry)` → `sync:healed|<gid>`; `Sync.Expect(gid)`.
  `session.lua`: `Session._OnHeal`, `Session._Ask` (`Session.HEAL_DELAYS` 0/600/1200/2400 Frames,
  danach `Session.HEAL_STUCK` 7200), `Session._HealTick` (eine Nachricht `fix|gid,…` höchstens alle
  30 Frames, ohne Antwort nach `Session.HEAL_WAIT` noch einmal), `Session._Unstuck`. Host:
  `Session._Fix` → `Session._StateLine` (aus `objects`, sonst aus der eigenen Welt über
  `Sync.StateOf`, sonst `D|gid|host|0`), nur an den Fragenden; außerhalb der Grenze `outside|gid`.
  Scheitert beim Host selbst eine Änderung eines Freundes: `Session._HostHeal` (vorher nur `U`
  über `Session._HostRefused`, jetzt auch `D`) – sein Stand geht an alle.
- **Besonderheiten:** Anlass: Runde des Eigners (25.11., 2.3.1) – ein `bObstructed` reichte für
  „nicht synchron“, viermal neu geladen, dann raus. Geprüft: Unit-Tests (Sitzung mit drei Spielern,
  sync.lua mit nachgestellter Welt); in der Testkopie `Sync.Expect` → `sync:healed`. Ein echter
  Fehlschlag im Spiel und zwei PCs offen (Bäume dürfen sich überlappen, ein Hindernis-Fehler ließ
  sich so nicht erzeugen).

### FEAT-086 – Abgleich nach Prüfsummen
- **Status:** Implemented-Untested · **Seit:** 2.4.0 · **Hängt ab von:** FEAT-085, FEAT-084
- **Funktion:** Alle 30 s vergleichen Host und Mitspieler die Szenerie je 64-m-Feld. Weicht ein Feld
  ab, vergleicht der Mitspieler die Objekte darin und holt, was in zwei Runden hintereinander
  abweicht oder fehlt (wie FEAT-085). So wird jede Abweichung gefunden, egal woher sie kommt
  (Sync-Grundlage S2).
- **Technik:** `sync.lua`: `Sync.CellSums`, `Sync.CellList`, `Sync.Settled`, `Sync.IsFenced`;
  Hash je Objekt aus Kennung, Ressource, Ort auf 25 cm, Drehung auf 0,02 (q und −q gleich),
  zwei 19-Bit-Hashes `a:b`, jeder Rechenschritt unter 2^24. `session.lua`: `Session._SumTick`/
  `Session._SumNow` (Host, Nachricht `sum`), `Session._OnSum` (nicht, solange etwas unterwegs ist:
  `Session._Unsettled`), `Session._Cells` (Host, `list`), `Session._OnList`, `Session._Suspect`
  (zweite Runde, höchstens `Session.SUM_ASK` je Runde, nach zwei Abgleichen ohne Erfolg
  `session:sum-ignored`), `Session._Outside`. Größe und Aussehen zählen noch nicht mit.
- **Besonderheiten:** Testkopie (2026-12-03): Die Lua des Spiels rechnet mit 32-Bit-Gleitkomma –
  ein 32-Bit-Hash verlor seine unteren Bits (`tests/test_cell_hash_float32.py`). Park gespeichert
  und über den laufenden Park geladen wie für einen Beitretenden: 868 von 870 Objekten mit gleicher
  Kennung, gleichem Feld und Hash; zwei Bäume an der Grenze wechselten die Seite (P49 nach außen,
  P234 nach innen) – deshalb `Sync.IsFenced` beim Mitspieler und `outside` vom Host. Mit zwei
  PCs ungeprüft.

### FEAT-088 – Zustandsbild vom Host (Pause, Park offen, Pannen, Status, Läden, Uhr, Gäste)
- **Status:** Implemented · **Seit:** 2.4.0 · **Hängt ab von:** FEAT-085
- **Funktion:** Alle 2 s schickt der Host ein Bild seines laufenden Parks: Pause und Tempo, ob
  der Park offen ist, und für jedes Fahrgeschäft Status (offen, zu, Test), Panne und Zustand.
  Das Spiel des Mitspielers gleicht an, was abweicht: Panne beim Host → hier auch; repariert
  der Mechaniker des Hosts → hier repariert. Was der Spieler gerade selbst geändert hat, wartet,
  bis der Host es hat. Park öffnen und schließen geht seit 2.4.0 auch an alle (Replay).
- **Technik:** `state.lua`: `State.Read`, `State.Lines` (`st`, `rs`), `State.ParseHead`,
  `State.ParseRides`, `State.RideSteps`, `State.Apply`, `State.QuietBreakdowns`, `State.Find`.
  Spielaufrufe: `rides:GetAllRides/IsOpen/IsTesting/GetStationsForRide`,
  `ridestation:IsBrokenDown/GetMaintenanceLevel/RequestBreakdown/SetMaintenanceLevel`,
  `attractions:Open/Close/TestAttraction` und `park:SetParkOpenForGuests` über `Replay.Raw` (das
  Original, nicht als Änderung des Spielers erfasst). `session.lua`: `Session._StateTick`,
  `Session._OnState`, `Session._OnRides`, `Session._NoteCommand`, `Session._HeldBack`
  (`Session.STATE_HOLD` 240 Frames), `Session._StateStep`; Pannen nicht öfter als alle
  `State.BREAK_AGAIN` Frames neu. Uhrzeit und Gäste werden nur gemessen (`sync-health`).
- **Besonderheiten:** In der Testkopie (Teetassen, 2026-12-03) jeder Aufruf einzeln geprüft:
  Panne → kaputt, `SetMaintenanceLevel` → repariert und wieder im alten Status, Test über das
  Original ohne `K`-Zeile, Park zu/auf, Pause. Ein Lesen über `attractions:IsOpen` und Nachbarn
  ließ die Testkopie abstürzen – solche Aufrufe nutzt die Mod nicht. Mit Pannen aus in der
  Sandbox wirkt `RequestBreakdown` nicht, Ausschalten repariert alles; daher Häufigkeit 0.
  Bahnen mit mehreren Stationen (Achterbahnen) ungeprüft, nur Teetassen.
- **Phase C (2026-12-04):** Einrichtungen (Läden, Toiletten …) sind im Bild (`fs`):
  offen/zu wie beim Host, geöffnet nur, wo das Spiel es kann (`CanBeOpened`), dieselbe
  Einrichtung nicht öfter als alle 30 s (`State.FacilitySteps`, `State.Facilities`). Die Uhr
  (`State.Clock`: Jahr, Monat, Tag, Anteil des Tages) lässt sich nicht stellen; wer hinterher ist
  (Ladezeit beim Beitreten), läuft eine Tempostufe schneller, bis er auf 0,002 Tage heran ist
  (`State.ClockBehind`, `State.Speed`, ab 0,01 Tage). Die Gästegrenze der Sandbox folgt der
  Gästezahl des Hosts mit einem Zehntel Luft (`State.GuestCap`, `State.SetGuestCap`, höchstens alle
  30 s). Testkopie: Bild mit Uhr und Pizzastand, ein Stand ohne Weg wird nicht erzwungen
  geöffnet (`cannot-open`), Gästegrenze gesetzt und gelesen. Ob die Grenze die Gäste im Park
  wirklich hält, ließ sich im leeren Testpark nicht sehen (alle Gäste vor dem Eingang).
  `api.time.GetTimeScaleRate` ohne Argumente ließ die Testkopie abstürzen – die Mod nutzt es nicht.
  Pools bleiben bei den Ereignissen (kein Pool im Testpark). Feuerwerk und Shows: Aufrufe
  gefunden (`sequence`: `GetAllSequences`, `GetIsTriggerSequenceRunningAndCurrentTime`,
  `PlayTriggerSequence`, `StopTriggerSequence`), aber ohne Show im Testpark nicht prüfbar – nicht
  eingebaut, weil ungeprüfte Spielaufrufe das Spiel beenden können.

### FEAT-250 – Achterbahn live aus dem Streckeneditor
- **Status:** Implemented-Untested · **Seit:** 2.4.0 · **Hängt ab von:** FEAT-072, FEAT-073
- **Funktion:** Solange jemand eine Bahn im Streckeneditor baut, sehen die anderen sie wachsen:
  Hat sie sich geändert, geht sie höchstens alle 5 s als Bauplan raus und wird bei allen
  ausgetauscht. Beim Verlassen des Editors kommt wie bisher die endgültige Fassung.
- **Technik:** `rides.lua`: `liveCheck` (alle 30 Frames, `LIVE_FRAMES` 300) vergleicht den
  Fingerabdruck der Bahn im Editor (`unitPrint`) und legt einen Auftrag mit `live` an; `send`
  sendet `ride|<alt>|<neu>|<datei>|<dlc>|live` und merkt sich den Schlüssel, unter dem die anderen
  sie haben (eine neue Bahn steht sonst doppelt). Host: `forwardRide` mit `|live`, ohne
  Verlaufszeile. Spieler: Scheitert ein `live`-`Y`, nur `sync:ride-live-skip`, kein Neuladen.
- **Besonderheiten:** Testkopie (2026-12-04, Boomerang aus einem Bauplan des Spiels):
  `PlayerInteractionHandler:OpenTrackEditMode(ride)` öffnet den Editor, er hält ohne Ziehen
  keine Vorschau, `SaveBlueprintToFile` geht bei offenem Editor; Live-Fassung und endgültige
  Fassung gingen an einen nachgestellten Spieler, eine `live`-Zeile tauschte die Bahn sauber aus.
  Gebaut wurde dabei kein Stück Strecke (geht nur mit der Maus); mit zwei PCs ungeprüft.

### FEAT-251 – Unbekannte Objekte nicht bauen (Absturzschutz)
- **Status:** Implemented · **Seit:** 2.4.0
- **Funktion:** Baut ein Mitspieler ein Objekt, das dein Spiel nicht kennt (ein Workshop-Teil,
  das du nicht abonniert hast, ein Mod-Objekt), wird es bei dir ausgelassen und einmal gemeldet:
  „Nicht gebaut: ein Objekt, das dein Spiel nicht kennt (Workshop oder Mod?).“ Vorher beendete
  so ein Objekt das Spiel.
- **Technik:** `sync.lua`: `Sync.KnownResource` (`api.entity.FindPrefab` für den Namen oder
  `<Name>_game`, wie `viz.lua`), vor `CreateNewPart` in `applyUpsert`/`applyUpserts`;
  `sync:content-unknown|<gid>|<name>[|again]`. `session.lua`: Hinweis, `diag` an den Host,
  die Prüfsummen holen das Objekt nicht wieder.
- **Besonderheiten:** Testkopie (2026-12-04): eine Szenerie-Zeile mit unbekanntem Namen ließ das
  Spiel abstürzen (Zugriffsfehler in `CreateNewPart`), mit dem Schutz bleibt es stehen. Passt zu
  den Nexus-Meldungen „Absturz beim Platzieren“. Baupläne (`Y`) mit unbekannten Teilen sind
  nicht geprüft.

### FEAT-252 – Pools nach Ort: auf/zu für alle
- **Status:** Implemented · **Seit:** 2.4.0 · **Hängt ab von:** FEAT-088
- **Funktion:** Pool öffnen und schließen kommt bei allen an, in beide Richtungen, und das
  Zustandsbild hält es gleich. Vorher ging es gar nicht raus: Pools haben keine Szenerie-Kennung.
- **Technik:** `sync.lua`: `Sync.EntityToGid` gibt Pools `W<x>_<y>_<z>` (Dezimeter, nur Einträge
  aus `pools:GetAllPools`), `Sync.GidToEntity` findet sie mit einem Dezimeter Spiel; damit
  übersetzt das Replay `pools.SetPoolOpen`. `state.lua`: `State.Pools`, `ps`,
  `State.FacilitySteps(…, "pool")`, Schritt `pool`.
- **Besonderheiten:** Testkopie: kleiner Pool aus dem Bauplan des Spiels, `GetIsPoolOpen`/
  `SetPoolOpen` sicher, Kennung hin und zurück, Schließen über das Bild.

### FEAT-253 – Geländeprüfung je Feld
- **Status:** Implemented-Untested · **Seit:** 2.4.0 · **Hängt ab von:** FEAT-086
- **Funktion:** Jede Minute vergleichen Host und Mitspieler die Geländehöhen in den Feldern des
  Parks. Weicht ein Feld zwei Runden lang um mehr als einen Meter ab, steht es im Log und in der
  Sync-Gesundheit. Angleichen geht nur über „Neu synchronisieren“ (Gelände lässt sich nicht
  stückweise holen).
- **Technik:** `State.TerrainCell` (64 Strahlen je 64-m-Feld mit `voxelterrain:RayCast`),
  `State.TerrainDiffers`; `Session._TerrainTick`, `Session._TerrainJob` (ein Feld pro Frame),
  `Session._OnTerrain`, `ts`, `session:terrain-differ`.
- **Besonderheiten:** Testkopie: Summen zweier Felder, zweimal gelesen gleich. Wasser (Seen) ist
  nicht dabei.

### FEAT-254 – Feuerwerk und Shows für alle
- **Status:** Implemented-Untested · **Seit:** 2.4.0 · **Hängt ab von:** FEAT-088
- **Funktion:** Feuerwerk, Licht- und Effektshows aus dem Sequenzer des Spiels laufen bei allen
  gleich. Läuft beim Host eine Show (per Knopf, zeitgesteuert oder in Schleife), läuft sie bei
  jedem Mitspieler ab derselben Stelle (höchstens 2 s auseinander); endet sie beim Host, endet sie
  überall. Wer eine Show baut oder ändert (Spuren, Effekte, Zeiten, Aktivierung), bei dem geht
  sie an den Host und von dort an alle; der Abspielknopf eines Mitspielers spielt die Show beim
  Host und damit überall.
- **Technik:** `show.lua`: `Show.Sequencers`, `Show.Items` (Text `m:`/`h:`/`t:`/`e:`),
  `Show.Hash`, `Show.Decode`, `Show.Write` (wie der Editor: `AddBlankSequenceItem`,
  `AddEventItem`, Ziele `SetTriggerControlledMoveObject`, `SetSequencerTriggerSequenceMoveObject`,
  `SetSequencerTriggerSettingsMoveObject`), `Show.Running`, `Show.Play`, `Show.Stop`,
  `Show.Wrap` (Abspielknopf des Fensters). `session.lua`: `Session._ShowLines` (`ss` im
  Zustandsbild), `Session._OnShows`, `Session._ShowCompare`, `Session._ShowSend` (`showfix`),
  `Session._OnShow` (`show`, `showset`), `Session._ShowOffer`, `Session._ShowPlay`
  (`showplay`), `Session._ShowPressed`, `Session._ShowTick` (schreibt eine Show nach der
  anderen, nie während einer Vorschau).
- **Besonderheiten:** Testkopie (2026-12-06): Show mit zwei Effekt-Düsen und einem Feuerwerk
  (`DLC1_Firework_Chrysanthemum`) per Skript gebaut, gelesen, auf einem zweiten Sequenzer
  nachgebaut (gleiche Spuren, Dauer, Aktivierung „Schleife, stündlich“), ab 1,5 s abgespielt,
  gestoppt; Abspielknopf des Fensters über die Hülle gesehen. Mit der gebauten Mod (Host in der
  Testkopie): `Show.Items` liest die Show (7 Einträge), `ss` geht ins Bild, die Sitzung schreibt
  sie in einen zweiten Sequenzer (gleicher Fingerabdruck, Ziele trigger-gesteuert), der Abgleich
  spielt ab der Stelle des Hosts und stoppt im zweiten Bild; keine Fehler im Log. Der Sequenzer gibt bei jedem Aufruf
  ein neues Show-Objekt; mit der Objekt-Nummer statt der Teil-Nummer stürzte die Testkopie ab –
  `show.lua` nimmt nur das Show-Objekt. Farbwechsel-Effekte (Typ 5–7) kommen mit der Farbe
  jedes Farbslots und der Überblendung: Testkopie mit Bodenleuchte (`AQ_Lighting_FloorLight_01`),
  Farbwechsel rot mit 2,5 s Überblendung, Wechsel-und-zurück 6 s, Stroboskop 4 an einer zweiten
  Leuchte – auf dem zweiten Sequenzer gleicher Fingerabdruck. Dabei gelernt: Den Typ setzen gibt
  dem Effekt eine neue Nummer (0 → 1), alles danach braucht die neue; die Überblendung von
  Wechsel-und-zurück schneidet das Spiel auf die halbe Dauer, die der Effekt gerade hat (also
  Dauer vorher setzen); ein Farbwechsel auf einem trigger-gesteuerten Ziel beginnt mit allen
  Slots, sonst mit keinem (also Ziele vorher markieren, wie der Editor). Gruppen in einer Spur
  kann der Editor des Spiels in dieser Version nicht anlegen (`AddGroup`/`_AddItem_Group` tun
  nichts, in den Skripten des Spiels gesehen); gibt es doch eine, zählt sie als ausgelassen. Fehlt
  ein Ziel beim Mitspieler, fehlt dessen Effekt (Hinweis „Eine Show kam nicht ganz an“). Mit zwei
  PCs ungeprüft.

### FEAT-255 – Einstellungen im Fenster eines Fahrgeschäfts für alle
- **Status:** Implemented-Untested · **Seit:** 2.4.0 · **Hängt ab von:** FEAT-071
- **Funktion:** Was im Fenster eines Fahrgeschäfts eingestellt wird, gilt für alle: Wartezeiten
  und Abfahrtsregeln, Fast-Pass-Regeln, Service, Reparatur und Generalüberholung anfordern
  (auch wenn ein Mitspieler klickt), Personal automatisch einstellen, Preissperre, Pannen aus,
  bei ebenen Fahrgeschäften Name, Musik, Farben, Muster, Variante und Programm sowie die Farben
  der Plattform; bei Achterbahnen und Schienenbahnen Anzahl der Züge und Wagen, Züge löschen und
  umsortieren, Reibung, Farben, Name, Musik und Runden durch die Station.
- **Technik:** `replay.lua`: `IMMEDIATE_METHODS` (`rides.SetStationLoadRules` mit der
  Regel-Tabelle, `rides.SetStationMergeRules`, `rides.SetCarShowName`, `ridestation.Request…`,
  `ridestation.SetTicketPriceLocked`, `attractions.SetShouldAutoHire`); Token-Aufrufe
  `IMMEDIATE_STATION_TOKEN` (`ridestation.SetBreakdownsDisabledForRideStation` mit `q<gid>`,
  `flatrides.SetRideName`/`SetRideMusic` mit dem neuen Ride-Token `j<gid>`, `TOKEN_TAGS`); im
  Commit aufgezeichnet (`OBJECT_METHODS`): `flatrides.SetFlexiColourForSemanticTag`,
  `SetPatternForSemanticTag`, `SetRideVariant`, `SetRideSequenceOptionElement`,
  `ridestation.SetPlatformMaterialFlexicolourForSemanticTag`. Anfragen sind keine Setter: der
  Host gibt sie weiter, nicht zurück. Achterbahnen: `TRACK_METHODS` – Funktionen von `api.track`
  ohne `self` (`SetNumTrains`, `SetNumCarsPerTrain`, `DeleteTrain`, `ReorderTrain`,
  `SetFrictionMultiplier`, `SetMaterialFlexiColourForTrack` im Commit; `SetRideName`,
  `SetRideMusic`, `SetNumberOfPassesThroughStation` sofort); der Track-Holder geht als Bahn
  (`o<gid>`, nur `F…`, nur mit `rides:IsRide`), der Empfänger holt seinen mit `GetTrackHolder`.
- **Besonderheiten:** Testkopie (2026-12-07): jeder Aufruf wie das Fenster des Spiels, die Mod
  zeichnet ihn auf, die Zeilen als `K` wieder eingespielt – Teetassen: Wartezeit 60 → 33 s,
  Tassenfarbe blau → grün; Achterbahn aus dem Bauplan des Spiels: 7 → 2 Wagen, Streckenfarbe
  grün → rot, Name, Musik. Nur in Unit-Tests: Muster, Variante, Programm, Plattformfarben, Züge
  löschen/umsortieren, Reibung (die Test-Bahn erlaubt nur einen Zug).
  `GetBreakdownsDisabledForRideStation` mit einer Stationsnummer beendete die Testkopie – die Mod
  ruft es nicht. Mit zwei PCs ungeprüft.

### FEAT-256 – Namen, Dienstpläne, Laden-Extras und kleine Fenster für alle
- **Status:** Implemented-Untested · **Seit:** 2.4.0 · **Hängt ab von:** FEAT-071, FEAT-255
- **Funktion:** Was in diesen Fenstern des Spiels geändert wird, gilt für alle: Namen von
  Deko-Objekten, Läden, Einrichtungen, Generatoren und Gebäudegruppen, von Personal und von
  Rettungsschwimmer- und Wachposten; wer welchen Posten bewacht, Orte, die ein Mitarbeiter
  meiden soll, der Dienstplan (Blöcke des Tages, Aufgaben, Pausen, feste Orte, Kopieren und
  Einfügen eines Blocks), Uniformfarben, Personal aus Personalraum oder Werkstatt schicken; im
  Laden alle Preise auf einmal, Priority Pass, wie oft ein Artikel gewählt wird,
  Souvenir-Auslagen, Personal automatisch einstellen, Laden-Radio; Arcade-Automaten
  (Gewinnchance, Spieldauer, Tickets); Aussichtspunkte (Reaktion der Gäste, Radius, Pause);
  Laufzeit und Auslöser animierter Deko; Warteschlangen-Tafeln (Zeit, Name, Einheiten,
  Lauftext); Wasserfarbe, Stärke und Nachtleuchten eines Pools; „Alles reparieren“,
  Fahrgäste aussteigen lassen, Fahrgeschäft neu vermarkten; die Musik-Lautstärke ebener
  Fahrgeschäfte.
- **Technik:** `replay.lua`: weitere `IMMEDIATE_METHODS` (`facilities`, `gameaudio`, `scenery`,
  `scenery_group`, `guests`, `sequence`, `staff`, `pools`, `rides`, `park`), dazu
  `staff.SetFlexiColourForTag` in `OBJECT_METHODS` (im Commit, wie Farben eines Fahrgeschäfts) und
  `flatrides.SetRideMusicVolume` mit dem Ride-Token. Neue Argumentart `p<gid>`: eine Teilnummer
  (`partRef`), beim Empfänger die Teilnummer seines eigenen Objekts. Ein ausgelassenes Objekt
  geht als `_`. `GUARDS` prüft beim Empfänger, dass das Ziel die richtige Art ist (die Prüfungen
  der Spielfenster: `rides:IsQueueTimeSign`, `scenery:IsVistaPointInteraction`,
  `sequence:IsTriggerTargetPropData`, `scenery_group:IsBuildingGroup`); sonst
  `replay:refused|<Aufruf>`, nichts wird aufgerufen. Kopieren und Einfügen eines Dienstplan-Blocks
  gehen in dieser Reihenfolge an alle; das Kopieren ersetzt dort die Zwischenablage des Dienstplans.
- **Besonderheiten:** Nicht dabei: Lautsprecher (Musik über mehrere Systeme mit Commit),
  Billboards, Heizungen, Pumpen, Kameras, Lichtmuster, Hotels, Parkzonen und Dienstplan-Zonen
  (Zonen werden nicht geteilt), eigene Bilder und eigene Musik (Dateien nur auf einem PC).
  Testkopie (2026-12-07, ein PC, nachgestellter Mitspieler): 18 Aufrufe wie aus den Fenstern
  (Namen von Laden und Fels, Personal und Posten, Wachposten, Pause und Aufgabe im Dienstplan,
  gemiedener Ort, alle Preise, Priority Pass, Auto-Einstellen, Laden-Radio, Arcade,
  Aussichtspunkt, Auslöser-Dauer, „Alles reparieren“) aufgezeichnet, zurückgestellt und als `K`
  eingespielt – ohne Fehler; Namen, Dienstplan, Auto-Einstellen, Radio und Aussichtspunkt
  danach wie aufgezeichnet. Die Arcade-Gewinnchance ist mit `GetArcadeMachineChanceData` nicht
  ablesbar (immer `nLuck=100`). Ein Fels als Ziel eines Aussichtspunkt- oder Auslöser-Aufrufs:
  `replay:refused`. Im Spiel offen: Uniformfarben, Souvenir-Auslagen, Warteschlangen-Tafeln,
  Poolfarbe, Gebäudegruppen; zwei PCs.

### FEAT-257 – Einstellungen besonderer Deko und Lautsprecher für alle
- **Status:** Implemented-Untested · **Seit:** 2.4.0 · **Hängt ab von:** FEAT-060, FEAT-256
- **Funktion:** Was in den Fenstern besonderer Deko eingestellt wird, gilt für alle: Heizung an/aus,
  Geschwindigkeit einer Wasserpumpe, Sicherheitskamera an/aus, Bildschirm-Billboard an/aus und
  stumm, Schleife einer animierten Deko, Lichtmuster eines Scheinwerfers, Wartezeit-Tafel an/aus,
  Schrift und verbundene Station, Blickziel eines Aussichtspunkts. Lautsprecher: Art, Musik,
  Lautstärke, Wiederholung, Tonhöhe.
- **Technik:** Die Deko-Einstellungen gehen über ein Bearbeitungs-Objekt des Spiels
  (`EditExistingPart`, `Set…(editObject)`, Commit). Sie stehen darum im Aussehen des Teils
  (`appearance.lua`, Felder `+key=wert`) und reisen mit der `up`/`U`-Zeile; der Empfänger setzt sie
  im selben Edit wie Farben und Schildtext (`applyAppearance`). Welche Werte ein Teil hat, bestimmt
  `kindOf` mit den Prüfungen, mit denen das Spiel das Fenster wählt (`InfoPopUpComponent:`
  `GetInfoPopUpType`, für Deko `IsVistaPointInteraction`, `IsCustomTexturePropData`,
  `IsTriggerTargetPropData`, `IsCustomisableLight`, `IsQueueTimeSign`, `IsPlayerControlledCamera`,
  `IsPathExtraPart` + `pools:IsWaterPump`); die Art gilt je Objektname. Station und Blickziel gehen als
  gid (`Sync.EntityToGid`/`GidToEntity`). Was dieses Spiel nicht anbietet, bleibt
  (`sync:setting-refused|<gid>|<n>`). Lautsprecher sind direkte Aufrufe mit der Teilnummer
  (`replay.lua`, `gameaudio.SetSpeaker…`, Typ-Prüfung `speaker`/`speakerEvent`).
- **Besonderheiten:** Testkopie (2026-12-07, ein PC, nachgestellter Mitspieler): Heizstrahler, Pumpe
  (`WTR_WaterPump` ist ein Weg-Extra vom Typ `ModularScenery`), Kamera, Bildschirm
  (`Facility_BB_Screen_4m`; die Schilder `PC_Signage_Billboard_*` sind keine Bild-Billboards), Tafel,
  Aussichtspunkt, Fisch (`AQ_FishBeastie`, Schleife), Scheinwerfer (`SIS_Spotlight_Lamp`, DLC):
  wie im Fenster geändert, als `up` gesendet, als `U` eines Mitspielers gesetzt und zurückgelesen.
  Die Lichtmuster heißen im Spiel klein geschrieben, „kein Muster“ ist `""` (gesendet `-`).
  Lautstärke eines Lautsprechers aufgezeichnet und eingespielt. Ein Fels mit einer
  Heizungs-Einstellung bleibt unberührt. Nicht dabei: Bild eines Billboards (eigene Bilder sind
  Dateien eines PCs; ob ein fehlendes Bild das Spiel stört, ist ungeprüft), Lautsprecher an
  Billboards, Zeitmaschine, Musik/Lautsprecher/Kameras von Shows, Verbindung von Tafel und Station
  im Spiel (nur Unit-Test). Ein Lautsprecher an einem Sequenzer bekommt die Nachricht an den
  Sequenzer nur beim Ändernden.

### FEAT-258 – Sandkasten-Einstellungen für alle
- **Status:** Implemented-Untested · **Seit:** 2.4.0 · **Hängt ab von:** FEAT-088
- **Funktion:** Die Sandkasten-Einstellungen des Pausenmenüs (Strom, Müll, Wetterfolgen, Bedürfnisse,
  Personal, Geld, Forschung …) sind bei allen die des Hosts. Ändert ein Mitspieler etwas, geht es an
  den Host und von dort an alle.
- **Technik:** `state.lua`: `State.Sandbox` (`ISandboxSettingsManager:GetCurrentSandboxSettings`),
  `SandboxLine` (Zeile `sb` im Zustandsbild), `ParseSandbox`, `SandboxChanges`, `SetSandbox`
  (`SetSandboxSettings`; beim Mitspieler danach `QuietBreakdowns`). `session.lua`: `_OnSandbox`
  folgt dem Host; ein Wert, der sich hier seit dem letzten Bild geändert hat, während der des Hosts
  gleich blieb, ist eine Änderung des Spielers und geht als `sbset` an den Host (`_OnSandboxSet`).
- **Besonderheiten:** Nicht weitergegeben: die Gästegrenze (folgt den Gästen des Hosts, FEAT-088) und
  die einmaligen `…Confirm`-Schalter (Geld setzen, Forschung und Kredite zurücksetzen). Testkopie
  (2026-12-07): Zeile mit 1071 Zeichen, Müll aus und wieder an über `SetSandbox`. Wetter selbst wird
  nicht abgeglichen: Die Wetter-Schnittstelle des Spiels hat keine Funktion, die das aktuelle
  Wetter liest (nur `RegenerateWeather`, Standardwerte, Szenario-Ereignisse).

### FEAT-089 – Abgleich von Fahrgeschäften und Personal
- **Status:** Implemented-Untested · **Seit:** 2.4.0 · **Hängt ab von:** FEAT-088, FEAT-083
- **Funktion:** Fehlt einem Mitspieler ein Fahrgeschäft des Hosts acht Zustandsbilder lang
  (16 s), schickt der Host es ihm noch einmal als Bauplan – nur ihm. Hat ein Mitspieler eins,
  das der Host nicht hat, wird es überall entfernt. Personal: alle 30 s listet der Host seine
  Mitglieder; wer bei beiden war und beim Host fehlt (gekündigt, entlassen), wird beim
  Mitspieler entlassen; eine Einstellung dieser Sitzung, die beim Mitspieler fehlt, kommt noch
  einmal. Nie für das, was der Spieler gerade baut, einstellt oder schickt.
- **Technik:** `Session._RideCompare`, `Session._RideFix` (`ridefix`), `Rides.Resend` (Bauplan mit
  altem Schlüssel `-`, Wasserrutschen mit ihrer Plattform), `Rides.Busy`, `Rides.SentLately`,
  das Ziel gilt zehn Minuten (an alle bekämen andere ein zweites); `Session._CrewTick`
  (`crew`), `Session._OnCrew`, `Session._CrewCompare`, `Session._CrewFix` (`crewfix`),
  `Crew.All`, `Crew.FireHere`, `Crew.Position`, `Session._staffPrefab`. Höchstens zwei Versuche je
  Fahrgeschäft bzw. Mitglied.
- **Besonderheiten:** Testkopie: Bild geht alle 2 s raus, `Rides.Resend` speichert die Teetassen
  und schickt sie (wartet, solange eine Editor-Vorschau offen ist), Mechaniker anheuern, Position,
  entlassen. Mit zwei PCs ungeprüft. Mitglieder, die nur ein Spiel je hatte (z. B. was das Spiel
  selbst erzeugt), bleiben unberührt.

### FEAT-087 – Sync-Gesundheit und Fehler der Mitspieler im Host-Log
- **Status:** Implemented · **Seit:** 2.4.0 · **Hängt ab von:** FEAT-222
- **Funktion:** Jede Minute schreiben Host und Mitspieler eine Zeile, was der Abgleich getan hat.
  Ein Mitspieler schickt seine Sync- und Lua-Fehler, diese Zeile und wie sein voriger Spielstart
  endete (mit Absturz-Notiz) an den Host – nach einer Runde zeigt das Log des Hosts beide Seiten
  (Sync-Grundlage S5). Dazu ein Zähler, wie oft der Editor des Spielers in eine eingebaute fremde
  Änderung lief (S3).
- **Technik:** `Session._HealthLine` → `session:sync-health|…`; `Session._Diag`, `Session._DiagTick`
  (eine `diag`-Nachricht pro Sekunde, höchstens 40 wartend), `Session.DIAG_KINDS`, Guard-Fehler
  über `Session._guard.Init`; `Session._Masked`. Beim Host `session:peer-diag|<Name>|<Text>`.
  DLL: Befehl `lastrun` (`pc2_last_run` in `native/report.cpp`): neuestes Log dieses Ordners außer
  dem eigenen, Ende `clean`/`unloaded`/`abrupt`, Mod-Version, die ersten zwei `exception|`-Zeilen.
  Beim Start fragt die Sitzung danach (`net:ready`), `session:last-run`, an den Host einmal je Host.
  `sync.lua`: `Handlers.Overlap` in den Undo-Hüllen (`PreviewChangeList`, `CommitPreview`,
  `CancelPreview`) → `sync:overlap`.
- **Besonderheiten:** Testkopie: `session:last-run|26 abrupt 2.3.0 -` (der vorige Testlauf wurde
  beendet, ohne Absturz) und `sync-health` jede Minute. Namen gehen nicht mit, nur der Text der
  Fehler; Steam-IDs werden ersetzt.
