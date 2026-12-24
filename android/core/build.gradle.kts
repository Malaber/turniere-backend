plugins { kotlin("jvm") version "2.2.21" }
kotlin { jvmToolchain(17) }
dependencies {
    compileOnly("org.json:json:20250517")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    testImplementation("com.squareup.okhttp3:mockwebserver:4.12.0")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20250517")
}

tasks.test {
    inputs.property("live", providers.environmentVariable("TURNIERE_LIVE_READ_ONLY").orElse("0"))
}
