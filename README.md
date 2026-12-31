# Vorratswacht

Notvorrat planen, verwalten und im Blick behalten. Offline, ohne Konto, ohne Werbung, ohne Tracking.

> Keine amtliche Anwendung. Im Ernstfall gelten die Anweisungen der Behörden.

## Screenshots

<p>
  <img src="docs/screenshots/uebersicht.png" width="160" alt="Übersicht mit Reichweite in Tagen">
  <img src="docs/screenshots/vorrat.png" width="160" alt="Vorratsliste mit Ablaufdaten">
  <img src="docs/screenshots/checklisten.png" width="160" alt="Checklisten">
  <img src="docs/screenshots/einkaufsliste.png" width="160" alt="Einkaufsliste mit fehlenden Mengen">
  <img src="docs/screenshots/uebersicht-dunkel.png" width="160" alt="Übersicht im Dark Mode">
</p>

## Funktionen

- Haushaltsprofil und Bedarf für 3–28 Tage auf Basis der BLE-Vorratstabelle
- Reichweite in Tagen mit der Gruppe, die zuerst ausgeht
- Bestand mit MHD und Verbrauchsdatum, Ausbuchen per Wischgeste
- Lokale Erinnerungen und halbjährlicher Vorratscheck
- Checklisten, Einkaufsliste, Notfallanleitung
- Barcode-Scan (Open Food Facts nur nach Zustimmung) und Datumsscan auf dem Gerät (Android)
- Backup und Wiederherstellung als JSON, Deutsch und Englisch

Noch nicht enthalten: Kassenbon-Scan, Widgets, iCloud-Sync, Tablet-Seitenleiste.

## Entwicklung

Flutter 3.50.4 und Java 21.

```sh
flutter pub get
flutter run
flutter test
(cd packages/core_calc && dart test)
flutter test --update-goldens tool/screenshots_test.dart   # Screenshots neu erzeugen
dart run build_runner build   # nach Änderungen an lib/data/database.dart
```

| Pfad | Inhalt |
|---|---|
| `packages/core_calc` | Bedarf, Reichweite, Termine, Datumsparser (reines Dart) |
| `lib/data` | Datenbank (Drift), Repository, Backup |
| `lib/domain` | Regeln für Bestand und Erinnerungen, Einstellungen, Inhalte |
| `lib/services` | Benachrichtigungen, Open Food Facts, Datumsscan |
| `lib/ui` | Oberfläche |
| `assets/content` | Checklisten und Notfallanleitung |

## Release

1. Einmalig den Signaturschlüssel anlegen und sicher aufbewahren. Ohne ihn sind keine Updates möglich.

   ```sh
   keytool -genkeypair -v -keystore release.jks -alias vorratswacht \
     -keyalg RSA -keysize 4096 -validity 10000
   base64 -w0 release.jks   # macOS: base64 -i release.jks
   ```

2. Unter *Settings → Secrets and variables → Actions* anlegen:

   | Secret | Inhalt |
   |---|---|
   | `ANDROID_KEYSTORE_BASE64` | Ausgabe von `base64` |
   | `ANDROID_KEYSTORE_PASSWORD` | Keystore-Passwort |
   | `ANDROID_KEY_ALIAS` | `vorratswacht` |
   | `ANDROID_KEY_PASSWORD` | nur falls abweichend vom Keystore-Passwort |

3. Version veröffentlichen:

   ```sh
   git tag v0.1.0 && git push origin v0.1.0
   ```

Der Workflow testet, baut und veröffentlicht ein GitHub-Release mit APKs (universell, arm64, armv7, x86_64), AAB und Prüfsummen. Ohne Secrets entsteht ein als „test“ markiertes Vorab-Release ohne AAB.

Für die meisten Handys ist `arm64-v8a` richtig. Danach bei derselben Variante bleiben: Die APKs je Architektur haben höhere Versionscodes als das universelle, ein Wechsel zurück gilt als Downgrade.

Lokal signieren: `android/key.properties` mit `storeFile`, `storePassword`, `keyAlias` und `keyPassword` anlegen (wird nicht eingecheckt).

## Datenquellen und Annahmen

- Mengen je Lebensmittelgruppe: BLE, [Vorratstabelle](https://www.ernaehrungsvorsorge.de/private-vorsorge/notvorrat/vorratstabelle/) und die Variante für ovo-lacto-vegetarische Ernährung, abgerufen am 31.12.2026. Übernommen sind nur die Summen, keine Texte oder Bilder. Eine ausdrückliche Nachnutzungslizenz nennt die Seite nicht; vor einer Store-Veröffentlichung bei der BLE nachfragen.
- Nicht amtlich, sondern eigene Schätzwerte: Altersfaktoren, Zuschläge für Schwangerschaft und Stillzeit, Haustiere, vegane Tabelle. Alle Werte stehen in `packages/core_calc/assets/need_table_v1.json`.
- Produktdaten: [Open Food Facts](https://world.openfoodfacts.org), ODbL.
- Ein überschrittenes Verbrauchsdatum zählt nicht mehr zum Vorrat, ein überschrittenes MHD schon.

## Datenschutz technisch

- Der Datumsscan (und auf Android der Barcode-Scan) nutzt Google ML Kit auf dem Gerät. Die Komponenten, über die ML Kit Nutzungsmetriken sendet, sind im Android-Manifest entfernt. Auf iOS ist das nicht möglich, deshalb ist der Datumsscan dort abgeschaltet.
- Android-Cloud-Backups sind deaktiviert, damit Daten das Gerät nur über das eigene Backup verlassen.

## Lizenz

[MIT](LICENSE)
