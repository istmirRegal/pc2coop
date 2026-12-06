# Changelog

Für Spieler: was sich in jeder Version geändert hat. Interne Änderungen stehen in
`docs/changelog/DEVLOG.md`. Neue Einträge zuerst unter „Unveröffentlicht“ sammeln.

## Unveröffentlicht

## 2.4.0 – 2026-11-25 (privater Testbuild)

- **Synchron bleiben statt neu laden:** Kann dein Spiel eine Änderung eines Mitspielers nicht
  übernehmen, holt es sich den Stand dieses einen Objekts vom Host, statt dass du den ganzen Park
  neu laden musst. „Nicht synchron“ erscheint erst, wenn das auch nach mehreren Versuchen nicht klappt.
- **Abweichungen werden gesucht:** Alle 30 Sekunden vergleichen Host und Mitspieler die Szenerie
  Feld für Feld und gleichen an, was nicht passt – auch Dinge, die unterwegs verloren gingen.
- **Pannen, Pause, Park offen – bei allen gleich:** Alle zwei Sekunden schickt der Host den
  Zustand seines Parks. Bricht beim Host ein Fahrgeschäft zusammen, steht es bei allen still,
  und wenn sein Mechaniker es repariert, läuft es überall wieder. Pause, Tempo, Park öffnen und
  schließen sowie offen/zu/Testbetrieb jedes Fahrgeschäfts gleichen sich ebenso an.
- **Achterbahnen live:** Baut jemand eine Achterbahn im Streckeneditor, sehen die anderen sie
  wachsen, nicht erst nach dem Verlassen des Editors.
- **Kein Absturz mehr durch fremde Objekte:** Baut ein Mitspieler ein Workshop- oder Mod-Objekt,
  das du nicht hast, wird es bei dir ausgelassen und gemeldet, statt dein Spiel zu beenden.
- **Pools auf und zu für alle:** Pool öffnen und schließen kommt jetzt bei allen an.
- **Feuerwerk und Shows für alle:** Shows aus dem Sequenzer (Feuerwerk, Licht, Effekte) laufen
  bei allen zur selben Zeit, ab derselben Stelle. Wer eine Show baut oder ändert, bei dem kommt
  sie bei allen an – auch Farbwechsel mit ihren Farben und Überblendungen –, und der
  Abspielknopf startet sie für alle.
- **Läden, Uhrzeit und Gäste:** Läden und andere Einrichtungen sind bei allen offen oder zu wie
  beim Host. Wer nach dem Beitreten mit der Parkuhr hinterher ist, läuft kurz eine Stufe
  schneller, bis die Uhr aufgeholt hat. Die Gästezahl folgt ungefähr der des Hosts.
- **Fehlende Fahrgeschäfte und Personal kommen nach:** Fehlt dir ein Fahrgeschäft des Hosts,
  schickt er es dir noch einmal; Personal, das beim Host gekündigt hat, geht auch bei dir.
- **Nach einem Verbindungsabbruch wieder dabei:** Dein Spiel meldet sich selbst wieder beim
  Host, statt in der Lobby hängen zu bleiben.
- **Fehlersuche mit einem Log:** Fehler der Mitspieler und wie ihr letzter Spielstart endete
  landen im Log des Hosts (Steam-IDs ersetzt). Nach einer Runde reicht der Problembericht des Hosts.
- **Kein Neuladen in Schleife mehr:** Bäume außerhalb der Parkgrenze werden nicht mehr abgeglichen.
  Das Spiel verschiebt manche davon selbst, und ein Freund war dadurch immer wieder „nicht mehr
  synchron“ und lud den Park neu.
- **Weniger Meldungen:** Hinweise wie „Laden nicht erreichbar“ oder „kein Strom“ zeigt jedes Spiel
  selbst; vom Host kommen nur noch die übrigen Meldungen, höchstens eine derselben Art alle 30 Sekunden.
- Ein Kabel, dessen Enden ein Mitspieler nicht hat, fehlt nur bei ihm – ohne Neuladen.
- **Sauberere Anzeige:** Lange Titel im Brett und im Markierungsmenü enden auf „…“ statt mitten im
  Wort abgeschnitten. Namensschilder im Park bleiben einzeilig (lange Namen etwas kleiner). Über dem
  Markierungsmenü liegen keine Namensschilder mehr.
