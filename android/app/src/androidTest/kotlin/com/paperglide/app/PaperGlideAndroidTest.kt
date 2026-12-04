package com.paperglide.app

import android.content.Intent
import android.graphics.BitmapFactory
import android.os.Build
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.UiDevice
import com.paperglide.core.ShareCard
import com.paperglide.core.ShareMessage
import com.paperglide.core.ShareOffer
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TestRule
import org.junit.runner.Description
import org.junit.runner.RunWith
import org.junit.runners.model.Statement
import java.io.File
import kotlin.math.abs
import kotlin.math.max

@Suppress("DEPRECATION")
private fun nestedIntent(intent: Intent): Intent? =
    if (Build.VERSION.SDK_INT >= 33) intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
    else intent.getParcelableExtra(Intent.EXTRA_INTENT)

@Suppress("DEPRECATION")
private fun streamOf(intent: Intent): android.net.Uri? =
    if (Build.VERSION.SDK_INT >= 33) intent.getParcelableExtra(Intent.EXTRA_STREAM, android.net.Uri::class.java)
    else intent.getParcelableExtra(Intent.EXTRA_STREAM)

private fun dismissFullScreen(device: UiDevice) {
    val labels = listOf("Got it", "GOT IT", "Dismiss", "OK", "Close", "Start")
    for (label in labels) {
        val node = device.findObject(androidx.test.uiautomator.By.text(label)) ?: continue
        if (label == "Start") continue
        node.click()
        return
    }
}

private fun findSaveTarget(device: UiDevice): androidx.test.uiautomator.UiObject2? {
    val selectors = listOf(
        androidx.test.uiautomator.By.text("Save image"),
        androidx.test.uiautomator.By.textContains("Save image"),
        androidx.test.uiautomator.By.descContains("Save image"),
        androidx.test.uiautomator.By.textContains("Save"),
        androidx.test.uiautomator.By.descContains("Save"),
        androidx.test.uiautomator.By.textContains("image"),
        androidx.test.uiautomator.By.descContains("image"),
    )
    val deadline = System.currentTimeMillis() + 8_000
    while (System.currentTimeMillis() < deadline) {
        for (selector in selectors) {
            device.findObject(selector)?.let { return it }
        }
        Thread.sleep(250)
    }
    return null
}

private fun visibleTexts(device: UiDevice): String =
    device.findObjects(androidx.test.uiautomator.By.clazz("android.widget.TextView"))
        .mapNotNull { it.text }
        .filter { it.isNotBlank() }
        .take(20)
        .joinToString(" | ")

private fun clickableLabels(device: UiDevice): String =
    device.findObjects(androidx.test.uiautomator.By.clickable(true)).take(15).joinToString(" | ") {
        it.text ?: it.contentDescription ?: ""
    }

private fun pressAppBack(
    rule: androidx.compose.ui.test.junit4.AndroidComposeTestRule<out TestRule, MainActivity>,
) {
    rule.runOnUiThread {
        rule.activity.onBackPressedDispatcher.onBackPressed()
    }
    rule.waitForIdle()
}

private fun profile(): String =
    InstrumentationRegistry.getArguments().getString("profile") ?: "device"

private fun shot(name: String) {
    val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
    val bitmap = automation.takeScreenshot() ?: return
    val dir = InstrumentationRegistry.getInstrumentation().targetContext.getExternalFilesDir("screenshots")
        ?: return
    dir.mkdirs()
    val file = File(dir, "android-$name-${profile()}-api${Build.VERSION.SDK_INT}.png")
    file.outputStream().use { bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it) }
    bitmap.recycle()
}

class Flags(private val apply: () -> Unit) : TestRule {
    override fun apply(base: Statement, description: Description) = object : Statement() {
        override fun evaluate() {
            DebugLaunch.clear()
            apply()
            try {
                base.evaluate()
            } finally {
                DebugLaunch.clear()
            }
        }
    }
}

@RunWith(AndroidJUnit4::class)
class StartAndBackTest {
    @get:Rule(order = 0)
    val flags = Flags { DebugLaunch.resetStore = true }

    @get:Rule(order = 1)
    val compose = createAndroidComposeRule<MainActivity>()

