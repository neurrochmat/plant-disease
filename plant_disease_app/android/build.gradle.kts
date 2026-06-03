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
}
subprojects {
    project.evaluationDependsOn(":app")
}

subprojects {
    val configureAction: Project.() -> Unit = {
        plugins.withId("com.android.application") {
            configure<com.android.build.api.dsl.ApplicationExtension> {
                if (compileSdk == null || compileSdk!! < 34) {
                    compileSdk = 34
                }
            }
        }
        plugins.withId("com.android.library") {
            configure<com.android.build.api.dsl.LibraryExtension> {
                if (compileSdk == null || compileSdk!! < 34) {
                    compileSdk = 34
                }
            }
        }
    }

    if (state.executed) {
        configureAction()
    } else {
        afterEvaluate { configureAction() }
    }
}

subprojects {
    configurations.all {
        resolutionStrategy {
            force("org.tensorflow:tensorflow-lite:2.17.0")
            force("org.tensorflow:tensorflow-lite-gpu:2.17.0")
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
