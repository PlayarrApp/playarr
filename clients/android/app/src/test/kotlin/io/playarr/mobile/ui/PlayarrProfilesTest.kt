package io.playarr.mobile.ui

import io.playarr.shared.auth.PinRequiredException
import io.playarr.shared.auth.SavedProfile
import io.playarr.shared.data.model.AvailableProfile
import kotlinx.coroutines.runBlocking
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.ResponseBody.Companion.toResponseBody
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import retrofit2.HttpException
import retrofit2.Response

class PlayarrProfilesTest {
    @Test
    fun `current profile navigates to the requested destination`() {
        val current = profile(isCurrent = true, pinLocked = true)

        assertEquals(
            ProfileActionResolution.Navigate(ProfileAction.Select),
            resolveProfileAction(current, ProfileAction.Select),
        )
        assertEquals(
            ProfileActionResolution.Navigate(ProfileAction.Settings),
            resolveProfileAction(current, ProfileAction.Settings),
        )
    }

    @Test
    fun `locked profile prompts before selection or settings`() {
        val locked = profile(isCurrent = false, pinLocked = true)

        assertEquals(
            ProfileActionResolution.PromptForPin(ProfileAction.Select),
            resolveProfileAction(locked, ProfileAction.Select),
        )
        assertEquals(
            ProfileActionResolution.PromptForPin(ProfileAction.Settings),
            resolveProfileAction(locked, ProfileAction.Settings),
        )
    }

    @Test
    fun `unlocked profile switches before selection or settings`() {
        val unlocked = profile(isCurrent = false, pinLocked = false)

        assertEquals(
            ProfileActionResolution.Switch(ProfileAction.Select),
            resolveProfileAction(unlocked, ProfileAction.Select),
        )
        assertEquals(
            ProfileActionResolution.Switch(ProfileAction.Settings),
            resolveProfileAction(unlocked, ProfileAction.Settings),
        )
    }

    @Test
    fun `profile chooser exposes only the current and saved Android sessions`() {
        val current = profile("current", isCurrent = true)
        val saved = profile("saved")
        val serverOnly = profile("server-only")

        assertEquals(
            listOf(current, saved),
            selectAndroidDeviceProfiles(
                available = listOf(current, saved, serverOnly),
                savedProfileIds = setOf("saved"),
                currentUserId = "current",
            ),
        )
    }

    @Test
    fun `saved sessions provide an offline profile chooser fallback`() {
        assertEquals(
            listOf(
                AvailableProfile("profile-a", "Alex", "Alex", isCurrent = true, pinLocked = false),
                AvailableProfile("profile-b", "Bailey", "Bailey", isCurrent = false, pinLocked = false),
            ),
            savedAndroidProfiles(
                profiles = listOf(
                    SavedProfile("https://playarr.example", "profile-a", "Alex"),
                    SavedProfile("https://playarr.example", "profile-b", "Bailey"),
                ),
                currentUserId = "profile-a",
            ),
        )
    }

    @Test
    fun `chooser lists every saved account across servers even when the server list omits them`() {
        val saved = listOf(
            SavedProfile("https://a.example", "user-a", "Alex"),
            SavedProfile("https://b.example", "user-b", "Bailey"),
            SavedProfile("https://b.example", "user-c", "Casey"),
        )

        val merged = mergeAccountProfiles(
            saved = saved,
            currentServerUrl = "https://b.example",
            currentUserId = "user-b",
            serverProfiles = listOf(profile("user-b", isCurrent = true).copy(displayName = "Bailey Live")),
        )

        assertEquals(listOf("user-a", "user-b", "user-c"), merged.map { it.id })
        assertEquals(listOf(false, true, false), merged.map { it.isCurrent })
        assertEquals("Bailey Live", merged[1].displayName)
        assertEquals(
            mapOf("user-a" to "a.example", "user-b" to "b.example", "user-c" to "b.example"),
            accountServerLabels(saved),
        )
        assertEquals(emptyMap<String, String>(), accountServerLabels(saved.drop(1)))
    }

    @Test
    fun `profile switch mode selects verify, unlock, activate, or login`() {
        assertEquals(ProfileSwitchMode.Login, resolveProfileSwitchMode(isSaved = false, pin = null, needsUnlockLease = false))
        assertEquals(ProfileSwitchMode.Login, resolveProfileSwitchMode(isSaved = false, pin = "1234", needsUnlockLease = true))
        assertEquals(ProfileSwitchMode.ActivateSaved, resolveProfileSwitchMode(isSaved = true, pin = null, needsUnlockLease = false))
        assertEquals(ProfileSwitchMode.ActivateSaved, resolveProfileSwitchMode(isSaved = true, pin = null, needsUnlockLease = true))
        assertEquals(ProfileSwitchMode.VerifyThenActivateSaved, resolveProfileSwitchMode(isSaved = true, pin = "1234", needsUnlockLease = false))
        assertEquals(ProfileSwitchMode.UnlockSavedLease, resolveProfileSwitchMode(isSaved = true, pin = "1234", needsUnlockLease = true))
    }

