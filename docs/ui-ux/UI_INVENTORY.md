# UI-Inventar

Jeder Ort, an dem der Spieler etwas von PC2Coop sieht oder bedient. Stand 1.13.0.
Darstellung: `probe/PC2CoopProbe/ui/UIGameface/js/pc2coop/CoopLayer.js` (Komponenten siehe
`docs/ui-ux/COMPONENTS.md`). Ein Klick schickt `request(<aktion>, <arg>)` →
`Engine.sendEvent('PC2Coop_Request', 'n|aktion|arg')` → Aktionstabelle in
`probe/PC2CoopProbe/Main/pc2coop/ui.lua` (`Ui._Request`).

**Regel:** Wer ein Bedienelement hinzufügt, ändert oder entfernt, trägt es hier ein
(und die Aktion in die Tabelle am Ende). `tools/check_docs.py` prüft, dass jede Aktion aus
`ui.lua` hier steht.

## 1. Einstiege in das Multiplayer-Fenster

| Ort | Element | Wann sichtbar | Aktion | FEAT |
|---|---|---|---|---|
| Hauptmenü, Reiter „Spielen“ | Kachel „Multiplayer“ neben Karriere (`patchStartTabClass`); Beschreibung mit Zustand („Sitzung offen · 2/8“, „<Freund> hat eine Sitzung – beitreten“, ohne Steam-Verbindung „Gerade nicht verfügbar – <Grund>“); öffnet die Multiplayer-Seite (auch ohne Steam: dort steht, was hilft) | immer | `open` | FEAT-113, FEAT-119 |
| Hauptmenü, jede Seite | Sitzungszeile (`MiniLobby`) in der oberen Leiste links neben den Knöpfen des Spiels: Avatare, Zustand, „Öffnen“, „Beenden“/„Verlassen“ (bei wenig Platz nur „Öffnen“) | in einer Sitzung, Seite nicht offen | `open`, `leave` | FEAT-034 |
| Park, Knopfspalte des Spiels links oben | runder Knopf „Multiplayer“ unter den Benachrichtigungen (Spiel-`ManagementMenuButton`, `patchManagementMenu`, ADR-021); gedrückt, solange das Fenster offen ist; das Fenster klappt direkt darunter aus | im Park | `open`/`close` | FEAT-120 |
| (entfernt) Bauleiste unten | Reiter „Multiplayer“ rechts neben der Leiste (ADR-007): seit P6 weg, die Leiste war unsymmetrisch | – | – | FEAT-111 |
| Park, Pausemenü (Esc) | Eintrag „Multiplayer“ (`patchMenuClass`); in einer Sitzung dazu „Sitzung verlassen“/„Sitzung beenden“ | im Park | `open`, `leave` | FEAT-112, FEAT-042 |
| Tastatur | **F7** öffnet/schließt das Fenster (`key:menu` → `Ui.Toggle`) | überall | – | FEAT-114 |
| Tastatur | **Enter** öffnet die Chat-Eingabe unten links (`key:chat` → `Ui.ChatKey`) | im Park, Fenster zu, kein Textfeld des Spiels aktiv | `chatinput` | FEAT-116 |
| Tastatur | **F8** Entwickler-Dialog (Spiel-Dialog, `menu.lua`) | nur mit Dev-Flag (`pc2coop-dev.flag`), im Park | – | FEAT-115 |

## 2. Multiplayer-Fenster (`Lobby`)

**Im Park** (UX-Overhaul P2, TP-11): Fenster im Look der Spiel-Fenster am **linken Rand**
(`renderParkPanel`: Klassen `Panel_*`, `TabBar_*`, Spiel-`Tab` und `CloseButton`), 23.5 rem breit,
ab 7.6 rem von oben, Inhalt 26 rem hoch mit Scrollen. **Nicht modal:** kein abgedunkelter Hintergrund,
Bauen geht weiter; der Chat-Bereich rückt rechts daneben.
- Kopf: Symbol, Titel („Multiplayer“ / „Deine Sitzung“ / „Sitzung von <Host>“), Schließen-X (`close`, Esc).
- Reiter (`paneltab`, Symbol mit Tooltip): **Spieler · Planen · Verlauf · Einstellungen**; ohne Sitzung
  nur „Spieler“ mit „Sitzung starten“ (`host`).
