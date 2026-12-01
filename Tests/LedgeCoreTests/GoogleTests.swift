import Foundation
import Testing

@testable import LedgeCore

@Suite struct GoogleTasksAPITests {
    private func api(_ transport: FakeTransport, tokens: TokenLog = TokenLog()) -> GoogleTasksAPI {
        GoogleTasksAPI(transport: transport) { force in await tokens.next(force: force) }
    }

    actor TokenLog {
        private(set) var forced: [Bool] = []
        func next(force: Bool) -> String {
            forced.append(force)
            return force ? "fresh" : "cached"
        }
    }

    @Test func readsAllPagesOfLists() async throws {
        let transport = FakeTransport([
            .init(json: #"{"items":[{"id":"A","title":"Personal"}],"nextPageToken":"p2"}"#),
            .init(json: #"{"items":[{"id":"B","title":"Work"}]}"#),
        ])
        let lists = try await api(transport).lists()
        #expect(lists == [TaskList(id: "A", title: "Personal"), TaskList(id: "B", title: "Work")])
        #expect(transport.requests[1].query["pageToken"] == "p2")
        #expect(transport.requests[0].value(forHTTPHeaderField: "Authorization") == "Bearer cached")
    }

    @Test func readsTasksIncludingFinishedOnes() async throws {
        let json = #"""
            {"items":[
              {"id":"1","title":"Buy tickets","notes":"Morning flight","status":"needsAction",
               "due":"2026-12-01T00:00:00.000Z","position":"00000000000000000001"},
              {"id":"2","title":"Sub","parent":"1","status":"completed","completed":"2026-11-29T08:15:30.000Z"},
              {"id":"3","title":"Gone","deleted":true}
            ]}
            """#
        let transport = FakeTransport([.init(json: json)])
        let tasks = try await api(transport).tasks(in: "my list")

        #expect(tasks.map(\.id) == ["1", "2"])
        #expect(tasks[0].due == DayDate(year: 2026, month: 12, day: 1))
        #expect(tasks[0].notes == "Morning flight")
        #expect(tasks[1].isCompleted)
        #expect(tasks[1].parentID == "1")
        #expect(tasks[1].completedAt != nil)
        let request = transport.requests[0]
        #expect(request.url!.absoluteString.contains("/lists/my%20list/tasks"))
        #expect(request.query["showHidden"] == "true")
        #expect(request.query["showCompleted"] == "true")
    }

    @Test func createsASubtaskAfterItsSibling() async throws {
        let transport = FakeTransport([.init(json: #"{"id":"9","title":"New","parent":"1"}"#)])
        let fields = TaskFields(title: "New", notes: "n", due: DayDate(year: 2026, month: 12, day: 3))
        let created = try await api(transport).create(fields, in: "L", parent: "1", previous: "8")

        #expect(created.id == "9")
        let request = transport.requests[0]
        #expect(request.httpMethod == "POST")
        #expect(request.query == ["parent": "1", "previous": "8"])
        #expect(request.jsonBody["title"] as? String == "New")
        #expect(request.jsonBody["due"] as? String == "2026-12-03T00:00:00.000Z")
    }

    @Test func clearingTheDateSendsAnExplicitNull() async throws {
        let transport = FakeTransport([.init(json: #"{"id":"9","title":"T"}"#)])
        _ = try await api(transport).update("9", in: "L", to: TaskFields(title: "T"))
        let request = transport.requests[0]
        #expect(request.httpMethod == "PATCH")
        #expect(request.jsonBody["due"] is NSNull)
    }

    @Test func reopeningClearsTheCompletionTime() async throws {
        let transport = FakeTransport([.init(json: #"{"id":"9"}"#), .init(json: #"{"id":"9"}"#)])
        _ = try await api(transport).setCompleted(true, taskID: "9", in: "L")
        _ = try await api(transport).setCompleted(false, taskID: "9", in: "L")
        #expect(transport.requests[0].jsonBody["status"] as? String == "completed")
        #expect(transport.requests[1].jsonBody["status"] as? String == "needsAction")
        #expect(transport.requests[1].jsonBody["completed"] is NSNull)
    }

    @Test func renewsTheTokenOnceWhenGoogleRejectsIt() async throws {
        let tokens = TokenLog()
        let transport = FakeTransport([.init(status: 401), .init(json: #"{"items":[]}"#)])
        _ = try await api(transport, tokens: tokens).lists()
        #expect(await tokens.forced == [false, true])
        #expect(transport.requests[1].value(forHTTPHeaderField: "Authorization") == "Bearer fresh")
    }

    @Test func givesUpAfterASecondRejection() async {
        let transport = FakeTransport([.init(status: 401), .init(status: 401)])
        await #expect(throws: APIError.unauthorized) { try await api(transport).lists() }
    }

    @Test func reportsGooglesOwnExplanation() async {
        let transport = FakeTransport([.init(status: 403, json: #"{"error":{"message":"Tasks is off"}}"#)])
        await #expect(throws: APIError.forbidden("Tasks is off")) { try await api(transport).lists() }
        #expect(Problem(APIError.forbidden("x")) == .denied)
        #expect(Problem(URLError(.timedOut)) == .offline)
        #expect(Problem(AuthError.expired) == .signedOut)
    }
}

@Suite struct GoogleOAuthTests {
    private let client = OAuthClient(clientID: " id.apps ", clientSecret: "secret\n")

    @Test func challengeMatchesThePublishedExample() {
        // The worked example from RFC 7636, appendix B.
        let pkce = PKCE(verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
        #expect(pkce.challenge == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        #expect(PKCE().verifier != PKCE().verifier)
        #expect(PKCE().verifier.count >= 43)
    }

    @Test func pastedKeysAreTrimmed() {
        #expect(client.clientID == "id.apps")
        #expect(client.clientSecret == "secret")
        #expect(!OAuthClient(clientID: "x", clientSecret: " ").isComplete)
    }

    @Test func signInPageAsksForTasksAndALongLivedSignIn() {
        let url = GoogleOAuth.authorizationURL(
            client: client, redirectURI: "http://127.0.0.1:5000", pkce: PKCE(verifier: "v"), state: "s1")
        let items = Dictionary(
            uniqueKeysWithValues: URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
                .map { ($0.name, $0.value ?? "") })
        #expect(url.host == "accounts.google.com")
        #expect(items["client_id"] == "id.apps")
        #expect(items["scope"] == "https://www.googleapis.com/auth/tasks")
        #expect(items["redirect_uri"] == "http://127.0.0.1:5000")
        #expect(items["access_type"] == "offline")
        #expect(items["prompt"] == "select_account consent")
        #expect(items["code_challenge_method"] == "S256")
        #expect(items["state"] == "s1")
    }

    @Test func readsTheCodeFromTheBrowserCallback() throws {
        #expect(
            GoogleOAuth.requestTarget(fromHTTP: "GET /?code=abc&state=s1 HTTP/1.1\r\nHost: x\r\n")
                == "/?code=abc&state=s1")
        #expect(GoogleOAuth.requestTarget(fromHTTP: "POST / HTTP/1.1") == nil)
        #expect(try GoogleOAuth.code(fromCallback: "/?state=s1&code=4%2Fabc", expectedState: "s1") == "4/abc")
        #expect(throws: AuthError.stateMismatch) {
            try GoogleOAuth.code(fromCallback: "/?state=other&code=abc", expectedState: "s1")
        }
        #expect(throws: AuthError.denied) {
            try GoogleOAuth.code(fromCallback: "/?error=access_denied&state=s1", expectedState: "s1")
        }
        #expect(throws: AuthError.malformedCallback) {
            try GoogleOAuth.code(fromCallback: "/?state=s1", expectedState: "s1")
        }
    }

    @Test func exchangesTheCodeForCredentials() async throws {
        let transport = FakeTransport([
            .init(json: #"{"access_token":"at","refresh_token":"rt","expires_in":3599}"#)
        ])
        let start = Date(timeIntervalSince1970: 1000)
        let service = TokenService(transport: transport, now: { start })
        let credentials = try await service.exchange(
            code: "4/abc", pkce: PKCE(verifier: "ver"), redirectURI: "http://127.0.0.1:5000", client: client)

        #expect(credentials == Credentials(accessToken: "at", refreshToken: "rt", expiresAt: start + 3599))
        let form = transport.requests[0].formBody
        #expect(form["grant_type"] == "authorization_code")
        #expect(form["code"] == "4/abc")
        #expect(form["code_verifier"] == "ver")
        #expect(form["redirect_uri"] == "http://127.0.0.1:5000")
        #expect(form["client_secret"] == "secret")
    }

    @Test func renewingKeepsTheLongLivedToken() async throws {
        let transport = FakeTransport([.init(json: #"{"access_token":"at2","expires_in":100}"#)])
        let old = Credentials(accessToken: "at", refreshToken: "rt", expiresAt: .distantPast)
        let fresh = try await TokenService(transport: transport).refresh(old, client: client)
        #expect(fresh.accessToken == "at2")
        #expect(fresh.refreshToken == "rt")
        #expect(transport.requests[0].formBody["grant_type"] == "refresh_token")
    }

    @Test func aRevokedSignInIsReportedAsExpired() async {
        let transport = FakeTransport([.init(status: 400, json: #"{"error":"invalid_grant"}"#)])
        let old = Credentials(accessToken: "at", refreshToken: "rt", expiresAt: .distantPast)
        await #expect(throws: AuthError.expired) {
            try await TokenService(transport: transport).refresh(old, client: client)
        }
    }

    @Test func wrongKeysCarryGooglesExplanation() async {
        let transport = FakeTransport([
            .init(status: 401, json: #"{"error":"invalid_client","error_description":"Unauthorized"}"#)
        ])
        await #expect(throws: AuthError.rejected("Unauthorized")) {
            try await TokenService(transport: transport).exchange(
                code: "c", pkce: PKCE(), redirectURI: "r", client: client)
        }
    }
}

@Suite struct AuthSessionTests {
    private let client = OAuthClient(clientID: "id", clientSecret: "secret")
    private let start = Date(timeIntervalSince1970: 1000)

    private func session(expiresIn seconds: TimeInterval, transport: FakeTransport, store: MemoryAccountStore)
        -> AuthSession
    {
        let start = start
        return AuthSession(
            client: client,
            credentials: Credentials(accessToken: "old", refreshToken: "rt", expiresAt: start + seconds),
            store: store, tokens: TokenService(transport: transport, now: { start }), now: { start })
    }

    @Test func reusesATokenThatIsStillGood() async throws {
        let transport = FakeTransport([])
        let token = try await session(expiresIn: 600, transport: transport, store: MemoryAccountStore()).accessToken()
        #expect(token == "old")
        #expect(transport.requests.isEmpty)
    }

    @Test func renewsAndSavesATokenAboutToExpire() async throws {
        let transport = FakeTransport([.init(json: #"{"access_token":"new","expires_in":3600}"#)])
        let store = MemoryAccountStore()
        let session = session(expiresIn: 30, transport: transport, store: store)

        #expect(try await session.accessToken() == "new")
        #expect(try await session.accessToken() == "new")
        #expect(transport.requests.count == 1)
        #expect(store.load()?.credentials?.accessToken == "new")
        #expect(store.load()?.credentials?.refreshToken == "rt")
    }

    @Test func simultaneousRequestsShareOneRenewal() async throws {
        let transport = FakeTransport([.init(json: #"{"access_token":"new","expires_in":3600}"#)])
        let session = session(expiresIn: 0, transport: transport, store: MemoryAccountStore())
        async let first = session.accessToken()
        async let second = session.accessToken()
        #expect(try await [first, second] == ["new", "new"])
        #expect(transport.requests.count == 1)
    }
}

@Suite struct FileAccountStoreTests {
    @Test func savesPrivatelyAndReadsBack() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ledge-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("nested/account.json")
        let store = FileAccountStore(url: url)
        let account = Account(
            client: OAuthClient(clientID: "id", clientSecret: "secret"),
            credentials: Credentials(
                accessToken: "at", refreshToken: "rt", expiresAt: Date(timeIntervalSince1970: 5000)))

        #expect(store.load() == nil)
        try store.save(account)
        try store.save(account)
        #expect(store.load() == account)
        let permissions = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
        #expect(permissions == 0o600)
        store.clear()
        #expect(store.load() == nil)
    }
}

@Suite struct LoopbackReceiverTests {
    @Test func handsOverWhatTheBrowserAskedFor() async throws {
        let receiver = try LoopbackReceiver(message: "Connected")
        let port = try await receiver.start()
        defer { receiver.stop() }
        #expect(port > 0)

        // A stray request first, as browsers make; it must not be mistaken for the callback.
        let stray = try await URLSession.shared.data(from: URL(string: "http://127.0.0.1:\(port)/favicon.ico")!)
        #expect((stray.1 as? HTTPURLResponse)?.statusCode == 404)

        let url = URL(string: "http://127.0.0.1:\(port)/?code=abc&state=s1")!
        let (data, response) = try await URLSession.shared.data(from: url)
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        #expect(String(decoding: data, as: UTF8.self).contains("Connected"))
        #expect(try await receiver.callback() == "/?code=abc&state=s1")
    }

    @Test func stoppingReleasesAnyoneWaiting() async throws {
        let receiver = try LoopbackReceiver(message: "x")
        _ = try await receiver.start()
        let waiting = Task { try await receiver.callback() }
        receiver.stop()
        await #expect(throws: CancellationError.self) { try await waiting.value }
    }
}
