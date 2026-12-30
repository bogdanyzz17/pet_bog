import Foundation
import CoreGraphics

enum Pose { case walk, sit, nap, love, eat, carry, coding, thinking }

struct Pixels {
    static let colors: [Character:UInt32] = [
        "v":0x9e7affff, "l":0xd7baffff, "n":0x191b36ff, "g":0x687399ff, "k":0x9cf892ff,
        "#":0x362139ff, "o":0xff9b43ff, "s":0xd65b2bff, "w":0xfff0ccff,
        "p":0xff9294ff, "b":0x4ed8c3ff, "d":0x198f9aff, "y":0xffdb52ff,
        "r":0xff4578ff, "i":0xffffffff, "t":0x82e0ffff, "a":0x251a3944
    ]
    var palette = Pixels.colors
    let width: Int
    let height: Int
    var data: [UInt32]
    init(_ w:Int = 48,_ h:Int = 38,style:Style = Style()) {
        for (c,color) in zip("osw",style.friend.colors) { palette[c] = color }
        if style.level >= 2 { palette["v"] = [0x9e7affff,0x9e7affff,0x33d5edff,0xf7679aff,0x82e681ff,0xffb534ff,0xff6945ff][min(6,style.level)] }
        width = w
        height = h
        data = Array(repeating:0,count:w*h)
    }
    mutating func dot(_ x:Int,_ y:Int,_ c:Character) {
        guard x >= 0, x < width, y >= 0, y < height, let color = palette[c] else { return }
        data[y*width+x] = color.bigEndian
    }
    mutating func box(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ c:Character) {
        for j in y..<(y+h) { for i in x..<(x+w) { dot(i,j,c) } }
    }
    mutating func stamp(_ x:Int,_ y:Int,_ rows:[String]) {
        for (j,line) in rows.enumerated() {
            for (i,c) in line.enumerated() where c != "." { dot(x+i,y+j,c) }
        }
    }
    mutating func oval(_ x:Int,_ y:Int,_ rx:Int,_ ry:Int,_ c:Character) {
        for j in -ry...ry {
            let span = Int((Double(rx)*sqrt(1-Double(j*j)/Double(ry*ry))).rounded())
            box(x-span,y+j,2*span+1,1,c)
        }
    }
    func image() -> CGImage {
        let bytes = data.withUnsafeBytes { Data($0) }
        return CGImage(width:width,height:height,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:width*4,
            space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.last.rawValue),
            provider:CGDataProvider(data:bytes as CFData)!,decode:nil,shouldInterpolate:false,intent:.defaultIntent)!
    }
}

