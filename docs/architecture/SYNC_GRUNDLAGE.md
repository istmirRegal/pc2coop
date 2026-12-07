# Sync-Grundlage 3 – zuverlässig synchron statt neu laden

Auftrag des Eigners (2026-12-03): Egal, wer was baut oder bedient – es soll auf allen PCs gleich
sein, und das Spiel darf nicht abstürzen. Oberfläche, Markierungen, Lobby sind zweitrangig.
Dieses Dokument hält fest, warum der bisherige Abgleich bricht, was eine Mod überhaupt
gleich halten kann und wie die neue Grundlage aussieht. Stand und Reihenfolge der Umsetzung:
Abschnitt „Phasen“ und `docs/project/ROADMAP.md`.

## 1. Befund

| Quelle | Was | Bedeutung |
|---|---|---|
| Runde des Eigners mit einem Freund (25.11., 2.3.1, Host-Log, 17 min) | Der Freund war fünfmal „nicht mehr synchron“, hat viermal neu geladen und ist dann raus. Ursachen: Bäume außerhalb der Parkgrenze (FEAT-084, behoben) und eine Szenerie-Änderung des Freundes nach seinem Achterbahnbau, die der Host nicht platzieren konnte (`bObstructed`). 29-mal hat die Mod die Vorschau des Spielers angehalten und neu aufgebaut, um fremde Änderungen einzubauen. | Ein Fehlschlag reicht für „nicht synchron“. Neu laden ist der einzige Weg zurück. |
| Nexus-Kommentare (25.11., 2.3.0) | Abstürze „fast jedes Mal, wenn ein Resync passiert“; Abstürze „beim Platzieren, Bestätigen, Kopieren“. | Neu laden ist für Mitspieler riskant; Einbauen fremder Änderungen während eigener Bearbeitung vermutlich auch. |
| GitHub #2 (24.11., 2.3.0, zwei echte PCs) | Weg 2 (Wege, Gelände, ebene Fahrgeschäfte) kam nicht an; ein DLC-Fahrgeschäft ließ den Mitspieler abstürzen; Status von Fahrgeschäften und Personal fehlten; Problembericht verriet den Namen des Mitspielers. | Seit 2.3.1/2.4.0 behoben bzw. gebaut – aber nicht veröffentlicht. |
| GitHub #3, #4 (25.11.) | Stromkabel, Aussehen von Workshop-Teilen. | 2.4.0 gebaut, mit zwei PCs ungeprüft. |
| Testkopie (03.12.) | Park viermal über den laufenden Park neu geladen (2.3.0 und 2.4.0, als Host mit nachgestelltem Spieler): kein Absturz. | Der Resync-Absturz hängt an etwas, das nur beim Mitspieler passiert. Seine Logs fehlen uns. |
| Veröffentlicht | 2.3.0. 2.3.1 und 2.4.0 (Absturz beim Beenden, DLC-Schutz, Restaurant-Absturz, Parkgrenze) liegen nur lokal. | Spieler draußen haben die alten Abstürze. |

## 2. Warum es bricht (Aufbau, nicht einzelne Fehler)

1. **Ein Fehlschlag = ganzer Park neu.** Kann ein Mitspieler eine Änderung nicht übernehmen,
   ist er „nicht synchron“ und muss den ganzen Park neu laden. Das dauert, kann abstürzen und
   erzeugt neue Abweichungen (der Host speichert dafür, das Spiel verschiebt dabei Dinge).
2. **Abweichungen werden nicht gesucht.** Erkannt wird nur, was beim Einbauen scheitert. Was
   still nicht ankommt (Weg 2 in 2.3.0, ein fehlender Aufruf), merkt niemand – bis ein späterer
   Bauschritt daran scheitert, oft weit weg vom eigentlichen Fehler.
3. **Fremde Änderungen mitten in der eigenen Bearbeitung.** Das Spiel kennt nur eine Vorschau
   zur Zeit. Die Mod bricht die des Spielers ab, baut die fremde Änderung ein und stellt seine
   Vorschau wieder her; seine Aufrufe bekommen solange „noch in Prüfung“. Das funktioniert in
   Tests, ist aber die empfindlichste Stelle der Mod.