- Verbindungen zwischen Versorgungskomponenten werden beim Setzen und Trennen erfasst. Die anderen Spieler lösen die beiden Endpunkte in ihrem eigenen Park auf.
- Bei Workshop-Szenerie reisen die verfügbaren Farbkanäle, Schildtexte und die gelesene Einzelteilgröße mit den Bauteilen. Ein fehlendes Workshop-Abo erfordert dafür keinen zusätzlichen Download. Benötigte Spielinhalte müssen vorhanden sein.
- Bei einer gehaltenen Auswahl mit fehlendem Vorschaumodell bleiben die verfügbaren Geister den richtigen Objekten zugeordnet.

- **Markierungen und Brett verbunden:** Markierst du (Mittelklick) einen Eintrag des Bretts, kannst du
  ihn direkt abhaken, ändern oder löschen. „Merken“ macht eine Markierung zu einer Aufgabe an der
  Stelle. Im Reiter „Planen“ lassen sich alle Einträge abhaken und ändern.
- **Mehr Einstellungen für alle:** Was ein Laden verkauft, eigene Warennamen und „fairer Preis“,
  Lichter an/aus und ihr Nachtmodus, Maskottchen-Bühnen an Bahnen, Gehalt und Schulung von
  Personal und der Name eines Fahrgeschäfts gelten jetzt bei allen.
- **Personal und Maskottchen für alle:** Wer Hausmeister, Mechaniker, Verkäufer, Rettungs-
  schwimmer, Fahrgeschäft-Personal, Sicherheitsleute oder ein Maskottchen einstellt, verschiebt
  oder entlässt, tut das jetzt für alle. Ein Maskottchen aus einem DLC, das jemandem fehlt, bleibt
  bei dir (mit Hinweis).
- **Wege kommen an:** Baute ein Mitspieler mehrere Wege kurz hintereinander, kam beim anderen
  keiner davon an. Jetzt wird jeder Weg einzeln gebaut, und ein fehlerhafter Weg nimmt die
  anderen nicht mehr mit.

## 2.3.1 – 2026-11-22

Besuchen und Markierungen nach dem Test des Eigners.

- **Kein Laufen mehr über Wasser:** In Becken geht die Figur am Boden, im Tiefen schwimmt sie
  mit dem Kopf über Wasser und steigt am Rand wieder heraus.
- **Mehr Kollision:** Bäume und die Deko an Fahrgeschäften und Bahnen halten die Figur jetzt
  auf, auch dünne Pfosten neben der Mitte.
- **Mauszeiger im Besuch weg:** Er wird jetzt so versteckt, wie das Spiel ihn beim Drehen der
  Kamera versteckt. Ist das Multiplayer-Fenster offen, ist die Maus frei.
- **Ich-Sicht (V):** Der Laufmodus des Spiels nahm bei manchen keine Tasten an. PC2Coop gibt
  ihn jetzt frei und schreibt ins Log, wenn man trotzdem nicht vom Fleck kommt – bitte mit
  „Problembericht erstellen“ schicken, falls es noch passiert.
- **Markierungen ausblenden:** Namen von Markierungen bleiben nicht mehr stehen, wenn ihre Art
  ausgeschaltet wird.
- **Scrollen im Multiplayer-Fenster** bleibt nicht mehr hängen (vorher half nur ein Reiterwechsel).
- **Fahrgeschäfte aus DLC:** Ein Fahrgeschäft oder eine Bahn aus einem DLC, das ein Mitspieler nicht
  hat, wird nicht mehr gebaut – wie bisher schon Szenerie. Das Platzieren bricht ab, und du siehst,
  wem das DLC fehlt. Kommt trotzdem eins an, baut das Spiel des Mitspielers es nicht (vorher konnte
  es abstürzen). Danke für den Bericht mit zwei PCs aus einem GitHub-Issue!
- **Ebene Fahrgeschäfte kamen manchmal nicht an:** Fragte das Spiel beim Platzieren nebenbei nach
  einem anderen Fahrgeschäft, ging das neue verloren. Verschiebst du mehrere Fahrgeschäfte auf
  einmal, kommen jetzt alle an, nicht nur das letzte.
