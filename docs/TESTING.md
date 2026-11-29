# Tatsächlich ausgeführte Prüfungen

Stand: 29. November 2026. Lokales macOS 26.6.2 (25G83), Apple Silicon, Swift 6.3.1. Keine Aussage über ungetestete Macs oder einen Vergleich mit FinderCue.

## Ergänzung: native Dateiauswahl (29. November)

- Nach Nutzerfeedback den echten Chrome-Dialog mit „Optionen einblenden“ über seine nativen Kontrollrechtecke untersucht. Die bisherige Platzierung verkürzte den freien Bereich bis vor diesen linken Knopf und blendete die Pfadzeile dadurch aus. Die neue Intervallberechnung nutzt den freien Platz rechts davon. Sieben Geometrie-Tests decken die tatsächlich gemessene Chrome-Anordnung, die einfache Anordnung, überlappende/linke Kontrollen, mehrere Zusatzkontrollen, andere Zeilen und zu wenig Platz ab; zusammen mit den Pfadtests 12 Fälle ohne Fehler. Der native Integrationstest lässt sich mit `--accessory` beziehungsweise `--accessory-open` für eingeklappte bzw. ausgeklappte Zusatzoptionen ausführen.
- Beide Zubehörvarianten vollständig bestanden: kollisionsfreie Platzierung neben dem Optionen-Knopf, ⌘L, Ordnerwechsel, Datei-URL mit Auswahl, ungültiger Pfad, Escape und Ausblenden nach Schließen. Der vorhandene Nutzer-Uploaddialog wurde ausschließlich strukturell untersucht; die Navigation lief in eigenen Testdialogen.

- `swift scripts/dialog-test.swift` vollständig bestanden: eigenes NSOpenPanel, ⌘L, Ordner mit Unicode/Leerzeichen, Datei-URL mit markierter Datei, ungültiger Pfad mit Fehlermeldung, Escape und Ausblenden nach dem Schließen. Der Dialog blieb nach erfolgreicher Navigation geöffnet; keine Auswahl wurde automatisch bestätigt.
- Die tatsächliche Panel-Geometrie wurde mit den AX-Rechtecken von „Abbrechen“ und „Öffnen“ verglichen: gleiche Aktionszeile, keine Überdeckung. Eine lokale Aufnahme des Chrome-Aktionsbereichs wurde visuell geprüft.
- Google Chrome mit eigener lokaler Upload-Testseite tatsächlich geprüft: Ordnerwechsel über FinderPath, danach exakte Auswahl einer selbst erzeugten Testdatei. Die native „Öffnen“-Taste blieb unbetätigt. Die Testseite hat keinen Upload-Endpunkt und überträgt keine Dateien.
- `swift test`: 5 Fälle, 0 Fehler. Der vollständige bestehende `ui-test.swift` bestand mit der installierten neuen Version: Pfadmarkierung, Kopieren/Einfügen, Unicode, relative Navigation, Dateimarkierung, Tastatur-/Mausvervollständigung, Breadcrumbs, Escape und Fehlermeldung. Nur das eigene Finder-Testfenster wurde geschlossen.
- Zwischentests scheiterten zunächst. Die erste Dialog-Teststeuerung blockierte selbst die Main Queue ihrer Test-App und damit die Verarbeitung der zu prüfenden Tastatureingaben; der Controller läuft jetzt auf einem Hintergrundthread mit gezielten Main-Queue-Zugriffen. Weitere Prüfungen zeigten, dass an den Host-PID gesendete Tasten die XPC-Eingabe des Dateidialogs nicht erreichen. Die finale Implementierung verwendet den System-Eingabeweg nach Prüfung des aktiven Zielkontexts und verifiziert den übernommenen Text vor dem Bestätigen des Unterdialogs.
- Das temporäre GoToWindow-Sheet wird separat berücksichtigt. AX-Proxies werden frisch aufgelöst und gegen die konkrete WindowServer-ID geprüft. Eine begrenzte Nachprüfung fängt verzögert erscheinende Dialoge ab. Der Geometrie-Timer läuft ausschließlich während eines erkannten geöffneten Dateidialogs.
- Auch beim Finder-Test gab es erfolglose Zwischenläufe zu Beginn der Fensterausrichtung bzw. Pfadmarkierung. Zum Vergleich wurde die unveränderte Version aus HEAD separat gebaut und geprüft; danach bestand der vollständige Test auch mit der neuen installierten Version unter einem frischen physischen Fixture-Pfad. Die Zwischenläufe werden nicht als erfolgreiche Prüfungen gezählt.

