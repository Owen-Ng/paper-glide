package com.paperglide.app

import android.content.Context
import android.content.Intent
import com.paperglide.core.AccountBackend
import com.paperglide.core.SupabaseConfig

data class LaunchOverrides(
    val reset: Boolean = false,
    val worstDeath: Boolean = false,
    val endScore: Int? = null,
    val seed: Long? = null,
    val guidedStride: Double? = null,
    val offline: Boolean = false,
    val deleteMode: String? = null,
    val seedBest: Int = 0,
)

/** Set before launch from instrumentation. A normal launch leaves every flag false. */
object DebugLaunch {
    @Volatile var resetStore: Boolean = false
    @Volatile var worstCaseDeath: Boolean = false
    @Volatile var endScore: Int? = null
    @Volatile var seed: Long? = null
    @Volatile var guidedStride: Double? = null
    @Volatile var forceShareFail: Boolean = false
    @Volatile var offline: Boolean = false
    /** "ok", "offline", or "fail". Null uses the real backend. */
    @Volatile var fakeDelete: String? = null
    @Volatile var seedBest: Int = 0

    fun clear() {
        resetStore = false
        worstCaseDeath = false
        endScore = null
        seed = null
        guidedStride = null
        forceShareFail = false
        offline = false
        fakeDelete = null
        seedBest = 0
    }
}

object ShareGate {
    @Volatile var blocked: Boolean = false
    fun blocked(): Boolean = blocked
}

fun launchOverrides(intent: Intent?): LaunchOverrides {
    fun flag(name: String) = intent?.getBooleanExtra(name, false) == true
    val overrides = LaunchOverrides(
        reset = flag("paperGlideResetStore") || DebugLaunch.resetStore.also { DebugLaunch.resetStore = false },
        worstDeath = flag("paperGlideWorstCaseDeath") || DebugLaunch.worstCaseDeath,
        endScore = intent?.getStringExtra("paperGlideEndScore")?.toIntOrNull() ?: DebugLaunch.endScore,
        seed = intent?.getStringExtra("paperGlideSeed")?.toLongOrNull() ?: DebugLaunch.seed,
        guidedStride = intent?.getStringExtra("paperGlideGuidedStride")?.toDoubleOrNull() ?: DebugLaunch.guidedStride,
        offline = flag("paperGlideOffline") || DebugLaunch.offline,
        deleteMode = DebugLaunch.fakeDelete,
        seedBest = DebugLaunch.seedBest,
    )
    ShareGate.blocked = flag("paperGlideForceShareFail") || DebugLaunch.forceShareFail
    return overrides
}

fun accountBackend(context: Context, config: SupabaseConfig, overrides: LaunchOverrides): AccountBackend =
    when (val mode = overrides.deleteMode) {
        null -> if (config.isConfigured && !overrides.offline) SupabaseAccountBackend(context, config) else OfflineBackend
        else -> FakeDeleteBackend(mode)
    }
