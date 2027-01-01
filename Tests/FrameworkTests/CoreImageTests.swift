// Core Image's recipes as the recordings a context makes of them: extents, the flip to a
// top-left origin, and each filter as the display-list group the painters run.
#if !canImport(CoreGraphics) || os(WASI)
import Testing
import WebCoreImage
import WebFoundation
import WebGraphics

private func bitmap(_ width: Int, _ height: Int) -> CGImage {
    CGImage(_content: .bitmap(DisplayBitmap(width: width, height: height, pixels: [UInt8](repeating: 255, count: width * height * 4))))
}

private func recording(_ image: CGImage?) -> [DisplayCommand] {
    guard let image, case .recording(let commands, _, _) = image._content else { return [] }
    return commands
}

private func filters(_ commands: [DisplayCommand]) -> [DisplayFilter] {
    commands.compactMap { if case .beginFilter(let filter, _) = $0 { return filter } else { return nil } }
}

@Suite struct CoreImageTests {
    @Test func extents() {
        let image = CIImage(cgImage: bitmap(4, 2))
        #expect(image.extent == CGRect(x: 0, y: 0, width: 4, height: 2))
        #expect(CIImage(color: .red).extent.isInfinite)
        #expect(CIImage.empty().extent.isNull)
        #expect(image.cropped(to: CGRect(x: 1, y: 0, width: 10, height: 1)).extent == CGRect(x: 1, y: 0, width: 3, height: 1))
        #expect(image.applyingGaussianBlur(sigma: 2).extent == CGRect(x: -6, y: -6, width: 16, height: 14))
        #expect(image.transformed(by: CGAffineTransform(translationX: 5, y: 1)).extent == CGRect(x: 5, y: 1, width: 4, height: 2))
        #expect(image.oriented(.right).extent == CGRect(x: 0, y: 0, width: 2, height: 4))
        #expect(CIImage(color: .red).composited(over: image).extent.isInfinite)
    }

