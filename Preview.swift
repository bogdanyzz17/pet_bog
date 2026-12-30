import AppKit
import ImageIO

@main struct Preview {
    static func main() throws {
        let w = 720, h = 380
        let canvas = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        canvas.interpolationQuality = .none
        let url = URL(fileURLWithPath:"build/team.gif")
        let gif = CGImageDestinationCreateWithURL(url as CFURL,"com.compuserve.gif" as CFString,72,nil)!
        CGImageDestinationSetProperties(gif,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
        for t in 0..<72 {
            canvas.setFillColor(red:0.16,green:0.15,blue:0.26,alpha:1)
            canvas.fill(CGRect(x:0,y:0,width:w,height:h))
            for (i,f) in Friend.allCases.enumerated() {
                let b = CGRect(x:(i%3)*240,y:(1-i/3)*190,width:240,height:190)
                var style = Style(friend:f)
                let pose: Pose
                let time: Int
                if t<36 {
                    pose = .coding
                    time = t+i
                    style.fast = i == 2 || i == 4
                } else {
                    time = t-36
                    pose = [.sit,.eat,.sit,.sit,.sit,.sit][i]
                    style.effect = [Effect.ok,nil,.coffee,.dance,.heat,.rack][i]
                    style.age = time
                }
                canvas.draw(Cat.frame(pose,tick:time,style:style).image(),in:b)
            }
            if t==7 {
                let png = NSBitmapImageRep(cgImage:canvas.makeImage()!).representation(using:.png,properties:[:])!
                try png.write(to:URL(fileURLWithPath:"build/preview.png"))
            }
            CGImageDestinationAddImage(gif,canvas.makeImage()!,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:0.07]] as CFDictionary)
        }
        precondition(CGImageDestinationFinalize(gif))
        precondition(CGImageSourceGetCount(CGImageSourceCreateWithURL(url as CFURL,nil)!) == 72)
    }
}
