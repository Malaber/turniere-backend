import Testing
@testable import TurniereCore

@Test func productionIgnoresPersistedTestSettings() {
    for address in ["", AppServer.beta.apiURL.absoluteString, "https://staging.example.org"] {
        #expect(AppServer.selected(allowTesting: false, savedAddress: address) == .production)
    }
    #expect(AppServer.selected(allowTesting: true, savedAddress: "") == .production)
    #expect(AppServer.selected(allowTesting: true, savedAddress: " https://BETA.api.turnie.re:443/ ") == .beta)
    #expect(AppServer.selected(allowTesting: true, savedAddress: "http://staging.example.org") == .production)
}

@Test func serverSettingsRejectAmbiguousAddresses() {
    for address in ["", "ftp://test.example", "https://", "https://test.example:99999",
                    "https://test.example/api", "https://test.example?url=other", "https://test.example/#details",
                    "https://player:password@test.example", "https://not a host", "https://test.example\\other"] {
        #expect(AppServer(address: address) == nil)
    }
}

@Test func separateServersKeepDistinctSessionsAndLibraries() throws {
    let custom = try #require(AppServer(address: "https://staging.example.org:443"))
    let other = try #require(AppServer(address: "https://staging.example.org:8443"))
    let servers: [AppServer] = [.production, .beta, custom, other]
    #expect(Set(servers.map(\.storageKey)).count == servers.count)
    #expect(Set(servers.map(\.libraryFilename)).count == servers.count)
    #expect(custom.webURL == nil)
    #expect(AppServer.beta.webURL?.host == "beta.turnie.re")
    #expect(AppServer.beta.libraryFilename == "beta-library.json")
    #expect(AppServer.production.libraryFilename == "library.json")
    #expect(custom == AppServer(address: "https://staging.example.org/"))
}
