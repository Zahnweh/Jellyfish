## Jellyfish 2.5.8

### Bugfixes
- **Bedingte Texte ohne Namen der Option**: Hat die gewählte Option einen bedingten Text, wird nur dieser eingefügt. Bisher stand der Name der Option zusätzlich im Text. Optionen ohne bedingten Text werden weiter selbst eingefügt
- **Keine leeren Zeilen mehr**, wo nur die Auswahl oder ein nicht gewählter Text derselben Auswahl stand

**Bitte prüfen:** Soll der Name der Option weiterhin erscheinen, schreibe ihn in den bedingten Text. Das betrifft zum Beispiel Anreden, bei denen „Herr“ oder „Frau“ einen eigenen bedingten Text hat.

## Jellyfish 2.5.7

### Geändert
- **Kürzel lösen nur noch am Wortanfang aus**: Mit dem Kürzel `sg` bleibt „losgehen“ jetzt „losgehen“. Nach Leerzeichen und Satzzeichen funktionieren Kürzel wie gewohnt. Direkt an ein Wort gehängt (`Dankemfg#`) lösen sie nicht mehr aus
- **Beim Login starten**: Jellyfish fragt beim ersten Start, statt sich ungefragt einzutragen

### Bugfixes
- **Autostart** bleibt ausgeschaltet, wenn du ihn in den Einstellungen ausschaltest. Bisher war er nach dem nächsten Start wieder an. Hast du ihn schon ausgeschaltet, fragt Jellyfish nach dem Update einmal nach
- **Falsch ausgelöste Kürzel**: „das g“ löst `sg` nicht mehr aus. Auch nach einem Mausklick oder Tasten wie Pos1 und Ende beginnt ein neues Kürzel
- **Kopierte Bilder und Dateien** sind nach dem Einfügen eines Bausteins weiterhin in der Zwischenablage
- **Einfrieren behoben**: Stand in der Zwischenablage selbst der Text `{ZWISCHENABLAGE}`, blieb Jellyfish bei formatierten Bausteinen mit diesem Platzhalter hängen

## Jellyfish 2.5.6

### Bugfixes
- **Tippen im Team**: Speichert jemand anderes, während du schreibst, bleibt der Cursor jetzt an seiner Stelle. In 2.5.5 sprang er an den Textanfang
- **Auswahl mit Uhrzeit**: Beginnt die erste Option mit der aktuellen Uhrzeit, wird sie nicht mehr abgeschnitten (aus „09:55 Uhr“ wurde „55 Uhr“). Betroffene Auswahlen bitte einmal öffnen und mit „Übernehmen“ speichern

## Jellyfish 2.5.5

**Wichtig für Teams:** Bitte auf allen Rechnern aktualisieren. Ältere Versionen können Änderungen anderer weiterhin überschreiben.

### Neu
- **Farbige Chips statt `{…}`**: Platzhalter erscheinen im Text als anklickbare Chips. Ein Klick öffnet den Editor, so lassen sich Datum, Uhrzeit, Datumsrechnung, Auswahl, Bedingungen und optionale Texte jederzeit nachträglich ändern
- **Zusammengehöriges auf einen Blick**: Eine Auswahl und die Texte, die sie steuert, haben dieselbe Farbe und Nummer. Beim Darüberfahren leuchtet die ganze Gruppe auf
- **Neue Oberfläche** für Hauptfenster, Ausfüllfenster, Schnellsuche, Einstellungen und Menüs, in Hell und Dunkel, mit Symbolen von Lucide

Das Speicherformat bleibt gleich. Bestehende Bausteine und Team-Ordner funktionieren unverändert weiter.

