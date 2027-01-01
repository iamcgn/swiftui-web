// Firebase's web version (decision 0029): what each call sends, checked against a stand-in
// transport that answers from canned replies and keeps every request, so nothing here reaches any
// Firebase project. The project and key are made up.
import Testing
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private final class StandIn: _FirebaseTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var kept: [URLRequest] = []
    private let replies: [(String, Int, Any)]

    /// Replies by a piece of the URL, first match wins.
    init(_ replies: [(String, Int, Any)]) { self.replies = replies }

    func send(_ request: URLRequest) async throws -> (Data, Int) {
        lock.withLock { kept.append(request) }
        let url = request.url?.absoluteString ?? ""
        guard let (_, status, body) = replies.first(where: { url.contains($0.0) }) else { return (Data("{}".utf8), 200) }
        return (try JSONSerialization.data(withJSONObject: body), status)
    }

    var requests: [URLRequest] { lock.withLock { kept } }

    func body(_ index: Int) -> [String: Any] {
        guard index < requests.count, let data = requests[index].httpBody else { return [:] }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }
}

private struct Car: Codable, Equatable {
    @DocumentID var id: String?
    var name: String
    var mileage: Int
    var serviced: Date
    var tags: [String]
    @ServerTimestamp var createdAt: Date?
}

@Suite(.serialized) struct FirebaseTests {
    private func configured(_ name: String, _ replies: [(String, Int, Any)]) -> (FirebaseApp, StandIn) {
        let transport = StandIn(replies)
        FirebaseApp._transport = transport
        let options = FirebaseOptions(googleAppID: "1:123:ios:abc", gcmSenderID: "123")
        options.apiKey = "test-key-\(name)"
        options.projectID = "demo-\(name)"
        FirebaseApp.configure(name: name, options: options)
        return (FirebaseApp.app(name: name)!, transport)
    }

    @Test func optionsComeFromGoogleServiceInfo() throws {
        let plist: [String: Any] = ["GOOGLE_APP_ID": "1:123:ios:abc", "GCM_SENDER_ID": "123", "API_KEY": "key", "PROJECT_ID": "demo-car",
                                    "BUNDLE_ID": "com.example.car", "STORAGE_BUCKET": "demo-car.appspot.com"]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("GoogleService-Info-\(UUID().uuidString).plist").path
        #expect(FileManager.default.createFile(atPath: path, contents: data))
        let options = try #require(FirebaseOptions(contentsOfFile: path))
        #expect(options.projectID == "demo-car")
        #expect(options.apiKey == "key")
        #expect(options.bundleID == "com.example.car")
        #expect(options.storageBucket == "demo-car.appspot.com")
    }

    @Test func anonymousSignInCallsTheIdentityToolkit() async throws {
        let (app, transport) = configured("auth", [("accounts:signUp", 200, ["localId": "u1", "idToken": "tok1", "refreshToken": "ref1", "expiresIn": "3600"])])
        let auth = Auth.auth(app: app)
        let result = try await auth.signInAnonymously()
        #expect(result.user.uid == "u1")
        #expect(result.user.isAnonymous)
        #expect(auth.currentUser?.uid == "u1")
        #expect(try await result.user.getIDToken() == "tok1")
        let url = try #require(transport.requests.first?.url?.absoluteString)
        #expect(url == "https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=test-key-auth")
        #expect(transport.body(0)["returnSecureToken"] as? Bool == true)
        try auth.signOut()
        #expect(auth.currentUser == nil)
    }

