# Babytagebuch

Kotlin-Multiplatform-App (iOS zuerst, Android vorbereitet) für Fotos, Messungen und Entdeckungen des eigenen Babys mit iCloud-Sync und Teilen über CloudKit.
Spezifikation: `docs/SPEC.md`.

## Module

- `core:domain` – Modelle, Repository-Schnittstellen, Use Cases (rein Kotlin)
- `core:data` – SQLDelight-Implementierung der Repositories
- `core:presentation` – `BaseViewModel` mit `observe()`-Brücke für Swift
- `feature:diary|growth|settings|backup` – ViewModels pro Feature
- `shared` – Koin-Verdrahtung und iOS-Framework `Shared` (`AppContainer`)
- `iosApp` – SwiftUI-App, CloudKit-Sync (`sync/cloudKitSync.swift`, `CKSyncEngine`), Kamera, ZIP- und PDF-Export

## Bauen und testen

```bash
./gradlew :core:domain:iosSimulatorArm64Test :core:data:iosSimulatorArm64Test \
          :feature:diary:iosSimulatorArm64Test :shared:iosSimulatorArm64Test
cd iosApp && xcodegen generate     # erzeugt BabyTagebuch.xcodeproj aus project.yml
```

Dann `iosApp/BabyTagebuch.xcodeproj` in Xcode öffnen. Beim ersten signierten Build legt Xcode die App-ID und den Container `iCloud.com.iamapo.babytagebuch` an (Signing & Capabilities).

Debug-Startargumente: `-disableCloudSync` (unsignierte Builds; ohne iCloud-Entitlement stürzt `CKContainer` ab), `-seedDemoData` (Demodaten), `-tab <0-3>`.

## Debug und Release

| | Debug | Release |
|---|---|---|
| Bundle-ID | `com.iamapo.babytagebuch.debug` | `com.iamapo.babytagebuch` |
| Name / Icon | „Little Steps β“, Icon mit BETA-Band (`AppIconDebug`) | „Little Steps“, `AppIcon` |
| iCloud | Container `iCloud.com.iamapo.babytagebuch`, Development-Umgebung | gleicher Container, Production-Umgebung (TestFlight/App Store) |
| Debug-Code (`#if DEBUG`) | aktiv | entfernt |

Beide Apps lassen sich nebeneinander installieren und haben getrennte lokale Daten. Run in Xcode baut Debug, Archive baut Release. Achtung: Auch ein Release-Build, der direkt aus Xcode installiert wird, nutzt die CloudKit-Development-Umgebung; Production gibt es nur bei TestFlight- und App-Store-Builds.

Versionen werden in `iosApp/project.yml` gepflegt (`MARKETING_VERSION`, `CURRENT_PROJECT_VERSION`), danach `xcodegen generate`. Jeder Upload braucht eine höhere `CURRENT_PROJECT_VERSION`.

## Release über TestFlight

1. Einmalig: Beim ersten signierten Debug-Build registriert Xcode die App-ID `…babytagebuch.debug`. Unter Signing & Capabilities prüfen, dass dort der Container `iCloud.com.iamapo.babytagebuch` angehakt ist.
2. Einmalig in App Store Connect: App mit der Bundle-ID `com.iamapo.babytagebuch` anlegen.
3. Vor jedem Release mit neuen Feldern: Debug-Version benutzen, damit das Schema in Development entsteht (alle Record-Typen und Felder, z. B. `dueDateEpochDay`), dann in der CloudKit Console „Deploy Schema Changes…“ nach Production.
4. Version und Build-Nummer in `project.yml` erhöhen, `xcodegen generate`, committen und taggen (`git tag -a vX.Y.Z`).
5. Xcode: Zielgerät „Any iOS Device (arm64)“ → Product → Archive → Distribute App → App Store Connect. Xcode setzt dabei automatisch `aps-environment` und die CloudKit-Umgebung auf Production.
6. In TestFlight installieren.
