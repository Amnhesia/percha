import groovy.json.JsonSlurper

plugins { id("com.android.application"); id("org.jetbrains.kotlin.android") }

// La misma dirección y llave pública que usan las webs. En las pruebas se apunta a un servidor de mentira: -Pservidor=http://10.0.2.2:8099
val publico = JsonSlurper().parse(rootDir.resolve("../../publico.json")) as Map<*, *>
val servidor = (findProperty("servidor") ?: publico["SUPABASE_URL"]).toString()

android {
    namespace = "pe.percha.cobros"
    compileSdk = 35
    defaultConfig {
        applicationId = "pe.percha.cobros"
        minSdk = 26
        targetSdk = 35
        versionCode = 6
        versionName = "1.5"
        buildConfigField("String", "SERVIDOR", "\"$servidor\"")
        buildConfigField("String", "SHALOM", "\"${findProperty("shalom") ?: "https://shalom.com.pe"}\"")
        buildConfigField("String", "GESTION", "\"${findProperty("gestion") ?: "https://amnhesia.github.io/percha/gestion/"}\"")
        buildConfigField("String", "MARCA", "\"${findProperty("marca") ?: ""}\"")       // solo en las pruebas: el emulador no es Xiaomi
        buildConfigField("String", "LLAVE_PUBLICA", "\"${publico["SUPABASE_ANON_KEY"]}\"")
    }
    buildFeatures { buildConfig = true }
    buildTypes {
        release { isMinifyEnabled = true; proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt")) }
        // Igual que la que se instala de verdad, pero puede hablar con el servidor de mentira del emulador.
        create("prueba") { initWith(getByName("release")); signingConfig = signingConfigs.getByName("debug") }
    }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    kotlinOptions { jvmTarget = "17" }
    lint { warningsAsErrors = false; abortOnError = true }
}

dependencies {
    implementation("com.google.zxing:core:3.5.3")      // lee el QR dentro del celular. Es la única librería.
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303")      // el de Android no funciona fuera de un celular
}
