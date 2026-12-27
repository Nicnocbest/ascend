@_exported import SwiftUI
public struct PHPickerFilter { public static let images = PHPickerFilter() }
public protocol Transferable {}
extension Data: Transferable {}
public struct PhotosPickerItem: Equatable, Sendable { public func loadTransferable<T: Transferable>(type: T.Type) async throws -> T? { nil } }
public struct PhotosPicker<L: View>: Prim { public nonisolated init(selection: Binding<PhotosPickerItem?>, matching: PHPickerFilter?, @ViewBuilder label: () -> L) {} }
extension View { public nonisolated func photosPicker(isPresented: Binding<Bool>, selection: Binding<PhotosPickerItem?>, matching: PHPickerFilter? = nil) -> some View { EmptyView() } }
