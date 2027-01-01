# Mundart Diktat

[Read in English](README.md)

Schweizerdeutsch reden, Hochdeutsch schreiben. Eine kleine App für die Menüleiste deines Macs: Taste halten, reden,
loslassen. Der hochdeutsche Text erscheint dort, wo dein Cursor steht.

- **Privat.** Die Erkennung läuft auf deinem Mac, und Aufnahmen werden nicht gespeichert. Ins Internet geht die App nur, wenn du ein Sprachmodell herunterlädst.
- **Schweizer Rechtschreibung.** Immer ss.
- **Eigene Wörter.** In einer Liste stehen Namen und Orte, die das Modell kennen soll.

> **Noch am Anfang.** Wie gut die App frei gesprochene Diktate in verschiedenen Dialekten versteht, haben wir noch nicht gemessen.

## Installieren

Du brauchst einen Mac mit Apple-Chip (M1 oder neuer) und macOS 14 oder neuer.

Fertige Versionen stehen unter [Releases](https://github.com/LucaKern/mundart-diktat/releases).
Falls dort noch keine ist, kannst du die App [selbst bauen](README.md#build-it).

1. Lade `Mundart-Diktat.zip` herunter, öffne die Datei und verschiebe die App in den Ordner «Programme».
2. Öffne die App. macOS meldet, dass es sie nicht prüfen kann, weil sie nicht bei Apple registriert ist. Schliesse die Meldung.
3. Gehe zu Systemeinstellungen > Datenschutz & Sicherheit, scrolle nach unten und klicke bei Mundart Diktat auf **Dennoch öffnen**.

Danach führt dich ein Fenster durch die Einrichtung: Mikrofon erlauben, Bedienungshilfen erlauben, Sprachmodell laden (874 MB).

Wenn die Taste nach einem Update nicht mehr reagiert, entferne die App unter
Systemeinstellungen > Datenschutz & Sicherheit > Bedienungshilfen und erlaube sie neu.

## Benutzen

Halte die **rechte Optionstaste**, rede und lass los. Im Menü kannst du eine andere Taste wählen.
Drückst du beim Halten eine weitere Taste, wird die Aufnahme verworfen. So funktionieren Zeichen wie @ weiterhin.

Landet der Text am falschen Ort, hilft **Letzten Text kopieren** im Menü.

Unter **Sprachmodell** wechselst du zwischen gcoli Turbo (874 MB, schnell) und Gschribe (1,7 GB, grösser und langsamer).

## Was du erwarten kannst

Die App schreibt Hochdeutsch, nicht Dialekt. Im Test des Autors von gcoli Turbo wichen bei vorgelesenen schweizerdeutschen
Sätzen 25,9 % der Wörter vom Vergleichstext ab, beim normalen Whisper-Modell 28,5 %. Manche Abweichungen sagen dasselbe mit anderen Worten.

Hat dich die App falsch verstanden? [Melde den Satz](https://github.com/LucaKern/mundart-diktat/issues/new/choose).
Das geht auch auf Deutsch.

## Lizenz

[MIT](LICENSE). Die Arbeit anderer ist in [THIRD-PARTY.md](THIRD-PARTY.md) aufgeführt.
