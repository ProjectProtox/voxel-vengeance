# VOXEL VENGEANCE

Ein vollständig lokaler 1v1-Ego-Shooter mit vertikalem Splitscreen, prozeduralen symmetrischen Arenen und automatischer Controller-Zuordnung.

## Starten

Die fertige Windows-Version befindet sich nach dem Build unter `build/VOXEL VENGEANCE.exe`. Sie benötigt weder Server noch Internetzugang.

Für die 8BitDo Ultimate 2C Controller:

1. Beide Dongles vor dem Spielstart verbinden.
2. Die Controller im XInput-/Windows-Modus einschalten.
3. Im Hauptmenü wird die Zuordnung zu Spieler 1 und Spieler 2 angezeigt.
4. Wird ein Controller getrennt und erneut verbunden, weist das Spiel die verbundenen Geräte automatisch neu zu.

## Steuerung

| Aktion | 8BitDo / XInput | Spieler 1 Tastatur/Maus | Spieler 2 Tastatur |
|---|---|---|---|
| Bewegen | Linker Stick | WASD | Pfeiltasten |
| Zielen | Rechter Stick | Maus | I/J/K/L |
| Feuern | RT | Linke Maustaste | M |
| Messerangriff | L3 / linken Stick drücken | Q | O |
| Springen/Klettern | A | Leertaste | N |
| Ducken (lautlos) | B | Strg oder C | Komma |
| Sprinten | LB | Umschalt | Umschalt |
| Nachladen | X | R | U |
| Pause | START | Escape | Escape |
| Vollbild | – | F11 | F11 |

## Spielregeln

- Best of 7: Wer zuerst vier Runden gewinnt, gewinnt das Match.
- Pro Runde werden eine neue spiegelsymmetrische Arena, Deckungen und Munitionspositionen erzeugt.
- Jede neue Runde startet beide Spieler garantiert mit 100 Leben.
- Startausrüstung: sieben Patronen im Magazin, 14 Patronen Reserve und ein Messer.
- Kopf: 120 Schaden; Oberkörper: 62; Bauch: 47; Gliedmaßen: 34.
- Messer: 68 Schaden von vorne, tödlicher Rückenstich mit 120 Schaden.
- Die Pistole besitzt ein festes, lernbares Rückstoßmuster. Bewegung und Sprünge verschlechtern die Präzision nachvollziehbar.
- Normales Laufen und Sprinten erzeugen räumliche Schritte. Geduckte Bewegung bleibt lautlos.
- Ein transparenter Schrittradar pulsiert nur dann in Richtung des Gegners, wenn dessen Schritte akustisch erreichbar sind. Ein Chevron kennzeichnet zusätzlich eine höhere oder tiefere Ebene.
- Pro Runde erscheint genau ein zufällig ausgewähltes Power-up erst acht Sekunden nach „LOS!“ an einem neutralen Punkt. Mega Jump erhöht die Sprungkraft, Speed Boost erhöht die Laufgeschwindigkeit; beide wirken zehn Sekunden.
- Die sichtbaren Blocktreppen besitzen eine durchgehende flache Kollisionsrampe und führen zuverlässig auf die obere Ebene.
- Nachladen bewegt Waffe und Magazin sichtbar; Messerangriffe besitzen eine eigene Schlaganimation.
- Die Hintergrundmusik ist ein vollständig lokal synthetisierter 8-Bit-Loop.

## Technik

- Godot 4.7.2, GDScript, Forward+ / Vulkan
- 120-Hz-Physik und 120-FPS-Limit im Windows-Build
- 4× MSAA plus temporale Kantenglättung
- Keine externen Marken-Assets: Modelle, Materialien, Arena und Audio werden im Spiel selbst erzeugt.