    @Test func contextFlipsToTopLeft() throws {
        let context = CIContext(options: [.cacheIntermediates: false])
        let made = try #require(context.createCGImage(CIImage(cgImage: bitmap(4, 2)), from: CGRect(x: 1, y: 0, width: 2, height: 2)))
        #expect(made.width == 2 && made.height == 2)
        let commands = recording(made)
        #expect(Array(commands.prefix(3)) == [.save, .clipRect(CGRect(x: 0, y: 0, width: 2, height: 2)),
                                              .concat(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: -1, ty: 2))])
        #expect(commands.contains { if case .drawBitmap = $0 { return true } else { return false } })
        #expect(context.createCGImage(CIImage(color: .blue), from: .infinite) == nil)
        #expect(context.createCGImage(.empty(), from: .zero) == nil)
    }

    /// Kingfisher's tint: a constant colour over the image, cropped back to the image.
    @Test func tintComposite() throws {
        let input = CIImage(cgImage: bitmap(3, 3))
        let color = try #require(CIFilter(name: "CIConstantColorGenerator"))
        color.setValue(CIColor(red: 1, green: 0, blue: 0, alpha: 0.5), forKey: kCIInputColorKey)
        let over = try #require(CIFilter(name: "CISourceOverCompositing"))
        over.setValue(color.outputImage, forKey: kCIInputImageKey)
        over.setValue(input, forKey: kCIInputBackgroundImageKey)
        let output = try #require(over.outputImage).cropped(to: input.extent)
        let commands = recording(CIContext().createCGImage(output, from: output.extent))
        let fill = commands.firstIndex { if case .fillRect(_, let c) = $0 { return c == RGBA(red: 1, green: 0, blue: 0, alpha: 0.5) } else { return false } }
        let draw = commands.firstIndex { if case .drawBitmap = $0 { return true } else { return false } }
        #expect(fill != nil && draw != nil && draw! < fill!)
    }

    @Test func colorFilters() {
        let input = CIImage(cgImage: bitmap(2, 2))
        let mono = input.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0.0])
        #expect(filters(recording(CIContext().createCGImage(mono, from: mono.extent))) == [.colorMatrix(.saturation(0))])
        let brighter = input.applyingFilter("CIColorControls", parameters: [kCIInputBrightnessKey: 0.25])
        #expect(filters(recording(CIContext().createCGImage(brighter, from: brighter.extent))) == [.colorMatrix(.brightness(0.25))])
        let exposed = input.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: 1.0])
        #expect(filters(recording(CIContext().createCGImage(exposed, from: exposed.extent)))
                == [.colorMatrix(ColorMatrix([2, 0, 0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 1, 0]))])
        let matrix = input.applyingFilter("CIColorMatrix", parameters: ["inputRVector": CIVector(x: 0, y: 1, z: 0, w: 0),
                                                                       kCIInputBiasVectorKey: CIVector(x: 0.1, y: 0, z: 0, w: 0)])
        #expect(filters(recording(CIContext().createCGImage(matrix, from: matrix.extent)))
                == [.colorMatrix(ColorMatrix([0, 1, 0, 0, 0.1, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0]))])
        let blurred = input.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 3])
        #expect(filters(recording(CIContext().createCGImage(blurred, from: input.extent))) == [.blur(radius: 3, opaque: false)])
    }

    @Test func filterInputs() throws {
        #expect(CIFilter(name: "CINoSuchFilter") == nil)
        #expect(CIImage(cgImage: bitmap(1, 1)).applyingFilter("CINoSuchFilter").extent.isNull)
        let controls = try #require(CIFilter(name: "CIColorControls"))
        #expect(controls.value(forKey: kCIInputContrastKey) as? Double == 1)
        #expect(controls.outputImage == nil)
        controls.setValue(2.0, forKey: kCIInputContrastKey)
        controls.setDefaults()
        #expect(controls.value(forKey: kCIInputContrastKey) as? Double == 1)
        #expect(CIFilter.filterNames(inCategory: kCICategoryBlur) == ["CIBoxBlur", "CIDiscBlur", "CIGaussianBlur", "CIMotionBlur"])
        let multiply = try #require(CIFilter(name: "CIMultiplyCompositing", parameters: [
            kCIInputImageKey: CIImage(color: .red), kCIInputBackgroundImageKey: CIImage(cgImage: bitmap(2, 2)),
        ]))
        let output = try #require(multiply.outputImage)
        let commands = recording(CIContext().createCGImage(output, from: CGRect(x: 0, y: 0, width: 2, height: 2)))
        #expect(commands.contains(.beginBlend(.multiply, bounds: CGRect(x: 0, y: 0, width: 2, height: 2))))
    }

    /// Nuke applies `filter.copy() as? CIFilter` so that requests sharing a processor don't
    /// share inputs: the copy keeps the name and inputs and changes on its own.
    @Test func aCopyHasTheInputsAndChangesOnItsOwn() throws {
        let controls = try #require(CIFilter(name: "CIColorControls"))
        controls.setValue(2.0, forKey: kCIInputContrastKey)
        let copy = try #require(controls.copy() as? CIFilter)
        #expect(copy !== controls)
        #expect(copy.name == "CIColorControls")
        #expect(copy.value(forKey: kCIInputContrastKey) as? Double == 2)
        copy.setValue(CIImage(cgImage: bitmap(1, 1)), forKey: kCIInputImageKey)
        #expect(copy.outputImage != nil)
        #expect(controls.outputImage == nil)
        copy.setDefaults()
        #expect(controls.value(forKey: kCIInputContrastKey) as? Double == 2)
    }

    @Test func colorsAndVectors() {
        let color = CIColor(string: "0.5 0.25 1")
        #expect(color.red == 0.5 && color.green == 0.25 && color.blue == 1 && color.alpha == 1)
        let rect = CIVector(cgRect: CGRect(x: 1, y: 2, width: 3, height: 4))
        #expect(rect.cgRectValue == CGRect(x: 1, y: 2, width: 3, height: 4) && rect.count == 4)
        #expect(CIVector(x: 7).value(at: 3) == 0)
    }
}

// QR codes: the generator's symbols read back by the detector, through scaling, rotation and
// damage, and ISO/IEC 18004's worked example ("01234567" at level M) for the data codewords.
private func qrCode(_ message: String, level: String = "M") throws -> CIImage {
    let filter = try #require(CIFilter(name: "CIQRCodeGenerator"))
    filter.setValue(Data(message.utf8), forKey: "inputMessage")
    filter.setValue(level, forKey: "inputCorrectionLevel")
    return try #require(filter.outputImage)
}

