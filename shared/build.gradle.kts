plugins {
    alias(libs.plugins.kotlin.multiplatform)
}

kotlin {
    listOf(iosArm64(), iosSimulatorArm64()).forEach { target ->
        target.binaries.all { linkerOpts("-lsqlite3") }
        target.binaries.framework {
            baseName = "Shared"
            isStatic = true
            // CKSyncEngine calls the SyncRepository from background executors.
            binaryOption("objcExportSuspendFunctionLaunchThreadRestriction", "none")
            export(project(":core:domain"))
            export(project(":core:presentation"))
            export(project(":feature:diary"))
            export(project(":feature:growth"))
            export(project(":feature:settings"))
            export(project(":feature:backup"))
        }
    }
    sourceSets {
        commonMain.dependencies {
            api(project(":core:domain"))
            api(project(":core:presentation"))
            api(project(":feature:diary"))
            api(project(":feature:growth"))
            api(project(":feature:settings"))
            api(project(":feature:backup"))
            implementation(project(":core:data"))
            implementation(libs.koin.core)
        }
    }
}
