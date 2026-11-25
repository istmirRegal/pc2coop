# Roadmap und offene Punkte

Richtung: `docs/KONZEPT.md` (Konzept des Eigners). Diese Datei sammelt, was offen ist.
Erledigtes wandert in CHANGELOG/DEVLOG; die Funktion bekommt ihren Status in der Registry.

## 2.4.0 – Koop komplett (Auftrag des Eigners, 2026-11-25, bis Samstag 28.11.)

Ziel: Mit drei Spielern lassen sich 99 % des Spiels gemeinsam spielen, ohne Ruckeln und ohne
falsche Optik. Grundlage: Bericht mit zwei echten PCs (GitHub-Issue #2, 2.3.0). Reihenfolge:

| Paket | Inhalt | Stand |
|---|---|---|
| P1 Weg 2 Ende zu Ende | Wege, Gelände, Pools, Seen, ebene Fahrgeschäfte, Ein-/Ausgänge: Batch beim Host aufzeichnen, in der Testkopie als Gast über `ops` empfangen, Ergebnis vergleichen; Fehler beheben | offen |
| P2 Personal und Maskottchen | Einstellen (`StaffPlacementMode._CommitStaffMember`), Entlassen, Verschieben, Zone; Maskottchen = Entertainer | offen |
| P3 Einstellungen und Status | alle Setter der Info-Fenster (Fahrgeschäfte, Läden, Personal, Park) gegen `IMMEDIATE_METHODS` prüfen | offen |
| P4 Stabilität | riskante Aufrufe absichern, lange Aufgaben vermeiden, Fehler sichtbar und mit Ausweg (Neu-Abgleich) | offen |
| P5 Pings | abhaken, löschen, ändern; mit dem Brett (Planen) verknüpft | offen |
| P6 Mitspieler sehen | Chips, Namen, Figuren, Geister gehaltener Objekte ohne zu nerven | offen |
| P7 Oberfläche | Umbrüche, Überdeckung, Layout, Symmetrie in allen Reitern (Bilder in der Testkopie) | offen |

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