    @Test func serviceErrorsBecomeAuthErrorCodes() async throws {
        let (app, _) = configured("autherror", [("accounts:signUp", 400, ["error": ["code": 400, "message": "EMAIL_EXISTS"]])])
        await #expect(throws: AuthErrorCode(.emailAlreadyInUse)) {
            _ = try await Auth.auth(app: app).createUser(withEmail: "a@example.invalid", password: "secret123")
        }
    }

    @Test func aSetSendsFieldsAndAServerTimestampTransformWithTheUsersToken() async throws {
        let (app, transport) = configured("write", [
            ("accounts:signUp", 200, ["localId": "u2", "idToken": "tok2", "refreshToken": "ref2", "expiresIn": "3600"]),
            (":commit", 200, ["writeResults": [[:]]]),
        ])
        let auth = Auth.auth(app: app)
        _ = try await auth.signInAnonymously()
        let car = Car(id: "ignored", name: "Civic", mileage: 120_000, serviced: Date(timeIntervalSince1970: 1_700_000_000), tags: ["daily"])
        let document = Firestore.firestore(app: app).collection("users/u2/cars").document("c1")
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            do {
                try document.setData(from: car) { error in if let error { done.resume(throwing: error) } else { done.resume() } }
            } catch {
                done.resume(throwing: error)
            }
        }
        let commit = try #require(transport.requests.last)
        #expect(commit.url?.absoluteString == "https://firestore.googleapis.com/v1/projects/demo-write/databases/(default)/documents:commit?key=test-key-write")
        #expect(commit.value(forHTTPHeaderField: "Authorization") == "Bearer tok2")
        let write = try #require((transport.body(transport.requests.count - 1)["writes"] as? [[String: Any]])?.first)
        let update = try #require(write["update"] as? [String: Any])
        #expect(update["name"] as? String == "projects/demo-write/databases/(default)/documents/users/u2/cars/c1")
        let fields = try #require(update["fields"] as? [String: Any])
        #expect(fields["id"] == nil)
        #expect((fields["name"] as? [String: Any])?["stringValue"] as? String == "Civic")
        #expect((fields["mileage"] as? [String: Any])?["integerValue"] as? String == "120000")
        #expect((fields["serviced"] as? [String: Any])?["timestampValue"] as? String == "2023-11-14T22:13:20.000000000Z")
        let transforms = try #require(write["updateTransforms"] as? [[String: Any]])
        #expect(transforms.first?["fieldPath"] as? String == "createdAt")
        #expect(transforms.first?["setToServerValue"] as? String == "REQUEST_TIME")
        try auth.signOut()
    }

    @Test func aQueryReadsDocumentsIntoModels() async throws {
        let document: [String: Any] = [
            "name": "projects/demo-read/databases/(default)/documents/cars/c9",
            "fields": ["name": ["stringValue": "Corolla"], "mileage": ["integerValue": "42"], "tags": ["arrayValue": ["values": [["stringValue": "work"]]]],
                       "serviced": ["timestampValue": "2023-11-14T22:13:20.5Z"], "createdAt": ["timestampValue": "2024-01-01T00:00:00Z"]],
            "updateTime": "2024-01-01T00:00:00Z",
        ]
        let (app, transport) = configured("read", [(":runQuery", 200, [["document": document, "readTime": "2024-01-01T00:00:00Z"]])])
        let snapshot = try await Firestore.firestore(app: app).collection("cars")
            .whereField("mileage", isGreaterThan: 10).order(by: "mileage", descending: true).limit(to: 5).getDocuments()
        #expect(snapshot.count == 1)
        let car = try snapshot.documents[0].data(as: Car.self)
        #expect(car.id == "c9")
        #expect(car.name == "Corolla")
        #expect(car.mileage == 42)
        #expect(car.tags == ["work"])
        #expect(car.serviced == Date(timeIntervalSince1970: 1_700_000_000.5))
        #expect(car.createdAt == Date(timeIntervalSince1970: 1_704_067_200))
        let query = try #require(transport.body(0)["structuredQuery"] as? [String: Any])
        #expect((query["from"] as? [[String: Any]])?.first?["collectionId"] as? String == "cars")
        #expect(query["limit"] as? Int == 5)
        let filter = try #require((query["where"] as? [String: Any])?["fieldFilter"] as? [String: Any])
        #expect(filter["op"] as? String == "GREATER_THAN")
        #expect((filter["value"] as? [String: Any])?["integerValue"] as? String == "10")
        #expect(((query["orderBy"] as? [[String: Any]])?.first?["direction"]) as? String == "DESCENDING")
    }

    @Test func aCountAsksForTheAggregateAlone() async throws {
        // CarMaintenance's widget counts a vehicle's events with `collection(…).count`.
        let (app, transport) = configured("count", [(":runAggregationQuery", 200, [["result": ["aggregateFields": ["count": ["integerValue": "7"]]],
                                                                                     "readTime": "2024-01-01T00:00:00Z"]])])
        let snapshot = try await Firestore.firestore(app: app).collection("vehicles/v1/events").count.getAggregation(source: .server)
        #expect(snapshot.count == 7)
        #expect(transport.requests.first?.url?.absoluteString
            == "https://firestore.googleapis.com/v1/projects/demo-count/databases/(default)/documents/vehicles/v1:runAggregationQuery?key=test-key-count")
        let body = try #require(transport.body(0)["structuredAggregationQuery"] as? [String: Any])
        #expect(((body["structuredQuery"] as? [String: Any])?["from"] as? [[String: Any]])?.first?["collectionId"] as? String == "events")
        #expect((body["aggregations"] as? [[String: Any]])?.first?["alias"] as? String == "count")
    }

    @Test func aReloadListsTheLinkedProviders() async throws {
        // A name of its own each run: the session is kept in UserDefaults, which a Mac keeps
        // between runs, and a user restored from an earlier run already lists the provider.
        let (app, _) = configured("providers-\(UUID().uuidString.prefix(8))", [
            ("accounts:signUp", 200, ["localId": "u3", "idToken": "tok3", "refreshToken": "ref3", "expiresIn": "3600"]),
            ("accounts:lookup", 200, ["users": [["localId": "u3", "email": "c@example.invalid",
                                                 "providerUserInfo": [["providerId": "apple.com", "rawId": "a1", "email": "c@example.invalid"]]]]]),
        ])
        let auth = Auth.auth(app: app)
        let user = try await auth.signInAnonymously().user
        #expect(user.providerData.isEmpty)
        try await user.reload()
        let provider = try #require(user.providerData.first)
        #expect(provider.providerID == "apple.com")
        #expect(provider.uid == "a1")
        #expect(provider.email == "c@example.invalid")
        try auth.useUserAccessGroup("TEAM.com.example.shared")
        #expect(auth.userAccessGroup == "TEAM.com.example.shared")
        auth.shareAuthStateAcrossDevices = true
        #expect(auth.shareAuthStateAcrossDevices)
        Firestore.enableLogging(false)
        try auth.signOut()
    }

    @Test func aRegionGivesItsMeasurementSystem() {
        #expect(Locale(identifier: "en_US").measurementSystem == .us)
        #expect(Locale(identifier: "en_GB").measurementSystem == .uk)
        #expect(Locale(identifier: "fr_FR").measurementSystem == .metric)
    }

    @Test func anUpdateReachesIntoMapsAndNeedsTheDocument() async throws {
        let (app, transport) = configured("update", [(":commit", 200, ["writeResults": [[:]]])])
        try await Firestore.firestore(app: app).document("cars/c1").updateData(["owner.name": "Ana", "mileage": FieldValue.increment(Int64(10))])
        let write = try #require((transport.body(0)["writes"] as? [[String: Any]])?.first)
        #expect((write["currentDocument"] as? [String: Any])?["exists"] as? Bool == true)
        #expect(Set((write["updateMask"] as? [String: Any])?["fieldPaths"] as? [String] ?? []) == ["owner.name"])
        let owner = ((write["update"] as? [String: Any])?["fields"] as? [String: Any])?["owner"] as? [String: Any]
        #expect((((owner?["mapValue"] as? [String: Any])?["fields"] as? [String: Any])?["name"] as? [String: Any])?["stringValue"] as? String == "Ana")
        let transform = (write["updateTransforms"] as? [[String: Any]])?.first
        #expect(transform?["fieldPath"] as? String == "mileage")
        #expect((transform?["increment"] as? [String: Any])?["integerValue"] as? String == "10")
    }

    @Test func aMissingDocumentDoesNotExist() async throws {
        let (app, _) = configured("missing", [("documents/cars/none", 404, ["error": ["code": 404, "message": "not found", "status": "NOT_FOUND"]])])
        let snapshot = try await Firestore.firestore(app: app).document("cars/none").getDocument()
        #expect(!snapshot.exists)
        #expect(snapshot.data() == nil)
    }

    @Test func timestampsRoundTripThroughRFC3339() throws {
        let stamp = Timestamp(seconds: 1_700_000_000, nanoseconds: 123_456_789)
        #expect(stamp.rfc3339 == "2023-11-14T22:13:20.123456789Z")
        #expect(Timestamp(rfc3339: stamp.rfc3339) == stamp)
        #expect(Timestamp(rfc3339: "2023-11-14T23:13:20.1+01:00") == Timestamp(seconds: 1_700_000_000, nanoseconds: 100_000_000))
    }
}
