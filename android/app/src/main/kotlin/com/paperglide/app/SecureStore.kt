package com.paperglide.app

import android.content.Context
import android.content.SharedPreferences
import android.util.Base64
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import com.paperglide.core.BoardEntry
import com.paperglide.core.BoardPeriod
import com.paperglide.core.CachedBoard
import com.paperglide.core.LeaderboardPage
import com.paperglide.core.RunSyncState
import com.paperglide.core.CloudStore
import com.paperglide.core.GameStorage
import com.paperglide.core.SessionStore
import com.paperglide.core.StoredRun
import com.paperglide.core.StoredSession
import org.json.JSONObject
import java.time.Instant

/** Keystore-backed prefs. This file is excluded from Auto Backup and device transfer. */
class KeystorePrefs(context: Context) {
    val prefs: SharedPreferences = EncryptedSharedPreferences.create(
        context,
        FILE,
        MasterKey.Builder(context).setKeyScheme(MasterKey.KeyScheme.AES256_GCM).build(),
        EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
        EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
    )

    fun clear() {
        prefs.edit().clear().commit()
    }

    companion object {
        const val FILE = "paper_glide_secure"
    }
}

class PrefSessionStore(private val secure: SharedPreferences) : SessionStore {
    override fun load(): StoredSession? {
        val user = secure.getString(USER, null) ?: return null
        val access = secure.getString(ACCESS, null) ?: return null
        val refresh = secure.getString(REFRESH, null) ?: return null
        val expires = secure.getLong(EXPIRES, 0L)
        if (expires == 0L) return null
        return StoredSession(user, access, refresh, Instant.ofEpochMilli(expires))
    }

    override fun save(session: StoredSession) {
        secure.edit()
            .putString(USER, session.userID)
            .putString(ACCESS, session.accessToken)
            .putString(REFRESH, session.refreshToken)
            .putLong(EXPIRES, session.expiresAt.toEpochMilli())
            .commit()
    }

    override fun clear() {
        secure.edit().remove(USER).remove(ACCESS).remove(REFRESH).remove(EXPIRES).commit()
    }

    companion object {
        const val USER = "user_id"
        const val ACCESS = "access_token"
        const val REFRESH = "refresh_token"
        const val EXPIRES = "expires_at"
    }
}

class PrefGameStorage(private val prefs: SharedPreferences) : GameStorage {
    override fun loadBestScore(): Int = prefs.getInt(BEST, 0)
    override fun saveBestScore(score: Int) { prefs.edit().putInt(BEST, score).apply() }
    override fun loadCoachCompleted(): Boolean = prefs.getBoolean(COACH, false)
    override fun saveCoachCompleted(completed: Boolean) { prefs.edit().putBoolean(COACH, completed).apply() }
    override fun clear() { prefs.edit().remove(BEST).remove(COACH).apply() }

    companion object {
        const val BEST = "paperGlide.bestScore"
        const val COACH = "paperGlide.coachCompleted"
    }
}

/** Runs, name, boards, and the launch-prompt flag. Same encrypted file as the anon session. */
class PrefCloudStore(private val secure: SharedPreferences) : CloudStore {
    override fun loadRuns(): List<StoredRun> = decodeRuns(secure.getString(RUNS, null))
    override fun saveRuns(runs: List<StoredRun>) {
        secure.edit().putString(RUNS, encodeRuns(runs)).commit()
    }
    override fun loadUsername() = secure.getString(NAME, null)
    override fun saveUsername(username: String?) {
        secure.edit().putString(NAME, username).commit()
    }
    override fun loadUserID() = secure.getString(USER, null)
    override fun saveUserID(userID: String?) {
        secure.edit().putString(USER, userID).commit()
    }
    override fun loadBoard(period: BoardPeriod): CachedBoard? = decodeBoard(secure.getString(boardKey(period), null))
    override fun saveBoard(board: CachedBoard?, period: BoardPeriod) {
        if (board == null) secure.edit().remove(boardKey(period)).commit()
        else secure.edit().putString(boardKey(period), encodeBoard(board)).commit()
    }
    override fun loadLaunchPromptDismissed() = secure.getBoolean(DISMISSED, false)
    override fun saveLaunchPromptDismissed(dismissed: Boolean) {
        secure.edit().putBoolean(DISMISSED, dismissed).commit()
    }
    override fun clear() {
        secure.edit().remove(RUNS).remove(NAME).remove(USER).remove(DISMISSED).apply {
            BoardPeriod.entries.forEach { remove(boardKey(it)) }
        }.commit()
    }

