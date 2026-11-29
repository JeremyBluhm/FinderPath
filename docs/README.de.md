# FinderPath

<p align="center"><img src="media/demo.gif" width="100%" alt="Bildschirmaufnahme: In einem Finder-Fenster mit FinderPath markiert ⌘L den aktuellen Pfad, ein eingefügter Dateipfad öffnet den Ordner Invoices 2026 mit markierter Datei invoice-0142.pdf, Tab vervollständigt Projects/Website Redesign und ein Klick auf einen Breadcrumb navigiert nach oben."></p>
<p align="center"><sub>Echte Bildschirmaufnahme unter macOS 26.6.2, ausschließlich Demo-Ordner.</sub></p>

> English version: [README.md](../README.md)

Kostenlose native Adressleiste für den originalen macOS Finder. Swift und AppKit, MIT-Lizenz, ohne Fremdbibliotheken, WebViews, Telemetrie oder Update-Dienst. Der Betrieb benötigt keinen Internetzugang. Nur ausdrücklich eingegebene SMB-Adressen bzw. Pfade auf bereits eingebundenen Netzlaufwerken können Netzwerkzugriffe auslösen.

## Verwendung

FinderPath läuft ohne Dock-Symbol. Im aktiven Finder-Fenster ersetzt es die Fläche der vorhandenen unteren Pfadleiste durch anklickbare Breadcrumbs. Die Symbolleiste, Dateiansicht und Finder-Einstellungen werden nicht verändert. Fehlt die native Pfadleiste, verwendet die App eine freie Außenkante; bei platzfüllenden Fenstern bleibt als letzte Alternative der exakt vermessene Ordner-Titelbereich. Gibt es keine sichere Fläche, bleibt die Leiste verborgen.

- Auf den freien Bereich klicken oder **⌘L** drücken: Pfad bearbeiten; der gesamte Pfad ist markiert.
- **⌘V**, **⌘C**, **⌘A**: Einfügen, Kopieren, Markieren mit dem nativen Texteditor.
- **Enter**: im vorhandenen Finder-Fenster bzw. aktiven Tab navigieren.
- **Escape**: abbrechen; **Tab**: vervollständigen; **↑/↓** und Enter: Vorschlag auswählen und öffnen.
- Breadcrumb anklicken: zum betreffenden Vorfahren navigieren. Rechtsklick: Pfad kopieren, Unterordner oder Terminal öffnen.
- Uhrsymbol: aktuelle Adresse kopieren oder zuletzt besuchte Verzeichnisse aufrufen.

In nativen **Dateiauswahldialogen** – etwa beim Datei-Upload im Browser – gibt es ebenfalls ein Eingabefeld, links neben „Abbrechen“ und „Öffnen“. Dort lassen sich vollständige Ordner- oder Dateipfade, `~/…` und lokale `file://`-Adressen eingeben. Die endgültige Auswahl wird weiterhin über „Öffnen“ bestätigt. Der Dialog stellt keinen verlässlichen vollständigen aktuellen Ordnerpfad bereit; das Feld beginnt deshalb leer und unterstützt dort keine relativen Pfade. Eigene Dateiauswahl-Oberflächen von Apps und Speicherdialoge werden nicht erkannt. Bei fehlender sicherer Fläche bleibt die Leiste verborgen.

Unterstützt sind absolute und relative Unix-Pfade, `~`, Leerzeichen, Unicode, lokale `file://`-URLs sowie `/Volumes`-, iCloud- und eingebundene Netzwerkpfade. Ein Dateipfad öffnet den übergeordneten Ordner und markiert die Datei. Pfade können in einfache oder doppelte Anführungszeichen eingeschlossen sein. Shell-Backslash-Escapes werden nicht automatisch verändert. Relative Pfade beziehen sich auf den aktuellen Ordner; an virtuellen Orten wie „Zuletzt benutzt“ auf den Benutzerordner.

`smb://server/freigabe` wird ausdrücklich an macOS übergeben. Dafür kann ein Verbindungs-/Anmeldedialog erscheinen. Das Einhängen neuer Freigaben ist eine macOS-Funktion und keine garantierte Navigation im bisherigen Fenster. URLs mit eingebettetem Benutzer/Passwort werden abgewiesen.

## Berechtigungen

**Bedienungshilfen**: Position, Größe, Fokus und Tab-/Fensterwechsel im Finder sowie native Dateiauswahldialoge der aktiven App erkennen und bedienen. FinderPath erhält diese Berechtigung separat von Terminal oder anderen Werkzeugen.

