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

## Vor dem ersten Release

- Das CloudKit-Schema in der Development-Umgebung durch einmalige Nutzung anlegen und im CloudKit-Dashboard nach Production deployen.
- App-Icon in `Assets.xcassets/AppIcon.appiconset` ergänzen.