- Fuß: Status-Punkt + Statustext, darunter:

| Knopf | Wann | Aktion |
|---|---|---|
| „Besuchen“ | im Park, nicht im Besuch | `visitor` 1 |
| „Neu synchronisieren“ | Gast mit Desync | `resync` |
| „Beenden“ (Host) / „Verlassen“ (Gast) | in Sitzung | `leave` |

**Im Hauptmenü** (UX-Overhaul P3): die Multiplayer-Seite (2.6). Der zentrierte Kasten (66 × 39 rem)
mit drei Spalten (2.1a) ist nur noch Rückfall, wenn die Seite nicht angelegt werden kann. Fuß:
„Sitzung starten“ (`host`), „Steam-Overlay“ (`invite_overlay`), „Beenden“/„Verlassen“ (`leave`),
„Schließen“ (`close`, auch Esc).

### 2.1 Spieler (Park)

| Abschnitt | Elemente | Aktionen | FEAT |
|---|---|---|---|
| „Möchte beitreten“ | Name + „Zulassen“/„Ablehnen“ (nur Host, nur bei Anfragen) | `approve`, `deny` | FEAT-027 |
| „Spieler n / 8“ | Zeile: Profilbild, Name, Krone (Host), Tätigkeit, Hinweis bei fehlenden Inhalten; runde Icon-Knöpfe „Hinbringen“ (`takemeto`) und „Folgen“ (`eye`, an = du folgst) | `jump`, `follow` | FEAT-043, FEAT-096, FEAT-097 |
| „+ Einladen“ | klappt „Freunde einladen“ auf: Freunde mit Status, „Einladen“/„Eingeladen“; „Steam-Overlay“ | `invite`, `invite_overlay` | FEAT-023 |

### 2.1a Hauptmenü (drei Spalten)

| Spalte | Abschnitt | Elemente | Aktionen | FEAT |
|---|---|---|---|---|
| links | „Möchte beitreten“ | Name + „Zulassen“/„Ablehnen“ (nur Host, nur bei Anfragen) | `approve`, `deny` | FEAT-027 |
| links | „Spieler“ | Profilbild, Name, Krone (Host), Aktivität, Farbe; „Hinbringen“, „Folgen“/„Nicht folgen“; freie Plätze bis 8 | `jump`, `follow` | FEAT-043, FEAT-096, FEAT-097 |
| Mitte | „Wo spielen wir?“ (Menü, Host) | „Öffne einen Park – alle kommen mit.“; Knöpfe „Sandbox“, „Franchise“ (Spielseiten) | `choose` (franchise) | FEAT-119 |
| Mitte | „Inhalte“ | DLC-Vergleich; Host: „Nur gemeinsame Inhalte“/„Alle Inhalte erlauben“ | `guard` | FEAT-037, FEAT-038 |
| rechts | „Chat“ | Nachrichten, Eingabe „Nachricht an alle“ (Enter sendet) | `chat` | FEAT-035 |
| rechts | „Freunde einladen“ / „Steam-Freunde“ | Freunde mit Status; „Einladen“/„Eingeladen“ (in Sitzung) oder „Beitreten“ (Freund hat Lobby) | `invite`, `join_friend` | FEAT-023, FEAT-024 |

### 2.6 Multiplayer-Seite im Hauptmenü (`MultiplayerPage`, P3)

Eigene Seite im Rahmen des Spiels (Kopf „MULTIPLAYER“, Brotkrumen „‹ Hauptmenü · Multiplayer“,
Esc zurück, schließt das Fenster). Titel, ein Satz, zwei bis drei Spalten:

| Spalte | Elemente | Aktionen | FEAT |
|---|---|---|---|
| „Spieler n / 8“ | acht Plätze: Spieler (Profilbild, Name, Krone, Tätigkeit oder fehlende Inhalte), Beitrittsanfragen als wartende Karte „<Name> möchte beitreten“ mit Icon-Knöpfen Haken (Zulassen) und X (Ablehnen), eingeladene Freunde blass „eingeladen“, nach 2 Minuten „keine Antwort“ mit Icon-Knopf „Noch einmal einladen“, freie Plätze „+ Einladen“; Fuß: Zustand (dreht sich, solange etwas läuft), „Sitzung starten“ (bis Steam antwortet gesperrt als „Startet …“) bzw. „Steam-Overlay“, „Beenden“/„Verlassen“. Während eines Beitritts stehen hier die vier Schritte (`joinSteps`) | `approve`, `deny`, `host`, `invite`, `invite_overlay`, `leave`, `cancel_join` | FEAT-119, FEAT-027, FEAT-023, FEAT-031 |
| rechts | ohne Sitzung „Steam-Freunde“ (Sitzung zuerst, dann PC2, online; „Beitreten“; nur wer online ist, sonst „Gerade ist keiner deiner Steam-Freunde online.“); nach „+ Einladen“ „Freund einladen“ mit „Einladen“/„Eingeladen“ (Tooltip: wann wieder), „Steam-Overlay“, „Fertig“; sonst „Chat“ mit Eingabe „Nachricht“. Ohne Steam-Verbindung steht im Spieler-Kasten der Grund und was hilft (`NET_PROBLEM`) | `join_friend`, `invite`, `invite_overlay`, `chat` | FEAT-024, FEAT-023, FEAT-035 |
| Host in der Lobby | Kacheln des Spiels (`FrontEndTileButton`) „Sandbox“ (öffnet die Sandbox-Seite des Spiels) und „Franchise“ (wie die Kachel des Spiels) | `choose` (franchise) | FEAT-119 |

### 2.2 Besuchen (Reiter entfallen, P2)

Besuchen ist eine Aktion (TP-23): Knopf „Besuchen“ im Fuß des Fensters. Die Fahrgeschäfte-Liste
öffnet im Besuch die Taste F (§4), „Testfahrt mit allen“ im Markieren-Radialmenü, die Ich-Sicht
wechselt man im Besuch mit V. Der Knopf in der Bauleiste neben „Multiplayer“ wurde verworfen: Bei
UI-Skalierung 1.0 verdeckte er die Icon-Knöpfe am Ende der Bauleiste des Spiels.

### 2.3 Planen

| Bereich | Elemente | Aktionen | FEAT |
|---|---|---|---|
| „Brett des Parks“ (Info-Icon: auch als Marker im Park) | Einträge als Zeilen mit Typ-Icon (Aufgabe `clipboard`, Baugebiet `flag`, Vorschlag `thoughts`, Kommentar `pinActive`, Treffpunkt `marker`), Titel, Art · von · → Zuständig, Stimmen, Notiz; runde Icon-Knöpfe: Haken (Erledigt/Wieder offen, seit 2.4.0 bei allen Arten), „Ändern“ (`edit`, seit 2.4.0: Titel und Notiz in der Zeile, „Abbrechen“/„Speichern“), Daumen hoch/runter, Zuständig wechseln (offene Aufgaben, Baugebiete), „Hinbringen“, Löschen | `board_done`, `board_edit`, `board_edit_end`, `board_vote`, `board_assign`, `goto`, `board_del` | FEAT-130–136 |
| „+ Neuer Eintrag“ → „Neuer Eintrag“ | Auswahl (`ListStepperRow`) „Art“, Titel, Notiz, Auswahl „Zuständig“ (alle, Spieler), Auswahl „Größe“ 10/20/40 m, „Hinzufügen“, „Abbrechen“; Ort = letzte Markierung oder Bildmitte; öffnet sich auch nach einer Brett-Aktion im Radialmenü | `board_add` | FEAT-130–134 |

### 2.4 Verlauf