### Bugfixes
- **Gleiche Auswahlfelder** in einem Baustein lassen sich jetzt unabhängig voneinander beantworten
- **Optionen mit Doppelpunkt** wie „10:00 Uhr“ werden richtig gelesen
- **Formatierte Bausteine** mit optionalem Text ohne eigenen Inhalt werden nicht mehr beschädigt
- **Schnellsuche**: Datumsangaben in formatierten Bausteinen werden schon im Ausfüllfenster eingesetzt
- **Suche in langen Auswahllisten** stürzt ohne Treffer nicht mehr ab
- **Gleichzeitiges Arbeiten im Team**: Änderungen anderer werden vor jedem Speichern Baustein für Baustein übernommen, statt überschrieben zu werden. Ändern zwei Personen denselben Baustein, gilt der zuletzt gespeicherte Stand
- **Beschädigte oder nicht erreichbare Dateien**: Jellyfish überschreibt sie nicht mehr, sondern zeigt eine Meldung mit dem Pfad
- **Fehler beim Speichern** werden jetzt angezeigt. Scheitert das Teilen eines Ordners, bleiben die Bausteine an ihrem bisherigen Ort
- **„Mit Team teilen“ ohne Team-Ordner** ließ Ordner und Bausteine verschwinden. Der Menüpunkt ist dann jetzt gesperrt
- **Rechtsklick** wirkt auf den angeklickten Eintrag, nicht mehr auf den markierten
- **Ordner löschen**: Die Rückfrage zählt jetzt auch die Bausteine in Unterordnern mit

### Verbesserungen
- Vor dem Löschen eines Textbausteins kommt eine Rückfrage
- Bei jedem Start entsteht eine lokale Sicherungskopie der Textbausteine unter `~/Library/Application Support/Jellyfish/Backup`

## Jellyfish 2.5.4

### Bugfixes
- **App-Icon im Release**: Das Icon fehlte im Download von 2.5.3 (Standard-Icon). Der Release-Build kompiliert das Icon jetzt zuverlässig und bricht ab, falls es fehlt
- Alle Baustein-Symbole (Kalender, Zwischenablage, Rechner, optionaler Block, Bedingung) sind jetzt auch im Release-Build enthalten

## Jellyfish 2.5.3

### Verbesserungen
- **Neues App-Icon-Design** mit überarbeiteten Hell/Dunkel-/Eingefärbt-Varianten, die macOS automatisch passend zur Systemeinstellung wählt
- Das Icon wird jetzt direkt aus dem Icon-Composer-Quellmaterial kompiliert; vorkompilierte Dateien und Workarounds entfallen

## Jellyfish 2.5.2

### Verbesserungen
- **Automatisches App-Icon je nach Erscheinungsbild**: Das Jellyfish-Icon passt sich in Finder, Dock, Launchpad und Spotlight jetzt selbstständig an Hell/Dunkel sowie an „Eingefärbt"/„Klar" (macOS 26) an — ganz ohne dass die App laufen muss. Der bisherige Laufzeit-Workaround wurde entfernt

## Jellyfish 2.5.1

### Bugfixes
- **Vorschau: Unterstreichung nach Link-Baustein** – Wenn ein Baustein mit Link (blau, unterstrichen) geöffnet und danach ein anderer Baustein ausgewählt wurde, erschien dessen Text komplett unterstrichen. Ursache war eine Attribut-Vererbung im NSTextStorage; der Editor setzt nun immer explizit saubere Attribute beim Laden eines Bausteins.

## Jellyfish 2.5

### Neu
- **Schnellsuche im Menüleisten-Icon**: Klick auf das Jellyfish-Icon öffnet jetzt direkt ein Suchfeld — Snippet-Name und Inhalt werden live durchsucht, Treffer zeigen eine zweizeilige Vorschau (Name + Textvorschau). Klick auf ein Ergebnis fügt das Snippet ein, genau wie beim Tippen des Kürzels (inkl. Platzhalter, Formatierungen und Datum)

## Jellyfish 2.4

### Neu
- **Weitere Zeitformate**: Neue Platzhalter für amerikanisches Datum (`{MM/TT/JJJJ}`, `{MM/TT/JJ}`), ISO 8601 komplett (`{JJJJ-MM-TT HH:MM:SS}`), 12h-Format (`{hh:MM AM/PM}`) sowie einzelne Zeitkomponenten (`{HH}`, `{Min}`, `{Sek}`), Kalenderwoche (`{KW}`) und Quartal (`{Q}`)

## Jellyfish 2.3

### Verbesserungen
- **Pulldown-Snippets: Tastatursteuerung**: Das Auswahlmenü öffnet sich beim Erscheinen des Dialogs automatisch — direkt mit Pfeiltasten navigieren und mit Enter bestätigen, ohne die Maus anzufassen

## Jellyfish 2.2

