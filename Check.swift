import Foundation
import CoreGraphics
@main struct Check {
    static func checkScreens() {
        let base = CGRect(x:0,y:0,width:1500,height:1000)
        let left = CGRect(x:-1200,y:-250,width:1200,height:800)
        let top = CGRect(x:180,y:1000,width:1280,height:1080)
        let lower = CGRect(x:0,y:-900,width:1400,height:900)
        let right = CGRect(x:1500,y:300,width:1080,height:1920)
        let stacked = [CGRect(x:0,y:78,width:1470,height:845),CGRect(x:-1009,y:956,width:3440,height:1440)]
        for areas in [[base],[base,left],[base,top],stacked,[base,left,top,lower,right]] {
            for scale in 2...5 {
                let size = CGSize(width:48*scale,height:38*scale)
                var route = Roaming(areas:areas,size:size)
                var pos = areas[0].origin
                var visited = Set<Int>()
                for _ in 0..<12000 {
                    let before = pos
                    pos = route.advance(from:pos,speed:CGFloat(scale*3))
                    if areas != stacked { precondition(hypot(pos.x-before.x,pos.y-before.y) <= CGFloat(3*scale)+0.01) }
                    let box = CGRect(origin:pos,size:size)
                    let covered = areas.reduce(CGFloat.zero) { total, area in
                        let part = box.intersection(area)
                        return total + part.width*part.height
                    }
                    precondition(abs(covered-size.width*size.height) < 0.1)
                    if !route.travelling {
                        visited.insert(route.nearest(pos)!)
                        if visited.count == areas.count { break }
                    }
                }
                precondition(visited.count == areas.count)
                route.reset()
                precondition(!route.travelling)
                let single = Roaming(areas:[base,base],size:size)
                precondition(single.areas.count == 1 && single.nearest(pos) == 0)
            }
        }
        print("Roaming OK: 1–5 screens, offsets, gaps, four sizes")
    }
    static func main() throws {
        checkScreens()
        for f in Friend.allCases {
            for fx in Effect.allCases {
                for t in [0,5,20,39] {
                    let frame = Cat.frame(.sit,tick:t,style:Style(friend:f,effect:fx,age:t,level:6,look:1,night:true))
                    precondition(frame.data.count == 1824)
                }
            }
        }
        let subjects = Set(Friend.allCases.map { Cat.frame(.coding,tick:7,style:Style(friend:$0)).data })
        precondition(subjects.count == Friend.allCases.count)
        var r = TypingRhythm()
        for i in 0..<4 {
            let fx = r.update(i*2,key:true,enter:false,delete:true)
            precondition((i == 3) == (fx == .fail))
        }
        precondition(r.update(10,key:true,enter:true,delete:false) == .enter)
        precondition(Progress(minutes:720).level == 6 && Progress(minutes:4).level == 0)
        var trip = Flight(from:.zero,to:CGPoint(x:120,y:20),target:1)
        trip.tick = 9
        precondition(trip.point.y > 20)
        trip.tick = 18
        precondition(trip.point == trip.to)
        var events = CodexEvents()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy/MM/dd"
        let day = folder.appendingPathComponent(fmt.string(from:Date()))
        try FileManager.default.createDirectory(at:day,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:folder) }
        let file = day.appendingPathComponent("test.jsonl")
        let begin = #"{"type":"event_msg","payload":{"type":"task_started"}}"#
        let end = #"{"type":"event_msg","payload":{"type":"task_complete"}}"#
        let fail = #"{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"CommandExecution","exit_code":1,"command":["swift","build"]}}}"#
        try (end+"\n").write(to:file,atomically:false,encoding:.utf8)
        precondition(events.poll(location:folder).isEmpty)
        let handle = try FileHandle(forWritingTo:file)
        try handle.seekToEnd()
        try handle.write(contentsOf:Data((begin+"\n"+fail+"\n"+end).utf8))
        precondition(events.poll(location:folder) == [.start,.failed] && events.active.count == 1)
        try handle.write(contentsOf:Data([10]))
        try handle.close()
        precondition(events.poll(location:folder) == [.done] && events.active.isEmpty)
        print("Friends, effects, rhythm, progression, flights and Codex OK")
        precondition(Cat.head.allSatisfy { $0.count == 20 })
        for pose in [Pose.walk,.sit,.eat,.nap,.love,.carry,.coding,.thinking] {
            var variants = Set<[UInt32]>()
            for t in 0..<(pose == .love ? 20 : 80) {
                let frame = Cat.frame(pose,tick:t)
                let data = frame.data
                precondition(data.count == 48*38)
                precondition(data.prefix(48).allSatisfy { $0 == 0 })
                precondition(data.filter { $0 != 0 }.count > 300)
                variants.insert(data)
            }
            precondition(variants.count >= 2)
            print(pose,variants.count,"frames")
        }
        var life = Life()
        life.x = 2
        life.start(.walk,for:100)
        life.advance(bounds:0...800,scale:3)
        precondition(life.x == 0 && life.facing == 1)
        for _ in 0..<60000 {
            life.advance(bounds:0...800,scale:3)
            precondition((0...800).contains(life.x))
        }
        life.pinned = true
        life.react(.love)
        let x = life.x
        for _ in 0..<8000 { life.advance(bounds:0...800,scale:3) }
        precondition(x == life.x)
        life.asleep = true
        life.start(.nap,for:1)
        life.advance(bounds:0...800,scale:3)
        precondition(life.pose == .nap)
        life.react(.eat)
        precondition(!life.asleep && life.pose == .eat)
        var keys = KeyActivity()
        precondition(!keys.sample(count:0,age:0))
        precondition(!keys.sample(count:0,age:0))
        precondition(keys.sample(count:1,age:0.01))
        precondition(!keys.sample(count:1,age:1.0))
        precondition(keys.sample(count:1,age:0.05))
        life.typeKey()
        precondition(life.pose == .eat)
        life.start(.walk,for:200)
        for t in 0..<90 {
            if t%5 == 0 { life.typeKey() }
            life.advance(bounds:0...800,scale:3)
            precondition(life.pose == .coding && life.tick == t+1 && life.x == x)
        }
        for _ in 0..<4 { life.advance(bounds:0...800,scale:3) }
        precondition(life.pose == .thinking)
        life.typeKey()
        precondition(life.pose == .coding)
        for _ in 0..<45 { life.advance(bounds:0...800,scale:3) }
        precondition(life.pose == .sit)
        life.asleep = true
        life.start(.nap,for:100)
        life.typeKey()
        precondition(life.pose == .nap)
        print("Typing transitions OK")
        print("Movement, sleep, feeding, pinning OK")
    }
}
