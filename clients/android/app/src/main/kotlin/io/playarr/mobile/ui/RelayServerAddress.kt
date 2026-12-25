package io.playarr.mobile.ui

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.net.HttpURLConnection
import java.net.URI
import java.net.URL

internal const val RELAY_DOMAIN = "relay.playarr.app"
internal const val PLAYARR_PORT = 8484
internal const val RELAY_PORT_DEFAULT = "443"
internal const val RELAY_PORT_LEGACY = "8484"
internal const val RELAY_PROBE_TIMEOUT_MS = 3_000

private val SCHEME_PATTERN = Regex("^[a-zA-Z][a-zA-Z0-9+.-]*://")
private val TYPED_PORT_PATTERN = Regex(
    "^[a-zA-Z][a-zA-Z0-9+.-]*://(?:[^/?#@]*@)?[^/?#:]*:(\\d+)(?:[/?#]|$)",
)
private val RELAY_HOST_PATTERN = Regex(
    "^v4-(\\d{1,3})-(\\d{1,3})-(\\d{1,3})-(\\d{1,3})\\.relay\\.playarr\\.app$",
    RegexOption.IGNORE_CASE,
)

internal interface RelayPortMemory {
    fun getPort(hostname: String): String?
    fun rememberPort(hostname: String, port: String)
}

internal object NoOpRelayPortMemory : RelayPortMemory {
    override fun getPort(hostname: String): String? = null
    override fun rememberPort(hostname: String, port: String) = Unit
}

internal class InMemoryRelayPortMemory : RelayPortMemory {
    private val ports = mutableMapOf<String, String>()

    override fun getPort(hostname: String): String? = ports[hostname.lowercase()]

    override fun rememberPort(hostname: String, port: String) {
        if (port == RELAY_PORT_DEFAULT || port == RELAY_PORT_LEGACY) {
            ports[hostname.lowercase()] = port
        }
    }
}

internal fun normaliseServerUrl(
    value: String,
    portMemory: RelayPortMemory = NoOpRelayPortMemory,
): String {
    val trimmed = value.trim()
    require(trimmed.isNotEmpty())
    val candidate = when {
        SCHEME_PATTERN.containsMatchIn(trimmed) -> trimmed
        trimmed.startsWith("//") -> "http:$trimmed"
        else -> "http://$trimmed"
    }
    val uri = runCatching { URI(candidate) }.getOrElse { throw IllegalArgumentException("Invalid server URL", it) }
    require(uri.scheme == "http" || uri.scheme == "https")
    require(!uri.host.isNullOrBlank())
    return publicIpv4RelayUrl(uri, candidate, portMemory) ?: candidate.trimEnd('/')
}

private fun typedPort(candidate: String): String? =
    TYPED_PORT_PATTERN.find(candidate)?.groupValues?.getOrNull(1)

private fun publicIpv4RelayUrl(
    uri: URI,
    rawCandidate: String,
    portMemory: RelayPortMemory,
): String? {
    val hostname = uri.host ?: return null
    val encodedAddress = RELAY_HOST_PATTERN.matchEntire(hostname)
        ?.groupValues
        ?.drop(1)
        ?.joinToString(".")
    val octets = publicIpv4Octets(encodedAddress ?: hostname) ?: return null
    val relayHost = "v4-${octets.joinToString("-")}.$RELAY_DOMAIN"
    val suffix = buildString {
        uri.rawPath?.takeUnless { it.isEmpty() || it == "/" }?.let(::append)
        uri.rawQuery?.let { append('?').append(it) }
        uri.rawFragment?.let { append('#').append(it) }
    }
    val explicitPort = uri.port.takeIf { it > 0 }?.toString() ?: typedPort(rawCandidate)
    val rememberedPort = if (explicitPort == null) portMemory.getPort(relayHost) else null
    val port = when {
        explicitPort != null -> ":$explicitPort"
        rememberedPort == RELAY_PORT_LEGACY -> ":$PLAYARR_PORT"
        else -> ""
    }
    return "https://$relayHost$port$suffix"
}

internal fun isPortlessRelayUrl(value: String): Boolean {
    val uri = runCatching { URI(value) }.getOrNull() ?: return false
    val host = uri.host ?: return false
    return uri.scheme.equals("https", ignoreCase = true) &&
        uri.port == -1 &&
        RELAY_HOST_PATTERN.matches(host) &&
        typedPort(value) == null &&
        publicIpv4Octets(
            RELAY_HOST_PATTERN.matchEntire(host)!!.groupValues.drop(1).joinToString("."),
        ) != null
}

internal fun relayFallbackUrl(value: String): String {
    if (!isPortlessRelayUrl(value)) return value
    val split = Regex("^(https://[^/?#]+)(.*)$").matchEntire(value) ?: return value
    return "${split.groupValues[1]}:$PLAYARR_PORT${split.groupValues[2]}"
}

/** A real `GET /api/system/version`, short timeout; true only for an HTTP 2xx answer. */
internal suspend fun probeRelayCandidate(
    baseUrl: String,
    timeoutMs: Int = RELAY_PROBE_TIMEOUT_MS,
): Boolean = withContext(Dispatchers.IO) {
    var connection: HttpURLConnection? = null
    try {
        val url = URL("${baseUrl.trimEnd('/')}/api/system/version")
        connection = (url.openConnection() as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = timeoutMs
            readTimeout = timeoutMs
            instanceFollowRedirects = true
        }
        val code = connection.responseCode
        code in 200..299
    } catch (_: Exception) {
        false
    } finally {
        connection?.disconnect()
    }
}

/**
 * `normaliseServerUrl` plus the 443 -> 8484 connection fallback. A bare public IPv4 address or
 * port-less relay hostname tries port 443 first, then port 8484 when 443 fails to connect, fails
 * TLS, or times out. The working port is remembered. Explicit ports, remembered ports, and
 * private/non-relay addresses are returned without probing.
 */
internal suspend fun resolveRelayAddress(
    value: String,
    portMemory: RelayPortMemory = NoOpRelayPortMemory,
    probe: suspend (String) -> Boolean = { candidate -> probeRelayCandidate(candidate) },
): String {
    val primary = normaliseServerUrl(value, portMemory)
    if (!isPortlessRelayUrl(primary)) return primary
    val hostname = URI(primary).host.lowercase()
    if (portMemory.getPort(hostname) == RELAY_PORT_DEFAULT) return primary

    if (probe(primary)) {
        portMemory.rememberPort(hostname, RELAY_PORT_DEFAULT)
        return primary
    }
    val fallback = relayFallbackUrl(primary)
    if (probe(fallback)) {
        portMemory.rememberPort(hostname, RELAY_PORT_LEGACY)
        return fallback
    }
    return primary
}

private fun publicIpv4Octets(hostname: String): List<Int>? {
    val octets = hostname.split('.').mapNotNull { it.toIntOrNull() }
    if (octets.size != 4 || octets.any { it !in 0..255 }) return null
    val (first, second, third) = octets
    if (
        first == 0 ||
        first == 10 ||
        first == 127 ||
        (first == 100 && second in 64..127) ||
        (first == 169 && second == 254) ||
        (first == 172 && second in 16..31) ||
        (first == 192 && second == 0 && third in setOf(0, 2)) ||
        (first == 192 && second == 88 && third == 99) ||
        (first == 192 && second == 168) ||
        (first == 198 && second in 18..19) ||
        (first == 198 && second == 51 && third == 100) ||
        (first == 203 && second == 0 && third == 113) ||
        first >= 224
    ) {
        return null
    }
    return octets
}