    @Test fun startShowsActionsAndSystemBackDoesNotAskToExit() {
        compose.onNodeWithTag("playButton").assertIsDisplayed().assertHeightIsAtLeast(48.dp)
        compose.onNodeWithTag("leaderboardButton").assertHeightIsAtLeast(48.dp)
        compose.onNodeWithTag("reportButton").assertIsDisplayed()
        compose.onNodeWithTag("deleteDataButton").assertIsDisplayed()
        compose.onNodeWithTag("paperSurface").assertIsDisplayed()
        compose.onNodeWithTag("nameLaterButton").performScrollTo().performClick()
        compose.waitUntil(5_000) {
            try {
                compose.onNodeWithTag("nameCard").assertDoesNotExist()
                true
            } catch (_: AssertionError) {
                false
            }
        }
        shot("start")
        val device = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation())
        device.pressBack()
        compose.onNodeWithText("exit?", ignoreCase = true).assertDoesNotExist()
        device.wait(androidx.test.uiautomator.Until.gone(androidx.test.uiautomator.By.pkg("com.paperglide.app")), 4_000)
        device.pressRecentApps()
        val tile = device.wait(androidx.test.uiautomator.Until.findObject(androidx.test.uiautomator.By.textContains("Paper Glide")), 4_000)
        if (tile != null) tile.click() else device.pressRecentApps()
        compose.onNodeWithTag("playButton").assertIsDisplayed()
        compose.onNodeWithTag("nameCard").assertDoesNotExist()
        shot("start-back")
    }

    @Test fun playBackPausesAndBackResumes() {
        val device = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation())
        compose.activity.holdFrames(true)
        compose.onNodeWithTag("playButton").performClick()
        compose.waitForIdle()
        dismissFullScreen(device)
        compose.onNodeWithTag("screenName").assertTextEquals("Play")
        pressAppBack(compose)
        compose.onNodeWithTag("pausedTitle").assertIsDisplayed()
        compose.onNodeWithText("Paused").assertIsDisplayed()
        compose.onNodeWithTag("resumeButton").assertHeightIsAtLeast(48.dp)
        compose.onNodeWithTag("pauseHomeButton").assertHeightIsAtLeast(48.dp)
        compose.activity.holdFrames(true)
        val frozen = compose.activity.marker()
        shot("play-pause")
        pressAppBack(compose)
        compose.onNodeWithTag("pausedTitle").assertDoesNotExist()
        assertEquals(frozen, compose.activity.marker())
        compose.activity.holdFrames(false)
    }

    @Test fun homeMidRunReturnsPaused() {
        val device = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation())
        compose.activity.holdFrames(true)
        compose.onNodeWithTag("playButton").performClick()
        compose.waitForIdle()
        dismissFullScreen(device)
        compose.onNodeWithTag("screenName").assertTextEquals("Play")
        device.pressHome()
        device.pressRecentApps()
        val tile = device.wait(androidx.test.uiautomator.Until.findObject(androidx.test.uiautomator.By.textContains("Paper Glide")), 5_000)
        if (tile != null) tile.click() else device.pressRecentApps()
        compose.onNodeWithTag("pausedTitle").assertIsDisplayed()
        shot("play-home")
    }

    @Test fun reportBackWithTextAsksToDiscard() {
        compose.onNodeWithTag("reportButton").performClick()
        compose.onNodeWithTag("reportText").performTextInput("the sky tore")
        pressAppBack(compose)
        compose.onNodeWithText("Discard report?").assertIsDisplayed()
        compose.onNodeWithTag("keepEditing").performClick()
        compose.onNodeWithTag("reportSheet").assertIsDisplayed()
        shot("report-discard")
    }

    @Test fun emptyReportBackCloses() {
        compose.onNodeWithTag("reportButton").performClick()
        pressAppBack(compose)
        compose.onNodeWithText("Discard report?").assertDoesNotExist()
        compose.onNodeWithTag("reportSheet").assertDoesNotExist()
    }

    @Test fun deleteBackCancelsAndOfflineCopyLeavesState() {
        compose.onNodeWithTag("deleteDataButton").performClick()
        compose.onNodeWithText("Delete your data?").assertIsDisplayed()
        compose.onNodeWithText(com.paperglide.core.DeleteCopy.body).assertIsDisplayed()
        pressAppBack(compose)
        compose.onNodeWithText("Delete your data?").assertDoesNotExist()
        compose.onNodeWithTag("startBestScore").assertIsDisplayed()
        compose.onNodeWithTag("deleteDataButton").performClick()
        compose.onNodeWithTag("deleteConfirm").performClick()
        compose.onNodeWithText("You're offline. Connect and try again.").assertIsDisplayed()
        compose.onNodeWithTag("startBestScore").assertIsDisplayed()
        shot("delete-offline")
    }
}

