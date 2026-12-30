import Foundation

struct Life {
    var pose = Pose.sit
    var tick = 0
    var until = 44
    var facing = -1
    var pinned = false
    var asleep = false
    var x: CGFloat = 0

    mutating func start(_ next: Pose, for frames: Int) {
        pose = next
        tick = 0
        until = frames
    }
    mutating func react(_ pose: Pose) {
        asleep = false
        start(pose,for:pose == .eat ? 38 : 20)
    }
    mutating func typeKey() {
        guard !asleep, pose != .carry, pose != .eat else { return }
        if pose != .coding { start(.coding,for:9) }
        else { until = tick + 9 }
    }
    mutating func advance(bounds: ClosedRange<CGFloat>, scale: CGFloat, roaming: Bool = false) {
        if pose == .carry { return }
        tick += 1
        if pose == .walk && !roaming {
            x += CGFloat(facing) * scale
            if !bounds.contains(x) {
                x = min(bounds.upperBound,max(bounds.lowerBound,x))
                facing *= -1
                start(.sit,for:28)
            }
        }
        guard tick >= until else { return }
        if pose == .coding { start(.thinking,for:36); return }
        if asleep { start(.nap,for:1200); return }
        if pose == .sit {
            if Int.random(in:0..<4) == 0 { start(.nap,for:Int.random(in:108...270)) }
            else if !pinned {
                if Int.random(in:0..<3) == 0 { facing *= -1 }
                if x <= bounds.lowerBound { facing = 1 }
                if x >= bounds.upperBound { facing = -1 }
                start(.walk,for:roaming ? 900 : Int.random(in:64...176))
            } else { start(.sit,for:95) }
        } else { start(.sit,for:Int.random(in:36...90)) }
    }
}

struct KeyActivity {
    private var previous: (UInt32,Double)?
    mutating func sample(count:UInt32,age:Double) -> Bool {
        defer { previous = (count,age) }
        guard let (before,oldAge) = previous else { return false }
        return count != before || (age >= 0 && age < 0.15 && age < oldAge)
    }
}