4. **Drei Wege mit Lücken.** Teile (Weg 1), Editor-Aufrufe (Weg 2), Baupläne (Weg 3). Was keiner
   erfasst (Feuerwerk, Pannen, Bahn im Editor während des Bauens …), fehlt ohne Hinweis.
5. **Diagnose nur beim Host.** Abstürze und Fehler der Mitspieler sehen wir nicht.

## 3. Was eine Mod gleich halten kann

| Art | Beispiele | Möglich |
|---|---|---|
| Gebautes (alles, was gespeichert wird) | Szenerie, Wege, Gelände, Wasser, Fahrgeschäfte, Bahnen, Kabel, Läden | **Exakt gleich.** Ziel: 100 %. |
| Einstellungen und Betrieb | Pause, Tempo, Preise, Öffnen/Schließen/Testbetrieb, Personal (Einstellen, Zonen, Gehalt), Forschung, Kredite | **Gleich**, wenn das Spiel einen Aufruf dafür hat (fast überall). |
| Ereignisse | Panne, Wartung, Feuerwerk/Show starten | **Gleich ausgelöst**, wenn es einen Aufruf gibt; Ablauf danach lokal. |
| Lebende Simulation | einzelne Besucher, Wagen auf der Strecke, Wege des Personals | **Nur angeglichen**, nicht Wagen für Wagen: jeder PC rechnet seinen Park selbst, das Spiel hat keinen gemeinsamen Takt. Angleichen lassen sich Zahlen (Besucher, Geld) und Zustände (Bahn offen, kaputt). |

## 4. Die neue Grundlage – fünf Säulen

**S1 Host ist die Wahrheit, Mitspieler heilen sich selbst.** Es gibt kein „nicht synchron, bitte
neu laden“ mehr. Scheitert eine Änderung beim Mitspieler, fragt er den Host nach dem aktuellen
Stand genau dieses Objekts (`fix|gid`) und baut ihn ein; scheitert das wieder, später noch einmal
(nach 10, 20, 40 s). Was hängen bleibt, zählt als Abweichung (sichtbar, „Neu laden“ nur noch als
freiwilliger Knopf). Ein Fehlschlag hält die Reihe nie mehr an.

**S2 Abgleich nach Prüfsummen (Anti-Entropie).** Alle 30 s schickt der Host je 64-m-Feld des Parks
eine Prüfsumme über seine Objekte. Der Mitspieler rechnet dieselbe über seine. Weicht ein Feld ab,
holt er die Objektliste des Hosts für dieses Feld und gleicht Objekt für Objekt an (anlegen,
verschieben, entfernen) – mit Toleranz, damit Rechen-Rauschen keinen Abgleich auslöst. So wird
jede Abweichung gefunden, egal woher sie kommt. Erst Szenerie (Weg 1), dann Fahrgeschäfte,
Wege, Gelände, sobald es für sie lesbare Zustände gibt.

**S3 Nie in die Hand des Spielers.** Fremde Änderungen werden eingebaut, wenn der eigene Editor
nichts in der Schwebe hat; das Anhalten der Vorschau bleibt nur für das Objekt am Mauszeiger,
und jeder Fall, in dem ein Aufruf des Spielers auf die angehaltene Vorschau trifft, wird gezählt
und geloggt (`sync:overlap`), bis wir wissen, ob er Abstürze macht.

**S4 Lebende Werte als Zustand vom Host.** Statt Ereignisse einzeln zu schicken, sendet der Host
jede Sekunde ein Zustandsbild: Zeit, Pause, Tempo, Geld, Status jedes Fahrgeschäfts (offen, zu,
Test, Panne, Wartung), Preise. Der Mitspieler übernimmt, was abweicht. Besucherzahl wird
angeglichen, falls das Spiel einen Aufruf dafür hat.

**S5 Messbar.** Beide Seiten schreiben eine Sync-Gesundheit ins Log (angewandt, geheilt,
Abweichungen, Prüfsummen-Runden). Ein Mitspieler schickt dem Host seine Fehlerzeilen und den
Absturzhinweis seines letzten Spielstarts; so zeigt das Log des Hosts beide Seiten. Steam-IDs
und Namen sind darin ersetzt.

