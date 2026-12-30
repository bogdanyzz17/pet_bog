import Foundation
import CoreGraphics

/// All positions are panel origins in global AppKit points.
struct Roaming {
    private struct Step {
        let point: CGPoint
        let skipGap: Bool
    }

    let areas: [CGRect]
    private let limits: [CGRect]
    private var tour = [Int]()
    private var path = [Step]()
    var travelling: Bool { !path.isEmpty }

    init(areas: [CGRect], size: CGSize) {
        var usable = [CGRect]()
        for area in areas where area.width >= size.width && area.height >= size.height {
            if !usable.contains(area) { usable.append(area) }
        }
        self.areas = usable
        limits = usable.map {
            CGRect(origin: $0.origin, size: CGSize(width: $0.width-size.width, height: $0.height-size.height))
        }
    }

    mutating func reset() {
        path.removeAll()
        tour.removeAll()
    }

    func nearest(_ point: CGPoint) -> Int? {
        func distance(_ i: Int) -> CGFloat {
            let r = limits[i]
            return hypot(max(r.minX-point.x, 0, point.x-r.maxX),
                         max(r.minY-point.y, 0, point.y-r.maxY))
        }
        return limits.indices.min { distance($0) < distance($1) }
    }

    private func crossing(_ i: Int, _ j: Int) -> (exit: CGPoint, entry: CGPoint, gap: Bool) {
        func axis(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) -> (CGFloat, CGFloat) {
            if b < c { return (b,c) }
            if d < a { return (a,d) }
            let middle = ((max(a,c)+min(b,d))/2).rounded(.down)
            return (middle,middle)
        }
        let a = limits[i], b = limits[j]
        let (x,u) = axis(a.minX,a.maxX,b.minX,b.maxX)
        let (y,v) = axis(a.minY,a.maxY,b.minY,b.maxY)
        let l = areas[i], r = areas[j]
        let horizontal = y == v && max(l.minX,r.minX) <= min(l.maxX,r.maxX)
        let vertical = x == u && max(l.minY,r.minY) <= min(l.maxY,r.maxY)
        return (CGPoint(x:x,y:y), CGPoint(x:u,y:v), !horizontal && !vertical)
    }

    // Visit every branch, including monitors in a T-shaped arrangement.
    private func itinerary(from root: Int) -> [Int] {
        var tree = Array(repeating:[Int](),count:areas.count)
        var seen = [root]
        while seen.count < areas.count {
            var best: (from:Int, to:Int, gap:Bool, distance:CGFloat)?
            for i in seen {
                for j in areas.indices where !seen.contains(j) {
                    let (a,b,gap) = crossing(i,j)
                    let distance = hypot(a.x-b.x,a.y-b.y)
                    if let old = best {
                        if gap && !old.gap { continue }
                        if gap == old.gap && distance >= old.distance { continue }
                    }
                    best = (i,j,gap,distance)
                }
            }
            guard let edge = best else { break }
            tree[edge.from].append(edge.to)
            seen.append(edge.to)
        }
        var result = [Int]()
        func visit(_ i:Int) {
            for j in tree[i] {
                result.append(j)
                visit(j)
                result.append(i)
            }
        }
        visit(root)
        return result
    }

    mutating func advance(from point: CGPoint, speed: CGFloat) -> CGPoint {
        if path.isEmpty {
            guard var i = nearest(point) else { return point }
            if areas.count > 1 {
                if tour.isEmpty { tour = itinerary(from:i) }
                let j = tour.removeFirst()
                let (exit,entry,gap) = crossing(i,j)
                path.append(Step(point:exit,skipGap:false))
                path.append(Step(point:entry,skipGap:gap))
                i = j
            }
            let room = limits[i].insetBy(dx:limits[i].width*0.15,dy:limits[i].height*0.10)
            let dest = CGPoint(x:CGFloat.random(in:room.minX...room.maxX),
                               y:CGFloat.random(in:room.minY...room.maxY))
            path.append(Step(point:dest,skipGap:false))
        }
        let next = path[0]
        let dx = next.point.x-point.x, dy = next.point.y-point.y
        let length = hypot(dx,dy)
        if length <= speed || next.skipGap {
            path.removeFirst()
            return next.point
        }
        return CGPoint(x:point.x+dx*speed/length,y:point.y+dy*speed/length)
    }
}
