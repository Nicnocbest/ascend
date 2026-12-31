// Zeigt, welche Namen die Bilderkennung kennt und was Ascend daraus macht
import Foundation
import Vision
let all = try VNClassifyImageRequest().supportedIdentifiers()
print("ALLE", all.count, all.joined(separator: " "))
