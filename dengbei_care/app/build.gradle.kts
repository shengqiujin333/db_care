plugins {
    alias(libs.plugins.androidApplication)
    alias(libs.plugins.jetbrainsKotlinAndroid)
}

android {
    namespace = "com.jinyuni.dengbei_care"
    compileSdk = 34

    defaultConfig {
        applicationId = "com.jinyuni.dengbei_care"
        minSdk = 26
        targetSdk = 34
        versionCode = 10
        versionName = "1.9"

        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"

        // AA-007 A-4：测试专用受控读数入口的编译标记。正式构建（debug/release）恒为 false；
        // 只有 atest 构建类型置 true，且测试代码/清单只存在于 app/src/atest/。
        buildConfigField("boolean", "ATEST_INGEST", "false")
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            signingConfig = signingConfigs.getByName("debug")
        }

        // AA-007 A-4（APP-CI，仅测试包）：与 debug 同源同签名同 applicationId，只额外打入
        // app/src/atest/ 的显式组件广播入口；A-FINAL = debug/release，不含该入口。
        create("atest") {
            initWith(getByName("debug"))
            versionNameSuffix = "-atest"
            isDebuggable = true
            buildConfigField("boolean", "ATEST_INGEST", "true")
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_1_8
        targetCompatibility = JavaVersion.VERSION_1_8
    }
    kotlinOptions {
        jvmTarget = "1.8"
    }
    buildFeatures {
        viewBinding = true
        // AGP 8 默认不生成 BuildConfig；A-4 需要 ATEST_INGEST 标记
        buildConfig = true
    }
    packaging {
        resources {
            excludes += listOf(
                "META-INF/DEPENDENCIES",
                "META-INF/LICENSE",
                "META-INF/LICENSE.txt",
                "META-INF/license.txt",
                "META-INF/NOTICE",
                "META-INF/NOTICE.txt",
                "META-INF/notice.txt",
                "META-INF/ASL2.0"
            )
        }
    }
    testOptions {
        // 宿主机单测（:app:testDebugUnitTest）中加载含 android.util.Log 的云上传类时，
        // 让 android.jar 桩返回默认值而非抛 “not mocked”（AGP 标准做法，仅影响单元测试）。
        unitTests.isReturnDefaultValues = true
    }
}

dependencies {

    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.appcompat)
    implementation(libs.material)
    implementation(libs.androidx.constraintlayout)
    implementation(libs.androidx.lifecycle.livedata.ktx)
    implementation(libs.androidx.lifecycle.viewmodel.ktx)
    implementation(libs.androidx.navigation.fragment.ktx)
    implementation(libs.androidx.navigation.ui.ktx)
    implementation(libs.androidx.legacy.support.v4)
    testImplementation(libs.junit)
    androidTestImplementation(libs.androidx.junit)
    androidTestImplementation(libs.androidx.espresso.core)
    implementation(libs.mpandroidchart)
    implementation(libs.okhttp)
    implementation(libs.espressif)
    implementation(libs.localbroadcast)
    implementation("androidx.annotation:annotation:1.6.0")
    implementation(libs.work.runtime)
//    implementation(libs.paho.service)
    implementation(libs.retrofit )
    implementation(libs.convertergson)
    implementation(libs.lifecycle)
//    implementation(libs.paho.service)
    implementation("com.google.zxing:core:3.5.3")
    implementation(libs.zxingandroidembedded)
    implementation(libs.paho.mqtt){
        exclude( group = "com.google.zxing", module = "core")
    }
}