**Automation → Finder**: aktuellen Ordner eindeutig lesen und das Ziel eines konkreten Finder-Fensters setzen. Auf dem geprüften macOS 26.6.2 liefert Finder kein `AXDocument`; seine nativen Breadcrumbs enthalten zudem die ausgewählte Datei. Der Pfad wird deshalb nicht aus Titeln geraten. Die App erklärt beide Freigaben in ihren Einstellungen. Falls Automation abgewiesen wurde: „Finder-Zugriff erlauben …“ drücken und gegebenenfalls unter Systemeinstellungen → Datenschutz & Sicherheit → Automation korrigieren.

FinderPath selbst fordert **keine Bildschirmaufnahme, Festplattenvollzugriff, Eingabeüberwachung oder Administratorrechte** an. Screenshot-Werkzeuge in den Entwicklungstests benötigen ihre eigenen Rechte. Für geschützte Verzeichnisse gelten weiterhin die normalen Dateizugriffsrechte von macOS.

## Fertige App aus den Releases

**[FinderPath.dmg direkt laden](https://github.com/JeremyBluhm/FinderPath/releases/latest/download/FinderPath.dmg)**, öffnen und FinderPath in „Programme“ ziehen. Unter [Releases](https://github.com/JeremyBluhm/FinderPath/releases/latest) liegen auch ZIP, Quellarchiv und `SHA256SUMS`. Version 1.0.1 wurde lokal aus dem getaggten Quellstand gebaut und geprüft. Der Release-Workflow erzeugt dieselben Paketformate für spätere Tags. Die App für Apple Silicon ist **ad-hoc signiert und nicht notarisiert**. macOS blockiert deshalb den ersten Start; unter Systemeinstellungen → Datenschutz & Sicherheit lässt sie sich mit „Dennoch öffnen“ freigeben. Wer das nicht möchte, baut die App wie unten beschrieben selbst.

Website mit interaktiver Vorschau: **https://jeremybluhm.github.io/FinderPath/**. Sie wird kostenlos von GitHub Pages ausgeliefert; kein eigener Server ist erforderlich.

```sh
shasum -a 256 -c SHA256SUMS --ignore-missing
```

## Build und Installation

Voraussetzungen: macOS 13+, Xcode bzw. passende Apple Command Line Tools. Lokal gebaut und geprüft auf **macOS 26.6.2 (25G83), arm64, Swift 6.3.1**. Frühere macOS-Versionen sind nicht praktisch geprüft. Das Package lässt sich in Xcode öffnen.

```sh
./scripts/build.sh
./scripts/install.sh
# Optional: App-ZIP, Quellarchiv und Prüfsummen erzeugen
./scripts/package.sh
```

Ergebnis: `build/FinderPath.app`; Installation standardmäßig unter `/Applications/FinderPath.app`. Ein alternatives Ziel ist als Verzeichnisparameter möglich, etwa `./scripts/install.sh "$HOME/Applications"`. Das Skript ersetzt ausschließlich die Bundle-ID `de.local.FinderPath`, beendet die laufende eigene App und archiviert vorherige Installationen unter `build/previous-installation/`. Es braucht kein `sudo`; fehlt Schreibzugriff, bricht es ab.

Die Signierung verwendet eine lokal vorhandene Apple-Development-/Developer-ID-Identität, sonst kostenloses Ad-hoc-Signing. Eine bestimmte Identität lässt sich über `FINDERPATH_SIGN_IDENTITY` wählen; `FINDERPATH_SIGN_IDENTITY=-` erzwingt Ad-hoc-Signing. Für bestehende TCC-Freigaben dieselbe Identität und denselben Installationsort beibehalten. Ad-hoc-Neubauten können eine erneute Freigabe benötigen. Das lokale Bundle ist nicht notarisiert und kein für beliebige fremde Macs freigegebenes Distributionspaket. Ein kostenpflichtiges Entwicklerkonto ist für einen eigenen Ad-hoc-Build nicht erforderlich.

Das native Icon entsteht reproduzierbar über `swift scripts/icon.swift` und `iconutil`. Es gibt keine heruntergeladenen Binärabhängigkeiten.

## Einstellungen und Entfernen

Das Menüleistensymbol öffnet Einstellungen, Pause, Verlaufslöschung und Deinstallation. Es lässt sich ausblenden; erneutes Öffnen von FinderPath zeigt die Einstellungen. Optionaler Anmeldestart verwendet `SMAppService.mainApp`; standardmäßig ist er aus. Alternativ zum Standardkurzbefehl kann ⌘⇧L gewählt werden. Der Verlauf lässt sich abschalten und löschen; er bleibt ausschließlich in den lokalen UserDefaults.

```sh
./scripts/uninstall.sh
# Zusätzlich lokale Einstellungen und Verlauf entfernen:
./scripts/uninstall.sh --purge-settings
```

Die Deinstallation meldet den Anmeldestart ab und legt die App in den Papierkorb. Finder-Einstellungen und Benutzerdateien bleiben erhalten. macOS verwaltet die früher erteilten Datenschutzfreigaben selbst. Optional lässt sich eine frühere Version aus `build/previous-installation/` zurückkopieren.

## Architektur

- `FinderMonitor`: AXObserver und NSWorkspace-Ereignisse für Fenster-, Fokus-, App-, Display- und Space-Wechsel. Begrenzte Wiederholungen fangen Übergänge ab, in denen AX und WindowServer noch unterschiedliche Geometrie melden.
- `FinderBridge`: typisierte öffentliche Apple Events aus dem lokal installierten `Finder.sdef`, auf einer seriellen Queue, mit konkreter Finder-/WindowServer-Fenster-ID und begrenztem Event-Timeout. Keine AppleScript-String-Interpolation und keine Shell-Navigation.
- `AddressBar`: nichtaktivierendes NSPanel auf einer nur bei aktivem Finder sichtbaren Panel-Ebene; native AppKit-Texteingabe, Breadcrumb-Buttons, Vorschlagstabelle, SF Symbols und Systemfarben. Der Finder bleibt die aktive Anwendung.
- Bewegung: ausschließlich zwischengespeicherte Ankergeometrie und WindowServer-Positionen. Ein fenstergebundener Display-Link fordert die maximale Bildwiederholrate der angeschlossenen Displays an und folgt Display-Wechseln; danach wird er gestoppt. Währenddessen keine AX-Baumabfragen, Pfadabfragen, Verlaufsschreibvorgänge oder Breadcrumb-Rekonstruktion. Da Finder und Panel getrennte Prozesse sind, kann ein kleiner Versatz bleiben. Eine atomare Anbindung an fremde Fenster bietet die öffentliche API nicht. Im normalen Leerlauf gibt es keinen wiederholten Polling-Timer. Nur das Berechtigungs-Onboarding verwendet bis zur Freigabe einen 1-Sekunden-Timer.
- Pfadauflösung und Dateisystemprüfung laufen auf einer Hintergrundqueue. Lokale Vorschläge werden in einer begrenzten, abbrechbaren Operation erzeugt; keine Rekursion. Nichtlokale Mounts werden anhand zwischengespeicherter Mount-Metadaten von der Vervollständigung ausgeschlossen. Versteckte Einträge erscheinen bei einem Punktpräfix. Eine hängende Dateisystemoperation lässt sich durch Foundation nicht hart abbrechen; die Oberfläche bleibt bedienbar, Folgeanfragen können bis zur Rückkehr des Datenträgers eingeschränkt sein.

Die technische Recherche mit Apple-Quellen und verglichenen offenen Projekten steht in [RESEARCH.md](RESEARCH.md).

## Prüfungen und Grenzen

Die tatsächlich ausgeführten Prüfungen und Messungen stehen in [TESTING.md](TESTING.md). Reproduzierbare Prüfwerkzeuge:

```sh
swift test
swift scripts/ui-test.swift /tmp/FinderPath-Test-unique
swift scripts/window-test.swift /tmp/FinderPath-Windows-unique /tmp/FinderPath.png
swift scripts/mouse-test.swift /tmp/FinderPath-Mouse-unique
python3 scripts/measure.py --seconds 30
```

Die Fixture-Verzeichnisse müssen neu sein; vorhandene Pfade werden zum Schutz bestehender Daten abgewiesen. Die UI-Tests bewegen bzw. öffnen **ein eigenes Testfenster** und verwenden reale Tastatureingaben. Sie daher ohne gleichzeitige Benutzereingaben ausführen. Der Clipboard-Inhalt wird nach einem erfolgreichen Test wiederhergestellt, sofern zwischenzeitlich nicht vom Benutzer verändert. `restart-test.swift` startet Finder ausdrücklich neu und ist ein gesonderter Integrationstest. Der eingebaute Debug-Signing-Modus (`FINDERPATH_CONFIGURATION=debug FINDERPATH_DEBUG_SIGNING=1`) ist nur für `leaks`/Debugger vorgesehen; der normale Build enthält kein `get-task-allow`.

**Öffentliche Apple-APIs erlauben keine echte, beliebige Finder-Toolbar-Subview und kein echtes fremdprozessiges Child-Window.** FinderPath ist daher eine sorgfältig nachgeführte Ergänzung. Nur das fokussierte Finder-Fenster erhält die interaktive Leiste; andere Fenster zeigen ihre ursprüngliche Finder-Pfadleiste. Die App blendet ihre Panels aus, sobald eine andere App aktiv wird. Ganz ohne Versatz bei jedem WindowServer-Frame lässt sich diese Architektur nicht garantieren. Stage Manager, Quick Look in allen Zuständen, beliebige Space-Konfigurationen, alle externen Netzlaufwerke, alle Finder-Sonderansichten und langfristige macOS-Updates sind nicht vollständig abgenommen. Eine Vergleichsüberlegenheit gegenüber FinderCue wurde nicht gemessen.
