import AppKit

// Build sprite sheets from the same renderer as the macOS app.
@main struct Export {
    static func main() throws {
        var ranges = [String:[Int]]()
        for (index,friend) in Friend.allCases.enumerated() {
            var frames = [Pixels]()
            func append(_ key:String,_ count:Int,_ draw:(Int)->Pixels) {
                ranges[key] = [frames.count,count]
                for t in 0..<count { frames.append(draw(t)) }
            }
            for (pose,count) in [(Pose.walk,48),(.sit,60),(.nap,36),(.love,20),(.eat,38),(.carry,24),(.thinking,36)] {
                append(String(describing:pose),count) { Cat.frame(pose,tick:$0,style:Style(friend:friend)) }
            }
            for level in 0...6 {
                for night in [false,true] {
                    append("coding\(level)" + (night ? "n" : ""),36) {
                        Cat.frame(.coding,tick:$0,style:Style(friend:friend,level:level,night:night))
                    }
                }
            }
            for fx in Effect.allCases {
                let pose: Pose = fx == .enter ? .coding : fx == .chute ? .carry : .sit
                append(String(describing:fx),24) {
                    Cat.frame(pose,tick:$0,style:Style(friend:friend,effect:fx,age:$0))
                }
            }
            let rows = (frames.count+31)/32
            var sheet = Pixels(48*32,38*rows)
            for (n,f) in frames.enumerated() {
                for j in 0..<38 {
                    let start = (n/32*38+j)*sheet.width+n%32*48
                    sheet.data.replaceSubrange(start..<(start+48),with:f.data[j*48..<(j+1)*48])
                }
            }
            let png = NSBitmapImageRep(cgImage:sheet.image()).representation(using:.png,properties:[:])!
            try png.write(to:URL(fileURLWithPath:"linux/assets/\(index).png"))
            if index == 0 {
                let icon = NSBitmapImageRep(cgImage:Cat.frame(.coding,tick:7).image())
                try icon.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"linux/assets/deskpet.png"))
            }
        }
        let info: [String:Any] = ["frames":ranges,"names":Friend.allCases.map(\.rawValue),"food":Friend.allCases.map(\.food),
                                 "effects":Effect.allCases.map { [String(describing:$0),$0.rawValue,$0.line] }]
        try JSONSerialization.data(withJSONObject:info,options:[.sortedKeys,.prettyPrinted]).write(to:URL(fileURLWithPath:"linux/assets/index.json"))
    }
}