private func readQRCode(_ image: CIImage) throws -> CIQRCodeFeature? {
    let detector = try #require(CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
    return detector.features(in: image).first as? CIQRCodeFeature
}

/// A symbol drawn from rows of `#` and `.`, `scale` pixels a module, with a four-module white
/// margin, as a pixel-backed image.
private func symbolImage(_ rows: [String], scale: Int = 6) throws -> CIImage {
    let modules = rows.map { $0.map { $0 == "#" } }
    let side = (modules.count + 8) * scale
    var pixels = [UInt8](repeating: 255, count: side * side * 4)
    for (y, row) in modules.enumerated() {
        for (x, dark) in row.enumerated() where dark {
            for py in 0..<scale {
                for px in 0..<scale {
                    let i = (((y + 4) * scale + py) * side + (x + 4) * scale + px) * 4
                    pixels[i] = 0
                    pixels[i + 1] = 0
                    pixels[i + 2] = 0
                }
            }
        }
    }
    let provider = try #require(CGDataProvider(data: Data(pixels)))
    let image = try #require(CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                                     space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(alphaInfo: .premultipliedLast),
                                     provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    return CIImage(cgImage: image)
}

@Suite struct Code128BarcodeTests {
    @Test func generatorDrawsOnePixelAModuleInsideTheQuietSpace() throws {
        let filter = CIFilter.code128BarcodeGenerator()
        filter.message = Data("AB12".utf8)
        // Six symbols (start, four characters, check) and the stop, with 7 white pixels all round.
        let image = try #require(filter.outputImage)
        let width: Double = 6 * 11 + 13 + 20
        #expect(image.extent == CGRect(x: 0, y: 0, width: width, height: 52))
        #expect(filter.quietSpace == 10 && filter.barcodeHeight == 32)
        filter.quietSpace = 0
        filter.barcodeHeight = 10
        #expect(filter.outputImage?.extent == CGRect(x: 0, y: 0, width: 79, height: 10))
        #expect(CIFilter(name: "CICode128BarcodeGenerator")?.outputImage == nil)
        filter.message = Data([200])
        #expect(filter.outputImage == nil)
        #expect(CIFilter.filterNames(inCategory: kCICategoryGenerator).contains("CICode128BarcodeGenerator"))
    }
}

@Suite struct QRCodeTests {
    @Test func generatorDrawsOnePixelAModuleWithAMargin() throws {
        let image = try qrCode("01234567")
        #expect(image.extent == CGRect(x: 0, y: 0, width: 23, height: 23))
        #expect(CIFilter(name: "CIQRCodeGenerator")?.outputImage == nil)
    }

