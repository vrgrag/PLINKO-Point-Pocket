allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

// ------------------------------------------------------------------
// Force every Android library subproject to compile against the same
// compileSdk as :app (36).  Some plugins still ship with compileSdk=34
// while their transitive deps require 36 → Gradle's CheckAarMetadata
// aborts the build.  See gray_part_pitfalls.md §2 + §7.
//
// This block MUST be registered BEFORE evaluationDependsOn(":app"),
// otherwise Gradle refuses to attach an afterEvaluate callback with:
//   "Cannot run Project.afterEvaluate when the project is already
//    evaluated" (pitfalls §7).
// ------------------------------------------------------------------
subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)

    afterEvaluate {
        extensions
            .findByType(com.android.build.gradle.LibraryExtension::class.java)
            ?.apply {
                if ((compileSdk ?: 0) < 36) {
                    compileSdk = 36
                }
            }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
