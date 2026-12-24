import Foundation
import SwiftUI
public struct Pub { public func receive(on: RunLoop) -> Pub { self } }
extension NotificationCenter { public func publisher(for: Notification.Name) -> Pub { Pub() } }
extension View { public func onReceive(_ p: Pub, perform: @escaping (Notification) -> Void) -> some View { EmptyView() } }