    @Test func standardExample() throws {
        let feature = try #require(try readQRCode(qrCode("01234567").transformed(by: CGAffineTransform(scaleX: 8, y: 8))))
        #expect(feature.type == CIFeatureTypeQRCode)
        #expect(feature.messageString == "01234567")
        let descriptor = try #require(feature.symbolDescriptor)
        #expect(descriptor.symbolVersion == 1)
        #expect(descriptor.errorCorrectionLevel == .levelM)
        #expect([UInt8](descriptor.errorCorrectedPayload) == [0x10, 0x20, 0x0C, 0x56, 0x61, 0x80, 0xEC, 0x11,
                                                             0xEC, 0x11, 0xEC, 0x11, 0xEC, 0x11, 0xEC, 0x11])
    }

    @Test func everyLevelAndModeReadsBack() throws {
        let messages = ["HELLO WORLD", "https://example.com/a?b=c&d=e", "Grüße aus Köln", String(repeating: "7", count: 300),
                        String(repeating: "Claude Duet ", count: 40)]
        for message in messages {
            for level in ["L", "M", "Q", "H"] {
                let image = try qrCode(message, level: level).transformed(by: CGAffineTransform(scaleX: 3, y: 3))
                let feature = try readQRCode(image)
                #expect(feature?.messageString == message, "\(level) \(message.prefix(12))")
            }
        }
    }

    @Test func cornersAreInTheImagesCoordinates() throws {
        let feature = try #require(try readQRCode(qrCode("corners").transformed(by: CGAffineTransform(scaleX: 10, y: 10))))
        // A 21-module code with a one-module margin, ten pixels a module, y up.
        #expect(abs(feature.topLeft.x - 10) < 2 && abs(feature.topLeft.y - 220) < 2)
        #expect(abs(feature.bottomRight.x - 220) < 2 && abs(feature.bottomRight.y - 10) < 2)
        #expect(abs(feature.bounds.width - 210) < 3)
    }

    @Test func rotatedOnAWhiteBackground() throws {
        let code = try qrCode("https://example.com/rotated", level: "Q")
            .transformed(by: CGAffineTransform(scaleX: 6, y: 6))
            .transformed(by: CGAffineTransform(rotationAngle: 0.6))
        let page = code.composited(over: CIImage.white).cropped(to: code.extent.insetBy(dx: -20, dy: -20))
        #expect(try readQRCode(page)?.messageString == "https://example.com/rotated")
    }

    @Test func damagedModulesAreCorrected() throws {
        let image = try qrCode("error correction", level: "H")
        let cgImage = try #require(image.cgImage)
        var pixels = [UInt8](try #require(cgImage.dataProvider?.data))
        let side = cgImage.width
        // Flip eight data modules away from the finders: fewer than either block can correct.
        for (x, y) in [(10, 10), (12, 14), (14, 11), (10, 15), (16, 16), (17, 13), (12, 18), (18, 18)] {
            let i = (y * side + x) * 4
            for c in 0..<3 { pixels[i + c] = 255 - pixels[i + c] }
        }
        let provider = try #require(CGDataProvider(data: Data(pixels)))
        let damaged = try #require(CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                                           space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(alphaInfo: .premultipliedLast),
                                           provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        let scaled = CIImage(cgImage: damaged).transformed(by: CGAffineTransform(scaleX: 4, y: 4))
        #expect(try readQRCode(scaled)?.messageString == "error correction")
    }

    /// Version 1-M, made apart from this encoder: ECI 23 (Windows-1252), then the byte 0x80.
    @Test func eciNamesTheCharacterSet() throws {
        let feature = try #require(try readQRCode(symbolImage([
        "#######....##.#######",
        "#.....#.......#.....#",
        "#.###.#.#.#...#.###.#",
        "#.###.#.#.#.#.#.###.#",
        "#.###.#.##..#.#.###.#",
        "#.....#.##.#..#.....#",
        "#######.#.#.#.#######",
        "........#.#..........",
        "#.#####....#..#####..",
        ".#......#..####....#.",
        "#.##..####..#.##..#..",
        "##...#.###.####...#..",
        "..#.####.##.#..#..#..",
        "........###.#..#..#..",
        "#######....#.#..#.##.",
        "#.....#.#.#....##.###",
        "#.###.#.#..#.#..#.##.",
        "#.###.#.#..####..#.#.",
        "#.###.#.###.#.##.....",
        "#.....#..######..#.##",
        "#######.#.#.#..#..##.",
        ])))
        #expect(feature.messageString == "\u{20AC}")
        let payload = [UInt8](try #require(feature.symbolDescriptor).errorCorrectedPayload)
        #expect(Array(payload.prefix(5)) == [0x71, 0x74, 0x01, 0x80, 0x00])
    }

    /// Version 1-M: ECI 26 (UTF-8) with the bytes C3 A9, then ECI 3 (Latin-1) with the byte E9.
    @Test func eciCanChangeWithinAMessage() throws {
        let feature = try #require(try readQRCode(symbolImage([
        "#######..###..#######",
        "#.....#.#.##..#.....#",
        "#.###.#.###...#.###.#",
        "#.###.#.#.###.#.###.#",
        "#.###.#..#.##.#.###.#",
        "#.....#...#.#.#.....#",
        "#######.#.#.#.#######",
        "........##.##........",
        "#.....#.#.#.###..###.",
        "....#..#.#..#.####...",
        ".##.########...##.#..",
        "##.#....#.#.....#.#..",
        "..#.###...#..##....##",
        "........########.....",
        "#######.....#.##...#.",
        "#.....#....###..#....",
        "#.###.#..##.#..#.##.#",
        "#.###.#...#.#....###.",
        "#.###.#.......#.#..##",
        "#.....#..#.....##.###",
        "#######.#.##.#.#..##.",
        ])))
        #expect(feature.messageString == "\u{E9}\u{E9}")
    }

    @Test func nothingToFind() throws {
        #expect(CIDetector(ofType: CIDetectorTypeFace, context: nil, options: nil) == nil)
        #expect(try readQRCode(CIImage(cgImage: bitmap(64, 64))) == nil)
        #expect(try readQRCode(CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 50, height: 50))) == nil)
    }
}
/// The typed filters (`import CoreImage.CIFilterBuiltins`): properties are the inputs by key.
@Suite struct CoreImageBuiltinFilterTests {
    @Test func typedPropertiesAreTheInputs() throws {
        let input = CIImage(cgImage: bitmap(4, 4))
        let blur = CIFilter.gaussianBlur()
        #expect(blur.radius == 10)
        blur.inputImage = input
        blur.radius = 3
        #expect(blur.value(forKey: kCIInputRadiusKey) as? Double == 3)
        #expect(blur.inputImage?.extent == input.extent)
        #expect(blur.name == "CIGaussianBlur")
        #expect(try #require(blur.outputImage).extent == CGRect(x: -9, y: -9, width: 22, height: 22))

        let controls = CIFilter.colorControls()
        #expect(controls.saturation == 1 && controls.contrast == 1 && controls.brightness == 0)
        controls.inputImage = input
        controls.saturation = 0
        #expect(controls.outputImage != nil)

        let sepia = CIFilter.sepiaTone()
        sepia.intensity = 0.5
        #expect(sepia.intensity == 0.5)
        let red = CIFilter.colorMatrix().rVector
        #expect(red.x == 1 && red.y == 0 && red.z == 0 && red.w == 0)
        #expect(CIFilter.photoEffectNoir().name == "CIPhotoEffectNoir")
    }

