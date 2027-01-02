// The Foundation names RevenueCat reaches for: `NSError.UserInfoKey` and the URL error keys,
// a URL error's failing address as text, the app's directories as `URL` statics, an operation
// queue's block operations, `NSNumber.objCType` and `Locale.currency`. The cases run against
// Foundation on macOS and Linux too, except where Foundation spells the name differently (the
// user info key), Linux's lacks it (the directory statics) or deprecates it (the failing address).
// And Swift errors bridged to NSError, held to Foundation's bridging on macOS and Linux.
import Testing
import WebFoundation
import WebFoundationFormats

// Apple's SDK spells the key as NSString, Linux's has none, so the key cases are wasm only.
#if os(WASI)
extension NSError.UserInfoKey {
    fileprivate static let statusCode: NSError.UserInfoKey = "status_code"
}
#endif

// Swift errors bridged to NSError (`error as NSError`), at the top level so their domains read
// "FrameworkTests.<Name>", as Foundation names them.
enum BridgedLoadError: Error { case offline, refused, timedOut }
enum BridgedStatusError: Int, Error { case notFound = 404 }
struct BridgedDescribedError: LocalizedError, RecoverableError {
    var errorDescription: String? { "The feed didn’t load." }
    var failureReason: String? { "The server is down." }
    var recoverySuggestion: String? { "Try again later." }
    var helpAnchor: String? { "feeds" }
    var recoveryOptions: [String] { ["Retry", "Cancel"] }
    func attemptRecovery(optionIndex: Int) -> Bool { optionIndex == 0 }
}
struct BridgedReasonError: LocalizedError { var failureReason: String? { "The disk is full." } }
struct BridgedCustomError: CustomNSError {
    static var errorDomain: String { "com.example.feeds" }
    var errorCode: Int { 7 }
    var errorUserInfo: [String: Any] { ["feed": "news", NSLocalizedDescriptionKey: "No news."] }
}

/// `error as NSError`: in an app on wasm the cast calls the shadow Foundation's
/// `_convertErrorToNSError`, which is `NSError._bridged(from:)`; these tests import WebFoundation
/// alone, so they call it by name there.
private func bridge(_ error: any Error) -> NSError {
    #if os(WASI)
    NSError._bridged(from: error)
    #else
    error as NSError
    #endif
}

@Suite struct ErrorKeysAndDirectoriesTests {
    /// A Swift error bridges with its type's full name as the domain, its case's index (or its
    /// integer raw value, or 1) as the code, a `CustomNSError`'s domain, code and user info, and
    /// its `LocalizedError` and `RecoverableError` answering the descriptions, as Foundation's do.
    @Test func swiftErrorsBridgeToNSError() {
        let offline = bridge(BridgedLoadError.offline), timedOut = bridge(BridgedLoadError.timedOut)
        #expect(offline.domain == "FrameworkTests.BridgedLoadError" && offline.code == 0 && timedOut.code == 2)
        #expect(BridgedLoadError.refused._code == 1 && BridgedLoadError.refused._domain == "FrameworkTests.BridgedLoadError")
        #expect(bridge(BridgedStatusError.notFound).code == 404)
        let described = bridge(BridgedDescribedError())
        #expect(described.domain == "FrameworkTests.BridgedDescribedError" && described.code == 1)
        let custom = bridge(BridgedCustomError())
        #expect(custom.domain == "com.example.feeds" && custom.code == 7 && custom.userInfo["feed"] as? String == "news")
        #expect(custom.localizedDescription == "No news.")
        let timedOutRequest = bridge(URLError(.timedOut))
        #expect(timedOutRequest.domain == NSURLErrorDomain && timedOutRequest.code == NSURLErrorTimedOut)
        let plain = NSError(domain: "D", code: 3)
        #expect(bridge(plain) === plain)
        #if os(WASI) || canImport(Darwin)
        // Apple's descriptions, through the value provider (Linux's Foundation writes them into
        // the user info and words the sentence differently).
        #expect(described.localizedDescription == "The feed didn’t load." && BridgedDescribedError().localizedDescription == "The feed didn’t load.")
        #expect(described.localizedFailureReason == "The server is down." && described.localizedRecoverySuggestion == "Try again later.")
        #expect(BridgedCustomError().localizedDescription == "No news.")
        #expect(offline.localizedDescription == "The operation couldn’t be completed. (FrameworkTests.BridgedLoadError error 0.)")
        #expect(BridgedLoadError.offline.localizedDescription == offline.localizedDescription)
        // Without a description, the failure reason finishes the sentence.
        #expect(bridge(BridgedReasonError()).localizedDescription == "The operation couldn’t be completed. The disk is full.")
        #expect(BridgedReasonError().localizedDescription == "The operation couldn’t be completed. The disk is full.")
        #expect(described.helpAnchor == "feeds" && described.localizedRecoveryOptions == ["Retry", "Cancel"] && described.recoveryAttempter != nil)
        #expect(plain.recoveryAttempter == nil && plain.localizedRecoveryOptions == nil)
        #endif
        #if os(WASI)
        // The bridged error keeps the Swift one, which `as Error` gives back (the shadow
        // Foundation's `_convertNSErrorToError`), and recovers through it.
        #expect(described._bridgedError is BridgedDescribedError && plain._bridgedError == nil)
        #expect(NSError.attemptRecovery(fromError: described, optionIndex: 0) && !NSError.attemptRecovery(fromError: described, optionIndex: 1))
        // A Swift error's user info is only a CustomNSError's, as Foundation's value provider
        // answers the descriptions without writing them in.
        #expect(described.userInfo.isEmpty && custom.userInfo.count == 2)
        #endif
    }