- **Testbetrieb** eines Fahrgeschäfts wird jetzt übertragen, wie Öffnen und Schließen.
- **Problembericht ohne Namen:** War ein Mitspieler schon gegangen, blieb sein Steam-Name im
  Bericht stehen. Jetzt werden alle Spieler ersetzt, die in den Logs vorkommen – auch aus
  früheren Spielstarts.
- **Kein Ruckeln und kein Absturz mehr nach großen Bauplänen:** Nach einem großen Bauplan
  hat PC2Coop beim Host für jedes Teil kurz die Vorschau dessen abgebrochen und neu angelegt, was
  man gerade platzierte – das Spiel ruckelte und konnte beim Platzieren (z. B. eines Restaurants)
  abstürzen. Jetzt bleibt die Vorschau in Ruhe.
- **Kein Absturz mehr beim Beenden:** Die Absturzmeldung von Frontier beim Beenden kam von
  PC2Coop. Die Mod hielt einen Spielstand und ihr Oberflächen-Paket bis zuletzt fest; das Spiel
  hatte die zugehörigen Teile dann schon abgebaut. Jetzt lässt sie beides vorher los – beim
  Beenden aus dem Park und aus dem Hauptmenü.

## 2.3.0 – 2026-11-22

Markierungen aufgeräumt, und PC2Coop für Linux.

- **Markierungen nach Art ein- und ausblenden:** Im Multiplayer-Fenster, Reiter „Planen“, steht
  oben eine Reihe Symbole – Kommentare, Vorschläge, Baugebiete, Aufgaben, Treffpunkte,
  Park-Meldungen, kurze Markierungen. Ausgeschaltet verschwindet die Art im Park und in der Liste.
- **Text ohne Zeilensalat:** Zeigst du mit der Maus auf eine Markierung, steht ihr Text als
  Tooltip des Spiels an der Maus, nicht mehr umbrochen über allem.
- **Kurze Markierungen** zeigen nur den Namen in der Farbe des Spielers. Liegen mehrere nah
  beieinander, stehen die Namen übereinander statt durcheinander.
- Die Sitzungszeile im Hauptmenü ist auch auf der Franchise-Seite schmal.
- **Linux (Steam/Proton):** PC2Coop-Linux-install.sh installiert, aktualisiert und entfernt –
  wie Setup unter Windows, ohne Zusatzprogramme. Danke für den Vorschlag aus einem GitHub-Issue!

## 2.2.0 – 2026-11-22

Nach dem ersten großen eigenen Test: ruhiger, aufgeräumter – und kein Absturz mehr beim Beenden.

**Installieren**
- Nexus Mods nimmt keine Programme an. Die ZIP enthält deshalb nur noch die Mod: mit Vortex
  installieren oder den Ordner von Hand kopieren. PC2Coop-Setup.exe gibt es auf GitHub als
  eigene Datei: starten, „Installieren“ – Setup holt die Mod selbst, prüft sie und sucht
  später Updates.

**Besser**
- Beim Beenden des Spiels kam jedes Mal die Absturzmeldung von Frontier. Die Mod gab dabei
  ihre DLL frei, während Steam sie noch benutzte; das ist behoben.
- Das Multiplayer-Fenster im Park steht neben der Icon-Leiste links und verdeckt sie nicht
  mehr; die Meldungen des Spiels schieben sich nicht mehr darunter. Im Pausemenü (Esc) ist die
  Oberfläche der Mod weg.
- Im Hauptmenü ist die Sitzung eine schmale Zeile oben neben den runden Knöpfen und verdeckt
  keine Kacheln mehr.
- Keine Meldungen „… hat … bearbeitet“ mehr unten links.
- Park-Meldungen und Brett-Einträge im Park sind kleine Punktkreise; den Text siehst du, wenn
  du mit der Maus darauf zeigst.
- Markierungen sieht man auch weit herausgezoomt.
- Das Markieren-Menü geht auch bei offenem Fenster; ein Eintrag aus dem Menü schließt das
  Fenster danach wieder (vorher kam beim nächsten Markieren kein Menü).
- Besuch: Emotes gehen wieder. Leertaste lässt die Figur hüpfen statt das Spiel zu pausieren.
  Q und E drehen die Kamera nicht mehr. Der Mauszeiger ist beim Umsehen weg.

**Noch offen:** Wasser im Besuch (man läuft darüber), Umsehen und V während der Fahrt, Laufen
in der Ich-Sicht.