@RunWith(AndroidJUnit4::class)
class DeathLayoutTest {
    @get:Rule(order = 0)
    val flags = Flags {
        DebugLaunch.resetStore = true
        DebugLaunch.worstCaseDeath = true
    }

    @get:Rule(order = 1)
    val compose = createAndroidComposeRule<MainActivity>()

    @Test fun fourButtonsFitAndDeathBackGoesHome() {
        for (tag in listOf("retryButton", "shareButton", "homeButton", "deathLeaderboardButton")) {
            compose.onNodeWithTag(tag).assertIsDisplayed().assertHeightIsAtLeast(48.dp)
        }
        compose.onNodeWithTag("newBestLabel").performScrollTo().assertIsDisplayed()
        compose.onNodeWithTag("deathSyncNote").performScrollTo().assertIsDisplayed()
        compose.onNodeWithTag("nameHelper").performScrollTo().assertIsDisplayed()
        compose.onNodeWithTag("nameSaveButton").assertIsDisplayed().assertHeightIsAtLeast(48.dp)
        compose.onNodeWithTag("nameLaterButton").assertIsDisplayed().assertHeightIsAtLeast(48.dp)
        shot("death-worst")
        pressAppBack(compose)
        compose.onNodeWithTag("nameCard").assertDoesNotExist()
        pressAppBack(compose)
        compose.onNodeWithTag("playButton").assertIsDisplayed()
        compose.onNodeWithTag("retryButton").assertDoesNotExist()
    }

    @Test fun boardsBackKeepsTheDeathScore() {
        compose.onNodeWithTag("deathLeaderboardButton").performClick()
        compose.onNodeWithTag("boardsScreen").assertIsDisplayed()
        compose.onNodeWithTag("period-Today").performClick()
        compose.onNodeWithTag("leaderboardBackButton").performClick()
        compose.onNodeWithTag("deathScore").assertIsDisplayed()
        compose.onNodeWithText("4").assertIsDisplayed()
        shot("boards")
    }

    @Test fun nameCardBackDropsTheDraft() {
        compose.onNodeWithTag("nameField").performTextInput("temp_name")
        pressAppBack(compose)
        compose.onNodeWithTag("nameCard").assertDoesNotExist()
        compose.onNodeWithText("temp_name").assertDoesNotExist()
    }

    @Test fun shareIntentCarriesTheCardAndSaveWritesAPicture() {
        androidx.test.espresso.Espresso.closeSoftKeyboard()
        compose.onNodeWithTag("shareButton").performClick()
        val device = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation())
        val save = findSaveTarget(device)
        val labels = clickableLabels(device) + " texts=" + visibleTexts(device)
        assertNotNull(
            "Chooser did not show Save. Package=${device.currentPackageName} intent=${Sharing.lastIntent?.action} error=${Sharing.lastError} labels=$labels",
            save,
        )
        shot("share-chooser")
        val intent = Sharing.lastIntent
        assertEquals(Intent.ACTION_CHOOSER, intent?.action)
        val send = nestedIntent(intent!!)
        assertNotNull(send)
        assertEquals(Intent.ACTION_SEND, send!!.action)
        assertEquals("image/png", send.type)
        assertEquals(ShareMessage.subject, send.getStringExtra(Intent.EXTRA_SUBJECT))
        assertEquals("I scored 4 in Paper Glide", send.getStringExtra(Intent.EXTRA_TEXT))
        assertNotNull(send.clipData)
        assertTrue(send.flags and Intent.FLAG_GRANT_READ_URI_PERMISSION != 0)
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val uri = streamOf(send)
        assertNotNull(uri)
        val png = context.contentResolver.openInputStream(uri!!)?.use { it.readBytes() }
        val bitmap = android.graphics.BitmapFactory.decodeByteArray(png, 0, png!!.size)
        assertEquals(1080, bitmap.width)
        assertEquals(1350, bitmap.height)
        bitmap.recycle()
        save!!.click()
        if (Build.VERSION.SDK_INT <= 28) {
            val allow = device.wait(
                androidx.test.uiautomator.Until.findObject(androidx.test.uiautomator.By.text(java.util.regex.Pattern.compile("(?i)allow"))),
                5_000,
            )
            assertNotNull("API ${Build.VERSION.SDK_INT} did not ask for storage permission at save time", allow)
            allow!!.click()
        }
        val deadline = System.currentTimeMillis() + 8_000
        while (System.currentTimeMillis() < deadline && Sharing.lastSavedPath == null && Sharing.pendingBanner == null) {
            Thread.sleep(200)
        }
        assertTrue(
            "save did not finish path=${Sharing.lastSavedPath} banner=${Sharing.pendingBanner} error=${Sharing.lastError}",
            Sharing.lastSavedPath != null || Sharing.pendingBanner == Sharing.SAVED,
        )
        compose.waitForIdle()
        if (runCatching { compose.onNodeWithTag("banner").assertTextEquals(Sharing.SAVED) }.isFailure) {
            device.pressBack()
            compose.waitUntil(8_000) {
                try {
                    compose.onNodeWithTag("banner").assertTextEquals(Sharing.SAVED)
                    true
                } catch (_: AssertionError) {
                    false
                }
            }
        }
        compose.onNodeWithTag("banner").assertTextEquals(Sharing.SAVED)
        val path = Sharing.lastSavedPath
        assertNotNull(path)
        assertTrue(path!!, path.contains("/Pictures/Paper Glide/paperglide_4_") && path.endsWith(".png"))
        val saved = android.graphics.BitmapFactory.decodeFile(path)
        assertNotNull("Could not decode $path", saved)
        assertEquals(1080, saved!!.width)
        assertEquals(1350, saved.height)
        saved.recycle()
    }
}