### Neu
- **Formatierter Text**: Textbausteine können jetzt als „Formatierter Text" angelegt werden — mit Fett, Kursiv, Unterstrichen und Links. Umschalten über das „Inhaltstyp"-Dropdown im Editor
- **Optionaler Block: Standard-Zustand**: Beim Anlegen eines optionalen Blocks kann jetzt festgelegt werden, ob er im Vorschau-Dialog standardmäßig aktiv oder inaktiv ist (`{optional:off:Label}` für default-aus)

### Verbesserungen
- Alle Platzhalter (Datum, Uhrzeit, Rechnung, Zwischenablage, Dropdown, optionale Blöcke) funktionieren jetzt auch in formatierten Textbausteinen
- URL-Dropdowns fügen Links mit lesbarem Anzeige-Text ein — kompatibel mit TinyMCE und anderen RTF-basierten Editoren (z. B. Awesome Support)

## Jellyfish 2.1.1

### Bugfixes
- Optionaler Block: Text erscheint jetzt korrekt in der Vorschau, wenn die Checkbox aktiviert ist
- Dropdown-Dialog: Einfüge-Position wird beim Öffnen des Dialogs gespeichert — verhindert, dass ein zweites Dropdown das erste überschreibt

### Verbesserungen
- Dialog „Optionaler Block": Beschriftung von „Label" auf „Text" geändert, mehrzeiliges Eingabefeld für längere Texte, veraltete Dropdown-Gruppen-Verknüpfung entfernt
- Dropdown-Dialog: Gruppen-Feld entfernt (Bedingte Texte sind über den f(x)-Dialog verfügbar)

## Jellyfish 2.1

### Bugfixes
- Warnung beim Versuch, persönlichen Sync-Ordner und Team-Ordner auf denselben Pfad zu setzen — verhindert doppelte JSON-Dateien im geteilten Ordner

## Jellyfish 2.0

### Neu
- **Cloud-Synchronisation**: Snippets über iCloud Drive, Dropbox oder einen beliebigen Cloud-Dienst auf allen eigenen Geräten synchronisieren — einstellbar unter Einstellungen → Persönlicher Sync
- **Team-Sharing**: Einzelne Ordner selektiv mit dem Team teilen — Team-Sync-Ordner in den Einstellungen konfigurieren, dann per Rechtsklick auf einen Ordner → „Mit Team teilen". Geteilte Ordner sind in der Sidebar mit einem Team-Icon gekennzeichnet
- **Auto-Reload**: Jellyfish erkennt Änderungen durch andere Geräte oder Teammitglieder und aktualisiert die Snippet-Liste automatisch im Hintergrund, ohne Neustart

## Jellyfish 1.6

### Neu
- **Suchfeld-Dropdown**: Optionslisten mit mehr als 10 Einträgen erhalten automatisch ein Suchfeld

### Bugfixes
- Picker-Breite passt sich dynamisch der Fensterbreite an

## Jellyfish 1.5

### Neu
- **CSV-Import/Export**: Snippets als CSV exportieren und importieren
- **TextExpander-Import**: TextExpander-Gruppen direkt importieren

## Jellyfish 1.1.1

### Neu
- **Textbausteine duplizieren**: Bestehende Snippets per Kontextmenü duplizieren

### Verbesserungen
- Fehlermeldung beim Auto-Update zeigt jetzt den genauen Grund an

## Jellyfish 1.0

Erste stabile Version mit vollständigem Feature-Set.

### Neu
- **Dropdown mit bedingten Texten** (f(x)-Button): erstellt Dropdown und optionale Blöcke in einem Dialog
- **Farbkodierung** im Vorschau-Dialog: jeder optionale Block in eigener Farbe, passend zur Checkbox
- **Größeres Vorschau-Fenster**: 50 % Bildschirmbreite × 70 % Höhe
- **Gruppen-Syntax**: `{AUSWAHL:1:...}` gleichwertig zu `{AUSWAHL:G1:...}`
- **Datum-Platzhalter**: 18 Formate, Datumsrechnung, Zwischenablage
- **Optionale Blöcke**: `{optional:Label}...{/optional}`
- **Ordner** mit Unterordnern, Drag & Drop, Umbenennen
- **Suchfeld**: Live-Suche über alle Textbausteine

### Bugfixes
- Dropdowns ohne explizite Gruppe synchronisierten sich fälschlicherweise
- Textexpansion funktioniert bei GUI-Start (macOS 15+)

## Jellyfish 0.0.2

Interner Test-Release für den Auto-Updater.
