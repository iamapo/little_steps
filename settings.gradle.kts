pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "BabyTagebuch"
include(":core:domain")
include(":core:data")
include(":core:presentation")
include(":feature:diary")
include(":feature:growth")
include(":feature:settings")
include(":feature:backup")
include(":shared")
