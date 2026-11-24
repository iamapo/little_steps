# BabyTagebuch – Spezifikation

Stand: 2026-11-23. Ergebnis der Design-Session (Q1–Q25).

## Ziel

Ein Tagebuch für das eigene Baby: regelmäßige Fotos (Monatsfoto), Messwerte (Gewicht, Größe, Kopfumfang) und Meilensteine/Entdeckungen in einer chronologischen Timeline. Zwei Elternteile pflegen dasselbe Tagebuch über iCloud. Export als Backup-ZIP und als PDF-Erinnerungsbuch.

## Plattform & Architektur

| Thema | Entscheidung |
|---|---|
| Plattformen | iOS zuerst (ab iOS 18). Android später ohne Umbau der Shared-Logik. |
| Shared-Code | Kotlin Multiplatform: `core:domain`, `core:data`, `feature:*` (ViewModels), `shared` (iOS-Umbrella-Framework + Koin-Setup) |
| Architektur | Clean Architecture (Abhängigkeiten zeigen nach innen zu `core:domain`) + MVVM |
| UI | iOS: SwiftUI nach Apple HIG. Android (später): Jetpack Compose. |
| DI | Koin |
| Persistenz | SQLDelight, lokale DB ist Single Source of Truth (offline-fähig) |
| Swift-Interop | Eigener kleiner Flow-Adapter (`BaseViewModel.observe`) statt SKIE – SKIE unterstützt Kotlin 2.4 nicht. |
| Bundle-ID | `com.iamapo.babytagebuch`, Container `iCloud.com.iamapo.babytagebuch` |

## Datenmodell

Alle Datensätze: UUID (`id`), `updatedAt` (Epoch-Millis), `deletedAt` (Soft-Delete, Tombstone), `isDirty` (lokal geändert, noch nicht synchronisiert).

- **Child**: Name, Geburtsdatum (Epoch-Day, leer während der Schwangerschaft), errechneter Termin (optional, vor der Geburt Pflicht), optional Profilfoto. Mehrere Kinder im Modell, UI zeigt eins.
- **Entry**: gehört zu einem Child. Typ `PHOTO`, `MEASUREMENT` oder `MILESTONE`. Zeitpunkt, Titel, Notiz, `isMonthlyPhoto`, `weightGrams`, `heightMm`, `headCircumferenceMm`.
- **Photo**: gehört zu einem Entry (oder als Profilfoto zum Child). Dateiname der Originaldatei (HEIC/JPEG) und Sortierung.

Einheiten: nur metrisch, intern ganze Zahlen (Gramm, Millimeter). Sprache Deutsch, lokalisierbar über einen String-Catalog.

## Funktionen (MVP)

1. **Onboarding**: Kind anlegen (Name, Geburtsdatum, optional Foto). Hinweis, falls iCloud nicht verfügbar ist; die App funktioniert dann lokal.
2. **Timeline**: alle Einträge chronologisch, nach Monaten gruppiert.
3. **Eintrag erstellen/bearbeiten**: Foto (Fotomediathek oder Kamera), Messung, Meilenstein.
4. **Monatsfoto**: eigene Kamera (AVFoundation) mit halbtransparentem Overlay des letzten Monatsfotos und Regler für die Deckkraft. Galerie der Monatsfotos.
5. **Erinnerung**: lokale Benachrichtigung am Monatstag der Geburt, Uhrzeit wählbar. Bis zum 3. Monat optional wöchentlich am Wochentag der Geburt. Die Benachrichtigungsberechtigung wird beim ersten Aktivieren abgefragt.
6. **Wachstum**: Swift-Charts-Linien für Gewicht, Größe und Kopfumfang (ohne WHO-Perzentilen).
7. **Zuletzt gelöscht**: gelöschte Einträge bleiben 30 Tage wiederherstellbar, danach werden sie endgültig entfernt.
8. **App-Sperre**: optional Face ID / Code, standardmäßig aus.
10. **Schwangerschaft**: Tagebuch ab ET statt Geburt. Einträge vor der Geburt bilden die Timeline-Gruppe „Schwangerschaft“ mit SSW-Label (z. B. „SSW 12+3“). Vorlagen (Test, Ultraschall, Herzschlag, Tritte, Geschlecht, Name, Dokumente) nutzen die bestehenden Eintragstypen. Bauchfotos = Monatsfoto-Flag vor der Geburt (Overlay-Kamera mit letztem Bauchfoto). „Baby ist da!“ setzt das Geburtsdatum und öffnet die Geburtsmessung.
11. **Zurücksetzen** (Einstellungen → Backup): „Auf diesem Gerät zurücksetzen“ löscht lokale Daten, Fotos und Sync-Status und lädt aus iCloud neu. „Alles endgültig löschen“ löscht zusätzlich die eigenen iCloud-Zonen (inkl. Freigaben) und verlässt geteilte Tagebücher. Bestätigungsdialog mit „Erst Backup erstellen“, bei aktiver App-Sperre zusätzlich Face ID. Andere eigene Geräte löschen eine Zone mit Grund `.deleted` lokal, statt sie neu hochzuladen.
9. **Fotos** bleiben in der App und in iCloud, kein automatisches Speichern in die Fotos-App.

## Sync (iCloud)

- Schnittstelle `CloudSyncGateway` in `core:domain`; iOS-Implementierung in Swift mit `CKSyncEngine` (eine Engine für die private, eine für die geteilte Datenbank).
- Pro Kind eine Record-Zone `child-<uuid>`, die komplett per `CKShare` geteilt wird (`UICloudSharingController`). Die eingeladene Person hat Lese- und Schreibrechte. Der iCloud-Speicher des Besitzers wird belegt.
- Konflikte: Last-Write-Wins pro Datensatz nach `updatedAt`. Löschungen werden als Tombstones synchronisiert.
- Fotos als `CKAsset` in Originalauflösung. Vorschaubilder werden nur lokal erzeugt.
- Ein späteres Server-Backend implementiert dieselbe Schnittstelle (`SyncRepository`) in Kotlin.

## Export / Import

1. **Backup-ZIP**: `diary.json` (mit `schemaVersion`) und `photos/<dateiname>`. Beim Import wird zusammengeführt: gleiche UUID → der neuere `updatedAt` gewinnt.
2. **PDF-Erinnerungsbuch**: eine Seite pro Lebensmonat mit großem Monatsfoto, Messwerten und Meilensteinen des Monats. Der Zeitraum ist wählbar. Die Seitendaten liefert ein geteilter Use Case (`BuildMemoryBookUseCase`), gerendert wird auf iOS mit `UIGraphicsPDFRenderer`.

## Nicht im MVP

Schlaf, Füttern, Windeln, Impfungen, Arzttermine, WHO-Perzentilen, Widgets, eigener Sync-Server, Android-UI, mehrere Kinder in der UI.