    @Test func generatorsAndComposites() throws {
        let qr = CIFilter.qrCodeGenerator()
        #expect(qr.correctionLevel == "M")
        qr.message = Data("hello".utf8)
        qr.correctionLevel = "H"
        let code = try #require(qr.outputImage)
        #expect(code.extent.width == code.extent.height && code.extent.width > 20)

        let tint = CIFilter.constantColorGenerator()
        tint.color = CIColor(red: 1, green: 0, blue: 0)
        let over = CIFilter.sourceOverCompositing()
        over.inputImage = tint.outputImage
        over.backgroundImage = CIImage(cgImage: bitmap(2, 2))
        #expect(try #require(over.outputImage).extent.isInfinite)
        let multiply = CIFilter.multiplyBlendMode()
        #expect(multiply.outputImage == nil)
    }

    /// Gradients, checkerboards and stripes are endless images drawn into the part rendered;
    /// the Lanczos scale is a scale transform.
    @Test func gradientAndPatternGenerators() throws {
        let context = CIContext()
        let linear = CIFilter.linearGradient()
        #expect(linear.point1 == CGPoint(x: 200, y: 200) && linear.color0.red == 1)
        linear.point0 = CGPoint(x: 0, y: 0)
        linear.point1 = CGPoint(x: 10, y: 0)
        linear.color0 = CIColor(red: 1, green: 0, blue: 0)
        linear.color1 = CIColor(red: 0, green: 0, blue: 1)
        let gradientImage = try #require(linear.outputImage)
        #expect(gradientImage.extent.isInfinite)
        let drawn = recording(context.createCGImage(gradientImage, from: CGRect(x: 0, y: 0, width: 10, height: 4)))
        let gradients = drawn.compactMap { command -> DisplayGradient? in
            if case .fillGradient(_, let gradient, _) = command { return gradient } else { return nil }
        }
        #expect(gradients.count == 1)
        #expect(gradients.first?.kind == .linear(start: CGPoint(x: 0, y: 0), end: CGPoint(x: 10, y: 0)))
        #expect(gradients.first?.stops.map(\.color) == [RGBA(red: 1, green: 0, blue: 0), RGBA(red: 0, green: 0, blue: 1)])

        let smooth = CIFilter.smoothLinearGradient()
        let smoothDrawn = recording(context.createCGImage(try #require(smooth.outputImage), from: CGRect(x: 0, y: 0, width: 4, height: 4)))
        let smoothStops = smoothDrawn.compactMap { command -> [DisplayGradient.Stop]? in
            if case .fillGradient(_, let gradient, _) = command { return gradient.stops } else { return nil }
        }.first ?? []
        #expect(smoothStops.count == 11)
        // Smoothstep at a fifth of the way is 0.104 of the change from white to black.
        #expect(abs((smoothStops.first { $0.location == 0.2 }?.color.red ?? 0) - (1 - 0.104)) < 0.001)

        let radial = CIFilter.radialGradient()
        #expect(radial.radius0 == 5 && radial.radius1 == 100 && radial.center == CGPoint(x: 150, y: 150))
        let radialDrawn = recording(context.createCGImage(try #require(radial.outputImage), from: CGRect(x: 0, y: 0, width: 300, height: 300)))
        #expect(radialDrawn.contains { command in
            if case .fillGradient(_, let gradient, _) = command { return gradient.kind == .radial(center: CGPoint(x: 150, y: 150), startRadius: 5, endRadius: 100) }
            return false
        })

        let checks = CIFilter.checkerboardGenerator()
        checks.center = .zero
        checks.width = 10
        let cells = recording(context.createCGImage(try #require(checks.outputImage), from: CGRect(x: 0, y: 0, width: 40, height: 20)))
        let squares = cells.compactMap { command -> CGRect? in
            if case .fillRect(let rect, let color) = command, color == .white { return rect } else { return nil }
        }
        // Eight cells in a 4-by-2 grid, half of them the first colour; the first sits at the centre.
        #expect(squares.count == 4)
        #expect(squares.contains(CGRect(x: 0, y: 0, width: 10, height: 10)))
        #expect(!squares.contains(CGRect(x: 10, y: 0, width: 10, height: 10)))

        let stripes = CIFilter.stripesGenerator()
        stripes.center = .zero
        stripes.width = 10
        let bands = recording(context.createCGImage(try #require(stripes.outputImage), from: CGRect(x: 0, y: 0, width: 40, height: 20)))
        #expect(bands.filter { if case .fillRect(_, let color) = $0 { return color == .white } else { return false } }.count == 2)

        let lanczos = CIFilter.lanczosScaleTransform()
        lanczos.inputImage = CIImage(cgImage: bitmap(4, 2))
        lanczos.scale = 3
        lanczos.aspectRatio = 2
        #expect(try #require(lanczos.outputImage).extent == CGRect(x: 0, y: 0, width: 24, height: 6))
        let affine = CIFilter.affineTransform()
        affine.inputImage = CIImage(cgImage: bitmap(4, 2))
        affine.transform = CGAffineTransform(translationX: 2, y: 3)
        #expect(try #require(affine.outputImage).extent == CGRect(x: 2, y: 3, width: 4, height: 2))
    }

    /// The photo filters: colour matrices for the colour effects, blurs of the right spread, a
    /// radial gradient multiplied over the image for a vignette, and the kernels a display list
    /// can't run drawn unchanged.
    @Test func photoFilters() throws {
        let context = CIContext()
        let photo = CIImage(cgImage: bitmap(200, 100))
        func matrix(_ filter: CIFilter) -> ColorMatrix? {
            let drawn = recording(context.createCGImage(filter.outputImage!, from: photo.extent))
            return filters(drawn).compactMap { if case .colorMatrix(let m) = $0 { return m } else { return nil } }.first
        }
        let hue = CIFilter.hueAdjust()
        hue.inputImage = photo
        #expect(matrix(hue) == .hueRotation(Angle(radians: 0)))
        hue.angle = 1
        #expect(matrix(hue) == .hueRotation(Angle(radians: 1)))
        // Monochrome at full intensity: the colour times the luminance; red stays red-tinted.
        let mono = CIFilter.colorMonochrome()
        mono.inputImage = photo
        mono.color = CIColor(red: 1, green: 0, blue: 0)
        mono.intensity = 1
        let tinted = try #require(matrix(mono)).apply(RGBA(red: 1, green: 1, blue: 1, alpha: 1))
        #expect(abs(tinted.red - 1) < 1e-9 && tinted.green == 0 && tinted.blue == 0)
        let falseColor = CIFilter.falseColor()
        falseColor.inputImage = photo
        falseColor.color0 = CIColor(red: 0, green: 0, blue: 1)
        falseColor.color1 = CIColor(red: 1, green: 1, blue: 0)
        let falseMatrix = try #require(matrix(falseColor))
        #expect(falseMatrix.apply(RGBA(red: 0, green: 0, blue: 0, alpha: 1)) == RGBA(red: 0, green: 0, blue: 1, alpha: 1))
        #expect(abs(falseMatrix.apply(RGBA(red: 1, green: 1, blue: 1, alpha: 1)).red - 1) < 1e-9)
        let mask = CIFilter.maskToAlpha()
        mask.inputImage = photo
        #expect(abs(try #require(matrix(mask)).apply(RGBA(red: 1, green: 1, blue: 1, alpha: 1)).alpha - 1) < 1e-9)
        // Equal white points change nothing; a warmer neutral is corrected towards blue.
        let temperature = CIFilter.temperatureAndTint()
        temperature.inputImage = photo
        #expect(temperature.neutral.x == 6500)
        let same = try #require(matrix(temperature)).values
        #expect(abs(same[0] - 1) < 1e-6 && abs(same[6] - 1) < 1e-6 && abs(same[12] - 1) < 1e-6)
        temperature.neutral = CIVector(x: 4000, y: 0)
        let cooled = try #require(matrix(temperature)).values
        #expect(cooled[12] > cooled[0])
        for effect in [CIFilter.photoEffectChrome(), CIFilter.photoEffectFade(), CIFilter.photoEffectInstant(),
                       CIFilter.photoEffectProcess(), CIFilter.photoEffectTransfer()] {
            effect.inputImage = photo
            #expect(matrix(effect) != nil)
        }
        // A box of half-width 9 is a Gaussian of sigma 9 / √3; a disc of radius 8, sigma 4.
        let box = CIFilter.boxBlur()
        box.inputImage = photo
        box.radius = 9
        #expect(filters(recording(context.createCGImage(box.outputImage!, from: photo.extent))) == [.blur(radius: 9 / 3.0.squareRoot(), opaque: false)])
        let disc = CIFilter.discBlur()
        disc.inputImage = photo
        #expect(filters(recording(context.createCGImage(disc.outputImage!, from: photo.extent))) == [.blur(radius: 4, opaque: false)])
        // A vignette multiplies a radial gradient about the centre over the photo, and does
        // nothing at its default intensity of 0.
        let vignette = CIFilter.vignette()
        vignette.inputImage = photo
        #expect(vignette.radius == 1 && vignette.intensity == 0 && vignette.outputImage === photo)
        vignette.intensity = 1
        let shaded = try #require(vignette.outputImage)
        #expect(shaded.extent == photo.extent)
        let shadedDrawn = recording(context.createCGImage(shaded, from: photo.extent))
        #expect(shadedDrawn.contains { if case .beginBlend(.multiply, _) = $0 { return true } else { return false } })
        #expect(shadedDrawn.contains { command in
            if case .fillGradient(_, let gradient, _) = command, case .radial(let center, _, _) = gradient.kind { return center == CGPoint(x: 100, y: 50) }
            return false
        })
        let bloom = CIFilter.bloom()
        bloom.inputImage = photo
        let bloomed = recording(context.createCGImage(bloom.outputImage!, from: photo.extent))
        #expect(bloomed.contains { if case .beginBlend(.screen, _) = $0 { return true } else { return false } })
        // What a display list can't draw keeps its inputs and gives the photo back.
        let pixellate = CIFilter.pixellate()
        pixellate.inputImage = photo
        pixellate.scale = 20
        #expect(pixellate.scale == 20 && pixellate.center == CGPoint(x: 150, y: 150) && pixellate.outputImage === photo)
        let twirl = CIFilter.twirlDistortion()
        twirl.inputImage = photo
        #expect(abs(twirl.angle - Float.pi) < 1e-6 && twirl.outputImage === photo)
        for name in ["CICrystallize", "CIEdges", "CIUnsharpMask", "CISharpenLuminance", "CIGloom", "CIVibrance", "CIMotionBlur", "CIVignetteEffect"] {
            let filter = try #require(CIFilter(name: name))
            filter.setValue(photo, forKey: kCIInputImageKey)
            #expect(filter.outputImage != nil, "\(name)")
        }
    }
}
#endif