| Abschnitt | Elemente | Aktionen | FEAT |
|---|---|---|---|
| „Meldungen des Parks“ | Zeilen mit Icon, Text, Icon-Knöpfen „Hinbringen“ und „Ausblenden“ (nur auf diesem PC) | `goto` | FEAT-140 |
| „Sicherungspunkte“ (Info-Icon: was Zurückholen bedeutet) | Liste oder „Noch keiner.“; Host: „Zurückholen…“ (fragt erst, `RestoreConfirm`), „Sicherungspunkt erstellen“ | `restore`, `checkpoint` | FEAT-141 |
| „Verlauf der Sitzung“ | Feed, auch „Seit deinem letzten Besuch: …“ (kommt beim Beitritt einmal als Meldung) | – | FEAT-044, FEAT-139 |

### 2.5 Einstellungen

| Abschnitt | Elemente | Aktionen | FEAT |
|---|---|---|---|
| „Für dich“ (nur auf deinem PC) | Schalter (`ToggleRow`) „Mitspieler in der Welt zeigen“; Tooltip: Name, Blickrichtung, gehaltenes Objekt, Sperr-Färbung. Schalter „Chat unten links einblenden“ (TP-32, seit 2.0.0; aus: keine einblendenden Zeilen, Enter zeigt den Verlauf trotzdem). Knopf „Problembericht erstellen“ mit Stand daneben (seit 2.1.0; im Hauptmenü auch unten auf der Seite „Multiplayer“) | `labels`, `chatlines`, `report` | FEAT-091, FEAT-122, FEAT-223 |
| „Inhalte“ | nur mit Mitspielern: DLC-Vergleich; Host: Schalter „Nur gemeinsame Inhalte“ | `guard` | FEAT-037, FEAT-038 |
| „Wettbewerb“ | Host: Thema, Bauduell/Koop gegen die Uhr je 15/30/60 Min.; laufend: Uhr, Bewertung Gestaltung/Technik 1–5, Ergebnis; Host: „Zeit beenden, bewerten“/„Bewertung abschließen“/„Wettbewerb schließen“ | `comp_start`, `comp_rate`, `comp_next`, `goto` | FEAT-145–147 |
| „Regeln dieser Sitzung“, Info-Icon mit der Rolle im Tooltip | Auswahl (`ListStepperRow`) „Schnellwahl“ Locker/Geordnet/Nur bauen (+ „Eigene“), „Spieltempo und Pause“ alle/nur der Host, „Fremde Bauten abreißen“ erlaubt/erst fragen; Schalter „Besucher-Modus“; Erklärung je Zeile im Tooltip; Mitspieler: gesperrt, Tooltip „Nur der Host ändert Regeln.“ | `rule_preset`, `rule` | FEAT-142–144 |
| Fuß | „Beenden“ (Host, Tooltip: endet für alle) mit Nachfrage „Für alle beenden?“, solange noch jemand da ist; „Verlassen“ (Tooltip: Park läuft beim Host weiter) | `leave` | FEAT-042, FEAT-144 |

## 3. Im Park ohne Fenster (HUD-Ebene)

