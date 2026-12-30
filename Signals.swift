import Foundation
import CoreAudio
import IOKit.ps
import Network

struct Progress {
    static let ranks = ["Стажёр","Junior","Middle","Senior","Lead","Архитектор","Легенда продакшена"]
    static let limits = [0,5,20,60,150,360,720]
    var minutes: Int
    var level: Int { Self.limits.lastIndex { minutes >= $0 } ?? 0 }
    var title: String { Self.ranks[level] }
    var summary: String {
        let next = level + 1
        return title+" · "+String(minutes)+(next < Self.limits.count ? "/"+String(Self.limits[next]) : "")+" мин"
    }
}

enum Signal: Equatable { case start, done, failed, stop }

struct CodexEvents {
    var offsets = [URL:UInt64]()
    var active = [URL:Date]()
    private var initialized = false
    static func parse(_ line:Data) -> Signal? {
        let prefix = String(decoding:line.prefix(350),as:UTF8.self)
        guard line.count < 2_000_000, prefix.contains("\"event_msg\""),
              ["task_started","task_complete","turn_aborted","task_aborted","CommandExecution"].contains(where:prefix.contains),
              let object = try? JSONSerialization.jsonObject(with:line) as? [String:Any],
              let msg = object["payload"] as? [String:Any] else { return nil }
        switch msg["type"] as? String {
        case "task_started": return .start
        case "task_complete": return .done
        case "turn_aborted","task_aborted": return .stop
        case "item_completed":
            guard let item = msg["item"] as? [String:Any], item["type"] as? String == "CommandExecution",
                  let code = item["exit_code"] as? Int, code != 0 else { return nil }
            let cmd = (item["command"] as? [String])?.joined(separator:" ") ?? (item["command"] as? String ?? "")
            return cmd.range(of:#"(^|[\s;/&])(swiftc|xcodebuild|make|build\.sh|swift build|cargo build|go build|npm run build|cmake --build)(\s|$)"#,options:.regularExpression) == nil ? nil : .failed
        default: return nil
        }
    }
    mutating func poll(now:Date = Date(),location:URL? = nil) -> [Signal] {
        let fm = FileManager.default
        let root = location ?? fm.homeDirectoryForCurrentUser.appendingPathComponent(".codex/sessions")
        var changes = [Signal]()
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier:"en_US_POSIX")
        fmt.dateFormat = "yyyy/MM/dd"
        let days = Set([-86400.0,0,86400.0].map { fmt.string(from:now.addingTimeInterval($0)) })
        for day in days {
            let folder = root.appendingPathComponent(day)
            let urls = (try? fm.contentsOfDirectory(at:folder,includingPropertiesForKeys:[.fileSizeKey,.contentModificationDateKey,.isRegularFileKey,.isSymbolicLinkKey])) ?? []
            for url in urls where url.pathExtension == "jsonl" {
                guard let meta = try? url.resourceValues(forKeys:[.fileSizeKey,.contentModificationDateKey,.isRegularFileKey,.isSymbolicLinkKey]),meta.isRegularFile == true,meta.isSymbolicLink != true,let size = meta.fileSize else { continue }
                let end = UInt64(size)
                guard initialized, now.timeIntervalSince(meta.contentModificationDate ?? .distantPast) < 120 else { offsets[url] = end; continue }
                let start = offsets[url] ?? 0
                guard start < end else { offsets[url] = end; continue }
                guard let file = try? FileHandle(forReadingFrom:url) else { continue }
                defer { try? file.close() }
                let pos = end-start > 4_000_000 ? end-4_000_000 : start
                guard (try? file.seek(toOffset:pos)) != nil, let bytes = try? file.read(upToCount:Int(end-pos)),
                      let last = bytes.lastIndex(of:10) else { continue }
                offsets[url] = pos+UInt64(last+1)
                for line in bytes[..<last].split(separator:10) {
                    guard let event = Self.parse(line) else { continue }
                    switch event {
                    case .start: active[url] = now
                    case .stop,.done: active[url] = nil
                    case .failed: break
                    }
                    changes.append(event)
                }
            }
        }
        active = active.filter { now.timeIntervalSince($0.value) < 3600 }
        initialized = true
        return changes
    }
}

final class Sensors {
    private let path = NWPathMonitor()
    var online: Bool?
    private var ticks: [UInt32]?
    private var hot = false
    private var plugged: Bool?
    private var low = false
    private var connected: Bool?
    private var sounding = false
    init() {
        path.pathUpdateHandler = { [weak self] value in self?.online = value.status == .satisfied }
        path.start(queue:.main)
    }
    func cpu() -> Bool {
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_,host) }
        var stats = host_cpu_load_info()
        let n = MemoryLayout.size(ofValue:stats)/MemoryLayout<integer_t>.size
        var count = mach_msg_type_number_t(n)
        let result = withUnsafeMutablePointer(to:&stats) {
            $0.withMemoryRebound(to:integer_t.self,capacity:n) { host_statistics(host,HOST_CPU_LOAD_INFO,$0,&count) }
        }
        guard result == KERN_SUCCESS else { return false }
        let v = stats.cpu_ticks
        let next = [v.0,v.1,v.2,v.3]
        defer { ticks = next }
        guard let ticks else { return false }
        let diff = zip(next,ticks).map { Int($0 &- $1) }
        return diff[Int(CPU_STATE_IDLE)]*5 < diff.reduce(0,+)
    }
    func audio() -> Bool {
        var addr = AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDefaultOutputDevice,mScope:kAudioObjectPropertyScopeGlobal,mElement:kAudioObjectPropertyElementMain)
        var id: UInt32 = 0, size: UInt32 = 4, running: UInt32 = 0
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject),&addr,0,nil,&size,&id) == noErr else { return false }
        addr.mSelector = kAudioDevicePropertyDeviceIsRunningSomewhere
        return AudioObjectGetPropertyData(id,&addr,0,nil,&size,&running) == noErr && running != 0
    }
    func sample() -> Effect? {
        var event: Effect?
        let playing = audio()
        if playing && !sounding { event = .dance }
        sounding = playing
        let heat = cpu()
        if heat && !hot { event = .heat }
        hot = heat
        if let source = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let list = IOPSCopyPowerSourcesList(source)?.takeRetainedValue() as? [CFTypeRef] {
            for s in list {
                guard let data = IOPSGetPowerSourceDescription(source,s)?.takeUnretainedValue() as? [String:Any],
                      data[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                      let level = data[kIOPSCurrentCapacityKey] as? Int, let max = data[kIOPSMaxCapacityKey] as? Int else { continue }
                let ac = data[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
                if ac && plugged == false { event = .plug }
                let drained = !ac && level*5 <= max
                if drained && !low { event = .low }
                low = drained
                plugged = ac
            }
        }
        if connected == true && online == false { event = .cable }
        connected = online
        return event
    }
}
