// Geocoding requests and addresses (iOS 26's MKGeocodingRequest, MKReverseGeocodingRequest,
// MKAddress and MKAddressRepresentations). A page has no geocoding service, as with place search
// (MKLocalSearch.swift) and CLGeocoder: a request fails as Apple's does when its service can't
// be reached (`MKError.serverFailure`), after the call returns, and an app's "couldn't find that
// place" path runs (OscarWeather names its location after the coordinate instead). Addresses and
// their representations are complete values, read from what a map item was made with. The two
// requests' loads are stubs only in a browser and the desktop app, since neither can reach Apple's
// geocoding service: each warns once in the console (`_WebStub`) and fails as above.
#if os(WASI)
import WebFoundation
#else
import Foundation
import WebFoundation   // _WebStub
#endif
// SwiftUI brings WebFoundationFormats (`Locale.Region`) on wasm when the app takes the
// FoundationFormats trait, as it does for the app.
import SwiftUI

/// A place's address, as a full one and an optional short one.
public final class MKAddress: NSObject, @unchecked Sendable {
    public let fullAddress: String
    public let shortAddress: String?

    /// Nil when the full address is empty, as Apple's is.
    public init?(fullAddress: String, shortAddress: String?) {
        guard !fullAddress.isEmpty else { return nil }
        self.fullAddress = fullAddress
        self.shortAddress = shortAddress
        super.init()
    }

    /// A placemark's address: its one-line title, and the street with the town as the short form.
    convenience init?(placemark: MKPlacemark) {
        let parts = [placemark.thoroughfare, placemark.locality, placemark.administrativeArea, placemark.postalCode, placemark.country]
        guard parts.contains(where: { $0 != nil }), let full = placemark.title else { return nil }
        var street = placemark.subThoroughfare ?? ""
        if let thoroughfare = placemark.thoroughfare { street += street.isEmpty ? thoroughfare : " " + thoroughfare }
        let short = MKAddressRepresentations.joined([street, placemark.locality ?? ""])
        self.init(fullAddress: full, shortAddress: short)
    }

    public override var description: String { fullAddress }
}

/// The ways of writing a map item's address: its city, its region (the country), and the address
/// on one line or several.
public final class MKAddressRepresentations: NSObject, @unchecked Sendable {
    /// How much context `cityWithContext(_:)` adds to the city.
    public enum ContextStyle: Hashable, Sendable { case automatic, short, full }

    private let placemark: MKPlacemark

    init?(placemark: MKPlacemark) {
        guard placemark.locality != nil || placemark.country != nil || placemark.isoCountryCode != nil
                || placemark.administrativeArea != nil || placemark.thoroughfare != nil else { return nil }
        self.placemark = placemark
        super.init()
    }

    /// The town or city.
    public var cityName: String? { placemark.locality }
    /// The city with its state: "Cupertino, CA".
    public var cityWithContext: String? { cityWithContext(.automatic) }
    /// The city with its state (`.short`, `.automatic`) or with its state and country (`.full`).
    public func cityWithContext(_ style: ContextStyle) -> String? {
        guard let city = placemark.locality else { return nil }
        switch style {
        case .automatic, .short:
            return Self.joined([city, placemark.administrativeArea ?? ""])
        case .full:
            return Self.joined([city, placemark.administrativeArea ?? "", placemark.country ?? ""])
        }
    }
    /// The country's name.
    public var regionName: String? { placemark.country }
    /// The country's ISO code ("US").
    public var regionCode: String? { placemark.isoCountryCode }
    #if !os(WASI) || FoundationFormats
    /// The country, as a region.
    public var region: Locale.Region? { placemark.isoCountryCode.map { Locale.Region($0) } }
    #endif