Nicht praktisch geprüft: Safari, Firefox, andere macOS-Versionen, benutzerdefinierte Picker und eine vollständige Matrix von Filter-/Mehrfachauswahl-Konfigurationen. Save-Panels werden nicht unterstützt. Die Dateidialoge veröffentlichen keinen verlässlichen aktuellen vollständigen Ordnerpfad; entsprechend beginnt die Eingabe leer und nimmt vollständige Pfade, Tilde-Pfade und lokale Datei-URLs an.

## Erfolgreich beobachtet

| Bereich | Ergebnis |
|---|---|
| Build | SwiftPM Release-Build, native arm64-App, Signaturprüfung, Installation unter /Applications |
| Pfade | 5 XCTest-Fälle mit mehreren Assertions: absolute/relative Pfade, Tilde, Unicode, Leerzeichen, file-URLs, SMB-Parsing, ungültige Eingaben, Datei-/Ordnerunterscheidung, Breadcrumb-Vorfahren, Vorschlagsreihenfolge, versteckte Ordner, Abbruch |
| Reale Eingabe | Eigenes Finder-Testfenster; Cmd+L, vollständige Pfadmarkierung, Cmd+C/V/A, Enter und Escape erfolgreich über echte Tastaturereignisse geprüft |
| Navigation | Unicode-Ordner, relative Unterordner und `..`, file-URL auf eine Datei, Markierung der Datei, unveränderte Zahl der Finder-Fenster |
| Vervollständigung | Tab, Pfeiltasten und Enter auf reale Vorschläge geprüft; separater Maus-Test mit Fokusbeibehaltung und anschließender Enter-Navigation bestanden; Verzeichnisse bevorzugt; versteckte Ordner in Core-Tests |
| Breadcrumbs | Native AXPress-Aktion auf einen Vorfahren navigiert korrekt |
| Ungültiges Ziel | Dezente Fehlermeldung; kein zusätzliches Finder-Fenster |
| Fenster | Verschieben, Größenänderung, Minimieren/Wiederherstellen, App-Wechsel und Wiederaktivierung |
| Displays | Drei angeschlossene Displays mit Skalierung 2×, 1×, 2×; geometrische Übereinstimmung mit der nativen Pfadleiste geprüft |
| Tabs | Neuer Tab, Cmd+L darin, Schließen und Rückkehr zum vorherigen Ordner |
| Mission Control | Über die installierte System-App tatsächlich geöffnet und im ursprünglichen Finder-Rechteck per Screenshot geprüft: keine abgelöste Leiste im Prüfbereich; Rückkehr danach erfolgreich. WindowServer meldete weiterhin ein Panel, seine Metadaten allein wurden daher nicht als Sichtbarkeitsbeweis verwendet. |
| Vollbild | Eintritt, Ausrichtung der Leiste und Austritt mit Wiederanbindung geprüft |
| Dateiklick/Z-Order | Nach dem Wechsel auf die Finder-gebundene Panel-Ebene: 12 native Inhaltsklicks, 120 WindowServer-Stichproben, 0 Stichproben ohne Panel oberhalb der normalen Finder-Ebene |
| Kontinuierliche Bewegung | 90 gemessene Bewegungen: Median 0 pt, p95 etwa 5,10 pt, Maximum etwa 6,08 pt Positionsabweichung im letzten vollständigen Fenster-Testlauf |
| Finder-Neustart | Finder tatsächlich neu gestartet, neuer PID beobachtet; FinderPath-Prozess blieb bestehen. Automatischer Erstversuch wartete zu früh auf Aktivierung und lief in einen Timeout. Nach abgeschlossenem Finder-Start und tatsächlicher Finder-Aktivierung war die Leiste ohne FinderPath-Neustart wieder vorhanden. Testskript wartet nun zusätzlich auf abgeschlossenen Start und Aktivierung. |
| Deinstallation | Eigenen installierten Build tatsächlich beendet und in den Papierkorb gelegt; /Applications/FinderPath.app war entfernt; anschließend erfolgreich wieder installiert und Signatur geprüft |

