package io.playarr.mobile.ui

import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class RelayServerAddressTest {
    private val bare = "https://v4-11-22-33-44.relay.playarr.app"

    @Test
    fun `tries 443 first and keeps it when it answers`() = runBlocking {
        val memory = InMemoryRelayPortMemory()
        val calls = mutableListOf<String>()
        val resolved = resolveRelayAddress("11.22.33.44", memory) { url ->
            calls.add(url)
            url == bare
        }
        assertEquals(bare, resolved)
        assertEquals(listOf(bare), calls)
    }

    @Test
    fun `falls back to 8484 when 443 does not answer, trying 443 first`() = runBlocking {
        val memory = InMemoryRelayPortMemory()
        val calls = mutableListOf<String>()
        val resolved = resolveRelayAddress("11.22.33.44", memory) { url ->
            calls.add(url)
            url == "$bare:8484"
        }
        assertEquals("$bare:8484", resolved)
        assertEquals(listOf(bare, "$bare:8484"), calls)
    }

    @Test
    fun `keeps path when falling back`() = runBlocking {
        val memory = InMemoryRelayPortMemory()
        val resolved = resolveRelayAddress("http://11.22.33.44/base", memory) { url ->
            url == "$bare:8484/base"
        }
        assertEquals("$bare:8484/base", resolved)
    }

    @Test
    fun `returns 443 address when neither port answers without persisting`() = runBlocking {
        val memory = InMemoryRelayPortMemory()
        val calls = mutableListOf<String>()
        val resolved = resolveRelayAddress("11.22.33.44", memory) { url ->
            calls.add(url)
            false
        }
        assertEquals(bare, resolved)
        assertEquals(2, calls.size)
        assertEquals(bare, normaliseServerUrl("11.22.33.44", memory))
    }

    @Test
    fun `persists working 8484 port and skips probing later`() = runBlocking {
        val memory = InMemoryRelayPortMemory()
        resolveRelayAddress("11.22.33.44", memory) { url -> url == "$bare:8484" }

        val calls = mutableListOf<String>()
        val resolved = resolveRelayAddress("11.22.33.44", memory) { url ->
            calls.add(url)
            false
        }
        assertEquals("$bare:8484", resolved)
        assertTrue(calls.isEmpty())
        assertEquals("$bare:8484", normaliseServerUrl("11.22.33.44", memory))
        assertEquals("$bare:8484", normaliseServerUrl(bare, memory))
    }

    @Test
    fun `persists working 443 port and skips probing later`() = runBlocking {
        val memory = InMemoryRelayPortMemory()
        resolveRelayAddress("11.22.33.44", memory) { url -> url == bare }

        val calls = mutableListOf<String>()
        val resolved = resolveRelayAddress("11.22.33.44", memory) { url ->
            calls.add(url)
            false
        }
        assertEquals(bare, resolved)
        assertTrue(calls.isEmpty())
    }

    @Test
    fun `explicit ports are respected verbatim and never probed`() = runBlocking {
        val memory = InMemoryRelayPortMemory()
        for (input in listOf("11.22.33.44:8080", "11.22.33.44:8484", "https://11.22.33.44:443")) {
            val calls = mutableListOf<String>()
            val resolved = resolveRelayAddress(input, memory) { url ->
                calls.add(url)
                true
            }
            assertEquals(normaliseServerUrl(input, memory), resolved)
            assertTrue(calls.isEmpty())
        }
    }

    @Test
    fun `private and documentation addresses are left unchanged and unprobed`() = runBlocking {
        val memory = InMemoryRelayPortMemory()
        for (input in listOf("192.168.1.20", "http://192.168.1.20:8484", "http://localhost:8484", "http://203.0.113.10")) {
            val calls = mutableListOf<String>()
            val resolved = resolveRelayAddress(input, memory) { url ->
                calls.add(url)
                true
            }
            val expected = if (input == "192.168.1.20") "http://192.168.1.20" else input
            assertEquals(expected, resolved)
            assertTrue(calls.isEmpty())
        }
    }
}