| Element | Ort | Wann | Bedienung | FEAT |
|---|---|---|---|---|
| Sitzungs-Cluster (`PlayerBar`): Avatar, Name, Krone, Zustands-Icon; Tätigkeit und „Klicken zum Folgen“ im Tooltip; einmal 5 s „Alle sind da“, wenn niemand mehr lädt; darunter die Wettbewerbs-Uhr | oben rechts, ab 4.2 rem; ist rechts ein Fenster des Spiels offen (Werkzeug, Info), links daneben (`trackRightPanels`) | in Sitzung im Park; beim Mitfahren nur Avatare | Klick auf Mitspieler = folgen | FEAT-090, FEAT-096 |
| Verbindungs-Pille (`ConnectionPill`): „Keine Verbindung zum Host · m:ss“ + „Verlassen“; „Verbindung wieder da“ (grün, 3 s); „Nicht synchron: …“ + „Neu synchronisieren“; „<Host> wählt im Hauptmenü einen Park“ + „Ins Hauptmenü“ | oben Mitte, 5 rem | nur bei Problemen (Mitspieler), Fenster zu | `leave`, `resync`, „Ins Hauptmenü“ = Spiel-Event `ExitToMainMenu` | FEAT-040, FEAT-041, FEAT-033 |
| Namensschilder: nur der Name in der Spielerfarbe | über dem Blickpunkt der Mitspieler (Coaster-Labels des Spiels, Stil in `DebugToolImports.js`) | Mitspieler im Park, „Für dich“ an (Reiter Einstellungen) | – | FEAT-091 |
| Bodenmarke, Sichtkegel, Geist, Sperr-Färbung, Figuren | in der Welt (`viz.lua`) | Mitspieler im Park | – | FEAT-092–094, FEAT-171 |
| Ablehnung am Objekt: Schild „<Name> baut hier gerade“ / „war schneller“ / „hat das gerade geändert“, Objekt blinkt in der Farbe des Mitspielers | 4 m über dem Objekt (Coaster-Labels), Blinken über Sperr-Färbung | 5 s nach einer zurückgenommenen eigenen Änderung (Blinken 2 s); ohne Objekt als Karte im Chat-Bereich | – | FEAT-082 |
| Markieren-Radialmenü (`ContextMenu`): Titel (Fahrgeschäft, Brett-Eintrag an der Stelle oder „Markierung“), seit 2.4.0 zuerst „Erledigt“/„Wieder offen“, „Ändern“, „Löschen“ für einen Brett-Eintrag an der Stelle (≤ 8 m bzw. sein Radius), „Merken“ (`clipboard`: Aufgabe an der Stelle), Kreise mit Spiel-Icons „Testfahrt mit allen“, „Mitfahren“, „Übernahme von …“, „Kommentar“, „Vorschlag“, „Baugebiet“, „Treffpunkt“; Mitte = Schließen | um die Maus | nach eigener Markierung (kurzer Mittelklick), nicht im Besuch | `ctx` (invite, ride, take, comment, proposal, area, meet, pin, item_done, item_edit, item_del, close) | FEAT-136, FEAT-137 |
| Hinweise „[Enter] Chat“ und „[Maus Mitte] Markieren“ in der Hinweiszeile des Spiels (`ButtonPromptHelper`, `BUILD_PROMPTS`) | Hinweiszeile über der Statusleiste | in Sitzung im Park, Fenster zu, kein Besuch, kein Radialmenü offen | – | FEAT-095 |
| Anfrage-Karte (`RequestCard`), eine zur Zeit mit Zähler „1 von n“: Beitrittsanfrage (Host) „Zulassen“/„Ablehnen“ → `approve`/`deny`; Abstimmung „Ja“/„Nein“ → `vote`; Testfahrt „Mitfahren“/„Später“ → `invitation`; Übernahme-Frage an den Bearbeitenden „Verstanden“ → `take_ok`; nach einem Bauduell „Bewerten“ → `paneltab` + `open` | oben Mitte, 7.5 rem | etwas wartet auf eine Antwort, Fenster zu | siehe Spalte links | FEAT-027, FEAT-141, FEAT-138, FEAT-137, FEAT-147 |
| Chat-Bereich (`ChatArea`): Chat-Zeilen (Name in Spielerfarbe), Spieler-Ereignisse (hell), darüber Meldungs-Karten | unten links, ab 6 rem; bei offenem Fenster im Park rechts daneben | Zeilen 10 s (max. 6), Karten 6 s (max. 3) | – | FEAT-044, FEAT-116 |
| Chat-Eingabe (`ChatArea`): letzte 12 Zeilen, Feld „Nachricht an alle“, Hinweise „[Enter] Senden“, „[Esc] Schließen“ | unten links | nach Enter im Park, Fenster zu | `chat`, `chatinput` | FEAT-035, FEAT-116 |
| Park-Meldungen | Meldungen des Spiels beim Host (Pannen, Wartung, Proteste; `World.HookNotifications`) gehen als `note` an alle → Verlauf | in Sitzung | – | FEAT-140 |
| Undo/Redo | Spielknopf und Strg+Z (`World.HookHUD`); in einer Sitzung mit Mitspielern sagt der Tooltip des Spielknopfs, dass nur der eigene letzte Schritt geht (`patchStatusControls`, TP-29) | immer; gesperrt für fremde Schritte | – | FEAT-074 |
| Spieltempo/Pause | Spielknöpfe (`World.HookHUD`); bei Regel „nur Host“ sagt ihr Tooltip beim Mitspieler den Grund (TP-29) | Regel „nur Host“ sperrt Gäste | – | FEAT-078 |
| Mittelklick kurz | Welt | im Park | Ping (DLL `key:mup`) | FEAT-095 |