Die Rohprotokolle und Screenshots dieser Entwicklungstests sind nicht Teil des Repositorys. Die Screenshot-/UI-Werkzeuge konnten die 28–30 Punkte hohen Panels teilweise nicht als reguläre App-Fenster auswählen. Deshalb wurden ergänzend eigene AX-/CGEvent-Testskripte und auf das Finder-Testfenster begrenzte Desktop-Captures verwendet. Die Anwendung selbst benötigt dafür keine Bildschirmaufnahme-Berechtigung.

## Gefundene und behobene Fehler

- Leeres Completion-Präfix wurde von Foundation nicht als Treffer behandelt; Punktpräfixe gingen bei zu früher Pfadnormalisierung verloren.
- `AXDocument` fehlt im lokalen Finder; Lesen und Navigation wurden auf typisierte Finder-Apple-Events umgestellt.
- Normales Fensterlevel erzeugte beim Dateiklick ein Rennen mit Finder. Wiederholtes Nachsortieren verhinderte den sichtbaren Blitz nicht zuverlässig. Der finale Ansatz verwendet ein nur bei aktivem Finder sichtbares höheres Panel-Level.
- Bewegungen führten ursprünglich vollständige AX-/Pfadabfragen aus. Jetzt werden währenddessen nur zwischengespeicherte Geometrie und WindowServer-Daten verwendet.
- Eine eigene abgerundete Box passte nicht zur Finder-Kontur. Die eingebettete Fläche wird nun anhand der vollständigen kontinuierlichen Finder-Fensterkontur maskiert.
- `resignKey` wurde auch ohne eigenen Key-Fokus aufgerufen; dadurch konnte ein älteres Finder-Fenster nach vorn kommen. Fokus wird jetzt nur bei tatsächlich eigenem Key-Fokus und gezielter Eingabebestätigung/-abbruch zurückgegeben.
- Identische Fensterpositionen/-größen waren mehrdeutig. Bei mehreren Kandidaten wird die vorderste konkrete Fenster-ID über Finder aufgelöst.
- Workspace-Aktivierung kann der eigentlichen Finder-Fokusaktualisierung vorausgehen; begrenzte Nachprüfungen fangen diesen Übergang ab.
- Deinstallation versuchte ein nicht gefundenes Anmeldeobjekt abzumelden. Abmeldung erfolgt nun ausschließlich bei aktiviertem oder genehmigungspflichtigem Dienst.
- Veraltete Vorschläge wurden beim Beginn neuer Eingaben nicht sofort verworfen; sie werden jetzt vor jeder neuen Anfrage entfernt.

Es gab auch fehlgeschlagene Zwischenläufe. Einige standen mit diesen tatsächlichen Fehlern in Zusammenhang; andere wurden durch zwischenzeitliche App-Aktivierung bzw. parallele Benutzereingaben unterbrochen. Erfolgreiche Aussagen oben beziehen sich auf tatsächlich erfolgreiche Läufe, nicht auf bloß abgesendete UI-Aktionen.

## Ressourcen

- Erster Debug-Build nach vollständiger Eingabe-/Navigationssequenz: Apples `leaks` konnte mit temporärem Debug-Entitlement prüfen und meldete **0 Leaks / 0 verlorene Bytes** bei 60.561 Allokationsknoten. Physischer Footprint 25,0 MB, Peak 25,3 MB.
- Normaler früher Release-Build nach Fenster-/Vollbildtests: physischer Footprint 22,1 MB, Peak 22,9 MB (`sample`).
- RSS lag je nach aufgewärmten AppKit-/Systemseiten ungefähr zwischen 57 und 100 MB. RSS und physischer Footprint sind unterschiedliche Kennzahlen; das 30-MB-Ziel ist beim Footprint in diesen Messungen erreicht, beim RSS nicht.
- Ruhiges 20-Sekunden-Intervall eines frühen aufgewärmten Builds: 0,00 s zusätzliche CPU-Zeit bei 0,01-s-Auflösung. Einflüsse von dauerhaftem Polling wurden vermieden.
- Spätere 20-Sekunden-Messungen direkt nach Start/Neuanbindung bzw. während Arbeit am Finder lagen bei etwa 0,5–0,7 % eines CPU-Kerns. Das sind keine bestätigten Leerlaufmessungen unter 0,1 %. Sie werden nicht als solche ausgegeben.
- Der finale Release-Build enthält kein `get-task-allow`. Der Debug-Build wurde anschließend ersetzt.

