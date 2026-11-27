# Integrationsentscheidung · 27. November 2026

Lokal festgestellt: macOS 26.6.2 (25G83), Apple Silicon arm64, Swift 6.3.1, Xcode. Vollständig offline im Betrieb. Die Recherche beim Entwickeln verwendete Internetzugriff; die Anwendung enthält keine HTTP-Clients oder Update-Dienste.

## Öffentliche APIs

| Ansatz | Ergebnis und Entscheidung |
|---|---|
| Finder Sync | Unterstützt Badges, Kontextmenüs und einen Toolbar-Knopf, kein beliebiges Textfeld. Beobachtungen beziehen sich auf Ordner, nicht eindeutig auf einzelne Fenster/Tabs. Für die Adressleiste ungeeignet. |
| AXUIElement + AXObserver | Liest aktive Finder-Fenster, Dokument-URL und Geometrie; meldet Fokus, Titel, Fenstererstellung, Position/Größe. Gewählte Grundlage. Benötigt Bedienungshilfen. |
| NSWorkspace | App-Aktivierung, Finder-Neustart, Space-Wechsel, explizites Öffnen von SMB-Adressen und Terminal. Öffnen einer lokalen URL allein garantiert keine Navigation im bestehenden Fenster; daher dafür nicht verwendet. |
| Apple Events / ScriptingBridge | Finder unterstützt Fensterziele über sein Scripting-Wörterbuch. Final genutzt: typisierte Apple Events auf einer seriellen Queue mit Timeout, zusätzliche Automation-Freigabe. AXDocument fehlt auf dem lokalen Finder. Bei identischen Fenstergeometrien wird die frontmost Fenster-ID zusätzlich durch Finder selbst aufgelöst. |
| NSPanel | Nichtaktivierende AppKit-Panels können Textfokus übernehmen, während Finder die aktive Anwendung bleibt. Finale Entscheidung nach Live-Tests: Panel-Ebene oberhalb normaler Finder-Fenster, nur während Finder aktiv ist. Das normale Fensterlevel wurde verworfen, weil native Dateiklicks Finder kurz über die Leiste heben konnten. Geometrie über öffentliche WindowServer-IDs. |
| NSWindow child windows | `addChildWindow` benötigt eine NSWindow-Instanz des Elternfensters; Finder stellt diese einem fremden Prozess nicht bereit. Kein öffentliches echtes Cross-Process-Parenting. |
| Toolbar | Finder Sync stellt keinen Custom-View-Slot bereit. Eigenes Overlay könnte Titel und Knöpfe verdecken. Stattdessen exakte native Pfadleistenfläche, falls vorhanden; sonst freie Außenkante. |
| Private WindowServer-/Spaces-APIs | Bewusst ausgeschlossen. Kein SIP-Eingriff, keine Injection, keine Systemdateiänderung. |

## Quellen

- [Apple: Finder Sync](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/Finder.html)
- [Apple: AX notification constants](https://developer.apple.com/documentation/applicationservices/axnotificationconstants_h)
- [Apple: Accessibility attributes](https://developer.apple.com/documentation/applicationservices/carbon_accessibility/attributes)
- [Apple: nonactivatingPanel](https://developer.apple.com/documentation/appkit/nswindow/stylemask-swift.struct/nonactivatingpanel)
- [Apple: relative Fensterreihenfolge](https://developer.apple.com/documentation/appkit/nswindow/order(_:relativeto:))
- [Apple: child windows](https://developer.apple.com/documentation/appkit/nswindow/addchildwindow(_:ordered:))
- [Apple: Space-Wechsel](https://developer.apple.com/documentation/appkit/nsworkspace/activespacedidchangenotification)
- [Apple: SMAppService](https://developer.apple.com/documentation/servicemanagement/smappservice)

## Vergleichbare Projekte

Quelltexte bzw. veröffentlichte Projektdokumentation geprüft; keine fremden Binaries installiert und kein Quellcode übernommen.

- [Thominho/finder-address-bar](https://github.com/Thominho/finder-address-bar), MIT: sichtbare Overlay-Zeile pro Fenster; Automation-basierter Ansatz. Eigene Beschreibung verspricht keine echte eingebettete Toolbar.
- [sirnaeemasghar/macOS-finder-address-bar](https://github.com/sirnaeemasghar/macOS-finder-address-bar), MIT: geometrisch vermessener Toolbar-Overlay. Dokumentiert selbst Preview-Status, Accessibility + Automation und offene Vollbildtests. Die untersuchte Platzermittlung sucht englische Knopfnamen; FinderPath verwendet rollen- und geometriebasierte Erkennung für den deutschen Finder.
- [editorroshan/PathBar](https://github.com/editorroshan/PathBar), MIT: AX-basierte Navigation durch den nativen Go-to-Folder-Dialog. Zeigt auf, dass reine AX-Wertänderungen nicht bei jeder Dialogversion eine Eingabeänderung auslösen. Beobachtung und Navigation wurden als Vergleich gelesen.
- [bho3538/FinderAddressbar](https://github.com/bho3538/FinderAddressbar): Repository enthält Handbuch/README, keinen öffentlich sichtbaren Swift-Quelltext im untersuchten Branch. Daher keine Grundlage für Codeübernahme.
- [FinderCue](https://findercue.app/): funktionale Referenz aus dem Auftrag. Keine Aussage einer nachgewiesenen Überlegenheit von FinderPath ohne Vergleichstest.

## Garantierbare Grenzen

Ein externes Panel kann mit öffentlichen APIs nicht dieselben WindowServer-Eigenschaften wie eine echte Finder-Subview erhalten. Die App zeigt nur die Leiste des aktuell fokussierten Finder-Fensters. Andere Finder-Fenster erhalten sie bei Aktivierung. Bei unklarer Zuordnung, minimierten Fenstern, virtuellen Zielen ohne Dateisystem-URL und fehlender freier Fläche wird ausgeblendet. Mission Control/Stage Manager/Vollbild benötigen praktische Prüfung; eine absolute Garantie wäre technisch unehrlich.

## Ergänzung nach Live-Tests

Für Stage Manager ist zusätzlich die öffentliche [canJoinAllApplications-Option](https://developer.apple.com/documentation/appkit/nswindow/collectionbehavior-swift.struct/canjoinallapplications) gesetzt. Apple beschreibt sie ausdrücklich für schwebende Fenster und Overlays. Die [transient-Option](https://developer.apple.com/documentation/appkit/nswindow/collectionbehavior-swift.struct) verbirgt Fenster in Mission Control. Mission Control wurde über die System-App geöffnet und per Screenshot geprüft; die CG-Metadaten allein geben die komponierte Sichtbarkeit dabei nicht zuverlässig wieder. Stage Manager selbst blieb ausgeschaltet.