## 4. Besucher-Modus (`VisitorHud`, `VisitorRides`, `EmoteWheel`)

Wie der Laufmodus des Spiels (UX-Overhaul P4, TP-24): keine Leiste oben. Die Bauleiste
(`BrowserModule_root`) und die Bau-Tastenhinweise des Spiels (`HUD_promptsList`) sind im Besuch
ausgeblendet (`syncVisitHud`), beim Mitfahren nicht (dort liegen die Knöpfe der Fahrkamera).

| Element | Ort | Wann | Bedienung | FEAT |
|---|---|---|---|---|
| Tastenhinweise im Look der Hinweiszeile des Spiels (Klassen `HUD_promptsList`, `ButtonPrompt_*`, `InputIcon_*`) | an der Stelle der Hinweiszeile des Spiels (gemessen, `trackPromptRow`) | im Besuch, Fenster zu | von hinten: Maus Umsehen, WASD Laufen, Umschalt Rennen, E Benutzen, F Fahrgeschäfte, T Emotes, V Ich-Sicht, Tab Zurück; Ich-Sicht: WASD, Alt Springen, Strg Ducken, L Lampe, E Shop, F, T, V Ansicht, Tab; Laden offen: Maus Kaufen, E Schließen | FEAT-160, FEAT-195 |
| „Du fährst <Bahn>“ | oben Mitte | beim Mitfahren | – | FEAT-166 |
| E-Hinweis | unter der Bildmitte | von hinten, vor einem Eingang | [E] + Spieltext, darunter der Sperrgrund (Lokalisierung über `shown()`) | FEAT-165 |
| Kauf-Panel „Kaufen“ | unten rechts über den Tastenhinweisen | Laden-Menü offen | Zeilen mit Artikel und Preis; Klick → `buy` (die Maus ist frei, solange es offen ist); E/Tab schließt | FEAT-169 |
| Fahrgeschäfte-Panel | links wie das Multiplayer-Fenster | F (oder X schließt) | Zeilen: Name, Art, Entfernung, Wartende, Werte, Bewertung als Sterne des Spiels (`Stars`); „Mitfahren“ → `ride`; „Deine Wertung“: fünf Sterne zum Klicken (gewählte gefüllt in Akzentfarbe) → `rate`; Vorschlag (Enter) → `rate`; Maus frei, solange offen | FEAT-166, FEAT-167 |
| Emote-Rad | Bildmitte, Kreise auf einem Ring wie das Markieren-Radialmenü | T gehalten | Gast-Icons des Spiels (`guestThoughts`) mit Wort; die Maus wählt (größer, Akzentfarbe), T loslassen sendet; keine Zahlentasten (P6) | FEAT-168 |

Tasten im Besuch (über die DLL, FEAT-195): **WASD** laufen, **Shift** rennen, **Maus** umsehen,
**E** Eingang/Laden, **F** Fahrgeschäfte, **V** Ich-Sicht ↔ von hinten, **T** Emote-Rad,
**Tab** zurück (schließt zuerst das Laden-Menü). Die Zahlentasten nutzt der Besuch seit P6 nicht
mehr: das Spiel reagiert selbst auf sie, ein Druck tat zwei Dinge (Fund A14). Mit Maus-Blick ist
der Zeiger ausgeblendet (DLL, `cursor: none`). Entfallen (P4): die Emote-Knöpfe
(das Rad reicht) und die Knöpfe „Ich-Sicht“ und „Zurück zum Bauen“ (V, Tab). In der Ich-Sicht gelten zusätzlich die Tasten
des Spiels (Alt springen, Strg ducken, L Lampe).

