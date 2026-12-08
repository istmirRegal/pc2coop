# Roadmap und offene Punkte

Richtung: `docs/KONZEPT.md` (Konzept des Eigners). Diese Datei sammelt, was offen ist.
Erledigtes wandert in CHANGELOG/DEVLOG; die Funktion bekommt ihren Status in der Registry.

## 2.4.0 – Koop komplett (Auftrag des Eigners, 2026-11-25, bis Samstag 28.11.)

Ziel: Mit drei Spielern lassen sich 99 % des Spiels gemeinsam spielen, ohne Ruckeln und ohne
falsche Optik. Grundlage: Bericht mit zwei echten PCs (GitHub-Issue #2, 2.3.0). Reihenfolge:

| Paket | Inhalt | Stand |
|---|---|---|
| P1 Editor und Fahrgeschäfte | Aufeinanderfolgende Bauschritte, DLC-Prüfung, Testbetrieb und Ersatz von Rutschenplattformen. | Wege, Gelände und ebenes Fahrgeschäft lokal mit nachgestelltem Gast geprüft. Pools, Seen und längere Achterbahnumbauten über drei PCs offen. |
| P2 Personal | Einstellen, Versetzen und Entlassen von Personal und Maskottchen. | Empfang im Testpark geprüft. Zonen werden beim Versetzen aus der Position bestimmt. Dienstpläne und selbstständige Bewegungen sind offen. |
| P3 Betrieb | Zusätzliche Laden-, Licht-, Personal- und Stationsoptionen. | Lua-Regressionstests. Der Vergleich von Betriebszuständen in einer laufenden Dreiergruppe steht aus. |
| P4 Stabilität | Arbeit nach einem Bauvorgang auf Frames verteilen; nichts außerhalb der Parkgrenze abgleichen (FEAT-084, Neulade-Schleife aus der Runde vom 25.11.); Parkmeldungen gefiltert; fehlende Kabelenden ohne Neuladen. | Grenze im Spiel geprüft, Rest automatisch. Lange Sitzung mit drei Steam-Konten offen. |
| P5 Pings | Standort als Aufgabe merken, Bretteintrag am Marker öffnen, ändern, abhaken oder löschen. | Menü und Formular „Eintrag ändern“ in der Testkopie gesehen (2026-12-03), lange Titel mit „…“. Mit echter Maus offen. |
| P6 Mitspieler | Anzeige von Namen, Position und gehaltenen Objekten. | Gemischte Auswahl und fehlende Vorschaumodelle in Lua getestet. Sichtbarkeit in dicht bebauten Parks mit drei Spielern offen. |
| P7 Oberfläche | Eigene Aktionszeile und Bearbeitungsformular im Planungsreiter; einzeilige Titel und Namensschilder, keine Schilder über dem Markierungsmenü. | Alle Reiter in der Testkopie (960×540) geprüft. Andere Auflösungen und UI-Skalierungen offen. |
| P13 Fenster-Einstellungen für alle | Was in den Fenstern des Spiels noch nur beim Ändernden ankommt (`SYNC_GRUNDLAGE.md` §12): Betrieb und Aussehen von Fahrgeschäften, Wartung durch Mitspieler, Namen, Dienstpläne, Laden-Extras, Hotels, Lautsprecher, Billboards, animierte Szenerie, Sandkasten-Einstellungen, Wetter. | Lücken erfasst (2026-12-07). Fahrgeschäfte gebaut (FEAT-255: Betrieb, Aussehen, Wartung, Züge; Testkopie, zwei PCs offen). Namen, Dienstpläne und Posten, Laden-Extras, Arcade, Aussichtspunkte, animierte Deko, Warteschlangen-Tafeln, Poolfarbe, „Alles reparieren“ gebaut (FEAT-256; Testkopie: Namen, Dienstplan, Laden, Aussichtspunkt, Typ-Prüfung; zwei PCs offen). Heizungen, Pumpen, Kameras, Billboards, Lichtmuster, Schleifen, Tafeln, Blickziele, Lautsprecher (FEAT-257) und Sandkasten-Einstellungen (FEAT-258) gebaut, Testkopie. Wetter: keine Lese-Funktion im Spiel, nicht abgleichbar. Offen: Bild eines Billboards, Hotels, Parkzonen, Zeitmaschine, Show-Musik/-Kameras. |
| P12 Feuerwerk und Shows | Laufende Shows, Show-Inhalt, Aktivierung und Abspielknopf für alle (FEAT-254, `SYNC_GRUNDLAGE.md` §11). | Unit-Tests; Testkopie mit Sequenzer, Effekt-Düsen und Feuerwerk (ein PC). Farbwechsel mit Farben und Überblendung geprüft (Leuchten). Offen: zwei PCs. |
| P11 Sync-Grundlage D | Achterbahn live (FEAT-250), Absturzschutz für unbekannte Objekte (FEAT-251), Pools für alle (FEAT-252), Geländeprüfung (FEAT-253). | Unit-Tests; Testkopie mit Spiel-Bauplänen. Offen: Seen, zwei PCs (Feuerwerk/Shows: P12). |
| P10 Sync-Grundlage C | Läden im Zustandsbild, Uhr einholen, Gästegrenze folgt dem Host (FEAT-088). | Unit-Tests; Testkopie mit Pizzastand. Offen: Feuerwerk/Shows (braucht einen Park mit Show), Pools, Gelände/Wasser, zwei PCs. |
| P9 Sync-Grundlage B | Zustandsbild vom Host (FEAT-088), Abgleich von Fahrgeschäften und Personal (FEAT-089), Wiederverbinden (FEAT-049). | Unit-Tests, Fuzz; Testkopie mit Teetassen und Mechaniker. Zwei PCs offen. Danach Phase C: Feuerwerk, Uhrzeit, Gäste, Läden/Pools im Bild. |
| P8 Sync-Grundlage A | Auftrag 2026-12-03 (`docs/architecture/SYNC_GRUNDLAGE.md`): Selbstheilung (FEAT-085), Prüfsummen für Szenerie (FEAT-086), Sync-Gesundheit und Fehler der Mitspieler im Host-Log (FEAT-087). | Unit-Tests; Testkopie: Summen nach Speichern/Laden gleich, `lastrun`, `sync-health`. Runde mit zwei PCs offen. Danach Phase B (Fahrgeschäfte, Wege, Personal, Zustandsbild). |

GitHub #3 und #4 gehören zum privaten Testpaket. Kabel setzen und trennen sowie Workshop-Szenerie ohne Abo sind als Regressionen erfasst. Abnahme mit echten Steam-Gästen bleibt offen.

## Rückmeldungen von Spielern (GitHub, Nexus) – Stand 2026-12-07

Veröffentlicht ist 2.4.0 (GitHub-Release 2026-12-08; Nexus lädt der Eigner hoch); alles unten als
„behoben“ Markierte ist darin enthalten.

| Meldung | Stand |
|---|---|
| GitHub #1: Installer für Arch/CachyOS | erledigt (Linux-Installer seit 2.3.0), geschlossen |
| GitHub #2a: Wege, Gelände, Pools, ebene Fahrgeschäfte kommen nicht an (zwei PCs) | behoben: Fahrgeschäfte aufzeichnen (2.3.1), Wege einzeln (2.4.0), Selbstheilung und Prüfsummen (2.4.0); Testkopie, zwei PCs offen |
| GitHub #2b: DLC-Fahrgeschäft lässt den Mitspieler abstürzen | behoben (2.3.1, DLC-Schutz für Fahrgeschäfte) |
| GitHub #2c: Status von Fahrgeschäften fehlt | behoben (Testbetrieb 2.3.1, Zustandsbild 2.4.0) |
| GitHub #2d: Personal und Maskottchen | gebaut (2.4.0), Empfang in der Testkopie geprüft |
| GitHub #2e: Ein- und Ausgänge (Edit-Token) | Token-Weg gebaut (2.3.1), Tor ließ sich ohne Maus nicht bestätigen – ungeprüft |
| GitHub #2f: Name des Mitspielers im Problembericht | behoben (2.3.1) |
| GitHub #3: Stromkabel | gebaut (2.4.0), zwei PCs offen |
| GitHub #4: Workshop-Baupläne verlieren Farbe, Text, Größe | gebaut (2.4.0), zwei PCs offen |
| Nexus (ilodev): Host kann Dateien im Spielordner schreiben/überschreiben | behoben (2.0.0: nur `pc2coop-…`-Namen ohne Pfad, Baupläne nur mit Absender-Id) |
| Nexus (Esbjerg175): Installation klappt nicht | Vortex und Setup seit 2.2.0 |
| Nexus (TheRavencroft): Englisch, Video | Englisch nach Spielsprache (FEAT-121); Video offen (Eigner) |
| Nexus (Nigel076): Absturz fast bei jedem Resync | Ursache unbekannt (Testkopie: kein Absturz bei vier Neuladungen); seit 2.4.0 seltener nötig (Selbstheilung, Parkgrenze); Logs der Mitspieler kommen jetzt ins Host-Log |
| Nexus (jerrold2401): Abstürze beim Platzieren, Bestätigen, Kopieren | teilweise: Vorschau-Absturz nach großen Bauplänen behoben (2.3.1); Überschneidungen werden gezählt (`sync:overlap`), Ursache nicht bewiesen |

## Als Nächstes

| Punkt | Notiz |
|---|---|
| **UX-Overhaul** | gebaut bis P6 (`docs/ui-ux/UX_OVERHAUL.md`, ADR-020); Abnahme mit zwei PCs offen |
| Test mit zwei (und drei) echten PCs | Abnahmebedingung aus `docs/COOP_DESIGN.md`; nach 1.5.0 nur mit nachgestelltem Mitspieler geprüft |
| Besuch: Wasser, Fahrt, Ich-Sicht | man läuft über Wasser; Umsehen und V in der Fahrt; Laufen in der Ich-Sicht – braucht Tests mit echter Eingabe |
| ACSE mitliefern? | Eigner fragt das ACSE-Team (GPL-3 erlaubt es); bei Ja installiert Setup ACSE, wo keins ist |
| Code-Signatur für Setup | gegen die SmartScreen-Frage; kostet (z. B. Azure Trusted Signing), braucht eine Identitätsprüfung des Eigners |

## Ungetestet im Spiel

- Echte Maus und Tasten im Besucher-Modus (bisher simulierte Eingaben).
- E an einem echten Eingang in der Ansicht von hinten mit einem zweiten Spieler.
- Seen und Wasserfälle über zwei PCs (FEAT-068).
- Fahrende Bahnen beim Tauschen des Bauplans (FEAT-072); Rückgängig an Achterbahnen.
- Alles aus 1.12.0/1.13.0/2.0.0 mit zwei echten Spielern.
- Die Oberfläche aus 2.0.0 mit echter Maus und Tastatur (UX-Overhaul P6).
- Setup-Fenster mit echter Maus auf einem fremden PC; Installation über Vortex (2.1.0).

## Später (aus KONZEPT.md)

- Wege/Pools mit Anfassern bearbeiten, Widget (heute nur Hinweis).
- Karriere und Herausforderungen/Szenarien gemeinsam spielen.
- Weitere Wettbewerbs-Formen.

## Aufräumen

Siehe `docs/changelog/DEVLOG.md`, Abschnitt „Bekannte Probleme und Aufräum-Kandidaten“
(`key:ping`, Legacy-Python, veraltete Kommentare).

## Nicht geplant (bewusst)

- Einzelne Gäste synchronisieren (keine Schnittstelle, siehe PROJECT_OVERVIEW).
- Einzelspieler-Funktionen des Spiels erweitern (ADR-014).
- Eigener Server oder Programm neben dem Spiel (ADR-001).
