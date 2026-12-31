/// A Firebase project's settings, as GoogleService-Info.plist holds them.
public final class FirebaseOptions: NSObject, NSCopying, @unchecked Sendable {
    public var apiKey: String?
    public var bundleID: String
    public var clientID: String?
    public var gcmSenderID: String
    public var projectID: String?
    public var storageBucket: String?
    public var googleAppID: String
    public var databaseURL: String?
    public var appGroupID: String?
    public var deepLinkURLScheme: String?

    /// Options with the app's ID and sender ID; the rest are set one by one.
    public init(googleAppID: String, gcmSenderID: String) {
        self.googleAppID = googleAppID
        self.gcmSenderID = gcmSenderID
        self.bundleID = Bundle.main.bundleIdentifier ?? ""
    }

    /// The options in the GoogleService-Info.plist at `path`.
    public convenience init?(contentsOfFile plistPath: String) {
        guard let data = FileManager.default.contents(atPath: plistPath) else { return nil }
        self.init(plist: data)
    }

    convenience init?(plist data: Data) {
        guard let values = (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? [String: Any],
              let appID = values["GOOGLE_APP_ID"] as? String else { return nil }
        self.init(googleAppID: appID, gcmSenderID: values["GCM_SENDER_ID"] as? String ?? "")
        apiKey = values["API_KEY"] as? String
        if let bundle = values["BUNDLE_ID"] as? String { bundleID = bundle }
        clientID = values["CLIENT_ID"] as? String
        projectID = values["PROJECT_ID"] as? String
        storageBucket = values["STORAGE_BUCKET"] as? String
        databaseURL = values["DATABASE_URL"] as? String
    }

    /// The options in the main bundle's GoogleService-Info.plist.
    public static func defaultOptions() -> FirebaseOptions? {
        guard let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") else { return nil }
        return FirebaseOptions(contentsOfFile: path)
    }

    public func copy(with zone: NSZone? = nil) -> Any {
        let copy = FirebaseOptions(googleAppID: googleAppID, gcmSenderID: gcmSenderID)
        copy.apiKey = apiKey
        copy.bundleID = bundleID
        copy.clientID = clientID
        copy.projectID = projectID
        copy.storageBucket = storageBucket
        copy.databaseURL = databaseURL
        copy.appGroupID = appGroupID
        copy.deepLinkURLScheme = deepLinkURLScheme
        return copy
    }
}
