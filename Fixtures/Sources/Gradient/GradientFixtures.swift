// Gradient fixtures: linear, radial and angular gradients filling shapes and backgrounds.
import SwiftUI
import FixtureKit

public enum GradientFixtures {
    public static let basic = Fixture("gradient/basic", size: CGSize(width: 320, height: 240)) {
        VStack(spacing: 16) {
            HStack(spacing: 16) {
                Rectangle().fill(LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing)).frame(width: 80, height: 50).probe("linear")
                Rectangle().fill(LinearGradient(gradient: Gradient(stops: [.init(color: .yellow, location: 0), .init(color: .green, location: 0.25), .init(color: .black, location: 1)]), startPoint: .top, endPoint: .bottom)).frame(width: 80, height: 50).probe("stops")
                Circle().fill(RadialGradient(colors: [.white, .blue], center: .center, startRadius: 0, endRadius: 25)).frame(width: 50, height: 50).probe("radial")
            }
            .probe("row1")
            HStack(spacing: 16) {
                RoundedRectangle(cornerRadius: 8).fill(AngularGradient(colors: [.red, .yellow, .green, .blue, .red], center: .center)).frame(width: 60, height: 60).probe("angular")
                Text("Sky").padding(12).background(LinearGradient(colors: [.blue, .white], startPoint: .top, endPoint: .bottom)).probe("background")
                Capsule().strokeBorder(LinearGradient(colors: [.purple, .orange], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 6).frame(width: 80, height: 40).probe("stroke")
            }
            .probe("row2")
        }
        .probe("stack")
    }

