@_exported import Foundation
public typealias SystemSoundID = UInt32
public let kSystemSoundID_Vibrate: SystemSoundID = 4095
nonisolated(unsafe) public var buzzed = 0
public func AudioServicesPlaySystemSound(_ i: SystemSoundID) { if i == 4095 { buzzed += 1 } }
