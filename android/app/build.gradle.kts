import java.util.Properties

plugins {
    id("com.android.application") version "8.13.2"
    id("org.jetbrains.kotlin.android") version "2.2.21"
    id("org.jetbrains.kotlin.plugin.compose") version "2.2.21"
}

val mobileVersion = Properties().apply {
    rootProject.file("../mobile-version.xcconfig").inputStream().use { load(it) }
}

android {
    namespace = "re.turnie"
    compileSdk = 36

    defaultConfig {
        applicationId = "re.turnie"
        minSdk = 26
        targetSdk = 36
        versionCode = mobileVersion.getProperty("ANDROID_BUILD").toInt()
        versionName = mobileVersion.getProperty("MARKETING_VERSION")
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }
    buildTypes {
        debug { applicationIdSuffix = ".debug" }
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            // The graphics-path AAR unconditionally keeps two otherwise unused JNI classes.
            // R8 must prove they are unreachable before we omit its stripped binaries.
            optimization.keepRules { ignoreFrom("androidx.graphics:graphics-path:1.0.1") }
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "release.pro")
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    buildFeatures { compose = true; buildConfig = true }
    testOptions { animationsDisabled = true }
    sourceSets["androidTest"].assets.srcDir("../core/src/test/resources")
}

androidComponents.onVariants(androidComponents.selector().withBuildType("release")) { variant ->
    variant.packaging.jniLibs.excludes.add("**/libandroidx.graphics.path.so")
}

dependencies {
    val compose = platform("androidx.compose:compose-bom:2025.10.01")
    implementation(compose)
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-core")
    implementation("androidx.core:core-ktx:1.17.0")
    implementation("androidx.activity:activity-compose:1.11.0")
    implementation("androidx.navigation:navigation-compose:2.9.8")
    implementation("androidx.lifecycle:lifecycle-viewmodel-ktx:2.9.4")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.9.4")
    implementation(project(":core"))
    androidTestImplementation(compose)
    androidTestImplementation("androidx.compose.ui:ui-test-junit4")
    androidTestImplementation("androidx.test:runner:1.7.0")
    androidTestImplementation("androidx.test.ext:junit:1.3.0")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
}
