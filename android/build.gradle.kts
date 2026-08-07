allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.buildDir = File(rootDir, "../build")

subprojects {
    // Keep Flutter app output under root /build for flutter tool discovery,
    // but do not remap external plugin modules from Pub cache.
    if (path == ":app") {
        buildDir = File(rootProject.buildDir, name)
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.buildDir)
}