@RunWith(AndroidJUnit4::class)
class DeleteFailureTest {
    @get:Rule(order = 0)
    val flags = Flags {
        DebugLaunch.resetStore = true
        DebugLaunch.fakeDelete = "fail"
    }

    @get:Rule(order = 1)
    val compose = createAndroidComposeRule<MainActivity>()

    @Test fun failedDeleteKeepsTheCopyAndTheBest() {
        compose.onNodeWithTag("deleteDataButton").performClick()
        compose.onNodeWithTag("deleteConfirm").performClick()
        compose.onNodeWithText("Something went wrong. Nothing was deleted. Try again.").assertIsDisplayed()
        compose.onNodeWithText("Best score 0").assertIsDisplayed()
    }
}

@RunWith(AndroidJUnit4::class)
class DeleteSuccessTest {
    @get:Rule(order = 0)
    val flags = Flags {
        DebugLaunch.resetStore = true
        DebugLaunch.fakeDelete = "ok"
    }

    @get:Rule(order = 1)
    val compose = createAndroidComposeRule<MainActivity>()

    @Test fun confirmedDeleteReturnsToAFreshStart() {
        compose.onNodeWithTag("deleteDataButton").performClick()
        compose.onNodeWithTag("deleteConfirm").performClick()
        compose.onNodeWithText("Your data is deleted.").assertIsDisplayed()
        compose.onNodeWithTag("nameHelper").assertIsDisplayed()
        compose.onNodeWithText("Best score 0").assertIsDisplayed()
        compose.onNodeWithTag("identityLine").assertTextEquals("anon=none;pending=0;best=0")
        compose.runOnUiThread { compose.activity.recreate() }
        compose.waitForIdle()
        compose.onNodeWithTag("nameHelper").assertIsDisplayed()
        compose.onNodeWithTag("identityLine").assertTextEquals("anon=none;pending=0;best=0")
    }
}

