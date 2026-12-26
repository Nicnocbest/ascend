import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Schickt den Lampen im WLAN kleine Nachrichten und sammelt ein, was zurückkommt.
/// Ein Rundruf an alle auf einmal wäre einfacher, den erlaubt iOS aber nur mit einer Sondergenehmigung. Deshalb bekommt jede Adresse ihre eigene.
enum LampLink {
    struct Answer: Sendable, Equatable {
        var host: String
        var data: Data
    }

    /// Nur für die Tests eine andere
    nonisolated(unsafe) static var port = Wiz.port
    private static let queue = DispatchQueue(label: "ascend.lampe", qos: .userInitiated, attributes: .concurrent)

    /// Fragt jede Adresse und wartet `wait` Sekunden auf Antworten. Wer still bleibt, wird noch `tries` - 1 Mal gefragt.
    static func ask(_ hosts: [String], _ text: String, tries: Int = 4, wait: Double = 0.35) async -> [Answer] {
        guard !hosts.isEmpty else { return [] }
        return await withCheckedContinuation { c in queue.async { c.resume(returning: talk(hosts, Data(text.utf8), tries, wait)) } }
    }

    private static func talk(_ hosts: [String], _ data: Data, _ tries: Int, _ wait: Double) -> [Answer] {
        #if canImport(Darwin)
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        #else
        let fd = socket(AF_INET, Int32(SOCK_DGRAM.rawValue), 0)
        #endif
        guard fd >= 0 else { return [] }
        defer { close(fd) }
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL, 0) | O_NONBLOCK)
        #if canImport(Darwin)
        // Mit einem VPN gingen die Nachrichten sonst durch den Tunnel statt ins eigene WLAN
        var wifi = if_nametoindex("en0")
        if wifi > 0 { setsockopt(fd, IPPROTO_IP, IP_BOUND_IF, &wifi, socklen_t(MemoryLayout<UInt32>.size)) }
        #endif
        var open = Set(hosts), out: [Answer] = [], buffer = [UInt8](repeating: 0, count: 4096)
        for _ in 0..<tries {
            for (n, h) in hosts.enumerated() where open.contains(h) {
                var a = sockaddr_in()
                a.sin_family = sa_family_t(AF_INET)
                a.sin_port = port.bigEndian
                guard inet_pton(AF_INET, h, &a.sin_addr) == 1 else { open.remove(h); continue }
                _ = data.withUnsafeBytes { d in withUnsafePointer(to: &a) { p in p.withMemoryRebound(to: sockaddr.self, capacity: 1) { sendto(fd, d.baseAddress, d.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } } }
                // Ganz viele auf einmal verwirft das iPhone zum Teil
                if n % 24 == 23 { usleep(8000) }
            }
            // Die Zeit seit dem Einschalten, die Uhr könnte jemand stellen
            let end = ProcessInfo.processInfo.systemUptime + wait
            while !open.isEmpty {
                let left = end - ProcessInfo.processInfo.systemUptime
                guard left > 0 else { break }
                var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
                guard poll(&p, 1, Int32(max(1, left * 1000))) > 0 else { break }
                var from = sockaddr_in(), size = socklen_t(MemoryLayout<sockaddr_in>.size)
                let n = withUnsafeMutablePointer(to: &from) { f in f.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(fd, &buffer, buffer.count, 0, $0, &size) } }
                guard n > 0 else { if n < 0, errno == EAGAIN || errno == EWOULDBLOCK { continue }; if n < 0 { break }; continue }
                var name = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                inet_ntop(AF_INET, &from.sin_addr, &name, socklen_t(INET_ADDRSTRLEN))
                let host = String(cString: name)
                // Nur, wen ich gefragt habe, und jeden nur einmal
                guard open.remove(host) != nil else { continue }
                out.append(Answer(host: host, data: Data(buffer[0..<n])))
            }
            if open.isEmpty { break }
        }
        return out
    }

    /// Alle Adressen im selben WLAN. Leer heißt: kein WLAN
    static func neighbors() -> [String] {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return [] }
        defer { freeifaddrs(list) }
        func text(_ a: UnsafeMutablePointer<sockaddr>?) -> String? {
            guard let a, a.pointee.sa_family == sa_family_t(AF_INET) else { return nil }
            var name = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            return a.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { p in inet_ntop(AF_INET, &p.pointee.sin_addr, &name, socklen_t(INET_ADDRSTRLEN)) == nil ? nil : String(cString: name) }
        }
        var next = list
        while let i = next {
            defer { next = i.pointee.ifa_next }
            // Beim iPhone heißt das WLAN immer so
            guard String(cString: i.pointee.ifa_name) == "en0", let ip = text(i.pointee.ifa_addr), let mask = text(i.pointee.ifa_netmask) else { continue }
            return Wiz.neighbors(ip, mask)
        }
        return []
    }
}