    @Test
    fun `saved pin switch verifies before locking and reuses pin for unlock lease`() = runBlocking {
        val calls = mutableListOf<String>()
        val leaseMarked = mutableListOf<String>()
        val leaseCleared = mutableListOf<String>()

        performSavedProfileSwitch(
            profileId = "user-b",
            pin = "4821",
            mode = ProfileSwitchMode.VerifyThenActivateSaved,
            previousUserId = "user-a",
            previousServer = "https://a.example",
            targetServer = "https://a.example",
            verifyPin = { id, pin ->
                calls.add("verify:$id:$pin")
                true
            },
            lockCurrentProfile = { calls.add("lock") },
            activateProfile = { _, id ->
                calls.add("activate:$id")
                true
            },
            refreshNow = {
                calls.add("refresh")
                throw PinRequiredException()
            },
            unlockWithPin = { pin -> calls.add("unlock:$pin") },
            markNeedsUnlockLease = { leaseMarked.add(it) },
            clearNeedsUnlockLease = { leaseCleared.add(it) },
        )

        assertEquals(
            listOf("verify:user-b:4821", "lock", "activate:user-b", "refresh", "unlock:4821"),
            calls,
        )
        assertTrue(leaseMarked.isEmpty())
        assertEquals(listOf("user-b"), leaseCleared)
    }

    @Test
    fun `rejected or locked pin never locks or leaves the current profile`() = runBlocking {
        var locked = false
        var activated = false

        var rejected: Throwable? = null
        try {
            performSavedProfileSwitch(
                profileId = "user-b",
                pin = "0000",
                mode = ProfileSwitchMode.VerifyThenActivateSaved,
                previousUserId = "user-a",
                previousServer = "https://a.example",
                targetServer = "https://a.example",
                verifyPin = { _, _ -> false },
                lockCurrentProfile = { locked = true },
                activateProfile = { _, _ ->
                    activated = true
                    true
                },
                refreshNow = {},
                unlockWithPin = {},
                markNeedsUnlockLease = {},
                clearNeedsUnlockLease = {},
            )
        } catch (failure: Throwable) {
            rejected = failure
        }
        assertTrue(rejected is ProfilePinRejectedException)
        assertFalse(locked)
        assertFalse(activated)

        val lockError = HttpException(
            Response.error<Any>(
                429,
                """{"error":"pin_locked","message":"locked","details":{"retry_after_seconds":90}}"""
                    .toResponseBody("application/json".toMediaType()),
            ),
        )
        var thrownLock: Throwable? = null
        try {
            performSavedProfileSwitch(
                profileId = "user-b",
                pin = "0000",
                mode = ProfileSwitchMode.VerifyThenActivateSaved,
                previousUserId = "user-a",
                previousServer = "https://a.example",
                targetServer = "https://a.example",
                verifyPin = { _, _ -> throw lockError },
                lockCurrentProfile = { locked = true },
                activateProfile = { _, _ ->
                    activated = true
                    true
                },
                refreshNow = {},
                unlockWithPin = {},
                markNeedsUnlockLease = {},
                clearNeedsUnlockLease = {},
            )
        } catch (failure: Throwable) {
            thrownLock = failure
        }
        assertEquals(lockError, thrownLock)
        assertFalse(locked)
        assertFalse(activated)
    }

    @Test
    fun `activate saved restores previous session and marks lease on pin required`() = runBlocking {
        val calls = mutableListOf<String>()
        val leaseMarked = mutableListOf<String>()
        var thrown: Throwable? = null
        try {
            performSavedProfileSwitch(
                profileId = "user-b",
                pin = null,
                mode = ProfileSwitchMode.ActivateSaved,
                previousUserId = "user-a",
                previousServer = "https://a.example",
                targetServer = "https://a.example",
                verifyPin = { _, _ -> error("must not verify") },
                lockCurrentProfile = { calls.add("lock") },
                activateProfile = { _, id ->
                    calls.add("activate:$id")
                    true
                },
                refreshNow = { throw PinRequiredException() },
                unlockWithPin = { error("must not unlock") },
                markNeedsUnlockLease = { leaseMarked.add(it) },
                clearNeedsUnlockLease = {},
            )
        } catch (failure: Throwable) {
            thrown = failure
        }
        assertTrue(thrown is PinRequiredException)
        assertEquals(listOf("lock", "activate:user-b", "activate:user-a"), calls)
        assertEquals(listOf("user-b"), leaseMarked)
    }

    private fun profile(
        id: String = "profile-id",
        isCurrent: Boolean = false,
        pinLocked: Boolean = false,
    ) = AvailableProfile(
        id = id,
        username = "viewer",
        displayName = "Viewer",
        isCurrent = isCurrent,
        pinLocked = pinLocked,
    )
}