    #if os(WASI)
    @Test func userInfoKeys() {
        let info: [NSError.UserInfoKey: Any] = [.statusCode: 404, NSLocalizedDescriptionKey: "Missing"]
        let error = NSError(domain: NSURLErrorDomain, code: NSURLErrorBadServerResponse, userInfo: info)
        #expect(error.userInfo[NSError.UserInfoKey.statusCode] as? Int == 404)
        #expect(error.localizedDescription == "Missing")
        #expect(NSURLErrorBadServerResponse == -1011)
        #expect(NSURLErrorCannotFindHost == -1003)
    }
    #endif

    // Every URL error code and key, held to Foundation's on Apple's platforms.
    #if os(WASI) || canImport(Darwin)
    @Test func everyURLErrorCodeHasFoundationsValue() {
        let codes: [(Int, Int)] = [
            (NSURLErrorUnknown, -1), (NSURLErrorCancelled, -999), (NSURLErrorBadURL, -1000), (NSURLErrorTimedOut, -1001),
            (NSURLErrorUnsupportedURL, -1002), (NSURLErrorCannotFindHost, -1003), (NSURLErrorCannotConnectToHost, -1004),
            (NSURLErrorNetworkConnectionLost, -1005), (NSURLErrorDNSLookupFailed, -1006), (NSURLErrorHTTPTooManyRedirects, -1007),
            (NSURLErrorResourceUnavailable, -1008), (NSURLErrorNotConnectedToInternet, -1009), (NSURLErrorRedirectToNonExistentLocation, -1010),
            (NSURLErrorBadServerResponse, -1011), (NSURLErrorUserCancelledAuthentication, -1012), (NSURLErrorUserAuthenticationRequired, -1013),
            (NSURLErrorZeroByteResource, -1014), (NSURLErrorCannotDecodeRawData, -1015), (NSURLErrorCannotDecodeContentData, -1016),
            (NSURLErrorCannotParseResponse, -1017), (NSURLErrorInternationalRoamingOff, -1018), (NSURLErrorCallIsActive, -1019),
            (NSURLErrorDataNotAllowed, -1020), (NSURLErrorRequestBodyStreamExhausted, -1021),
            (NSURLErrorAppTransportSecurityRequiresSecureConnection, -1022), (NSURLErrorFileDoesNotExist, -1100),
            (NSURLErrorFileIsDirectory, -1101), (NSURLErrorNoPermissionsToReadFile, -1102), (NSURLErrorDataLengthExceedsMaximum, -1103),
            (NSURLErrorFileOutsideSafeArea, -1104), (NSURLErrorSecureConnectionFailed, -1200), (NSURLErrorServerCertificateHasBadDate, -1201),
            (NSURLErrorServerCertificateUntrusted, -1202), (NSURLErrorServerCertificateHasUnknownRoot, -1203),
            (NSURLErrorServerCertificateNotYetValid, -1204), (NSURLErrorClientCertificateRejected, -1205),
            (NSURLErrorClientCertificateRequired, -1206), (NSURLErrorCannotLoadFromNetwork, -2000), (NSURLErrorCannotCreateFile, -3000),
            (NSURLErrorCannotOpenFile, -3001), (NSURLErrorCannotCloseFile, -3002), (NSURLErrorCannotWriteToFile, -3003),
            (NSURLErrorCannotRemoveFile, -3004), (NSURLErrorCannotMoveFile, -3005), (NSURLErrorDownloadDecodingFailedMidStream, -3006),
            (NSURLErrorDownloadDecodingFailedToComplete, -3007), (NSURLErrorBackgroundSessionRequiresSharedContainer, -995),
            (NSURLErrorBackgroundSessionInUseByAnotherProcess, -996), (NSURLErrorBackgroundSessionWasDisconnected, -997),
            (NSURLErrorCancelledReasonUserForceQuitApplication, 0), (NSURLErrorCancelledReasonBackgroundUpdatesDisabled, 1),
            (NSURLErrorCancelledReasonInsufficientSystemResources, 2),
        ]
        for (index, pair) in codes.enumerated() { #expect(pair.0 == pair.1, "code \(index): \(pair.0), not \(pair.1)") }
        let keys: [(String, String)] = [
            (NSURLErrorFailingURLErrorKey, "NSErrorFailingURLKey"), (NSURLErrorFailingURLStringErrorKey, "NSErrorFailingURLStringKey"),
            (NSURLErrorFailingURLPeerTrustErrorKey, "NSURLErrorFailingURLPeerTrustErrorKey"),
            (NSURLErrorBackgroundTaskCancelledReasonKey, "NSURLErrorBackgroundTaskCancelledReasonKey"),
            (NSURLErrorNetworkUnavailableReasonKey, "NSURLErrorNetworkUnavailableReasonKey"),
            (NSURLSessionDownloadTaskResumeData, "NSURLSessionDownloadTaskResumeData"), (NSURLErrorDomain, "NSURLErrorDomain"),
        ]
        for pair in keys { #expect(pair.0 == pair.1) }
        // URLError names each code too.
        let named: [(URLError.Code, Int)] = [
            (.appTransportSecurityRequiresSecureConnection, NSURLErrorAppTransportSecurityRequiresSecureConnection),
            (.downloadDecodingFailedToComplete, NSURLErrorDownloadDecodingFailedToComplete),
            (.backgroundSessionWasDisconnected, NSURLErrorBackgroundSessionWasDisconnected), (.clientCertificateRequired, NSURLErrorClientCertificateRequired),
        ]
        for pair in named { #expect(pair.0.rawValue == pair.1) }
        #if os(WASI)
        // An iOS code that macOS's URLError doesn't name.
        #expect(URLError.Code.fileOutsideSafeArea.rawValue == NSURLErrorFileOutsideSafeArea)
        #endif
    }
    #endif

    #if os(WASI)
    @Test func failingAddressAsText() {
        let error = URLError(.badURL, userInfo: [NSURLErrorFailingURLStringErrorKey: "https://example.com/x"])
        #expect(error.failureURLString == "https://example.com/x")
    }
    #endif

    #if os(WASI) || canImport(Darwin)
    @Test func directories() {
        #expect(URL.documentsDirectory == FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0])
        #expect(URL.cachesDirectory == FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0])
        #expect(URL.applicationSupportDirectory == FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0])
        #expect(URL.temporaryDirectory.path == FileManager.default.temporaryDirectory.path)
    }
    #endif

    // A queue of its own: the test process doesn't drain Linux's main queue.
    @Test func blockOperation() async {
        let queue = OperationQueue()
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            queue.addOperation { done.resume() }
        }
    }

    @Test func objCTypes() {
        // Linux's Foundation stores a small integer narrower ("i"); Apple's and ours keep "q".
        #if os(WASI) || canImport(Darwin)
        #expect(String(cString: NSNumber(value: 3 as Int).objCType) == "q")
        #endif
        #expect(String(cString: NSNumber(value: 1.5).objCType) == "d")
        #expect(String(cString: NSNumber(value: true).objCType) == "c")
        #if os(WASI) || canImport(Darwin)
        // The width each was made with; Core Foundation has no unsigned types, so an unsigned
        // integer reads as the next wider signed one, and "Q" only past Int64.max.
        let signed = [NSNumber(value: Int8(1)), NSNumber(value: Int16(1)), NSNumber(value: Int32(1)), NSNumber(value: Int64(1)), NSNumber(value: Float(1))]
        let signedCodes = signed.map { String(cString: $0.objCType) }
        #expect(signedCodes == ["c", "s", "i", "q", "f"])
        #endif
        #if os(WASI)
        // The unsigned encodings await Apple's answers, which objCTypeProbe prints on macOS.
        let unsigned = [NSNumber(value: UInt8(1)), NSNumber(value: UInt16(1)), NSNumber(value: UInt32(1)), NSNumber(value: UInt64(1)), NSNumber(value: UInt64.max)]
        let unsignedCodes = unsigned.map { String(cString: $0.objCType) }
        #expect(unsignedCodes == ["s", "i", "q", "q", "Q"])
        #endif
    }

    #if canImport(Darwin)
    /// Foundation's objCType for each unsigned width, small and large, printed as OPROBE lines so
    /// that the wasm encodings (NSNumber.swift) can be set to Apple's.
    @Test func objCTypeProbe() {
        let numbers: [(String, NSNumber)] = [
            ("UInt8 1", NSNumber(value: UInt8(1))), ("UInt8 200", NSNumber(value: UInt8(200))),
            ("UInt16 1", NSNumber(value: UInt16(1))), ("UInt16 60000", NSNumber(value: UInt16(60_000))),
            ("UInt32 1", NSNumber(value: UInt32(1))), ("UInt32 4000000000", NSNumber(value: UInt32(4_000_000_000))),
            ("UInt64 1", NSNumber(value: UInt64(1))), ("UInt64 2^63", NSNumber(value: UInt64(1) << 63)), ("UInt64 max", NSNumber(value: UInt64.max)),
            ("UInt 1", NSNumber(value: UInt(1))), ("UInt max", NSNumber(value: UInt.max)),
        ]
        for (label, number) in numbers {
            print("OPROBE objCType \(label) => \(String(cString: number.objCType)) \(number.stringValue)")
        }
        #expect(numbers.count == 11)
    }
    #endif

    @Test func currency() {
        #expect(Locale(identifier: "en_US").currency?.identifier == "USD")
        #expect(Locale(identifier: "de_DE").currency?.identifier == "EUR")
        #expect(Locale.Currency("JPY").identifier == "JPY")
        #if os(WASI) || canImport(Darwin)
        // A currency keyword outranks the region's; ISO 4217's codes, and the unknown one.
        #expect(Locale(identifier: "en_US@currency=EUR").currency?.identifier == "EUR")
        #expect(Locale.Currency("EUR").isISOCurrency && Locale.Currency("RUB").isISOCurrency && !Locale.Currency("ABC").isISOCurrency)
        #expect(Locale.Currency.isoCurrencies.contains(Locale.Currency("RUB")) && Locale.Currency.unknown.identifier.lowercased() == "xxx")
        #endif
        #if os(WASI)
        #expect(Locale(identifier: "en-US-u-cu-jpy").currency?.identifier == "JPY" && Locale(identifier: "de_DE@calendar=gregorian;currency=usd").currencyCode == "USD")
        #expect(Locale(identifier: "en_US@currency=EUR").currencySymbol == "€")
        #endif
    }

    #if os(WASI) || canImport(Darwin)
    // Apple declares the style on NSTimeZone and names it on TimeZone too.
    @Test func zoneNameStylesAreOneType() {
        let style: NSTimeZone.NameStyle = TimeZone.NameStyle.daylightSaving
        #expect(style.rawValue == 2 && NSTimeZone.NameStyle.shortGeneric.rawValue == 5)
    }
    #endif
}
