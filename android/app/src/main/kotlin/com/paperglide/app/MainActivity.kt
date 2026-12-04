package com.paperglide.app

import android.os.Bundle
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.PredictiveBackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Modifier
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import androidx.lifecycle.lifecycleScope
import kotlinx.coroutines.flow.collect
class MainActivity : ComponentActivity() {
    private lateinit var model: PaperModel

    override fun onCreate(savedInstanceState: Bundle?) {
        installSplashScreen()
        super.onCreate(savedInstanceState)
        AppContext.holder = applicationContext
        enableEdgeToEdge()
        WindowCompat.setDecorFitsSystemWindows(window, false)
        if (android.os.Build.VERSION.SDK_INT >= 29) {
            window.decorView.isForceDarkAllowed = false
            window.isNavigationBarContrastEnforced = false
            window.isStatusBarContrastEnforced = false
        }
        model = PaperModel(applicationContext, lifecycleScope, intent)
        setContent {
            PaperTheme {
                Box(Modifier.fillMaxSize()) {
                    AndroidView(
                        factory = { GameSurface(it, model) },
                        modifier = Modifier.fillMaxSize(),
                    )
                    val inApp = model.deleteOpen || model.reportOpen || model.discardReport || model.showName || model.screen != Screen.Start
                    BackHandler(enabled = inApp) { model.back() }
                    PredictiveBackHandler(enabled = !inApp) { progress ->
                        progress.collect { }
                        moveTaskToBack(true)
                    }
                    PaperApp(model)
                    LaunchedEffect(model.screen, model.paused) {
                        val play = model.screen == Screen.Play
                        model.immersive = play
                        val controller = WindowInsetsControllerCompat(window, window.decorView)
                        if (play) {
                            controller.hide(WindowInsetsCompat.Type.systemBars())
                            controller.systemBarsBehavior =
                                WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                        } else {
                            controller.show(WindowInsetsCompat.Type.systemBars())
                            controller.isAppearanceLightStatusBars = true
                            controller.isAppearanceLightNavigationBars = true
                        }
                    }
                    LaunchedEffect(model.shareRequested) {
                        if (!model.shareRequested) return@LaunchedEffect
                        model.shareRequested = false
                        try {
                            val launch = Sharing.intent(this@MainActivity, model.score, model.claimedName())
                            startActivity(launch)
                        } catch (error: Throwable) {
                            Sharing.lastError = error.toString()
                        }
                    }
                }
            }
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    fun holdFrames(hold: Boolean) {
        model.framesEnabled = !hold
    }

    fun marker(): String = model.flightLine

    override fun onResume() {
        super.onResume()
        if (::model.isInitialized) {
            Sharing.pendingBanner?.let {
                model.banner = it
                Sharing.pendingBanner = null
            }
        }
    }

    override fun onPause() {
        super.onPause()
        if (::model.isInitialized) model.onPause()
    }
}