## 5. Beitritt (Dialoge des Spiels)

| Element | Wann | Knöpfe | FEAT |
|---|---|---|---|
| `JoinConfirm` „Der Sitzung von … beitreten?“ | Einladung angenommen, Nachfrage an | „Beitreten“ `confirm_join`, „Abbrechen“ `cancel_join` | FEAT-028 |
| `JoinProgress` Karte (im Hauptmenü auf der Seite statt der Plätze) | während des Beitritts | `ProgressSteps` des Spiels: Verbinden, Zustimmung, Park kommt (mit Balken und %), Park lädt; „Abbrechen“ `cancel_join` bis der Park lädt | FEAT-031 |
| `JoinFailed` | Beitritt gescheitert, auch: Steam konnte keine Sitzung erstellen oder hat 30 s nicht geantwortet (im Hauptmenü auch über der Seite) | „Erneut versuchen“ `retry_join`, „Abbrechen“/„Schließen“ `cancel_join` | FEAT-031, FEAT-020 |
| `Rejoin` „Du warst eben noch in der Sitzung von …“ | nach Absturz | „Wieder beitreten“ `rejoin`, „Nein“ `forget_rejoin` | FEAT-039 |
| `ConnectionDialog` „Keine Verbindung zum Host“ | Mitspieler im Park, Host 30 s still (nicht im Besuch) | „Warten“ (schließt, Pille bleibt), „Verlassen“ `leave` | FEAT-040 |
| `ConnectionDialog` „Der Host ist im Hauptmenü“ | Mitspieler im Park, Host zurück im Hauptmenü (nicht im Besuch) | „Ins Hauptmenü“ (`ExitToMainMenu`), „Hier warten“ (Pille bleibt) | FEAT-033 |
| `RestoreConfirm` „Sicherungspunkt zurückholen“ | Host klickt „Zurückholen…“ | „Zurückholen“ `restore`, „Abbrechen“ | FEAT-141 |
| `SessionEnded` „Die Sitzung ist beendet“ | Host weg (Park oder Hauptmenü) | Park: „Weiterspielen“ `ended_ok`, „Hauptmenü“ `ended_ok` + `ExitToMainMenu`; Hauptmenü: „OK“ `ended_ok` | FEAT-042 |

## 6. F8-Dialog (`menu.lua`, Dialog des Spiels)

Nur für Entwickler: Die DLL meldet F8 nur mit `pc2coop-dev.flag` (TP-31). Spieler sehen ihn nicht.

Hauptseite: Status-Text (Rolle, Spieler, Zähler, letzte Ereignisse) und „Raum hosten“,
„Freunde einladen“, „Sitzung beenden“/„Sitzung verlassen“, „Zu <Name>“, „Entwickler“, „Schliessen“.
Entwickler-Seite: technische Werte und „API-Rekorder an/aus“, „Namensschilder an/aus“,
„Sync pausieren/fortsetzen“, „Zurueck“. (FEAT-115, FEAT-214)

## 7. Alle UI-Aktionen (`ui.lua`)

