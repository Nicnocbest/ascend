import Foundation
public enum PHAccessLevel { case addOnly, readWrite }
public enum PHAuthorizationStatus { case notDetermined, restricted, denied, authorized, limited }
public enum PHAssetResourceType { case photo, video }
public class PHAssetResourceCreationOptions {}
public class PHPhotoLibrary {
    public static func shared() -> PHPhotoLibrary { fatalError() }
    public static func requestAuthorization(for: PHAccessLevel) async -> PHAuthorizationStatus { .denied }
    public func performChanges(_ block: @escaping @Sendable () -> Void) async throws {}
}
public class PHAssetCreationRequest {
    public static func forAsset() -> PHAssetCreationRequest { fatalError() }
    public func addResource(with: PHAssetResourceType, data: Data, options: PHAssetResourceCreationOptions?) {}
}
