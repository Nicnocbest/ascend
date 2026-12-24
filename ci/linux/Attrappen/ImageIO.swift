@_exported import CoreVideo
public enum CGImagePropertyOrientation: UInt32, Sendable { case up = 1, upMirrored, down, downMirrored, leftMirrored, right, rightMirrored, left }
public final class CGImageSource {}
public let kCGImageSourceCreateThumbnailFromImageAlways: CFString = "", kCGImageSourceThumbnailMaxPixelSize: CFString = "", kCGImageSourceShouldCacheImmediately: CFString = "", kCGImagePropertyOrientation: CFString = ""
public func CGImageSourceCreateWithURL(_ u: CFURL, _ o: CFDictionary?) -> CGImageSource? { nil }
public func CGImageSourceCreateThumbnailAtIndex(_ s: CGImageSource, _ i: Int, _ o: CFDictionary?) -> CGImage? { nil }
