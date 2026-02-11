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

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
    project.evaluationDependsOn(":app")

    // Fix for twitter_login package missing namespace (AGP 8.x compatibility)
    if (project.name == "twitter_login") {
        project.afterEvaluate {
            val androidExtension = project.extensions.findByName("android")
            if (androidExtension != null) {
                (androidExtension as? com.android.build.gradle.LibraryExtension)?.let {
                    it.namespace = "com.maru.twitter_login"
                }
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