    /// Gradient foreground styles on text and gradient shadings in a Canvas.
    public static let text = Fixture("gradient/text", size: CGSize(width: 320, height: 180)) {
        VStack(spacing: 16) {
            Text("Gradient").font(.largeTitle)
                .foregroundStyle(LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing))
                .probe("text")
            HStack(spacing: 16) {
                Text("Sky").foregroundStyle(.red).probe("red")
                Text("Sky").foregroundStyle(.red).foregroundStyle(.primary).probe("hierarchical")
            }
            Canvas { context, size in
                context.fill(Path(CGRect(x: 0, y: 0, width: 120, height: 40)),
                             with: .linearGradient(Gradient(colors: [.green, .yellow]), startPoint: .zero, endPoint: CGPoint(x: 120, y: 0)))
                context.stroke(Path(ellipseIn: CGRect(x: 140, y: 4, width: 32, height: 32)),
                               with: .radialGradient(Gradient(colors: [.blue, .purple]), center: CGPoint(x: 156, y: 20), startRadius: 0, endRadius: 16), lineWidth: 6)
                context.fill(Path(CGRect(x: 0, y: 48, width: 180, height: 12)),
                             with: .style(AngularGradient(colors: [.red, .orange, .red], center: .center)))
            }
            .frame(width: 180, height: 60)
            .probe("canvas")
        }
        .probe("stack")
    }

    /// Corners (sw-gradients): an elliptical gradient (the end fraction 0.5 touches the edges),
    /// a mesh gradient smooth and flat, `in(_:)` pinning the frame, `opacity` and `.secondary`
    /// fading, a symbol and a template image under a gradient foreground style.
    public static let corners = Fixture("gradient/corners", size: CGSize(width: 360, height: 240)) {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Rectangle().fill(EllipticalGradient(colors: [.red, .blue])).frame(width: 110, height: 60).probe("elliptical")
                Rectangle().fill(.ellipticalGradient(colors: [.yellow, .green], center: .topLeading, startRadiusFraction: 0.2, endRadiusFraction: 0.9)).frame(width: 110, height: 60).probe("ellipticalCorner")
                Rectangle().fill(LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing).in(CGRect(x: 30, y: 0, width: 50, height: 60))).frame(width: 110, height: 60).probe("inRect")
            }
            .probe("row1")
            HStack(spacing: 10) {
                MeshGradient(width: 3, height: 3, points: [
                    [0, 0], [0.5, 0], [1, 0],
                    [0, 0.5], [0.8, 0.3], [1, 0.5],
                    [0, 1], [0.5, 1], [1, 1],
                ], colors: [.red, .purple, .indigo, .orange, .white, .blue, .yellow, .green, .mint])
                .frame(width: 110, height: 110).probe("mesh")
                MeshGradient(width: 2, height: 2, points: [[0, 0], [1, 0], [0, 1], [1, 1]], colors: [.red, .blue, .yellow, .green], smoothsColors: false)
                    .frame(width: 110, height: 110).probe("meshFlat")
                VStack(spacing: 6) {
                    Rectangle().fill(LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing).opacity(0.5)).frame(width: 110, height: 24).probe("opacity")
                    Rectangle().fill(LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing).secondary).frame(width: 110, height: 24).probe("secondary")
                    HStack(spacing: 6) {
                        Image(systemName: "star.fill").resizable().foregroundStyle(LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing)).frame(width: 50, height: 50).probe("symbol")
                        Image("icon").resizable().foregroundStyle(LinearGradient(colors: [.green, .orange], startPoint: .top, endPoint: .bottom)).frame(width: 50, height: 50).probe("template")
                    }
                }
            }
            .probe("row2")
        }
    }

    /// Five rectangles filled with the hierarchical levels, primary to quinary.
    struct Levels: View {
        var body: some View {
            HStack(spacing: 8) {
                Rectangle().fill(.primary).frame(width: 40, height: 20)
                Rectangle().fill(.secondary).frame(width: 40, height: 20)
                Rectangle().fill(.tertiary).frame(width: 40, height: 20)
                Rectangle().fill(.quaternary).frame(width: 40, height: 20)
                Rectangle().fill(.quinary).frame(width: 40, height: 20)
            }
        }
    }

    /// The hierarchical levels over an inherited foreground style (`gradient/hierarchy`): under
    /// red, under blue, under no style, and the levels of a colour itself (`Color.red.secondary`).
    public static let hierarchy = Fixture("gradient/hierarchy", size: CGSize(width: 264, height: 128)) {
        VStack(spacing: 8) {
            Levels().foregroundStyle(.red).probe("red")
            Levels().foregroundStyle(.blue).probe("blue")
            Levels().probe("plain")
            HStack(spacing: 8) {
                Rectangle().fill(Color.red).frame(width: 40, height: 20)
                Rectangle().fill(Color.red.secondary).frame(width: 40, height: 20)
                Rectangle().fill(Color.red.tertiary).frame(width: 40, height: 20)
                Rectangle().fill(Color.red.quaternary).frame(width: 40, height: 20)
                Rectangle().fill(Color.red.quinary).frame(width: 40, height: 20)
            }
            .probe("ofColor")
        }
    }

    /// The same levels in the dark appearance.
    public static let hierarchyDark = Fixture("gradient/hierarchy-dark", size: CGSize(width: 264, height: 128)) {
        IOSDrawingFixtures.hierarchyRows()
    }.colorScheme(.dark)

    /// A colour's own gradient (`gradient/color-gradient`): `Color.gradient` for system and
    /// plain colours, on shapes of other sizes, as a stroke, faded, in the dark appearance, and
    /// a `Gradient` used as a style.
    public static let colorGradient = Fixture("gradient/color-gradient", size: CGSize(width: 420, height: 230)) {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                Rectangle().fill(Color.red.gradient).frame(width: 44, height: 44).probe("red")
                Rectangle().fill(Color.blue.gradient).frame(width: 44, height: 44)
                Rectangle().fill(Color.green.gradient).frame(width: 44, height: 44)
                Rectangle().fill(Color.orange.gradient).frame(width: 44, height: 44)
                Rectangle().fill(Color.gray.gradient).frame(width: 44, height: 44)
                Rectangle().fill(Color.black.gradient).frame(width: 44, height: 44)
                Rectangle().fill(Color.white.gradient).frame(width: 44, height: 44)
                Rectangle().fill(Color(red: 0.2, green: 0.4, blue: 0.6).gradient).frame(width: 44, height: 44)
            }
            HStack(spacing: 6) {
                Rectangle().fill(Color.blue.gradient).frame(width: 30, height: 90).probe("tall")
                Rectangle().fill(Color.blue.gradient).frame(width: 110, height: 20)
                Circle().fill(Color.purple.gradient).frame(width: 60, height: 60)
                Circle().stroke(Color.red.gradient, lineWidth: 10).frame(width: 60, height: 60)
                Rectangle().fill(Color.blue.gradient.opacity(0.5)).frame(width: 44, height: 44)
                Rectangle().fill(Color.blue.opacity(0.5).gradient).frame(width: 44, height: 44)
            }
            HStack(spacing: 6) {
                Rectangle().fill(Gradient(colors: [.red, .blue])).frame(width: 44, height: 44).probe("plain")
                Rectangle().fill(Gradient(colors: [.yellow, .green, .black])).frame(width: 44, height: 44)
                Color.clear.frame(width: 44, height: 44).background(Color.teal.gradient)
                Color.clear.frame(width: 44, height: 44).background(.pink.gradient, in: Capsule())
                HStack(spacing: 6) {
                    Rectangle().fill(Color.red.gradient).frame(width: 44, height: 44)
                    Rectangle().fill(Color.blue.gradient).frame(width: 44, height: 44)
                    Rectangle().fill(Color.gray.gradient).frame(width: 44, height: 44)
                }
                .padding(4)
                .background(Color.black)
                .environment(\.colorScheme, .dark)
            }
        }
        .probe("stack")
    }

    /// One pair of colours of `gradient/color-space`: no space named, perceptual, device.
    struct SpaceBars: View {
        let colors: [Color]
        var body: some View {
            VStack(spacing: 2) {
                Rectangle().fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)).frame(width: 130, height: 16)
                Rectangle().fill(.linearGradient(Gradient(colors: colors).colorSpace(.perceptual), startPoint: .leading, endPoint: .trailing)).frame(width: 130, height: 16)
                Rectangle().fill(.linearGradient(Gradient(colors: colors).colorSpace(.device), startPoint: .leading, endPoint: .trailing)).frame(width: 130, height: 16)
            }
        }
    }

    /// The colour space a gradient's stops are mixed in (`gradient/color-space`): no space
    /// named, `.perceptual` and `.device` for three pairs of colours and three stops, and the
    /// radial, elliptical and conic kinds in the device space. Captured through SwiftUI's
    /// rasteriser: a window on a wide-gamut display mixes the stops in the display's space, so
    /// its picture depends on the monitor.
    public static let colorSpace = Fixture("gradient/color-space", size: CGSize(width: 420, height: 250)) {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                SpaceBars(colors: [.red, .green]).probe("redGreen")
                SpaceBars(colors: [.blue, .yellow])
                SpaceBars(colors: [.black, .white])
            }
            HStack(spacing: 8) {
                SpaceBars(colors: [.red, .yellow, .blue])
                SpaceBars(colors: [Color(red: 1, green: 0, blue: 0), Color(red: 0, green: 0, blue: 1)])
                SpaceBars(colors: [Color.red.opacity(0), .red])
            }
            HStack(spacing: 8) {
                Rectangle().fill(.radialGradient(Gradient(colors: [.red, .green]).colorSpace(.device), center: .center, startRadius: 0, endRadius: 30)).frame(width: 60, height: 60).probe("radial")
                Rectangle().fill(.ellipticalGradient(Gradient(colors: [.red, .green]).colorSpace(.device))).frame(width: 90, height: 60)
                Rectangle().fill(.conicGradient(Gradient(colors: [.red, .green, .red]).colorSpace(.device), center: .center)).frame(width: 60, height: 60)
                Rectangle().fill(Gradient(colors: [.red, .green]).colorSpace(.device)).frame(width: 60, height: 60)
                Rectangle().fill(Gradient(colors: [.red, .green])).frame(width: 60, height: 60)
            }
        }
        .probe("stack")
    }.rasterized()

    /// A colour's gradient in the other gradient kinds (`gradient/color-gradient-kinds`): a
    /// dark, a middling and a light colour, each as a linear gradient across and along a
    /// diagonal, a radial, an elliptical, an angular and a conic one, and under `colorSpace`.
    public static let colorGradientKinds = Fixture("gradient/color-gradient-kinds", size: CGSize(width: 420, height: 230)) {
        VStack(spacing: 10) {
            ColorGradientKindRow(color: Color(red: 0.1, green: 0.2, blue: 0.5), name: "dark")
            ColorGradientKindRow(color: .red, name: "red")
            ColorGradientKindRow(color: Color(red: 0.95, green: 0.9, blue: 0.6), name: "light")
            HStack(spacing: 6) {
                Rectangle().fill(Color.red.gradient.colorSpace(.perceptual)).frame(width: 44, height: 44).probe("perceptual")
                Rectangle().fill(Color.red.gradient.colorSpace(.device)).frame(width: 44, height: 44)
                Rectangle().fill(.linearGradient(Color.blue.gradient.colorSpace(.perceptual), startPoint: .leading, endPoint: .trailing)).frame(width: 44, height: 44)
                Rectangle().fill(.radialGradient(Color.blue.gradient.colorSpace(.perceptual), endRadius: 22)).frame(width: 44, height: 44)
                Rectangle().fill(.linearGradient(Color.blue.gradient, startPoint: .bottom, endPoint: .top)).frame(width: 44, height: 44)
                Rectangle().fill(.radialGradient(Color.blue.gradient, startRadius: 10, endRadius: 22)).frame(width: 44, height: 44)
            }
        }
        .padding(12)
    }

    struct ColorGradientKindRow: View {
        let color: Color
        let name: String
        var body: some View {
            HStack(spacing: 6) {
                Rectangle().fill(.linearGradient(color.gradient, startPoint: .leading, endPoint: .trailing)).frame(width: 44, height: 44).probe(name)
                Rectangle().fill(.linearGradient(color.gradient, startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 44, height: 44)
                Rectangle().fill(.radialGradient(color.gradient, endRadius: 22)).frame(width: 44, height: 44)
                Rectangle().fill(.ellipticalGradient(color.gradient)).frame(width: 60, height: 44)
                Rectangle().fill(.angularGradient(color.gradient, startAngle: .zero, endAngle: .degrees(360))).frame(width: 44, height: 44)
                Rectangle().fill(.conicGradient(color.gradient, angle: .degrees(90))).frame(width: 44, height: 44)
            }
        }
    }

    /// Gradient forms not covered elsewhere (`gradient/forms`), in 60 × 44 tiles. Row 0:
    /// angular gradients over part of a turn (0 to 180°, 90 to 270°, an end before the start,
    /// more than a turn), a conic one at an angle and one off centre. Row 1: radial gradients
    /// with a start radius, a centre off the middle, an end radius smaller than the start, a
    /// zero end radius, and elliptical ones with radius fractions and a centre off the
    /// middle. Row 2: linear gradients with points beyond the unit square, both points equal,
    /// stops out of order, stops at one location, stops within 0.25 to 0.75, and one colour.
    public static let forms = Fixture("gradient/forms", size: CGSize(width: 440, height: 180), content: {
        let colors: [Color] = [.red, .yellow, .blue]
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                GradientFormTile(AngularGradient(colors: colors, center: .center, startAngle: .degrees(0), endAngle: .degrees(180)))
                GradientFormTile(AngularGradient(colors: colors, center: .center, startAngle: .degrees(90), endAngle: .degrees(270)))
                GradientFormTile(AngularGradient(colors: colors, center: .center, startAngle: .degrees(180), endAngle: .degrees(90)))
                GradientFormTile(AngularGradient(colors: colors, center: .center, startAngle: .degrees(0), endAngle: .degrees(540)))
                GradientFormTile(AngularGradient(colors: colors, center: .center, angle: .degrees(45)))
                GradientFormTile(AngularGradient(colors: colors, center: UnitPoint(x: 0.25, y: 0.75)))
            }
            HStack(spacing: 10) {
                GradientFormTile(RadialGradient(colors: colors, center: .center, startRadius: 10, endRadius: 28))
                GradientFormTile(RadialGradient(colors: colors, center: UnitPoint(x: 0.2, y: 0.3), startRadius: 0, endRadius: 40))
                GradientFormTile(RadialGradient(colors: colors, center: .center, startRadius: 28, endRadius: 8))
                GradientFormTile(RadialGradient(colors: colors, center: .center, startRadius: 0, endRadius: 0))
                GradientFormTile(EllipticalGradient(colors: colors, center: .center, startRadiusFraction: 0.2, endRadiusFraction: 0.4))
                GradientFormTile(EllipticalGradient(colors: colors, center: UnitPoint(x: 0.25, y: 0.25), startRadiusFraction: 0, endRadiusFraction: 0.75))
            }
            HStack(spacing: 10) {
                GradientFormTile(LinearGradient(colors: colors, startPoint: UnitPoint(x: -0.5, y: 0), endPoint: UnitPoint(x: 1.5, y: 1)))
                GradientFormTile(LinearGradient(colors: colors, startPoint: .center, endPoint: .center))
                GradientFormTile(LinearGradient(stops: [.init(color: .red, location: 0.8), .init(color: .yellow, location: 0.2), .init(color: .blue, location: 0.5)],
                                                startPoint: .leading, endPoint: .trailing))
                GradientFormTile(LinearGradient(stops: [.init(color: .red, location: 0.5), .init(color: .blue, location: 0.5)], startPoint: .leading, endPoint: .trailing))
                GradientFormTile(LinearGradient(stops: [.init(color: .red, location: 0.25), .init(color: .blue, location: 0.75)], startPoint: .top, endPoint: .bottom))
                GradientFormTile(LinearGradient(colors: [.green], startPoint: .leading, endPoint: .trailing))
            }
        }
        .padding(10)
        .probe("stack")
    }).rasterized()

    /// Angular gradients whose sweep is nothing or more than a turn (`gradient/angular-sweeps`).
    /// Row 1: a start and an end at one angle (0, 90), a sweep of two turns and a half, of
    /// three turns, of two turns from 30 degrees, and of exactly one turn from 45.
    /// Row 2: backwards by one turn, by a turn and a quarter, by two turns, by two and a
    /// half, forwards by a turn and a quarter, and a sweep of one degree.
    public static let angularSweeps = Fixture("gradient/angular-sweeps", size: CGSize(width: 440, height: 128), content: {
        let colors: [Color] = [.red, .yellow, .blue]
        func tile(_ start: Double, _ end: Double) -> GradientFormTile<AngularGradient> {
            GradientFormTile(AngularGradient(colors: colors, center: .center, startAngle: .degrees(start), endAngle: .degrees(end)))
        }
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                tile(0, 0)
                tile(90, 90)
                tile(0, 900)
                tile(0, 1080)
                tile(30, 750)
                tile(45, 405)
            }
            HStack(spacing: 10) {
                tile(360, 0)
                tile(0, -450)
                tile(0, -720)
                tile(0, -900)
                tile(0, 450)
                tile(0, 1)
            }
        }
        .padding(10)
        .probe("stack")
    }).rasterized()

    /// Mesh gradients taken apart (`gradient/mesh-forms`). Row 0, even 3 × 3 grids with smooth
    /// colours: columns black, white, black; black, black, white; four columns black, black,
    /// white, white; and a white centre in black. Row 1, the centre moved to (0.8, 0.3) with a
    /// colour ramp (red by the column, green by the row) bilinear and smooth, the top edge's
    /// middle point moved to 0.3 likewise, and the first row's black, white, black unsmoothed.
    /// Row 2, over the moved centre with smooth colours: columns black, white, black; black,
    /// black, white; a white centre; a white last corner.
    public static let meshForms = Fixture("gradient/mesh-forms", size: CGSize(width: 460, height: 340)) {
        let even: [SIMD2<Float>] = [[0, 0], [0.5, 0], [1, 0], [0, 0.5], [0.5, 0.5], [1, 0.5], [0, 1], [0.5, 1], [1, 1]]
        let bent: [SIMD2<Float>] = [[0, 0], [0.5, 0], [1, 0], [0, 0.5], [0.8, 0.3], [1, 0.5], [0, 1], [0.5, 1], [1, 1]]
        let edged: [SIMD2<Float>] = [[0, 0], [0.3, 0], [1, 0], [0, 0.5], [0.5, 0.5], [1, 0.5], [0, 1], [0.5, 1], [1, 1]]
        let black = Color(red: 0, green: 0, blue: 0), white = Color(red: 1, green: 1, blue: 1)
        let ramp: [Color] = (0..<9).map { Color(red: Double($0 % 3) / 2, green: Double($0 / 3) / 2, blue: 0) }
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                MeshGradient(width: 3, height: 3, points: even, colors: [black, white, black, black, white, black, black, white, black]).frame(width: 100, height: 100).probe("peak")
                MeshGradient(width: 3, height: 3, points: even, colors: [black, black, white, black, black, white, black, black, white]).frame(width: 100, height: 100).probe("step")
                MeshGradient(width: 4, height: 2, points: [[0, 0], [1.0 / 3, 0], [2.0 / 3, 0], [1, 0], [0, 1], [1.0 / 3, 1], [2.0 / 3, 1], [1, 1]],
                             colors: [black, black, white, white, black, black, white, white]).frame(width: 100, height: 100).probe("four")
                MeshGradient(width: 3, height: 3, points: even, colors: [black, black, black, black, white, black, black, black, black]).frame(width: 100, height: 100).probe("centre")
            }
            HStack(spacing: 10) {
                MeshGradient(width: 3, height: 3, points: bent, colors: ramp, smoothsColors: false).frame(width: 100, height: 100).probe("bentFlat")
                MeshGradient(width: 3, height: 3, points: bent, colors: ramp).frame(width: 100, height: 100).probe("bentSmooth")
                MeshGradient(width: 3, height: 3, points: edged, colors: ramp, smoothsColors: false).frame(width: 100, height: 100).probe("edgedFlat")
                MeshGradient(width: 3, height: 3, points: even, colors: [black, white, black, black, white, black, black, white, black], smoothsColors: false).frame(width: 100, height: 100).probe("peakFlat")
            }
            HStack(spacing: 10) {
                MeshGradient(width: 3, height: 3, points: bent, colors: [black, white, black, black, white, black, black, white, black]).frame(width: 100, height: 100).probe("bentPeak")
                MeshGradient(width: 3, height: 3, points: bent, colors: [black, black, white, black, black, white, black, black, white]).frame(width: 100, height: 100).probe("bentStep")
                MeshGradient(width: 3, height: 3, points: bent, colors: [black, black, black, black, white, black, black, black, black]).frame(width: 100, height: 100).probe("bentCentre")
                MeshGradient(width: 3, height: 3, points: bent, colors: [black, black, black, black, black, black, black, black, white]).frame(width: 100, height: 100).probe("bentCorner")
            }
        }
        .probe("stack")
    }

    public static let all: [Fixture] = [basic, text, corners, hierarchy, hierarchyDark, colorGradient, colorSpace, colorGradientKinds, forms, angularSweeps, meshForms]
}

/// One tile of `gradient/forms`.
private struct GradientFormTile<S: ShapeStyle>: View {
    let style: S
    init(_ style: S) { self.style = style }
    var body: some View { Rectangle().fill(style).frame(width: 60, height: 44) }
}