Das Bewegungsmaß vergleicht WindowServer-Geometrie. Es ist keine Hochgeschwindigkeitskamera-Messung der tatsächlich präsentierten Pixel und beweist keine perfekte Frame-Synchronität. Ein einmaliger Leak-Test beweist ebenfalls keine langfristige Leak-Freiheit.

- Finaler normaler Release-Sample nach weiteren Tests: physischer Footprint 23,6 MB, Peak 24,6 MB.
- Hintergrundereignisse wurden zuletzt weiter reduziert: Finder-Tastaturmonitor und Hotkey werden bei anderer aktiver App abgemeldet; Hintergrund-AX-Ereignisse lösen keine Fensterabfragen aus.

- Nach der letzten Reduktion der Hintergrundereignisse: 30,02 s aufgewärmtes Hintergrundintervall, 0,00 s zusätzliche CPU-Zeit bei 0,01-s-Auflösung; RSS 78,44 MiB. Damit ist der Messwert für dieses Intervall unter 0,1 %, ohne eine Dauer- oder Aktivnutzungsgarantie abzuleiten.

- Abschließende Bereinigung: Fünf leere native Testfenster blieben nach AX-Schließen-Aktionen ohne Finder-Browsermodell zurück. Ein weiterer Finder-Neustart entfernte sie; danach meldete die Fensterinventur keine Testfenster mehr. FinderPath lief mit demselben PID weiter. Beim anschließenden Öffnen eines echten Programme-Fensters erschien die Leiste wieder, und nach Rückkehr zur vorherigen App waren 0 FinderPath-Panels auf dem Bildschirm.
- Die Testwerkzeuge wurden anschließend auf die eindeutig benannte Fixture statt eines sofort abgefragten Fokusfensters eingegrenzt; fehlgeschlagene Eingabetests versuchen ausschließlich dieses eigene Fenster zu schließen.

## Nicht vollständig abgenommen

Stage Manager war ausgeschaltet und wurde nicht umkonfiguriert. Die öffentliche `canJoinAllApplications`-Option ist für das Panel gesetzt; ein praktischer Stage-Manager-Test steht aus. Beliebige Kombinationen mehrerer Spaces wurden nicht vollständig visuell geprüft. Quick Look konnte in den versuchten Läufen wegen zwischenzeitlicher Aktivierung von Chrome bzw. eines nicht erfolgreichen Services-Aufrufs des Testhosts nicht vollständig geprüft werden. Nach weiterem Nutzerbetrieb ist dafür ein isolierter Prüflauf erforderlich. Konkrete SMB-Server, externe Volumes und iCloud-Downloadzustände wurden ohne entsprechende Testdatenträger nicht live abgenommen. Der Anmeldestart und alle Terminal-/Kontextmenüvarianten sind implementiert, aber nicht in einer vollständigen Systemmatrix geprüft. Ein mehrtägiger Dauerlauf steht aus. Die Anwendung bleibt ein externes Panel und keine echte Finder-Subview.

## Nachprüfung für 1.0.1 am 27.11.2026

