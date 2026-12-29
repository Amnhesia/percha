plugins { id("com.android.application"); id("org.jetbrains.kotlin.android") }
android {
    namespace = "pe.percha.falsa"
    compileSdk = 35
    defaultConfig { applicationId = (findProperty("paquete") ?: "com.bcp.innovacxion.yapeapp").toString(); minSdk = 26; targetSdk = 35; versionCode = 1; versionName = "prueba" }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    kotlinOptions { jvmTarget = "17" }
}
