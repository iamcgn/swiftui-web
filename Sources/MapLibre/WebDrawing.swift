// Drawing the map (decision 0029): the page draws it with MapLibre GL JS, the web build of the
// same renderer, beneath the canvas at the map view's frame (`HostElement.Kind.script`). The
// view hands the page its camera and, when it changed, the style as this model holds it, with
// what the app added; the page answers when it took the style, when it's done drawing and when
// something failed. The map view clears its frame on the canvas, so its annotation views,
// ornaments and whatever the app puts over it still paint above the map.
//
// MapLibre GL JS 5.24.1 (BSD-3-Clause, about 275 KB compressed) comes from jsDelivr, checked by
// its integrity hash, the first time a map shows: a page without a map never fetches it, and
// the module adds only the few lines below to an app that links it. Tiles, glyphs and sprites
// come from wherever the app's style says; nothing here names a tile service.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

extension MLNMapView: _UIHostElementProviding, _HostElementReceiving {
    /// The page's map, once there's a style to draw.
    public var _hostElementKind: HostElement.Kind? {
        guard style != nil else { return nil }
        return .script(name: "maplibre", code: Self.pageScript, state: hostState())
    }

    /// The camera as JSON on the first line; after a line break, while the page hasn't taken this
    /// revision of the style, the style JSON and the images the app gave the style, as PNG data
    /// URLs with their scale (JSON text never holds a raw line break).
    func hostState() -> String {
        if let hostStateCache { return hostStateCache }
        let camera: [String: Any] = [
            "center": [cameraCenter.longitude, cameraCenter.latitude],
            "zoom": zoom,
            "bearing": heading,
            "pitch": Double(tilt),
            "styleRevision": styleRevision,
        ]
        var text = Self.jsonText(camera) ?? "{}"
        if drawnStyleRevision != styleRevision, let style {
            var images: [String: Any] = [:]
            for name in style.imageNames {
                guard let image = style.image(forName: name), let png = image.pngData() ?? image.data else { continue }
                images[name] = ["url": "data:image/png;base64," + png.base64EncodedString(), "pixelRatio": Double(image.scale)]
            }
            if let json = Self.jsonText(["style": style.styleJSON(), "images": images]) { text += "\n" + json }
        }
        hostStateCache = text
        return text
    }

    /// What the page sent: it took a style revision, wants the style again (a new element), is
    /// done drawing, or failed.
    public func _hostElementReceived(_ message: String) {
        guard let data = message.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let event = object["event"] as? String else { return }
        switch event {
        case "styled":
            if let revision = object["revision"] as? Int, revision == styleRevision {
                drawnStyleRevision = revision
                hostStateCache = nil
            }
        case "restyle":
            drawnStyleRevision = -1
            hostStateCache = nil
            setNeedsDisplay()
        case "idle":
            delegate?.mapViewDidFinishRenderingMap(self, fullyRendered: true)
            delegate?.mapViewDidBecomeIdle(self)
        case "error":
            let text = object["message"] as? String ?? "The map couldn't be drawn."
            delegate?.mapViewDidFailLoadingMap(self, withError: NSError(domain: "MLNErrorDomain", code: 3, userInfo: [NSLocalizedDescriptionKey: text]))
        default:
            break
        }
    }

