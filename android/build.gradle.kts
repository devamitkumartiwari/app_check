group = "com.devamitkumartiwari.appcheck_kit"
version = "1.0-SNAPSHOT"

buildscript {
    val kotlinVersion = "2.4.20"
    repositories {
        google()
        mavenCentral()
    }

    dependencies {
        classpath("com.android.tools.build:gradle:9.3.1")
        classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:$kotlinVersion")
    }
}

// Huawei AppGallery support is opt-in: add `appcheck_kit.huawei=true` to the app's
// android/gradle.properties. Only then are the HMS SDK and Huawei's Maven repository used.
val huaweiEnabled = (rootProject.findProperty("appcheck_kit.huawei") as String?)?.trim()?.toBoolean() == true

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// The HMS SDK is only published on Huawei's repository. Add it to every project of the
// app (the app module resolves this plugin's dependencies too), so apps need no setup.
if (huaweiEnabled) {
    rootProject.allprojects {
        repositories {
            maven { url = uri("https://developer.huawei.com/repo/") }
        }
    }
}

plugins {
    id("com.android.library")
}

android {
    namespace = "com.devamitkumartiwari.appcheck_kit"

    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    sourceSets {
        getByName("main") {
            java.srcDirs("src/main/kotlin", if (huaweiEnabled) "src/huawei/kotlin" else "src/nohuawei/kotlin")
        }
        getByName("test") {
            java.srcDirs("src/test/kotlin")
        }
    }

    defaultConfig {
        minSdk = 24
    }

    testOptions {
        unitTests {
            isIncludeAndroidResources = true
            // android.jar stubs return defaults so plain model classes work on the JVM.
            isReturnDefaultValues = true
            all {
                it.useJUnitPlatform()

                it.outputs.upToDateWhen { false }

                it.testLogging {
                    events("passed", "skipped", "failed", "standardOut", "standardError")
                    showStandardStreams = true
                }
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    implementation("com.google.android.play:app-update:2.1.0")
    if (huaweiEnabled) implementation("com.huawei.hms:appservice:6.16.2.300")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")

    testImplementation("org.jetbrains.kotlin:kotlin-test")
    testImplementation("org.junit.jupiter:junit-jupiter:5.12.2")
    testRuntimeOnly("org.junit.platform:junit-platform-launcher")
}
