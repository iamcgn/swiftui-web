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
import WebMetal
/// The Metal device's replay of a frame on the map's WebGL2 context (the page global
/// `__swiftuiwebMetalGL`); off wasm there's no device and no page.
private let metalReplayScript = _WebGLDevice._pageReplayScript
#else
import Foundation
private let metalReplayScript = ""
#endif

extension MLNMapView: _UIHostElementProviding, _HostElementReceiving, _HostElementAnswering {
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
        var camera: [String: Any] = [
            "center": [cameraCenter.longitude, cameraCenter.latitude],
            "zoom": zoom,
            "bearing": heading,
            "pitch": Double(tilt),
            "styleRevision": styleRevision,
            "repaint": customLayerRevision,
        ]
        if _MLNDebug.enabled { camera["debug"] = true }
        var text = Self.jsonText(camera) ?? "{}"
        if drawnStyleRevision != styleRevision, let style {
            var images: [String: Any] = [:]
            for name in style.imageNames {
                guard let image = style.image(forName: name), let png = image.pngData() ?? image.data else { continue }
                images[name] = ["url": "data:image/png;base64," + png.base64EncodedString(), "pixelRatio": Double(image.scale)]
            }
            let custom = style.customLayerPlacements.map { placement -> [String: Any] in
                var entry: [String: Any] = ["id": placement.identifier]
                if let before = placement.before { entry["before"] = before }
                return entry
            }
            if let json = Self.jsonText(["style": style.styleJSON(), "images": images, "custom": custom]) { text += "\n" + json }
            _MLNDebug.log("style revision \(styleRevision) goes to the page with \(style.layers.count) layers, custom \(custom.map { $0["id"] as? String ?? "" })")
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
            _MLNDebug.log("the page took style revision \(object["revision"] as? Int ?? -1) (now \(styleRevision))")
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

    /// What the page asks while it draws: a custom layer's frame (`MetalBackend.swift`).
    public func _hostElementAsked(_ message: String) -> String {
        guard let data = message.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              object["event"] as? String == "draw" else { return "" }
        #if os(WASI)
        return drawCustomLayer(object)
        #else
        return ""
        #endif
    }

    private static func jsonText(_ object: Any) -> String? {
        var replaced: [String] = []
        let safe = jsonSafe(object, path: "", replaced: &replaced)
        if !replaced.isEmpty { _MLNDebug.log("values JSON can't hold went to the page as null or text: \(replaced.prefix(8).joined(separator: ", "))") }
        guard JSONSerialization.isValidJSONObject(safe), let data = try? JSONSerialization.data(withJSONObject: safe) else {
            _MLNDebug.log("the page's state couldn't be written as JSON")
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    /// The value as only what JSON holds: an app's style can carry a number JSON has no form for
    /// (NaN or an infinity), a Float or CGFloat, an Optional, or an object of its own, any of
    /// which made the whole style fail to go to the page. Each becomes the nearest JSON value.
    static func jsonSafe(_ value: Any, path: String, replaced: inout [String]) -> Any {
        if let dictionary = value as? [String: Any] {
            var out: [String: Any] = [:]
            for (key, item) in dictionary { out[key] = jsonSafe(item, path: path + "." + key, replaced: &replaced) }
            return out
        }
        if let array = value as? [Any] {
            return array.enumerated().map { jsonSafe($0.element, path: path + "[\($0.offset)]", replaced: &replaced) }
        }
        let mirror = Mirror(reflecting: value)
        if mirror.displayStyle == .optional {
            guard let wrapped = mirror.children.first?.value else { return NSNull() }
            return jsonSafe(wrapped, path: path, replaced: &replaced)
        }
        switch value {
        case let text as String: return text
        case let flag as Bool: return flag
        case let number as Int: return number
        case let number as Int32: return Int(number)
        case let number as Int64: return Int(truncatingIfNeeded: number)
        case let number as UInt: return Int(truncatingIfNeeded: number)
        case let number as UInt32: return Int(number)
        case let number as Double: return finite(number, path, &replaced)
        case let number as Float: return finite(Double(number), path, &replaced)
        case let number as CGFloat: return finite(Double(number), path, &replaced)
        case is NSNull: return value
        case let number as NSNumber: return finite(number.doubleValue, path, &replaced)
        case let url as URL: return url.absoluteString
        default:
            replaced.append(path + " (\(type(of: value)))")
            return String(describing: value)
        }
    }

    private static func finite(_ number: Double, _ path: String, _ replaced: inout [String]) -> Any {
        if number.isFinite { return number }
        replaced.append(path + " (\(number))")
        return NSNull()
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
      // With -MLNDebugCustomLayers YES the page says what it did with each state (StyleModel.swift).
      const debug = (el, ...words) => { const c = el.__debugCamera; if (c && c.debug) console.log('MapLibre page:', ...words); };
      const view = (c) => ({ center: c.center, zoom: c.zoom, bearing: c.bearing, pitch: c.pitch });
      // Custom layers (MetalBackend.swift): GL JS asks the app to draw each while it draws its
      // frame, with its projection in world pixels as Native's is, and replays the frame the app
      // recorded on the map's own context.
      \(metalReplayScript)
      const replay = globalThis.__swiftuiwebMetalGL;
      const custom = (el, id) => ({ id, type: 'custom', renderingMode: '2d',
        render(gl, a) {
          const map = el.__map;
          if (!map || !el.__ask) return;
          // A run's pixel check leaves one layer's draws out to compare (the page re-adds custom
          // layers with each restyle, so their visibility doesn't stay set).
          if (el.__metalSkip === id) return;
          const m = (a && (a.modelViewProjectionMatrix || (a.defaultProjectionData && a.defaultProjectionData.mainMatrix))) || a;
          const ws = 512 * Math.pow(2, map.getZoom()), n = Array.from(m);
          // Native's matrix takes world pixels: GL JS's takes Mercator units (0 to 1), which the
          // map's centre shows, projecting to the middle of the screen.
          const mc = maplibregl.MercatorCoordinate.fromLngLat(map.getCenter());
          const cw = n[3] * mc.x + n[7] * mc.y + n[15], cx = (n[0] * mc.x + n[4] * mc.y + n[12]) / cw;
          el.__metalCentre = cx;
          if (Math.abs(cx) < 0.5) for (let i = 0; i < 4; i++) { n[i] /= ws; n[4 + i] /= ws; }
          // GL's clip depth (-w to w) as Metal's (0 to w), kept to the middle half (w/4 to 3w/4).
          // GL JS puts the map's plane at its far plane: the 2D layers' points came out with a
          // depth a few millionths of w from it, which rounding to 32-bit floats pushed past it,
          // and the GPU clipped the whole layer (OscarWeather's radar drew nothing).
          for (let c = 0; c < 4; c++) n[c * 4 + 2] = 0.25 * n[c * 4 + 2] + 0.5 * n[c * 4 + 3];
          const fresh = el.__context !== gl;
          if (fresh) { el.__context = gl; el.__gl = { programs: {}, textures: {}, buffers: {}, samplers: {}, scratch: [] }; }
          const c = map.getCenter(), cv = map.getCanvas();
          const text = el.__ask(JSON.stringify({ event: 'draw', layer: id, ctx: el.__ctx, fresh, matrix: n, zoom: map.getZoom(),
            bearing: map.getBearing(), pitch: map.getPitch(), lat: c.lat, lng: c.lng, fov: (a && a.fov) || 0.6435011087932844,
            w: cv.clientWidth, h: cv.clientHeight, pw: gl.drawingBufferWidth, ph: gl.drawingBufferHeight }));
          el.__metalFrames = (el.__metalFrames || 0) + 1; el.__metalLast = text ? text.length : 0; el.__metalMatrix = n;
          if (text) {
            try {
              const f = JSON.parse(text);
              // For a run that asks why a layer shows nothing: what its last frame held.
              if (el.__debugCamera && el.__debugCamera.debug) el.__metalSummary = { draws: f.draws.length, programs: f.programs.length,
                textures: f.textures.map((t) => t.f + ' ' + t.w + 'x' + t.h), buffers: f.buffers.length,
                prims: f.draws.map((d) => d.prim + ':' + d.count + 'x' + d.inst + (d.blend ? ' blend' : '') + (d.depth ? ' depth ' + d.depth.join('/') : '') + ' tex ' + d.tex.length + ' uni ' + d.uni.length),
                draw: f.draws.slice(0, 2).map((d) => ({ mask: d.mask, blend: d.blend || null, vp: d.vp || null, sc: d.sc || null, cull: d.cull,
                  uni: d.uni.map((u) => u.s + ' ' + u.n + ' ' + u.t + ' ' + JSON.stringify(u.v).slice(0, 120)),
                  data: d.data.map((b) => b.s + ' ' + b.u + (b.b !== undefined ? ' buffer ' + b.b : ' bytes ' + (b.d || '').length) + ' at ' + b.off),
                  tex: d.tex.map((t) => t.s + ' ' + t.u + ' #' + t.t + ' ' + t.p.join('/')) })),
                passed: el.__gl && el.__gl.passed, textureStats: el.__gl && el.__gl.texStats };
              el.__gl.debug = !!(el.__debugCamera && el.__debugCamera.debug);
              replay(gl, el.__gl, f);
            } catch (e) { console.warn('Metal layer:', e); }
          }
        } });
      // Custom layers join once the style has loaded, beneath the style layer each goes under.
      // The style's own layers are in once its JSON is applied: `isStyleLoaded()` also waits for
      // every source's tiles and image, which never all settle on a map that changes its style
      // several times a second (OscarWeather's pulsing location dot), so the layers never joined.
      const applied = (map) => !!(map.style && (map.style._loaded || map.isStyleLoaded()));
      const customs = (el, map) => {
        if (!applied(map)) {
          if (!el.__customWait) { el.__customWait = true; map.once('styledata', () => { el.__customWait = false; customs(el, map); }); }
          return;
        }
        const want = el.__custom || [];
        debug(el, 'custom layers join', JSON.stringify(want.map((w) => w.id)), 'style layers', (map.getStyle().layers || []).length);
        for (const id of el.__customHave || []) if (map.getLayer(id)) map.removeLayer(id);
        for (const w of want) {
          if (map.getLayer(w.id)) map.removeLayer(w.id);
          map.addLayer(custom(el, w.id), w.before && map.getLayer(w.before) ? w.before : undefined);
        }
        el.__customHave = want.map((w) => w.id);
      };
      window.__swiftuiwebElements.modules.maplibre = {
        mount(el, t, send, ask) {
          el.__send = send; el.__ask = ask; el.__state = t; el.__ctx = 'map' + Math.random().toString(36).slice(2);
          load().then(() => {
            if (!el.isConnected || el.__map) return;
            const { c, s } = parse(el.__state);
            el.__debugCamera = c;
            debug(el, 'mount: revision', c.styleRevision, s ? 'with its style, custom ' + JSON.stringify((s.custom || []).map((w) => w.id)) : 'without a style, asks for it');
            const map = new maplibregl.Map(Object.assign({ container: el, interactive: false,
              style: s ? s.style : { version: 8, sources: {}, layers: [] } }, view(c)));
            el.__map = map;
            el.__images = s ? s.images : {};
            el.__custom = s ? (s.custom || []) : []; el.__repaint = c.repaint;
            customs(el, map);
            // A restyle GL JS can't apply as a diff reloads the whole style when it has loaded,
            // later than the update that asked for it, and that drops the custom layers: they
            // join again whenever the style has changed and one is missing.
            map.on('styledata', () => {
              if (applied(map) && (el.__custom || []).some((w) => !map.getLayer(w.id))) customs(el, map);
            });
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
          el.__debugCamera = c;
          if (s) debug(el, 'update: revision', c.styleRevision, 'with its style, custom', JSON.stringify((s.custom || []).map((w) => w.id)));
          if (s) {
            images(el, map, s.images);
            if (applied(map)) {
              map.setStyle(s.style);
            } else {
              // A style still loading starts again from nothing under a new one, so an app that
              // restyles every few milliseconds (OscarWeather) kept the map from ever loading
              // one: the newest style waits for the load instead.
              const waiting = !!el.__pendingStyle;
              el.__pendingStyle = s.style;
              if (!waiting) map.once('style.load', () => {
                const pending = el.__pendingStyle;
                el.__pendingStyle = null;
                if (pending) map.setStyle(pending);
                customs(el, map);
              });
            }
            styled(el, c); el.__custom = s.custom || []; customs(el, map);
          }
          map.jumpTo(view(c));
          if (c.repaint !== el.__repaint) { el.__repaint = c.repaint; map.triggerRepaint(); }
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
