pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
dependencyResolutionManagement { repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS); repositories { google(); mavenCentral() } }
rootProject.name = "percha-cobros"
include(":app", ":falsa")      // falsa: hace de Yape en las pruebas del emulador. Nunca se publica.
