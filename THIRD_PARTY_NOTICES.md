# Third-party notices

The [MIT License](LICENSE) covers DeskGlide’s own code and assets. Third-party components retain their respective terms.

| Component | Use | License |
| --- | --- | --- |
| [Gradle Wrapper 8.13](https://github.com/gradle/gradle/tree/v8.13.0) | Android build scripts and the bundled wrapper JAR | [Apache 2.0](docs/licenses/Apache-2.0.txt) |
| [ZXing Core 3.5.4](https://github.com/zxing/zxing) | Android QR scanning | [Apache 2.0](docs/licenses/Apache-2.0.txt) |
| [Bouncy Castle Java 1.87](https://github.com/bcgit/bc-java) | Android TLS client, provider and utilities | [Bouncy Castle license](docs/licenses/BouncyCastle.txt) |

Gradle downloads the Android libraries at build time. Their versions and the test dependencies are declared in [android/app/build.gradle](android/app/build.gradle). Keep the applicable license and copyright notices when redistributing a build.
