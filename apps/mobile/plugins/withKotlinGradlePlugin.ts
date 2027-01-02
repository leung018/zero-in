import { ConfigPlugin, withProjectBuildGradle } from 'expo/config-plugins'

// TODO: Revert this commit (also will delete this file) when upgrading to expo sdk 59+, then check the Android build still passes

const KOTLIN_CLASSPATH =
  /classpath\(['"]org\.jetbrains\.kotlin:kotlin-gradle-plugin(?::[^'"]*)?['"]\)/

// `android.kotlinVersion` of expo-build-properties doesn't change the Kotlin compiler:
// the unversioned classpath in android/build.gradle resolves to React Native's own version.
const withKotlinGradlePlugin: ConfigPlugin<{ version: string }> = (config, { version }) => {
  return withProjectBuildGradle(config, (config) => {
    const { contents } = config.modResults
    if (!KOTLIN_CLASSPATH.test(contents)) {
      throw new Error('kotlin-gradle-plugin classpath not found in android/build.gradle')
    }

    config.modResults.contents = contents.replace(
      KOTLIN_CLASSPATH,
      `classpath('org.jetbrains.kotlin:kotlin-gradle-plugin:${version}')`
    )
    return config
  })
}

export default withKotlinGradlePlugin