@RunWith(AndroidJUnit4::class)
class ShareCardPixelTest {
    @Test fun fourCasesStayNearTheIosGolden() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val assets = InstrumentationRegistry.getInstrumentation().context.assets
        AppContext.holder = context
        val cases = listOf(
            Triple("death-card-noname-0.png", 0, null as String?),
            Triple("death-card-owen-27.png", 27, "owen"),
            Triple("death-card-longname-4096.png", 4096, "skyward_pilot_01"),
        )
        for ((file, score, name) in cases) {
            val rendered = ShareCards.render(ShareCard.copy(score, name))
            assertNotNull(rendered)
            assertEquals(1080, rendered!!.width)
            assertEquals(1350, rendered.height)
            val golden = assets.open("golden/$file").use { BitmapFactory.decodeStream(it) }
            val mae = meanError(rendered, golden)
            assertTrue("$file mae=${mae.first} within=${mae.second}", mae.first <= 18.0 && mae.second >= 0.80)
            golden.recycle()
            rendered.recycle()
        }
        val zero = assets.open("golden/death-card-noname-0.png").use { BitmapFactory.decodeStream(it) }
        val twelve = ShareCards.render(ShareCard.copy(12, null))
        assertNotNull(twelve)
        assertEquals(1080, twelve!!.width)
        assertEquals(1350, twelve.height)
        val outside = meanError(twelve, zero) { y -> y < 700 || y > 1150 }
        assertTrue("12 outside score band mae=${outside.first} within=${outside.second}", outside.first <= 18.0 && outside.second >= 0.80)
        val scoreBand = meanError(twelve, zero) { y -> y in 750..1100 }
        assertTrue("12 score band should differ from the 0 card", scoreBand.first > 1.0)
        val offer = com.paperglide.core.ShareCard.offer(12, null, ShareCards.png(twelve))
        assertTrue(offer is ShareOffer.Card)
        assertEquals("I scored 12 in Paper Glide", (offer as ShareOffer.Card).caption)
        twelve.recycle()
        zero.recycle()
        ShareGate.blocked = true
        val failed = Sharing.intent(context, 12, null)
        ShareGate.blocked = false
        assertEquals("text/plain", failed.type)
        assertEquals("I scored 12 in Paper Glide", failed.getStringExtra(Intent.EXTRA_TEXT))
    }

    private fun meanError(
        actual: android.graphics.Bitmap,
        golden: android.graphics.Bitmap,
        include: (Int) -> Boolean = { true },
    ): Pair<Double, Double> {
        var total = 0.0
        var close = 0
        var count = 0
        val step = 2
        var y = 0
        while (y < actual.height) {
            if (!include(y)) {
                y += step
                continue
            }
            var x = 0
            while (x < actual.width) {
                val a = actual.getPixel(x, y)
                val g = golden.getPixel(x, y)
                val d = max(max(abs(((a shr 16) and 255) - ((g shr 16) and 255)), abs(((a shr 8) and 255) - ((g shr 8) and 255))), abs((a and 255) - (g and 255)))
                total += d
                if (d <= 32) close += 1
                count += 1
                x += step
            }
            y += step
        }
        return (total / count) to (close.toDouble() / count)
    }
}

@RunWith(AndroidJUnit4::class)
class FontScaleDeathTest {
    @get:Rule(order = 0)
    val flags = Flags {
        DebugLaunch.resetStore = true
        DebugLaunch.worstCaseDeath = true
        InstrumentationRegistry.getInstrumentation().uiAutomation
            .executeShellCommand("settings put system font_scale 1.3").close()
    }

    @get:Rule(order = 1)
    val compose = createAndroidComposeRule<MainActivity>()

    @After fun restore() {
        InstrumentationRegistry.getInstrumentation().uiAutomation
            .executeShellCommand("settings put system font_scale 1.0").close()
    }

    @Test fun largeFontKeepsLabelsReachable() {
        for (tag in listOf("retryButton", "shareButton", "homeButton", "deathLeaderboardButton", "nameSaveButton", "nameLaterButton")) {
            compose.onNodeWithTag(tag).assertIsDisplayed().assertHeightIsAtLeast(48.dp)
        }
        shot("death-font-1-3")
    }
}

@RunWith(AndroidJUnit4::class)
class SaveDenialTest {
    @get:Rule(order = 0)
    val flags = Flags {
        DebugLaunch.resetStore = true
        DebugLaunch.worstCaseDeath = true
    }

    @get:Rule(order = 1)
    val compose = createAndroidComposeRule<MainActivity>()

    @Test fun deniedPermissionShowsCouldntSave() {
        if (Build.VERSION.SDK_INT > 28) return
        val device = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation())
        androidx.test.espresso.Espresso.closeSoftKeyboard()
        compose.onNodeWithTag("shareButton").performClick()
        val save = device.wait(androidx.test.uiautomator.Until.findObject(androidx.test.uiautomator.By.textContains("Save")), 8_000)
            ?: device.findObject(androidx.test.uiautomator.By.descContains("Save"))
            ?: device.findObject(androidx.test.uiautomator.By.textContains("image"))
        assertNotNull("Save image was not in the chooser. Package=${device.currentPackageName}", save)
        save!!.click()
        val deny = device.wait(
            androidx.test.uiautomator.Until.findObject(androidx.test.uiautomator.By.text(java.util.regex.Pattern.compile("(?i)deny|don't allow"))),
            5_000,
        )
        assertNotNull(deny)
        deny!!.click()
        compose.waitUntil(8_000) {
            try {
                compose.onNodeWithTag("banner").assertTextEquals(Sharing.FAILED)
                true
            } catch (_: AssertionError) {
                false
            }
        }
        compose.onNodeWithTag("banner").assertTextEquals(Sharing.FAILED)
        assertEquals(null, Sharing.lastSavedPath)
    }
}
