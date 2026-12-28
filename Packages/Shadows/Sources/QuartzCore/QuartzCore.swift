// Apple's `QuartzCore` module for wasm: Core Animation under its own module name, for a file
// that imports QuartzCore for its layers, display links, 3D transforms or media timing and not
// UIKit (SwiftUIExperiments' globe and blob animation, OldOS, OscarWeather). The classes and
// functions are UIKitWeb's, which UIKit apps already use; each is imported on its own so the
// rest of UIKit stays out of the file's scope, as on iOS. Foundation and CoreGraphics come with
// it, as they do with Apple's.
#if os(WASI)
@_exported import Foundation
@_exported import CoreGraphics

// Layers.
@_exported import class UIKitWebCore.CALayer
@_exported import class UIKitWebCore.CAShapeLayer
@_exported import class UIKitWebCore.CAGradientLayer
@_exported import class UIKitWebCore.CATextLayer
@_exported import class UIKitWebCore.CAEmitterLayer
@_exported import class UIKitWebCore.CAEmitterCell
@_exported import class UIKitWebCore.CATransformLayer
@_exported import class UIKitWebCore.CAReplicatorLayer
@_exported import protocol UIKitWebCore.CALayerDelegate
@_exported import protocol UIKitWebCore.CAAction
@_exported import struct UIKitWebCore.CACornerMask
@_exported import struct UIKitWebCore.CALayerContentsGravity
@_exported import struct UIKitWebCore.CALayerContentsFormat
@_exported import struct UIKitWebCore.CALayerContentsFilter
@_exported import struct UIKitWebCore.CAEdgeAntialiasingMask
@_exported import struct UIKitWebCore.CALayerCornerCurve
@_exported import struct UIKitWebCore.CAShapeLayerFillRule
@_exported import struct UIKitWebCore.CAGradientLayerType
@_exported import struct UIKitWebCore.CATextLayerAlignmentMode
@_exported import struct UIKitWebCore.CATextLayerTruncationMode
@_exported import struct UIKitWebCore.CAEmitterLayerEmitterMode
@_exported import struct UIKitWebCore.CAEmitterLayerEmitterShape
@_exported import struct UIKitWebCore.CAEmitterLayerRenderMode
@_exported import class UIKitWebCore.CAScrollLayer
@_exported import class UIKitWebCore.CATiledLayer
@_exported import struct UIKitWebCore.CAScrollLayerScrollMode

// Animations and timing.
@_exported import class UIKitWebCore.CAAnimation
@_exported import class UIKitWebCore.CAPropertyAnimation
@_exported import class UIKitWebCore.CABasicAnimation
@_exported import class UIKitWebCore.CAKeyframeAnimation
@_exported import class UIKitWebCore.CAAnimationGroup
@_exported import class UIKitWebCore.CASpringAnimation
@_exported import class UIKitWebCore.CATransition
@_exported import struct UIKitWebCore.CAAnimationCalculationMode
@_exported import struct UIKitWebCore.CAAnimationRotationMode
@_exported import struct UIKitWebCore.CATransitionType
@_exported import struct UIKitWebCore.CATransitionSubtype
@_exported import var UIKitWebCore.kCATransition
@_exported import protocol UIKitWebCore.CAAnimationDelegate
@_exported import class UIKitWebCore.CAMediaTimingFunction
@_exported import struct UIKitWebCore.CAMediaTimingFunctionName
@_exported import struct UIKitWebCore.CAMediaTimingFillMode
@_exported import class UIKitWebCore.CAValueFunction
@_exported import struct UIKitWebCore.CAValueFunctionName
@_exported import enum UIKitWebCore.CATransaction
@_exported import class UIKitWebCore.CADisplayLink
@_exported import typealias UIKitWebCore.CAFrameRateRange
@_exported import func UIKitWebCore.CACurrentMediaTime

// 3D transforms.
@_exported import struct UIKitWebCore.CATransform3D
@_exported import var UIKitWebCore.CATransform3DIdentity
@_exported import func UIKitWebCore.CATransform3DIsIdentity
@_exported import func UIKitWebCore.CATransform3DEqualToTransform
@_exported import func UIKitWebCore.CATransform3DMakeTranslation
@_exported import func UIKitWebCore.CATransform3DMakeScale
@_exported import func UIKitWebCore.CATransform3DMakeRotation
@_exported import func UIKitWebCore.CATransform3DTranslate
@_exported import func UIKitWebCore.CATransform3DScale
@_exported import func UIKitWebCore.CATransform3DRotate
@_exported import func UIKitWebCore.CATransform3DConcat
@_exported import func UIKitWebCore.CATransform3DInvert
@_exported import func UIKitWebCore.CATransform3DMakeAffineTransform
@_exported import func UIKitWebCore.CATransform3DIsAffine
@_exported import func UIKitWebCore.CATransform3DGetAffineTransform
#endif