- Eingabe und Vorschläge: echte App unter `/Applications` mit derselben lokalen Signieridentität aktualisiert. `layout-test.swift` öffnet ein eigenes Finder-Fenster, tippt über Cmd+L/Cmd+V und liest die sichtbare AX-Geometrie aus. Textfeld 18 Punkte hoch, mittig in einer 28-Punkte-Leiste; Vorschlagszeile 32 Punkte, Text 18 Punkte mit je 7 Punkten Abstand. Screenshot visuell geprüft. Die automatische Tabellenformatierung wird durch explizite Zeilenhöhe und natives Auto Layout ersetzt.
- `ui-test.swift`: vollständiger Lauf mit Cmd+L, C/V/A, Unicode, relativen Pfaden, file-URL und tatsächlicher Dateiauswahl, Pfeiltasten, Tab, Mausauswahl, Enter, Escape und ungültigem Pfad bestanden. Frühere Läufe scheiterten an einer fragilen AX-Abfrage bzw. einer falschen AppleScript-Abfrage der Auswahl und an gleichzeitigem Browser-Tastaturtesten. Die Auswahl wird jetzt unabhängig von Dateiansicht und ausgeblendeten Erweiterungen als echter Finder-Auswahlpfad geprüft. Native und Browser-Eingabetests laufen nacheinander.
- `window-test.swift`: drei Displays mit Skalierungen 2×/1×/2×, Verschieben, Größenwechsel, Minimieren/Wiederherstellen, App-Wechsel, Tab öffnen/Cmd+L/schließen sowie Vollbild ein/aus bestanden. Der Test wartet auf den Abschluss der Tab-Animation, bevor er Cmd+L auslöst. 120 Stichproben nach 12 nativen Inhalt-Klicks: 0 fehlende Panels über Finder.
- Bewegung: der Display Link hängt jetzt am Panel-Fenster, folgt Display-Wechseln und fordert die maximale angeschlossene Bildwiederholrate an. Zwei Läufe mit je 90 WindowServer-Geometrie-Stichproben nach programmgesteuerten AX-Bewegungen bei 60 Hz: Median jeweils 0 Punkte; p95 4,12 bzw. 3,61 Punkte; Maximum 6,08 bzw. 5,10 Punkte. Das ist eine Positionsmessung, keine Messung der sichtbaren Verzögerung in Millisekunden und kein Nachweis perfekter 120-Hz-Nachführung. Ein kleiner Versatz bleibt möglich.
- `multiwindow-test.swift`: zwei eigene Finder-Fenster absichtlich auf identische Position und Größe gebracht. Navigation im vorderen Fenster bestand; der Pfad des hinteren Fensters blieb unverändert. Finder kann nach Fokus-/Tab-Übergängen AX-Fensterobjekte ersetzen. Deshalb prüft FinderBridge die stabile vordere Finder-Fenster-ID direkt in der Apple-Event-Warteschlange vor der Mutation; die fragile AX-Objektgleichheit ist entfernt.
- DMG: mit `hdiutil` erstellt, CRC-Prüfung bestanden, nur lesbar eingehängt, App-Signatur verifiziert, Version 1.0.1 und Applications-Verknüpfung geprüft, wieder ausgehängt. Der öffentliche Build ist ad-hoc signiert und nicht notarisiert. Die lokal installierte App behält ihre lokale Signieridentität.
- README-Illustration: Cursor und jeweiliges Textpräfix stehen in derselben SVG-Textzeile. Keine geschätzten Pixelpositionen oder abgeschnittenen Zeichen mehr.
- Zusätzlicher Fokusfehler bei der Medienaufnahme: Das manuelle AX-Raise am Ende einer Eingabe konnte ein zuvor gespeichertes anderes Fenster aktivieren und dadurch die sichere Navigation ablehnen. Entfernt; AppKit gibt den Key-Fokus zurück. Vollständiger Eingabe-, Überlappungs- und Fenstertest nach dieser Änderung erneut bestanden. Im letzten Bewegungslauf während gleichzeitig laufender Video-Konvertierung: Median 0, p95 5,0, Maximum 20,0 Punkte. Last kann die Nachführung verschlechtern; keine Null-Latenz-Zusage.
- Neue öffentliche Medien aus dem korrigierten Build: 21-Sekunden-GIF und zwei Screenshots. Kontaktbogen geprüft: nur neutrale Demo-Ordner und das eigene Finder-Fenster. Fehlgeschlagene Aufnahmeversuche (abgebrochene Aufnahme, bereits vorhandene Zieldatei und Navigationsabweichung vor der Fokuskorrektur) werden nicht veröffentlicht.
- Website lokal im echten Browser geprüft: 390-Pixel-Mobilansicht sowie 1440-Pixel-Desktop, Light/Dark, keine horizontale Überbreite, alle Bilder geladen, keine Konsolenfehler. Interaktive Vorschau: Pfad eingeben, Tab, Enter, Dateipfad mit Dateimarkierung. SVG-Animation bei 4,9 Sekunden angehalten und Cursor direkt am letzten Zeichen visuell bestätigt. Die Vorschau ist ausdrücklich eine Illustration und keine im Browser laufende Finder-Erweiterung.

Die weiter oben dokumentierten Speicher-/CPU-Messungen stammen aus den vorherigen Builds. Sie wurden durch die UI-Korrektur nicht pauschal erneut bestätigt. Die Grenzen unter „Nicht vollständig praktisch geprüft“ gelten weiterhin.
