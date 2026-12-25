@testable import PlayarrKit
import XCTest

final class RelayServerAddressTests: XCTestCase {
    private let bare = "https://v4-11-22-33-44.relay.playarr.app"

    func testBarePublicIPv4DefaultsToPortless443() {
        let memory = InMemoryRelayPortMemory()
        for value in ["11.22.33.44", "http://11.22.33.44", "https://11.22.33.44", "//11.22.33.44", "  11.22.33.44  "] {
            XCTAssertEqual(RelayServerAddress.publicIPv4RelayString(value, portMemory: memory), bare)
        }
    }

    func testExplicitPortsArePreservedVerbatim() {
        let memory = InMemoryRelayPortMemory()
        XCTAssertEqual(RelayServerAddress.publicIPv4RelayString("11.22.33.44:8080", portMemory: memory), "\(bare):8080")
        XCTAssertEqual(RelayServerAddress.publicIPv4RelayString("https://11.22.33.44:9443", portMemory: memory), "\(bare):9443")
        XCTAssertEqual(RelayServerAddress.publicIPv4RelayString("https://11.22.33.44:443", portMemory: memory), "\(bare):443")
        XCTAssertEqual(RelayServerAddress.publicIPv4RelayString("http://11.22.33.44:8484", portMemory: memory), "\(bare):8484")
    }

    func testTries443FirstAndKeepsItWhenItAnswers() async {
        let memory = InMemoryRelayPortMemory()
        var calls: [String] = []
        let resolved = await RelayServerAddress.resolve("11.22.33.44", portMemory: memory) { url in
            calls.append(url)
            return url == self.bare
        }
        XCTAssertEqual(resolved, bare)
        XCTAssertEqual(calls, [bare])
    }

    func testFallsBackTo8484When443DoesNotAnswer() async {
        let memory = InMemoryRelayPortMemory()
        var calls: [String] = []
        let resolved = await RelayServerAddress.resolve("11.22.33.44", portMemory: memory) { url in
            calls.append(url)
            return url == "\(self.bare):8484"
        }
        XCTAssertEqual(resolved, "\(bare):8484")
        XCTAssertEqual(calls, [bare, "\(bare):8484"])
    }

    func testKeepsPathWhenFallingBack() async {
        let memory = InMemoryRelayPortMemory()
        let resolved = await RelayServerAddress.resolve("http://11.22.33.44/base", portMemory: memory) { url in
            url == "\(self.bare):8484/base"
        }
        XCTAssertEqual(resolved, "\(bare):8484/base")
    }

    func testReturns443WhenNeitherAnswersWithoutPersisting() async {
        let memory = InMemoryRelayPortMemory()
        var calls: [String] = []
        let resolved = await RelayServerAddress.resolve("11.22.33.44", portMemory: memory) { url in
            calls.append(url)
            return false
        }
        XCTAssertEqual(resolved, bare)
        XCTAssertEqual(calls.count, 2)
        XCTAssertEqual(RelayServerAddress.publicIPv4RelayString("11.22.33.44", portMemory: memory), bare)
    }

    func testPersistsWorking8484AndSkipsProbingLater() async {
        let memory = InMemoryRelayPortMemory()
        _ = await RelayServerAddress.resolve("11.22.33.44", portMemory: memory) { url in
            url == "\(self.bare):8484"
        }
        var calls: [String] = []
        let resolved = await RelayServerAddress.resolve("11.22.33.44", portMemory: memory) { url in
            calls.append(url)
            return false
        }
        XCTAssertEqual(resolved, "\(bare):8484")
        XCTAssertTrue(calls.isEmpty)
        XCTAssertEqual(RelayServerAddress.publicIPv4RelayString("11.22.33.44", portMemory: memory), "\(bare):8484")
        XCTAssertEqual(RelayServerAddress.publicIPv4RelayString(bare, portMemory: memory), "\(bare):8484")
    }

    func testPersistsWorking443AndSkipsProbingLater() async {
        let memory = InMemoryRelayPortMemory()
        _ = await RelayServerAddress.resolve("11.22.33.44", portMemory: memory) { url in
            url == self.bare
        }
        var calls: [String] = []
        let resolved = await RelayServerAddress.resolve("11.22.33.44", portMemory: memory) { url in
            calls.append(url)
            return false
        }
        XCTAssertEqual(resolved, bare)
        XCTAssertTrue(calls.isEmpty)
    }

    func testExplicitPortsAreNeverProbed() async {
        let memory = InMemoryRelayPortMemory()
        for value in ["11.22.33.44:8080", "11.22.33.44:8484", "https://11.22.33.44:443"] {
            var calls: [String] = []
            let resolved = await RelayServerAddress.resolve(value, portMemory: memory) { url in
                calls.append(url)
                return true
            }
            XCTAssertEqual(resolved, RelayServerAddress.publicIPv4RelayString(value, portMemory: memory))
            XCTAssertTrue(calls.isEmpty)
        }
    }

    func testPrivateAndDocumentationAddressesRemainUnchangedAndUnprobed() async {
        let memory = InMemoryRelayPortMemory()
        for value in ["192.168.1.20", "http://192.168.1.20:8484", "http://localhost:8484", "http://203.0.113.10"] {
            var calls: [String] = []
            let resolved = await RelayServerAddress.resolve(value, portMemory: memory) { url in
                calls.append(url)
                return true
            }
            XCTAssertEqual(resolved, value)
            XCTAssertTrue(calls.isEmpty)
        }
    }
}