## 5. Funktionsliste (was gleich sein muss)

Stand 2026-12-03. „Geprüft“ = im Spiel mit nachgestelltem Mitspieler; mit zwei echten PCs ist
außer Szenerie und Bauplan-Bahnen (GitHub #2) nichts bestätigt.

| Bereich | Weg heute | Stand | Prüfsumme (S2) |
|---|---|---|---|
| Szenerie setzen, bewegen, skalieren, löschen | 1 | geprüft, zwei PCs bestätigt | Phase A |
| Workshop-Teile (Farbe, Schild, Größe) | 1 | Test gebaut (#4) | Phase A |
| Wege, Treppen, Warteschlangen | 2 | 2.4.0 lokal geprüft | Phase B |
| Gelände, Wasser, Seen | 2 | Gelände geprüft, Seen ungeprüft | Phase C |
| Pools, Rutschen | 2 / 3 | teilweise | Phase B |
| Ebene Fahrgeschäfte | 2 | geprüft | Phase B |
| Achterbahn fertig gebaut | 3 (Bauplan beim Verlassen des Editors) | zwei PCs bestätigt | Phase B |
| Achterbahn live im Streckeneditor | – | fehlt | – (eigene Phase D) |
| Ein-/Ausgänge, Stationen | 2 | ungeprüft | Phase B |
| Stromkabel | 2 | Test gebaut (#3) | Phase B |
| Personal und Maskottchen einstellen, versetzen, entlassen | eigene Zeilen | Empfang geprüft | Phase B |
| Pause, Tempo | Zustand | geprüft | S4 |
| Preise, Öffnen/Schließen, Kredit, Forschung | 2 | geprüft (Teile) | S4 |
| Status Fahrgeschäft (Test, Panne, Wartung) | Test seit 2.3.1 | teilweise | S4 |
| Feuerwerk, Shows | Zustandsbild + Show als Text (FEAT-254) | Testkopie (ein PC) | S4 |
| Geld, Besucherzahl | Anzeige des Host-Werts | nur Anzeige | S4 |
| Wetter, Tageszeit | – | fehlt | S4 |

## 6. Phasen

| Phase | Inhalt | Fertig, wenn |
|---|---|---|
| **A** | S1 (Selbstheilung, kein automatisches Neuladen), S2 für Szenerie, S5 (Sync-Gesundheit, Fehler und Absturzhinweis des Mitspielers im Host-Log), S3-Zähler | Unit-Tests; in der Testkopie: Prüfsumme gleich nach Speichern/Laden, Heilung mit nachgestelltem Host; Runde mit zwei PCs ohne „nicht synchron“ |
| **B** | S2 für Fahrgeschäfte, Wege, Kabel, Personal; S4 Zustandsbild (Status Fahrgeschäfte, Preise, Zeit, Geld) | Funktionsliste Zeile für Zeile im Spiel geprüft |
| **C** | Gelände und Wasser in S2; Besucherzahl angleichen | dto. |
| **D** | Achterbahn live im Streckeneditor (Zwischenstände als Bauplan oder Geist) | Eigner baut, Freund sieht die Kurven entstehen |

Veröffentlichen entscheidet der Eigner. Empfehlung: nach Phase A und einer Runde mit zwei PCs,
weil draußen noch 2.3.0 mit den alten Abstürzen läuft.

## 7. Stand Phase A (2026-12-03)

| Säule | Gebaut | Geprüft |
|---|---|---|
| S1 Selbstheilung | FEAT-085: `heal`/`fix`/`healed`, Wiederholungen 0/10/20/40 s, dann „nicht synchron“ mit Nachfragen alle 2 min; Host nimmt auch gescheiterte Löschungen zurück | Unit-Tests; Testkopie: `Sync.Expect` → `healed`. Echter Fehlschlag und zwei PCs offen |
| S2 Prüfsummen (Szenerie) | FEAT-086: `sum`/`cells`/`list`/`outside`, 64-m-Felder, Hash grob (25 cm, 0,02), nur nach zwei Runden, höchstens 64 Objekte je Runde, nach zwei Abgleichen Ruhe | Unit-Tests, Float32-Nachbildung; Testkopie: nach Speichern/Laden 868/870 gleich, Rest Grenzbäume (abgefangen). Reparatur im Spiel und zwei PCs offen |
| S3 Nie in die Hand | nur der Zähler `sync:overlap` (FEAT-087) | Unit-Tests |
| S5 Messbar | FEAT-087: `sync-health`, `diag` → `peer-diag`, DLL `lastrun` | Testkopie: `last-run`, `sync-health` |

Gefunden dabei: Die Lua des Spiels rechnet mit 32-Bit-Gleitkommazahlen (24 Bit Mantisse). Alles,
was auf zwei PCs gleich gerechnet werden muss, bleibt unter 2^24 (siehe FEAT-086).

Noch nicht in Phase A: Größe und Aussehen in der Prüfsumme; Neuladen nach einer hängenden
Verbindung (`selfStalled`, `resync` vom Host) – das könnte S2 künftig ersetzen.

## 8. Stand Phase B (2026-12-03)

| Teil | Gebaut | Geprüft |
|---|---|---|
| S4 Zustandsbild | FEAT-088: `st`/`rs` alle 2 s – Pause, Tempo, Park offen, je Fahrgeschäft Status, Panne, Zustand; Uhrzeit und Gäste gemessen | Unit-Tests; Testkopie: jeder Aufruf an Teetassen, Bild geht raus |
| S2 Fahrgeschäfte | FEAT-089: fehlt/zu viel nach 16 s → Host schickt seins nur dem Spieler oder entfernt es | Unit-Tests; Testkopie: Bauplan wird neu gespeichert und gesendet |
| S2 Personal | FEAT-089: `crew` alle 30 s, entlassen/neu schicken | Unit-Tests; Testkopie: anheuern, Position, entlassen |
| Wiederverbinden | FEAT-049: „geladen“ wiederholen, Hallo nach 10 s Stille | Fuzz-Test (gutes Netz, schlechtes WLAN, Ausfälle) |

Offen für Phase C: Feuerwerk und Shows (Aufrufe `sequence:PlayTriggerSequence` gefunden, nicht
geprüft), Uhrzeit angleichen (nur gemessen), Gästezahl (nur gemessen), Läden und Pools im Bild
(heute nur über Ereignisse), Gelände und Wasser in den Prüfsummen. Achterbahn live im
Streckeneditor bleibt Phase D.

## 9. Stand Phase C (2026-12-04)

| Teil | Gebaut | Geprüft |
|---|---|---|
| Läden und Einrichtungen | im Bild (`fs`), offen/zu wie beim Host, nur wo es geht | Unit-Tests; Testkopie mit Pizzastand |
| Uhrzeit | nicht stellbar: wer hinterher ist, läuft eine Stufe schneller, bis er nah ist | Unit-Tests; Testkopie liest die Uhr |
| Gäste | Gästegrenze folgt dem Host (mit Luft) | Unit-Tests; Testkopie setzt die Grenze. Wirkung auf Gäste im Park ungeprüft |
| Feuerwerk, Shows | **nicht gebaut** – Aufrufe gefunden, ohne Show im Testpark nicht prüfbar | – |
| Pools | weiter über Ereignisse (`SetPoolOpen`) | – |

Gelände und Wasser in den Prüfsummen sind nicht begonnen: Ihr Zustand ist im Spiel als Voxel
bzw. Volumen gespeichert, ein Lese-Aufruf dafür ist nicht gefunden.

## 10. Stand Phase D (2026-12-04)

| Teil | Gebaut | Geprüft |
|---|---|---|
| Achterbahn live | FEAT-250: Bahn im Editor geht höchstens alle 5 s raus, wenn sie sich ändert | Unit-Tests; Testkopie: Editor offen, Live- und End-Fassung gesendet, Live-Zeile eingebaut. Kein Streckenstück gebaut, zwei PCs offen |
| Absturzschutz | FEAT-251: unbekannte Objektnamen werden nicht gebaut | Unit-Tests; Testkopie: vorher Absturz, jetzt Hinweis |
| Pools | FEAT-252: nach Ort benannt, auf/zu für alle, im Bild | Unit-Tests; Testkopie mit Pool aus Spiel-Bauplan |
| Gelände | FEAT-253: Höhensummen je Feld, nur Meldung | Unit-Tests; Testkopie liest Summen |
| Feuerwerk, Shows | **nicht gebaut** | Testkopie: Sequenzer (`FWK_Prop_Sequencer`) lässt sich setzen und kommt als Szenerie an; `GetIsTriggerSequenceRunningAndCurrentTime` auf einem leeren Sequenzer beendete das Spiel. Die programmierte Show selbst wird nicht übertragen (eigene Bearbeitung im Sequenzer) |

## 11. Feuerwerk und Shows (2026-12-06, FEAT-254)

Feuerwerk, Licht- und Animationsshows laufen in Planet Coaster 2 über einen Sequenzer
(`FWK_Prop_Sequencer`). Feuerwerke sind Szenerie-Teile `DLC1_Firework_…` (85 Stück, Grundspiel
und PDLC4) mit der Vorlage `…_game`; sie kommen als gewöhnliche Szenerie an (der Absturzschutz
FEAT-251 kennt sie).

**Gebaut (zweiter Teil des Tages):** Das Ablauf-Objekt kommt aus
`sequence:GetSequencerTriggerSequence(<Teil-Nummer>)` – so holen es das Fenster des Sequenzers und
der Editor (entpackte Skripte des Spiels: `DisplaySequencerInfoPopUpGameface`,
`GamefaceBaseAdvancedTriggerUIMode`). Damit sind sicher (Testkopie): Zustand und Zeit
(`GetIsTriggerSequenceRunningAndCurrentTime`), Dauer, `PlayTriggerSequence(show, <Startzeit>, true)`,
`StopTriggerSequence`, die Spuren und Effekte lesen (`CountItems`, `GetSequenceItemFromIndex`,
`GetSequenceItems`, `GetEventItemFromIndex`, `GetEvent…WithItemID`), eine Show nachbauen
(`ClearItems`, `AddBlankSequenceItem`, `AddEventItem`, `SetEvent…WithItemID`,
`SetSequenceItemWithItemID`) und über `EditExistingPart` + `SetSequencerTriggerSequenceMoveObject`
bzw. `SetSequencerTriggerSettingsMoveObject` festschreiben. `show.lua` und das Zustandsbild (`ss`)
setzen das um: laufende Shows starten beim Mitspieler ab der Stelle des Hosts, geänderte Shows
gehen als Text hin und her (`showfix`, `show`, `showset`), der Abspielknopf geht an den Host
(`showplay`). Farbwechsel-Effekte kommen mit Farbslots und Überblendung
(`SetupFlexiColourEvent`, `SetEventColourWithItemID`, `SetEventFadeToColour`). Gruppen in Spuren
kann der Editor dieser Spielversion nicht anlegen (seine Gruppen-Funktionen sind leer).

Forschungsstand davor (Vormittag):

| Frage | Ergebnis |
|---|---|
| Kommt der Sequenzer bei den anderen an? | Ja, als gewöhnliches Szenerie-Objekt (`U`). |
| Kommt die programmierte Show mit? | Nein. Sie steckt in den Daten des Sequenzers und wird im Sequenzer-Editor (`gamefaceadvancedtriggersequenceruimode`, `_CommitChanges`) bearbeitet; die Mod überträgt diese Daten nicht. Eine Show, die schon im Park war, als ein Freund beitrat, hat er (Park-Übertragung). Nach einer Änderung bringt „Neu synchronisieren“ sie. |
| Wann läuft eine Show? | Nach den Einstellungen im Fenster des Sequenzers (`ActivationPlayEverySeconds`, feste Zeiten, Monate) oder per Knopf. Zeitgesteuerte Shows laufen auf jedem Spiel selbst; die Uhr holt seit Phase C auf (FEAT-088), damit sie etwa gleichzeitig starten. |
| Abspielknopf | `displaysequencerinfopopupgameface.PlayTriggerSequence` (Fenster über `InfoPopUpComponent:CreateAndOpenInfoPopUpForEntity`). Beim Drücken rief es `sequence:StopTriggerSequence(<Ablauf-Objekt>)` – ein internes Objekt, keine Sequenzer-Nummer. Wird nicht übertragen. |
| Zustand lesen | `sequence:GetAllSequences()` liefert die Sequenzer-Nummern, `GetPartID` ist sicher. `GetIsTriggerSequenceRunningAndCurrentTime` und `GetDurationOfSequence` mit einer Sequenzer-Nummer beendeten die Testkopie – mit leerem Sequenzer und mit dem programmierten der Luftschleuse (Bauplan `Blueprints_SciFi_Airlock` des Spiels). Woher das Ablauf-Objekt kommt, ist nicht gefunden. |

Die Abstürze kamen also von der falschen Nummer (Objekt- statt Teil-Nummer, und ohne das
Show-Objekt dazwischen), nicht vom Lesen an sich. Ein weiterer Absturz der Testkopie kam von
einem eigenen Probe-Skript: `EditExistingPart` mit einem Teil, das nicht platziert wurde –
`show.lua` prüft jedes Teil direkt vor dem Bearbeiten.

Gelernt: Unbekannte Namen beenden das Spiel in `CreateNewPart`; Lese-Aufrufe ohne passende
Argumente (`api.time.GetTimeScaleRate()`, Sequenz-Zustand eines leeren Sequenzers,
`attractions:IsOpen` und Nachbarn) ebenso. Jeder neue Aufruf wird deshalb einzeln in der
Testkopie geprüft, bevor die Mod ihn benutzt.

## 12. Was noch nicht geteilt wird – Prüfung der Spielfenster (2026-12-07)

Vorgehen: 296 Fenster- und Hilfsskripte des Spiels entpackt und dekompiliert (nur Forschung,
nichts davon im Repository), jeder Aufruf `<Schnittstelle>:<Funktion>`, der etwas ändert,
gesammelt und mit dem verglichen, was die Mod weitergibt (Replay-Listen, Zustandsbild,
`show.lua`, Personal, Bahnen, Szenerie). Zwei Funde dazu: Die Einstellungen im Fenster eines
Fahrgeschäfts laufen über Lua-Datastore-Komponenten des Spiels (z. B. Wartezeiten über
`rides:SetStationLoadRules`), und die Bahn-Suche in `rides.lua` vergleicht nur Ort und Größe –
Züge und Farben einer Bahn fallen ihr nicht auf. Nichts davon ist als Absturzursache bekannt;
die Folge ist, dass nur der Ändernde die Änderung sieht („Neu synchronisieren“ holt den Stand
des Hosts).

| Bereich | Funktionen des Spiels (Beispiele) | Möglicher Weg |
|---|---|---|
| Fahrgeschäft: Betrieb | `rides:SetStationLoadRules`, `rides:SetStationMergeRules`, Züge über `api.track` (`SetNumTrains`, `SetNumCarsPerTrain`, `DeleteTrain`, `ReorderTrain`, `SetFrictionMultiplier`), Tempo über die Datastore-Komponente | **gebaut (FEAT-255, 2026-12-07)** |
| Fahrgeschäft: Aussehen, Musik | `flatrides:SetFlexiColourForSemanticTag`, `SetPatternForSemanticTag`, `SetRideVariant`, `SetCustomTexture`, `SetRideMusic`, `api.track` `SetMaterialFlexiColourForTrack`, `ridestation:SetPlatformMaterialFlexicolourForSemanticTag` | **gebaut (FEAT-255, 2026-12-07)** |
| Wartung durch Mitspieler | `ridestation:RequestRepair`/`RequestService`/`RequestRefurbishment`/`RequestCancel…`, `SetBreakdownsDisabledForRideStation`, `SetTicketPriceLocked`, `attractions:SetShouldAutoHire`, Generatoren über `infrastructure:Request…` | **gebaut (FEAT-255, 2026-12-07)** |
| Namen | `flatrides:SetRideName`, `scenery:OverridePropName`, `scenery_group:SetGroupName`, `staff:SetStaffUIName`, `staff:SetPostName` | **gebaut (FEAT-256, 2026-12-07)**; offen: `flumes:SetFlumePlatformName` (Plattform-Nummer ungeprüft), `park:SetParkZoneName_PlayerOverride` (Zonen werden nicht geteilt), `pools:SetPoolDesignerOverrideName` (nur Debug) |
| Personal | `staff:Schedule…` (Dienstplan, feste Orte), `SetLifeguardAssignedPost`, `SetSecurityAssignedPost`, `BlacklistLocation`, `SetFlexiColourForTag`, `facilities:EjectStaffMemberFrom…` | **gebaut (FEAT-256, 2026-12-07)**; offen: `ScheduleSetParkZone` (Zonen) |
| Läden, Hotels | `facilities:SetAllShopItemPrice`, `SetPriorityPassSold`, `SetWeightedShopItemProbabilityWeight`, Souvenir-Auslagen, `SetShouldAutoHire`, `park:SetArcadeMachine…`, `gameaudio:SetShopRadioEnabled` | **gebaut (FEAT-256, 2026-12-07)**; offen: Hotels (`park:…_MoveObject`), Werbetafeln für Ziele (`scenery_signage:SetGuestDestinationAdvertDestinations`) |
| Szenerie-Einstellungen | Lautsprecher (`gameaudio:SetSpeaker…`), Billboards (`scenery:SetCustomTexture_On`, `SetBillboardIsOn`, `SetBillboardMuted`), animierte Szenerie (`sequence:SetTriggerType`, `SetLoopAnim`, `SetTriggerDurationPart`), `scenery:SetHeaterIsOn`, `SetWaterPumpSpeed`, `SetSecurityCameraIsOn`, `SetLightCookieName`, Aussichtspunkte, Zeitmaschine (`sequence:SetRideCam…`), Musik, Lautsprecher und Kameras von Shows | **gebaut (FEAT-257, 2026-12-07)**: Heizung, Pumpe, Kamera, Billboard an/stumm, Schleife, Lichtmuster als Teile-Daten (Aussehen), Lautsprecher per Replay; offen: Bild eines Billboards, Lautsprecher an Billboards, Zeitmaschine, Musik/Lautsprecher/Kameras von Shows |
| Kleinere Fenster | Warteschlangen-Tafeln (`rides:SetQueueTimeSignShow…`, `…ScrollText`), Pool-Wasserfarbe (`pools:SetPoolWaterColourData`), Aussichtspunkte (`guests:SetVistaPointGuestReaction`, `SetReactionPoint…`), animierte Deko (`sequence:SetTriggerDurationPart`, `SetTriggerType`) | **gebaut (FEAT-256, 2026-12-07)**; Tafel an/aus, Schrift, Station, Schleife und Blickziel seit FEAT-257; offen: Parkzonen-Symbol |
| Sandkasten-Einstellungen in der Sitzung | `managers.sandboxsettingsmanager` (Strom, Müll, Wetterfolgen, Geld, Forschung, Personal …) | **gebaut (FEAT-258, 2026-12-07)**: Zeile `sb` im Zustandsbild, Änderung eines Mitspielers geht über den Host (`sbset`) |
| Park-Aktionen | `park:RepairAllVandalisedItems`, `rides:PurgeAllRideGuests`, `rides:Rebrand` | **gebaut (FEAT-256, 2026-12-07)**; offen: `park:RepairVandalisedItem` (über ein Bearbeitungs-Objekt), `FillBin`; `guests:EjectGuestsFromPark` bleibt lokal (Gäste rechnet jeder PC selbst) |
| Wetter | keine Lese-Funktion für das aktuelle Wetter gefunden | geprüft (2026-12-07): die Wetter-Schnittstelle hat keine Lese-Funktion (nur `RegenerateWeather`, Standardwerte, Szenario-Ereignisse) – nicht abgleichbar; die Wetterfolgen gehen mit den Sandkasten-Einstellungen |

Bewusst lokal: Kamera, Werkzeug-Einstellungen (Pinsel, Raster), Fotomodus, Heatmaps,
Hervorhebungen, einzelne Gäste. Jede neue Funktion wird vor dem Einbau in der Testkopie
einzeln geprüft (Argumente: Objekt-, Teil- oder Stationsnummer).
