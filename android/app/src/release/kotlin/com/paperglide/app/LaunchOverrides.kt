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

fun launchOverrides(intent: Intent?): LaunchOverrides = LaunchOverrides()

fun accountBackend(context: Context, config: SupabaseConfig, overrides: LaunchOverrides): AccountBackend =
    if (config.isConfigured && !overrides.offline) SupabaseAccountBackend(context, config) else OfflineBackend

object ShareGate {
    fun blocked(): Boolean = false
}