| Aktion | Argument | Wirkung | Knopf in JS? |
|---|---|---|---|
| `hello` | hud/frontend | Oberfläche neu gestartet, Zustand neu senden | automatisch |
| `open` / `close` | – | Fenster öffnen/schließen | ja |
| `host` | – | `Session.Host` | ja |
| `invite_overlay` | – | Steam-Overlay | ja |
| `invite` | sid | Freund einladen | ja |
| `join_friend` | sid | Lobby eines Freundes beitreten | ja |
| `leave` | – | Sitzung verlassen/beenden | ja |
| `resync`, `retry_join` | – | `Session.Resync` | ja |
| `cancel_join`, `confirm_join` | – | Beitritt abbrechen/bestätigen | ja |
| `ended_ok` | – | „Die Sitzung ist beendet“ schließen (`Session.DismissEnded`) | ja |
| `approve`, `deny` | sid | Beitrittsanfrage | ja |
| `rejoin`, `forget_rejoin` | – | Wiederbeitritt | ja |
| `chat` | Text | Chat senden | ja |
| `chatinput` | 1/0 | Chat-Eingabe offen/zu (`Session.SetTyping`) | ja (automatisch beim Öffnen/Schließen) |
| `labels` | 1/0 | Mitspieler in der Welt zeigen an/aus (`Menu.labelsEnabled`) | ja |
| `chatlines` | 1/0 | Chat unten links einblenden an/aus (`shared.chatLinesOff`, bis zum Spielende) | ja |
| `jump` | sid | Kamera zum Spieler | ja |
| `follow` | sid | folgen an/aus | ja |
| `ping` | – | Ping unter dem Mauszeiger (`Session.Ping`) | **nein** (Ping kommt über Mittelklick) |
| `visitor` | 1/0 | Besuch starten/beenden | ja |
| `guest` | – | Laufmodus des Spiels (`Visitor.WatchGuest`) | nein (seit P2; im Besuch V) |
| `view` | – | Ich-Sicht ↔ von hinten | ja |
| `ride` | Bahn-Key | mitfahren | ja |
| `emote` | Art | Emote | ja |
| `buy` | 1–6 (Zeile im Kauf-Panel) | kaufen | ja (Klick) |
| `shopclose` | – | Laden-Menü schließen | **nein** (E/Tab) |
| `visitorlist` | 1/0 | Fahrgeschäfte-Panel (`Visitor.SetList`) | ja (X am Panel; öffnen mit F) |
| `rate` | key\|sterne\|text | bewerten | ja |
| `invite_ride` | key\|name | Testfahrt-Einladung | nein (seit P2; Radialmenü „Testfahrt mit allen“ über `ctx`) |
| `invitation` | 1/0 | Einladung annehmen/später | ja |
| `take_ok` | – | Übernahme-Frage gelesen („Verstanden“) | ja |
| `report` | – | Problembericht erstellen (FEAT-223) | ja |
| `mark_filter` | Art (comment, proposal, area, task, meet, note, ping) | Art im Park und in der Liste ein-/ausblenden (FEAT-140) | ja |
| `lang` | de/en | Sprache des Spiels für Schilder, die Lua zeichnet (ADR-022) | nein (beim Start, automatisch) |
| `paneltab` | team/plan/history/session (visit veraltet, zeigt „Spieler“) | Reiter | ja |
| `board_add` | art\|titel\|text\|zuständig\|radius | Brett-Eintrag | ja |
| `board_vote` | id\|1/0 | Vorschlag abstimmen | ja |
| `board_done` | id\|1/0 | Aufgabe erledigt | ja |
| `board_assign` | id\|name | Zuständigen setzen | ja (Reiter Planen, Icon-Knopf) |
| `board_del` | id | Eintrag löschen | ja |
| `board_edit` | id\|titel\|notiz | Eintrag ändern (leerer Titel bleibt; seit 2.4.0) | ja |
| `board_edit_end` | – | Ändern abgebrochen (seit 2.4.0) | ja |
| `ctx` | Punkt | Kontextmenü-Auswahl | ja |
| `goto` | x\|z | Kamera hin | ja |
| `rule`, `rule_preset` | name\|wert / preset | Regeln | ja |
| `checkpoint`, `restore`, `vote` | – / n / 1/0 | Sicherungspunkte | ja |
| `comp_start`, `comp_next`, `comp_rate` | … | Wettbewerb | ja |
| `guard` | 1/0 | Content Guard | ja |
| `dlc` | Liste | eigene DLCs melden | automatisch (`reportDlc`) |
| `parks` | – | Parkliste neu laden | nein (seit P3, Park über die Spielseiten) |
| `choose` | save\|id / new\|biom\|kreativ / franchise | Park wählen | nur franchise (Kachel) |
| `start` | – | gewählten Park öffnen | nein (seit P3) |
| `opening` | – | Host öffnet einen Park auf den Spielseiten: Wahl „einen Park“, startet (alle sehen „<Host> öffnet einen Park“) | automatisch (Ladeseiten des Spiels) |