## 2.1.0 – 2026-11-22

Einfacher installieren, Probleme leichter finden.

- **Eine ZIP für alle.** Auf GitHub und Nexus Mods liegt dieselbe Datei. Entpacken,
  PC2Coop-Setup.exe doppelklicken, „Installieren“ – fertig. Setup findet das Spiel selbst,
  merkt, wenn ACSE fehlt (und öffnet dann die Download-Seite), und holt auf Knopfdruck Updates.
- **Vortex** legt PC2Coop jetzt richtig ins Spiel, nur den Mod-Ordner.
- **Problembericht.** Klappt etwas nicht, erstellt „Problembericht erstellen“ eine Datei auf dem
  Desktop (im Park: Multiplayer → Einstellungen; im Hauptmenü unten auf der Seite
  „Multiplayer“). Steam-IDs und Namen sind darin ersetzt. Einfach dem Entwickler schicken.
- Fehler der Mod werden mit der genauen Stelle aufgeschrieben; stürzt das Spiel ab, steht es im
  Log. Bei einem Fehler der Mod läuft das Spiel weiter.
- Haben zwei Spieler verschiedene Versionen, sagt die Meldung jetzt: Setup → „Nach Update suchen“.

**Wer PC2Coop schon hat:** Das alte UPDATE.cmd kann diese Version nicht installieren. Einmal die
neue ZIP herunterladen und Setup starten – danach aktualisiert Setup selbst.

## 2.0.0 – 2026-11-21

Die große Überarbeitung: PC2Coop sieht aus wie ein Teil des Spiels, spricht Englisch und ist
sicherer übers Netz. (Während der Entwicklung hieß diese Version 1.14.0.)

**Neu**
- Englisch: Läuft Planet Coaster 2 nicht auf Deutsch, ist auch die Mod englisch.
- Seite „Multiplayer“ im Hauptmenü: acht Plätze, Freunde einladen mit einem Klick, Chat. Den
  Park öffnet der Host auf den Seiten des Spiels, alle laden ihn mit.
- Im Park: runder Knopf „Multiplayer“ links oben, das Fenster klappt darunter auf. Du baust
  weiter, während es offen ist.
- Chat unten links mit Enter (abschaltbar unter „Für dich“).
- Eine Karte oben für alles, was eine Antwort braucht: Beitritt, Abstimmungen, Testfahrten,
  Übernahmen.
- Beitreten in vier sichtbaren Schritten, bis zum Laden abbrechbar.

**Besser**
- Alles im Stil des Spiels: Farben, Schrift, Knöpfe, Scrollen und Tooltips; folgt Akzentfarbe,
  Farbenblind-Modus, Auflösung und UI-Skalierung.
- Markieren verdeckt nichts mehr: Am Objekt blinkt sein Umriss, am Boden liegt ein Punktkreis.
- Klare Hinweise, wenn der Host nicht mehr antwortet, ins Hauptmenü geht oder die Sitzung endet,
  jeweils mit Warten, Mitkommen oder Verlassen.
- Wird eine Änderung zurückgenommen, steht am Objekt, warum („Vici baut hier gerade“).
- Besuch: weichere Figur, Tasten wie im Laufmodus des Spiels, Kaufen per Klick.
- Stabiler bei wackeliger Verbindung: Kommt der Park nicht an, fragt die Mod neu. Nach dem
  Neuladen sind Brett, Regeln und Bewertungen wieder da.
- Sicherer: Niemand kann die anderen mit Nachrichten fluten oder fremde Dateien überschreiben.

**Behoben**
- Gespeicherte Parks ließen sich manchmal nicht öffnen („unknown park“).
- Die Log-Datei zeigte im Editor nur chinesische Zeichen.
- Der Installer warnte bei jedem, die Spielversion sei nicht getestet.
- Meldungen ohne Umlaute, unsichtbare Icons, Tooltips unter dem Fenster.

## 1.13.0 – 2026-11-19

- Besucher-Figur ist jetzt ein animierter Parkgast im Look deines Frontier-Avatars; deine
  Mitspieler sehen dich gehen, rennen, winken.
