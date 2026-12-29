// What the Dec 28 app scan found missing (OscarWeather, SwiftUIExperiments): MapKit's address
// filter, Locale's named regions, annotation title visibility, a view's content scale factor and
// MapLibre's older gesture flag names.
import Testing
import SwiftUI
import MapKit
import MapLibre

#if !os(WASI)
@Suite @MainActor struct ScanGapsDec28Tests {
    /// OscarWeather's place search keeps cities only, and reads whether the user is in Taiwan.
    @Test func anAddressFilterIncludesOrExcludesTheKindsItNamesAndASearchKeepsIt() {
        let cities = MKAddressFilter(including: [.locality, .subLocality])
        #expect(cities.includesOptions(.locality) && cities.includesOptions([.locality, .subLocality]))
        #expect(!cities.includesOptions(.country) && cities.excludesOptions([.country, .postalCode]) && !cities.excludesOptions(.locality))
        let noPostcodes = MKAddressFilter(excluding: .postalCode)
        #expect(noPostcodes.includesOptions([.country, .locality]) && noPostcodes.excludesOptions(.postalCode))
        #expect(MKAddressFilter.includingAll.includesOptions(.postalCode) && MKAddressFilter.excludingAll.excludesOptions(.country))
        #expect(MKAddressFilter(including: .locality) == MKAddressFilter(including: .locality))

        let request = MKLocalSearch.Request(naturalLanguageQuery: "Taipei")
        request.addressFilter = cities
        #expect(MKLocalSearch(request: request).request.addressFilter == cities)
        let completer = MKLocalSearchCompleter()
        completer.addressFilter = noPostcodes
        #expect(completer.addressFilter === noPostcodes)

        #expect(Locale.Region.taiwan.identifier == "TW" && Locale.Region.world.identifier == "001")
        #expect(Locale(identifier: "zh_TW").region == .taiwan)
    }

    /// SwiftUIExperiments' map explore hides its markers' titles.
    @Test func annotationTitlesHidesOrShowsTheTitlesOfTheContentItWraps() {
        let ferry = CLLocationCoordinate2D(latitude: 37.7955, longitude: -122.3937)
        var items: [_MapItem] = []
        Marker("Ferry Building", coordinate: ferry).annotationTitles(.hidden)._collect(into: &items)
        #expect(items.count == 1 && items[0].title == "Ferry Building" && items[0].titleVisibility == .hidden)
        items = []
        Annotation("Pier", coordinate: ferry) { Circle() }.annotationTitles(.visible).annotationSubtitles(.hidden)._collect(into: &items)
        #expect(items.count == 1 && items[0].titleVisibility == .visible)
        items = []
        Marker("Ferry Building", coordinate: ferry)._collect(into: &items)
        #expect(items[0].titleVisibility == .automatic)
    }

    /// OscarWeather sizes its wind particles by the map view's content scale factor.
    @Test func aViewsContentScaleFactorIsItsLayersContentsScale() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        #expect(view.contentScaleFactor == view.layer.contentsScale)
        view.contentScaleFactor = 3
        #expect(view.layer.contentsScale == 3)
    }

    /// OscarWeather's location picker turns tilting off with MapLibre's older names.
    @Test func mapLibresOlderFlagNamesSetTheGestureFlags() {
        let map = MLNMapView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        map.allowsTilting = false
        map.allowsRotating = false
        #expect(!map.isPitchEnabled && !map.isRotateEnabled && map.allowsZooming && map.allowsScrolling)
        map.isScrollEnabled = false
        #expect(!map.allowsScrolling)
    }
}
#endif
