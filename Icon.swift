import AppKit
@main struct Icon {
    static func chunk(_ tag:String,_ data:Data) -> Data {
        var length = UInt32(data.count+8).bigEndian
        return Data(tag.utf8)+Data(bytes:&length,count:4)+data
    }
    static func main() throws {
        var pixels = Pixels(24,18)
        Cat.face(&pixels,2,3,closed:false,happy:false)
        Cat.headset(&pixels,2,3)
        var icons = Data()
        for (size,tag) in [(16,"icp4"),(32,"icp5"),(64,"icp6"),(128,"ic07"),(256,"ic08"),(512,"ic09"),(1024,"ic10")] {
            let ctx = CGContext(data:nil,width:size,height:size,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.scaleBy(x:CGFloat(size)/1024,y:CGFloat(size)/1024)
            let rect = CGRect(x:60,y:60,width:904,height:904)
            ctx.addPath(CGPath(roundedRect:rect,cornerWidth:210,cornerHeight:210,transform:nil))
            ctx.clip()
            let colors = [CGColor(red:0.19,green:0.12,blue:0.34,alpha:1),CGColor(red:0.53,green:0.39,blue:0.85,alpha:1)]
            let gradient = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:colors as CFArray,locations:nil)!
            ctx.drawLinearGradient(gradient,start:.zero,end:CGPoint(x:240,y:1024),options:[])
            ctx.interpolationQuality = .none
            ctx.draw(pixels.image(),in:CGRect(x:152,y:242,width:720,height:540))
            let png = NSBitmapImageRep(cgImage:ctx.makeImage()!).representation(using:.png,properties:[:])!
            icons.append(chunk(tag,png))
        }
        try chunk("icns",icons).write(to:URL(fileURLWithPath:"build/DeskPet.app/Contents/Resources/App.icns"))
    }
}