struct Cat {
    static let head = [
        "..##............##..",
        ".#oo#..........#oo#.",
        ".#ooo##########ooo#.",
        ".#oppoosossosooppo#.",
        ".#oppoosossosooppo#.",
        ".#oooooosoosoooooo#.",
        "#ssooooooooooooooss#",
        "#oooooooooooooooooo#",
        "#soooooooooooooooos#",
        "#ooooooooowwooooooo#",
        "#oooowwwwwwwwwwwooo#",
        ".#oowwwwwwwwwwwwwo#.",
        "..#wwwwwwwwwwwwww#..",
        "...##wwwwwwwwww##...",
        ".....##########....."
    ]
    static let heart = [".##.##.","#rr#rr#","#rirrr#",".#rrr#.","..#r#..","...#..."]
    static func face(_ p: inout Pixels,_ x:Int,_ y:Int,closed:Bool,happy:Bool,style:Style = Style()) {
        p.stamp(x,y,head)
        let f = style.friend
        if f != .cat {
            p.box(x+3,y+3,14,3,"o")
            p.box(x+1,y+6,18,3,"o")
            if f == .raccoon {
                for i in [6,14] { p.oval(x+i,y+7,4,3,"s") }
            }
            if f == .corgi { p.box(x+9,y+3,3,7,"w"); p.box(x+8,y+7,5,3,"w") }
        }
        for i in [6,14] {
            if f == .frog { continue }
            if happy { p.stamp(x+i-1,y+7,[".#.","#.#"]) }
            else if closed { p.box(x+i-1,y+8,3,1,"#") }
            else {
                p.box(x+i-1,y+6,3,3,"#")
                p.dot(x+i+style.look,y+7,style.night ? "r":"i")
            }
        }
        p.box(x+3,y+9,3,1,"p")
        p.box(x+15,y+9,2,1,"p")
        switch f {
        case .mouse: p.stamp(x+6,y+9,["...ppp...","##..#..##","..#####..",".#.ii..#."])
        case .bunny: p.stamp(x+8,y+9,[".ppp.","#.#.#",".#i#."])
        case .corgi: p.stamp(x+7,y+8,["..###..","..###..","...#...","#######","..prp..","...p..."])
        case .frog: p.stamp(x+4,y+7,["#..........#",".##########.","..oooooooo.."])
        case .raccoon: p.stamp(x+8,y+9,[".###.","..#..",".#.#."])
        default: p.stamp(x+8,y+9,["..#..","#.#.#",".#.#."])
        }
    }
    static func headset(_ p: inout Pixels,_ x:Int,_ y:Int) {
        p.stamp(x-2,y-3,[
            ".......##########.......",
            ".....##lvvvvvvvvl##.....",
            "....#vv##########vv#....",
            "...#v##..........##v#...",
            "..#v#..............#v#..",
            ".#v#................#v#.",
            ".#v#................#v#.",
            ".#v#................#v#.",
            ".####..............####.",
            "#lvvv#............#vvvl#",
            "#vnnv#............#vnnv#",
            "#vbbv#............#vbbv#",
            "#vnnv#............#vnnv#",
            ".#vv#..............#vv#.",
            "..##................##.."
        ])
    }
    static func workstation(_ tick:Int,typing:Bool,style:Style) -> Pixels {
        var p = Pixels(style:style)
        let phase = (style.fast ? tick*2 : tick) % 6
        let nod = style.effect == .enter ? 1 : typing ? (phase % 3 == 2 ? 1 : 0) : (tick % 24 < 12 ? 0 : 1)
        p.oval(24,36,21,1,"a")
        let wag = (tick/4)%4
        var tail = (0...10).map { i in
            let x = 12-min(i,8)
            let y = 33-max(0,i-5)-max(0,i-8)*(wag == 1 ? 2 : wag == 3 ? 0 : 1)
            return (x,y)
        }
        if style.friend == .frog || style.friend == .bunny { tail.removeAll() }
        for (x,y) in tail { p.box(x-2,y-2,5,5,"#") }
        for (i,(x,y)) in tail.enumerated() {
            p.box(x-1,y-1,3,3,style.friend == .raccoon ? (i/2%2 == 0 ? "s":"w") : i>8 ? "w" : i==6 ? "s" : "o")
        }
        p.oval(16,28,9,7,"#")
        p.oval(16,28,8,6,"o")
        p.oval(18,28,6,6,"n")
        p.stamp(10,30,[".#####.","#oooos#","#oowwww#","#oowwsw#",".######."])
        p.stamp(14,24,["#vvvvvvvvv#",".#llvvvvl#.","..##b##b#..","....b..b..."])
        face(&p,8,9+nod,closed:tick%58 >= 56,happy:false,style:style)
        headset(&p,8,9+nod)
        p.ears(style.friend,8,9+nod)
        p.stamp(31,18,[
            "..#############.",
            ".#llllllllllllg#",
            ".#gnnnnnnnnnnng#",
            ".#gnnnnnnnnnnng#",
            ".#gnnnnnnnnnnng#",
            ".#gnnnnnnnnnnng#",
            ".#gnnnnnnnnnnng#",
            ".#gnnnnnnnnnnng#",
            ".#gnnnnnnnnnnng#",
            ".#gnnnnnnnnnnng#",
            ".#gnnnnnnnnnnng#",
            ".#gnnnnnnnnnnng#",
            ".#ggggggggggggg#",
            "..#############."
        ])
        if style.level >= 4 { p.box(34,30,11,1,"b") }
        if style.level >= 6 { p.stamp(34,11,["..y....y..",".yyy..yyy.","..y....y.."]) }
        if style.level >= 1 { p.box(34,19,11,1,"v") }
        if style.level >= 3 { p.stamp(4,17,["#####","#www###","#wrw#w#","#www###","#####"]) }
        if style.night { p.stamp(2,15,[".ggg.","#bbb#","#byb#","#byb#","#bbb#","#ggg#"]) }
        if style.level >= 5 { p.stamp(16,2,["y..y..y","yy.y.yy","yyyyyyy",".yrrry."]) }
        for i in 0..<4 {
            let len = [7,4,6,3,5][(i+tick/7)%5]
            p.box(35+(i%2),22+i*2,len,1,["b","v","p","k"][i])
        }
        if tick%12<7 { p.dot(43,28,"i") }
        p.stamp(18,31,["..#########################.",".#gngngngngngngnggggggggggg#","#llllllllllllllllllllllllll#",".#ggggggggggggggggggggggg#.","..########################.."])
        p.stamp(21,24,[".#####..","#vvvvg#.","#ggvvvg#",".##ggvv#","...####."])
        for i in 0...1 {
            let up = style.effect == .enter ? (i == 1 ? max(0,4-style.age) : 0) : typing ? [0,2,3,2,0,0][(phase+i*3)%6] : 0
            let x = 19+i*7
            p.stamp(x,28-up,[".####.","#ooww#","#wwwww#","#wwwsw#",".#####."])
        }
        return p
    }
    static func frame(_ pose:Pose,tick:Int,style:Style = Style()) -> Pixels {
        var p = draw(pose,tick:tick,style:style)
        p.decorate(style)
        return p
    }
    static func draw(_ pose:Pose,tick:Int,style:Style) -> Pixels {
        if pose == .coding || pose == .thinking { return workstation(tick,typing:pose == .coding,style:style) }
        var p = Pixels(style:style)
        let phase = (tick/2)%8
        let sleep = pose == .nap, walk = pose == .walk, carry = pose == .carry
        let sit = pose == .sit || pose == .love
        let bounce = style.effect == .dance ? [0,-1,-2,-1][(tick/2)%4] : walk ? [0,-1,-1,0,0,-1,-1,0][phase] : (tick%36 < 16 ? 0 : 1)
        let blink = tick%57 >= 55
        let lift = pose == .love ? [0,2,4,5,5,4,2,0][min(tick,7)] : 0
        let base = 35-lift-(carry ? 3 : 0)
        if !carry { p.oval(24,36,16-lift,1,"a") }
        let bx = sit ? 22 : 21
        let by = base-(sleep ? 5 : sit ? 9 : 8)+bounce
        let wag = [0,1,2,1,0,-1,-2,-1][(tick/3)%8]
        var tail = [(Int,Int)]()
        for i in 0...13 {
            let x = bx-6-min(i,8)+max(0,i-10)*(sleep ? -1 : 1)
            let y = sleep ? base-3-i/5 : by+2-max(0,i-4)+wag*i/9
            tail.append((x,y))
        }
        if style.friend == .frog || style.friend == .bunny { tail.removeAll() }
        for (x,y) in tail { p.box(x-2,y-2,5,5,"#") }
        for (i,point) in tail.enumerated() {
            p.box(point.0-1,point.1-1,3,3,style.friend == .raccoon ? (i/3%2 == 0 ? "s":"w") : i>10 ? "w" : i==8 ? "s" : "o")
        }
        if style.friend == .bunny { p.oval(bx-11,by+1,4,4,"#"); p.oval(bx-11,by+1,3,3,"w") }
        if !sleep {
            let paws: [Int] = sit ? [16,24,21,28] : [16,30,13,27]
            for (index,x) in paws.enumerated() {
                let step = (phase + ([0,4,4,0][index]))%8
                let move = walk ? [-2,-1,0,1,2,1,0,-1][step] : 0
                let foot = base-(walk && step >= 5 ? 2 : 0)+(carry ? index%2+1 : 0)
                let left = x+move
                p.box(left,foot-6,5,7,"#")
                p.box(left+1,foot-5,3,4,index<2 ? "s":"o")
                p.box(left+1,foot-2,3,2,index<2 ? "s":"w")
            }
        }
        let rx = sit ? 10 : 12, ry = sleep ? 5 : sit ? 8 : 6
        p.oval(bx,by,rx,ry,"#")
        p.oval(bx,by,rx-1,ry-1,"o")
        p.oval(bx+2,by+2,rx-4,ry-3,"w")
        for i in 0...2 { p.box(bx-7+i*3,by-ry+3,2,3-i%2,"s") }
        let hx = sleep ? 19 : sit ? 16 : 20
        let hy = sleep ? base-14+bounce : pose == .eat ? base-16+(tick/3)%2 : by-(sit ? 14 : 12)
        if !sleep {
            p.box(hx+3,hy+13,12,3,"#")
            p.box(hx+4,hy+13,10,2,"b")
            p.stamp(hx+9,hy+14,[".##.","#yy#","#yo#",".##."])
        }
        face(&p,hx,hy,closed:sleep || blink,happy:pose == .love || pose == .eat,style:style)
        if !sleep { headset(&p,hx,hy) }
        p.ears(style.friend,hx,hy)
        if style.friend == .frog && (sleep || blink) {
            for i in [5,14] {
                p.box(hx+i-1,hy,3,4,"o")
                p.box(hx+i-1,hy+2,3,1,"#")
            }
        }
        if sleep {
            p.stamp(15,base-3,[".####.","#wwww#","#wwsw#",".####."])
            p.stamp(34,12-(tick/6)%3,["####","..#.",".#..","####"])
            p.stamp(39,5-(tick/6)%3,["#####","...#.","..#..",".#...","#####"])
        }
        if pose == .love { p.stamp(37,6-tick/5,heart) }
        if pose == .eat {
            p.stamp(32,31,style.friend.snack)
        }
        return p
    }
}
