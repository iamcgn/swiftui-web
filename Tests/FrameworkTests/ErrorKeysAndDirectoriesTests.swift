// The Foundation names RevenueCat reaches for: `NSError.UserInfoKey` and the URL error keys,
// a URL error's failing address as text, the app's directories as `URL` statics, an operation
// queue's block operations, `NSNumber.objCType` and `Locale.currency`. The cases run against
// Foundation on macOS and Linux too, except where Foundation spells the name differently (the
// user info key), Linux's lacks it (the directory statics) or deprecates it (the failing address).
import Testing
import WebFoundation
import WebFoundationFormats

// Apple's SDK spells the key as NSString, Linux's has none, so the key cases are wasm only.
#if os(WASI)
extension NSError.UserInfoKey {
    fileprivate static let statusCode: NSError.UserInfoKey = "status_code"
}
#endif

@Suite struct ErrorKeysAndDirectoriesTests {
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
        let unsigned = [NSNumber(value: UInt8(1)), NSNumber(value: UInt16(1)), NSNumber(value: UInt32(1)), NSNumber(value: UInt64(1)), NSNumber(value: UInt64.max)]
        let unsignedCodes = unsigned.map { String(cString: $0.objCType) }
        #expect(unsignedCodes == ["s", "i", "q", "q", "Q"])
        #endif
    }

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
