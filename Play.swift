import AppKit

final class Bubble: NSPanel {
    let label = NSTextField(labelWithString:"")
    init() {
        super.init(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        isOpaque = false
        backgroundColor = .clear
        ignoresMouseEvents = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces,.stationary,.ignoresCycle]
        hidesOnDeactivate = false
        label.textColor = .white
        label.font = .monospacedSystemFont(ofSize:12,weight:.semibold)
        contentView?.wantsLayer = true
        contentView?.layer?.backgroundColor = NSColor(red:0.14,green:0.1,blue:0.22,alpha:0.96).cgColor
        contentView?.layer?.cornerRadius = 9
        contentView?.addSubview(label)
    }
    func say(_ text:String, near box:CGRect,area:CGRect) {
        label.stringValue = text
        label.sizeToFit()
        label.setFrameOrigin(CGPoint(x:11,y:7))
        let w = label.frame.width+22
        let h = label.frame.height+14
        let x = min(area.maxX-w,max(area.minX,box.midX-w/2))
        let y = box.maxY+h < area.maxY ? box.maxY : box.minY-h
        setFrame(CGRect(x:x,y:y,width:w,height:h),display:true)
        orderFrontRegardless()
    }
}

struct Ledge {
    let id: Int
    let x: ClosedRange<CGFloat>
    let y: CGFloat
    static func windows(area:CGRect,scale:CGFloat) -> [Ledge] {
        guard let top = NSScreen.screens.first?.frame.maxY,
              let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] else { return [] }
        var seen = [CGRect]()
        var ledges = [Ledge]()
        for item in info {
            guard item[kCGWindowLayer as String] as? Int == 0,
                  let id = item[kCGWindowNumber as String] as? Int,
                  let data = item[kCGWindowBounds as String] as? [String:CGFloat],
                  let left = data["X"],let y = data["Y"],let w = data["Width"],let h = data["Height"],h>60 else { continue }
            let frame = CGRect(x:left,y:top-y-h,width:w,height:h)
            defer { seen.append(frame) }
            let lo = max(area.minX,left), hi = min(area.maxX,left+w)-48*scale
            guard hi-lo > 24,frame.maxY > area.minY+30,frame.maxY+38*scale <= area.maxY else { continue }
            let edge = CGRect(x:lo,y:frame.maxY-2,width:hi-lo+48*scale,height:2)
            if !seen.contains(where:{ $0.intersects(edge) }) {
                ledges.append(Ledge(id:id,x:lo...hi,y:frame.maxY))
            }
        }
        return ledges
    }
}

struct Flight {
    let from: CGPoint
    let to: CGPoint
    let target: Int?
    var tick = 0
    var duration: Int { target == nil ? 30 : 18 }
    var point: CGPoint {
        let t = min(1,CGFloat(tick)/CGFloat(duration))
        let arc = target == nil ? 0 : 220*t*(1-t)
        return CGPoint(x:from.x+(to.x-from.x)*t,y:from.y+(to.y-from.y)*t+arc)
    }
}

struct TypingRhythm {
    var strokes = [Int]()
    var deletes = [Int]()
    var enterDown = false, deleteDown = false
    mutating func update(_ frame:Int,key:Bool,enter:Bool,delete:Bool) -> Effect? {
        strokes.removeAll { frame-$0 > 15 }
        deletes.removeAll { frame-$0 > 24 }
        if key { strokes.append(frame) }
        defer { enterDown = enter; deleteDown = delete }
        if delete && (!deleteDown || key) { deletes.append(frame) }
        if deletes.count >= 4 { deletes.removeAll(); return .fail }
        if enter && !enterDown { return .enter }
        return nil
    }
}