- **V** wechselt zwischen Ansicht von hinten und der Ich-Sicht (Laufmodus des Spiels).
- **E** an Eingängen wie im Spiel (Fahrgeschäfte, Rutschen-Treppen, Shows) – mit den Texten des Spiels.
- Kaufen an Shops und Automaten: **E** zeigt die Waren, **1–6** kauft; der Preis geht in die
  Parkkasse des Hosts; deine Figur isst oder trinkt beim Gehen.
- „G – Gast begleiten“ aus einer Testversion ist wieder entfernt (doppelt zum Spiel).

## 1.12.3 – 2026-11-19

- Wege und Pools, die per Mehrfachauswahl gelöscht werden, verschwinden auch bei den Mitspielern.
- Pakete enthalten kein ACSE mehr – bitte ACSE selbst von Nexus installieren.
- Nexus-Paket ohne Skripte (zum Kopieren in den Spielordner).

## 1.12.2 – 2026-11-18

- Der Reiter „Multiplayer“ in der Bauleiste sperrt die Oberfläche nicht mehr.

## 1.12.1 – 2026-11-18

- Reiter in der Bauleiste heißt sichtbar „Multiplayer“.

## 1.12.0 – 2026-11-18

- Multiplayer-Fenster mit Reitern Team, Besuchen, Planen, Verlauf, Sitzung; Reiter in der Bauleiste.
- Brett pro Park: Baugebiete, Aufgaben, Bauvorschläge mit Abstimmung, Kommentare, Treffpunkte.
- Mittelklick-Menü: Testfahrt-Einladung, Mitfahren, Übernahme anfragen, Brett-Einträge.
- Verlauf mit Park-Meldungen und „Seit deinem letzten Besuch“; Sicherungspunkte mit Abstimmung.
- Sitzungsregeln mit Schnellwahl; Wettbewerbe (Bauduell, Koop gegen die Uhr).
- Besucher-Modus v2: Figur, Maus-Steuerung, Emote-Rad (T), Kollision.
- Pinsel/Radierer für Wege, Stempel, ebene Fahrgeschäfte als Bauplan.

## 1.11.0 – 2026-11-18

- Besucher-Modus: als Gast durch den Park laufen, mitfahren, Fahrgeschäfte bewerten, Emotes.

## 1.10.0 – 2026-11-18

- Achterbahnen, Schienenbahnen und Wasserrutschen werden synchronisiert (beim Verlassen des Editors).
- Eine Bahn im Streckeneditor ist für die anderen gesperrt.

## 1.9.1 – 2026-11-17

- Abreißen von ebenen Fahrgeschäften wird synchronisiert.

## 1.9.0 – 2026-11-17

- Park in der Lobby wählen (gespeichert, neu, Franchise); Chat-Feld; Klick auf Mitspieler = folgen;
  Ping mit kurzem Mittelklick (statt F6).

## 1.8.0 – 2026-11-17

- Lobby im Hauptmenü: Freunde warten dort und laden den Park, den der Host öffnet.
- Steam-Profilbilder, offene Lobbys von Freunden, DLC- und Mod-Vergleich, „Nur gemeinsame Inhalte“.
- Installer nutzt ein vorhandenes ACSE.

## 1.7.0 – 2026-11-17

- Ping für alle, Kamera folgen, Urheber am Objekt, Wiederbeitritt nach Absturz.

## 1.6.1 – 2026-11-17

- Sicherer Beitritt: nur Sitzungen von Steam-Freunden, Freigabe durch den Host, Dateien nur vom Host.

## 1.6.0 – 2026-11-15

- Mitspieler im Park sehen (Bodenmarke, Sichtkegel, Geist, Färbung); Sperren beim Bearbeiten.
- Pause und Tempo für alle; Zahlen und Meldungen des Host-Parks; Rückgängig nur für eigene Schritte.

## 1.5.0 – 2026-11-14

- Beitritt zuverlässiger (doppelte Steam-Meldung), viele Änderungen gebündelt, flüssigere Namensschilder.
- Dialoge mit Doppelpunkt im Text werden wieder angezeigt.

## 1.4.3 – 2026-11-14

- Park-Übertragung beim Beitritt bleibt nicht mehr bei 7 % hängen.

## 1.4.2 – 2026-11-14

- Läuft unabhängig von der genauen Spielversion.

## 1.4.1 – 2026-11-14

- Erste öffentliche Version: Live-Multiplayer über Steam mit Installer und Updater.
