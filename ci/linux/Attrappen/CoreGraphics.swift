@_exported import Foundation
public typealias CFString = String
public typealias CFData = Data
public typealias CFURL = URL
public typealias CFDictionary = [String: Any]
public final class CGImage: @unchecked Sendable { public var width: Int { 0 }; public var height: Int { 0 }; public init() {} }
public final class CGColorSpace { public init() {} }
public struct CGAffineTransform: Sendable { public init() {}
  public init(translationX: CGFloat, y: CGFloat) {}; public init(scaleX: CGFloat, y: CGFloat) {}
  public func rotated(by: CGFloat) -> CGAffineTransform { self }; public func scaledBy(x: CGFloat, y: CGFloat) -> CGAffineTransform { self }
  public func translatedBy(x: CGFloat, y: CGFloat) -> CGAffineTransform { self }; public func concatenating(_ o: CGAffineTransform) -> CGAffineTransform { self } }
extension CGPoint { public func applying(_ t: CGAffineTransform) -> CGPoint { self } }
public func autoreleasepool<R>(invoking b: () throws -> R) rethrows -> R { try b() }

public typealias CGDataProviderReleaseDataCallback = @convention(c) (UnsafeMutableRawPointer?, UnsafeRawPointer, Int) -> Void
public final class CGDataProvider { public init?(data: CFData) {}; public init?(dataInfo info: UnsafeMutableRawPointer?, data: UnsafeRawPointer, size: Int, releaseData: CGDataProviderReleaseDataCallback) {} }
public enum CGColorRenderingIntent { case defaultIntent }
public func CGColorSpaceCreateDeviceGray() -> CGColorSpace { CGColorSpace() }
extension CGImage { public convenience init?(width: Int, height: Int, bitsPerComponent: Int, bitsPerPixel: Int, bytesPerRow: Int, space: CGColorSpace, bitmapInfo: Any, provider: CGDataProvider, decode: UnsafePointer<CGFloat>?, shouldInterpolate: Bool, intent: CGColorRenderingIntent) { self.init() } }
extension CGImage { public func cropping(to: CGRect) -> CGImage? { nil } }