    /// The address, with or without its country, on one line (comma separated) or one part a line.
    public func fullAddress(includingRegion: Bool, singleLine: Bool) -> String? {
        var street = placemark.subThoroughfare ?? ""
        if let thoroughfare = placemark.thoroughfare { street += street.isEmpty ? thoroughfare : " " + thoroughfare }
        var state = placemark.administrativeArea ?? ""
        if let postalCode = placemark.postalCode { state += state.isEmpty ? postalCode : " " + postalCode }
        var parts = [street, placemark.locality ?? "", state]
        if includingRegion { parts.append(placemark.country ?? "") }
        return Self.joined(parts, separator: singleLine ? ", " : "\n")
    }

    static func joined(_ parts: [String], separator: String = ", ") -> String? {
        var text = ""
        for part in parts where !part.isEmpty { text += text.isEmpty ? part : separator + part }
        return text.isEmpty ? nil : text
    }
}

extension MKMapItem {
    /// The item's address written out several ways (iOS 26); nil when its placemark has no address.
    public var addressRepresentations: MKAddressRepresentations? { MKAddressRepresentations(placemark: placemark) }
}

/// One geocoding request's state, shared by both kinds: a request loads once, and cancelling it
/// ends a load without an answer.
public class _MKGeocodingRequestBase: NSObject, @unchecked Sendable {
    public var preferredLocale: Locale?
    public private(set) var isLoading = false
    public private(set) var isCancelled = false

    /// Ends the request: a load in flight never answers, and later loads fail.
    public func cancel() { isCancelled = true; isLoading = false }

    /// The request's type in Apple's spelling, for its stub warning.
    private var stubTypeName: String { self is MKReverseGeocodingRequest ? "MKReverseGeocodingRequest" : "MKGeocodingRequest" }

    /// The map items found. Throws `MKError.serverFailure`, as Apple's does with no geocoding
    /// service, or `MKError.unknown` once the request was cancelled or already loading.
    public var mapItems: [MKMapItem] {
        get async throws {
            guard !isCancelled, !isLoading else { throw MKError(.unknown) }
            // Stub only (SwiftUI Web): Apple's geocoding service is behind the device, and a page and the desktop app can't reach it.
            _WebStub.used(stubTypeName + ".mapItems", "every request fails with MKError.serverFailure")
            isLoading = true
            await Task.yield()
            isLoading = false
            throw MKError(isCancelled ? .unknown : .serverFailure)
        }
    }

    /// The map items found, to a handler called on the main actor after this returns (with
    /// `MKError.serverFailure`); a cancelled request's handler is never called.
    public func getMapItems(completionHandler: @escaping @MainActor ([MKMapItem]?, (any Error)?) -> Void) {
        if isCancelled || isLoading {
            Task { @MainActor in completionHandler(nil, MKError(.unknown)) }
            return
        }
        // Stub only (SwiftUI Web): Apple's geocoding service is behind the device, and a page and the desktop app can't reach it.
        _WebStub.used(stubTypeName + ".getMapItems(completionHandler:)", "every request fails with MKError.serverFailure")
        isLoading = true
        let request = _Carried(self)
        Task { @MainActor in
            let request = request.value
            guard !request.isCancelled else { return }
            request.isLoading = false
            completionHandler(nil, MKError(.serverFailure))
        }
    }
}

/// A request for the places at an address string.
public final class MKGeocodingRequest: _MKGeocodingRequestBase, @unchecked Sendable {
    public let addressString: String
    /// The area to favour.
    public var region: MKCoordinateRegion?

    /// Nil for an empty address, as Apple's is.
    public init?(addressString: String) {
        guard !addressString.isEmpty else { return nil }
        self.addressString = addressString
        super.init()
    }
}

/// A request for the places at a location.
public final class MKReverseGeocodingRequest: _MKGeocodingRequestBase, @unchecked Sendable {
    public let location: CLLocation

    /// Nil for a location whose coordinate isn't valid, as Apple's is.
    public init?(location: CLLocation) {
        guard CLLocationCoordinate2DIsValid(location.coordinate) else { return nil }
        self.location = location
        super.init()
    }
}