    private static func jsonText(_ object: Any) -> String? {
        guard JSONSerialization.isValidJSONObject(object), let data = try? JSONSerialization.data(withJSONObject: object) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Registers `maplibre` with the page's element registry: loads MapLibre GL JS once, makes a
    /// map per element that the app's gestures move (the map itself takes no input), applies
    /// each state, and reports back.
    static let pageScript = """
    (() => {
      const B = 'https://cdn.jsdelivr.net/npm/maplibre-gl@5.24.1/dist/maplibre-gl.';
      let ready;
      const load = () => ready || (ready = new Promise((ok, fail) => {
        if (window.maplibregl) return ok();
        const css = document.createElement('link');
        css.rel = 'stylesheet'; css.href = B + 'css'; css.crossOrigin = 'anonymous';
        css.integrity = 'sha384-uTttxo/aOKbdE5RlD/SPzSDoDmNvGlUYPjONi2MN/b7c9HPSvW07OIuyP7uL6jxK';
        document.head.appendChild(css);
        const s = document.createElement('script');
        s.src = B + 'js'; s.crossOrigin = 'anonymous';
        s.integrity = 'sha384-nXMl9YiLoSG5KBPTFgvxVuIqQQcqIvo0bFrvoEaGJC6r7IibIzF1S36Zbf/sKBtL';
        s.onload = () => ok(); s.onerror = () => { ready = null; fail(new Error('MapLibre GL JS did not load')); };
        document.head.appendChild(s);
      }));
      const parse = (t) => { const i = t.indexOf('\\n'); return { c: JSON.parse(i < 0 ? t : t.slice(0, i)), s: i < 0 ? null : JSON.parse(t.slice(i + 1)) }; };
      // The app's style images join when the style asks for one; a changed image is dropped and
      // asked for again.
      const images = (el, map, given) => {
        for (const name of Object.keys(el.__images || {})) if (map.hasImage(name)) map.removeImage(name);
        el.__images = given || {};
      };
      const missing = (el, map, name) => {
        const entry = (el.__images || {})[name];
        if (!entry || map.hasImage(name)) return;
        const img = new Image();
        img.onload = () => { if (!map.hasImage(name)) map.addImage(name, img, { pixelRatio: entry.pixelRatio || 1 }); };
        img.src = entry.url;
      };
      const styled = (el, c) => el.__send(JSON.stringify({ event: 'styled', revision: c.styleRevision }));
      const view = (c) => ({ center: c.center, zoom: c.zoom, bearing: c.bearing, pitch: c.pitch });
      window.__swiftuiwebElements.modules.maplibre = {
        mount(el, t, send) {
          el.__send = send; el.__state = t;
          load().then(() => {
            if (!el.isConnected || el.__map) return;
            const { c, s } = parse(el.__state);
            const map = new maplibregl.Map(Object.assign({ container: el, interactive: false,
              style: s ? s.style : { version: 8, sources: {}, layers: [] } }, view(c)));
            el.__map = map;
            el.__images = s ? s.images : {};
            map.on('styleimagemissing', (e) => missing(el, map, e.id));
            if (s) styled(el, c); else send('{"event":"restyle"}');
            map.on('idle', () => send('{"event":"idle"}'));
            map.on('error', (e) => send(JSON.stringify({ event: 'error', message: String((e && e.error && e.error.message) || 'error') })));
            el.__resize = new ResizeObserver(() => map.resize());
            el.__resize.observe(el);
          }, (e) => send(JSON.stringify({ event: 'error', message: String(e.message) })));
        },
        update(el, t) {
          el.__state = t;
          const map = el.__map;
          if (!map) return;
          const { c, s } = parse(t);
          if (s) { images(el, map, s.images); map.setStyle(s.style); styled(el, c); }
          map.jumpTo(view(c));
        },
        unmount(el) {
          if (el.__resize) el.__resize.disconnect();
          if (el.__map) el.__map.remove();
          el.__map = null;
        }
      };
    })();
    """
}

// MARK: Gestures

extension MLNMapView {
    /// Panning, pinching, rotating and double-tapping move the camera, as on iOS; the page's map
    /// follows the camera.
    func addGestures() {
        var lastPan = CGPoint.zero
        let pan = UIPanGestureRecognizer { [weak self] recognizer in
            guard let self, self.isScrollEnabled, let pan = recognizer as? UIPanGestureRecognizer else { return }
            let translation = pan.translation(in: self)
            if pan.state == .began { lastPan = .zero }
            let delta = CGPoint(x: translation.x - lastPan.x, y: translation.y - lastPan.y)
            lastPan = translation
            self.pan(by: delta)
        }
        addGestureRecognizer(pan)
        var startZoom = 0.0
        let pinch = UIPinchGestureRecognizer { [weak self] recognizer in
            guard let self, self.isZoomEnabled, let pinch = recognizer as? UIPinchGestureRecognizer, pinch.scale > 0 else { return }
            if pinch.state == .began { startZoom = self.zoom }
            self.move(cameraCenter: self.cameraCenter, zoom: startZoom + log2(Double(pinch.scale)), heading: self.heading, pitch: self.tilt,
                      animated: false, reason: .gesturePinch)
        }
        addGestureRecognizer(pinch)
        var startHeading = 0.0
        let rotate = UIRotationGestureRecognizer { [weak self] recognizer in
            guard let self, self.isRotateEnabled, let rotate = recognizer as? UIRotationGestureRecognizer else { return }
            if rotate.state == .began { startHeading = self.heading }
            self.move(cameraCenter: self.cameraCenter, zoom: self.zoom, heading: startHeading - Double(rotate.rotation) * 180 / .pi, pitch: self.tilt,
                      animated: false, reason: .gestureRotate)
        }
        addGestureRecognizer(rotate)
        let doubleTap = UITapGestureRecognizer { [weak self] recognizer in
            guard let self, self.isZoomEnabled, recognizer.state == .ended else { return }
            self.zoomIn(around: recognizer.location(in: self))
        }
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
    }

    /// Moves the map with the finger: the point under it stays under it.
    package func pan(by delta: CGPoint) {
        let middle = CGPoint(x: bounds.midX - delta.x, y: bounds.midY - delta.y)
        move(cameraCenter: convert(middle, toCoordinateFrom: self), zoom: zoom, heading: heading, pitch: tilt, animated: false, reason: .gesturePan)
    }

    /// Zooms in a level around `point`, which stays where it is: the point goes to the middle
    /// at the new zoom, then the map moves it back by its distance from the middle.
    package func zoomIn(around point: CGPoint) {
        let anchor = convert(point, toCoordinateFrom: self)
        let target = min(zoom + 1, maximumZoomLevel)
        move(cameraCenter: anchor, zoom: target, heading: heading, pitch: tilt, animated: false, reason: .gestureZoomIn)
        let centre = convert(CGPoint(x: 2 * bounds.midX - point.x, y: 2 * bounds.midY - point.y), toCoordinateFrom: self)
        move(cameraCenter: centre, zoom: target, heading: heading, pitch: tilt, animated: false, reason: .gestureZoomIn)
    }
}