    companion object {
        const val RUNS = "cloud_runs"
        const val NAME = "cloud_username"
        const val USER = "cloud_user_id"
        const val DISMISSED = "launch_prompt_dismissed"
        fun boardKey(period: BoardPeriod) = "board_${period.name}"
    }
}

class PrefAnalyticsDisk(private val secure: SharedPreferences) : com.paperglide.core.AnalyticsDisk {
    override fun load(): List<com.paperglide.core.QueuedEvent> = decodeEvents(secure.getString(KEY, null))
    override fun save(events: List<com.paperglide.core.QueuedEvent>) {
        secure.edit().putString(KEY, encodeEvents(events)).commit()
    }
    fun clear() { secure.edit().remove(KEY).commit() }
    companion object { const val KEY = "analytics_queue" }
}

private fun encodeBoard(board: CachedBoard): String {
    val page = board.page
    val lines = page.entries.joinToString("\n") { "${it.rank}\t${it.username}\t${it.score}\t${it.isYou}" }
    val you = page.you?.let { "${it.rank}\t${it.username}\t${it.score}\t${it.isYou}" }.orEmpty()
    return "${page.fetchedAt}\n$you\n--\n$lines"
}

private fun decodeBoard(raw: String?): CachedBoard? {
    if (raw.isNullOrBlank()) return null
    val parts = raw.split("\n--\n", limit = 2)
    if (parts.size != 2) return null
    val head = parts[0].split('\n')
    val fetched = runCatching { Instant.parse(head.first()) }.getOrNull() ?: return null
    val you = head.drop(1).firstOrNull()?.let(::decodeEntry)
    val entries = parts[1].lineSequence().filter { it.isNotBlank() }.mapNotNull(::decodeEntry).toList()
    return CachedBoard(LeaderboardPage(entries, you, fetched))
}

private fun decodeEntry(line: String): BoardEntry? {
    val bits = line.split('\t')
    if (bits.size != 4) return null
    return BoardEntry(bits[0].toIntOrNull() ?: return null, bits[1], bits[2].toIntOrNull() ?: return null, bits[3].toBoolean())
}

private fun encodeRuns(runs: List<StoredRun>): String =
    runs.joinToString("\n") { "${it.id}\t${it.score}\t${it.durationSeconds}\t${it.playedAt}\t${it.state}" }

private fun decodeRuns(raw: String?): List<StoredRun> =
    raw?.lineSequence()?.filter { it.isNotBlank() }?.mapNotNull { line ->
        val parts = line.split('\t')
        if (parts.size != 5) return@mapNotNull null
        runCatching {
            StoredRun(parts[0], parts[1].toInt(), parts[2].toDouble(), Instant.parse(parts[3]), RunSyncState.valueOf(parts[4]))
        }.getOrNull()
    }?.toList().orEmpty()

private fun encodeEvents(events: List<com.paperglide.core.QueuedEvent>): String =
    events.joinToString("\n") {
        listOf(it.id, it.kind.name, it.occurredAt.toString(), it.page.orEmpty(), it.control.orEmpty(), it.count?.toString().orEmpty(), it.category.orEmpty(), it.text.orEmpty()).joinToString("\t")
    }

private fun decodeEvents(raw: String?): List<com.paperglide.core.QueuedEvent> =
    raw?.lineSequence()?.filter { it.isNotBlank() }?.mapNotNull { line ->
        val parts = line.split('\t')
        if (parts.size < 3) return@mapNotNull null
        runCatching {
            com.paperglide.core.QueuedEvent(
                id = parts[0],
                kind = com.paperglide.core.AnalyticsKind.valueOf(parts[1]),
                occurredAt = Instant.parse(parts[2]),
                page = parts.getOrNull(3)?.ifBlank { null },
                control = parts.getOrNull(4)?.ifBlank { null },
                count = parts.getOrNull(5)?.toIntOrNull(),
                category = parts.getOrNull(6)?.ifBlank { null },
                text = parts.getOrNull(7)?.ifBlank { null },
            )
        }.getOrNull()
    }?.toList().orEmpty()

fun userIdFromJwt(token: String): String? {
    val parts = token.split('.')
    if (parts.size < 2) return null
    return try {
        val payload = Base64.decode(parts[1], Base64.URL_SAFE or Base64.NO_WRAP or Base64.NO_PADDING)
        JSONObject(String(payload)).optString("sub").ifBlank { null }
    } catch (_: Exception) {
        null
    }
}
