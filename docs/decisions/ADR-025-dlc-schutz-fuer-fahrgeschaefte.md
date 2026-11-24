# ADR-025: DLC-Schutz für Fahrgeschäfte über die Prüfung des Spiels

- **Status:** Akzeptiert
- **Datum:** 2026-11-24
- **Betrifft:** FEAT-038, FEAT-065, FEAT-069, FEAT-072, ADR-003, ADR-014

## Kontext

Der Content Guard (FEAT-038) prüfte nur Szenerie: `World.RequiredDLC` fragt
`scenery:GetRequiredDLCForPart`, für Fahrgeschäfte und Wege ist das immer 0. Ein Tester mit zwei
echten PCs (GitHub-Issue #2, 2.3.0) meldete: Platziert der Host ein ebenes Fahrgeschäft aus einem
DLC, das der Gast nicht hat, stürzt das Spiel des Gastes ab. Bei Szenerie lehnt der Host neue
Teile ab und lässt sie beim Bauenden wieder entfernen; ein Fahrgeschäft wieder zu entfernen ist
schwieriger (Ein- und Ausgang folgen gleich danach, eine Bahn ist viel Arbeit).

Das Spiel selbst prüft DLC beim Bestätigen einer Platzierung:
`SingleFeatureUndoablePlacementModeBase._CommitPreview` fragt `cMoveObject:GetRequiredDLC()` und
`api.content.GetUnownedMask`, zeigt `OpenDLCPopup` und bricht mit `SetCancelMode` ab. Bis zu
diesem Punkt baut das Spiel auch fehlende DLC-Fahrgeschäfte als Vorschau – erst das Bestätigen ist
gesperrt.

## Entscheidung

Drei Stellen, alle in `dlc.lua`:

1. **Beim Bauenden:** In einer Sitzung zählt für diese eine Frage des Spiels auch das DLC, das
   einem Mitspieler fehlt, als „nicht vorhanden“, wenn die Platzierung Fahrgeschäfte enthält
   (`ContainsRides`). Das Spiel bricht auf seinem eigenen Weg ab; statt seines Shop-Fensters
   steht unser Hinweis, wem das DLC fehlt. Gilt für die Platzier-Modi, die über die Basis
   bestätigen: ebene Fahrgeschäfte, Rutschen-Plattformen, Bahnhöfe (neue Bahnen),
   Mehrfach-Verschieben, Baupläne. `Object.class` kopiert Methoden in jede Klasse, deshalb wird
   jede Klasse einzeln ummantelt.
2. **Beim Host (Autorität, ADR-003):** `cmd` und `ride` tragen die DLC-Bits der Fahrgeschäfte;
   der Host gibt nichts weiter, was einem Spieler fehlt (für jemanden, der inzwischen beigetreten
   ist). Bahnen, die schon gebaut sind, bleiben beim Bauenden („Nur bei dir“).
3. **Bei jedem Empfänger:** Ein Fahrgeschäft aus einem DLC, das dieses Spiel nicht besitzt, wird
   nie bestätigt (`dlc-missing`), nicht wiederholt, und der Host erfährt es als `desync`. Das gilt
   immer, auch wenn der Host „Alle Inhalte erlauben“ gewählt hat: dieser Schalter verhindert
   keinen Absturz.

## Alternativen

- `GetUnownedMask` für die ganze Sitzung ändern: träfe auch Laden, Speichern und Verschieben
  vorhandener Objekte.
- Beim Bauenden erst nach dem Bestätigen rückgängig machen: Ein- und Ausgang-Modus des Spiels
  zeigt dann auf ein gelöschtes Fahrgeschäft; bei Verzögerung träfe das Rückgängig den falschen
  Schritt.
- Nur beim Empfänger prüfen: kein Absturz, aber die Parks laufen auseinander, ohne dass der
  Bauende es merkt.

## Konsequenzen

- Mit Schutz an kann niemand ein Fahrgeschäft aus einem DLC bauen oder verschieben, das einem
  Mitspieler fehlt – wie das Spiel es einem Spieler ohne das DLC selbst verbietet.
- Mit „Alle Inhalte erlauben“ entsteht so ein Fahrgeschäft nur bei denen, die das DLC haben.
- Nicht auf zwei PCs geprüft (der Eigner besitzt alle DLC); der Absturz selbst ist die Meldung
  des Testers.
