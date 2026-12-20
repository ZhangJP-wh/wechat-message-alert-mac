import Cocoa

// Both the menu template and the app icon use the same 100-unit drawing.
func drawReminder(_ ink:NSColor) {
    func bubble(_ x:CGFloat,_ y:CGFloat,_ mirror:Bool)->NSBezierPath {
        let p=NSBezierPath()
        func pt(_ a:CGFloat,_ b:CGFloat)->NSPoint {NSPoint(x:x+(mirror ? 62-a:a),y:y+b)}
        p.move(to:pt(23,12))
        p.curve(to:pt(52,14),controlPoint1:pt(35,9),controlPoint2:pt(45,10))
        p.curve(to:pt(31,58),controlPoint1:pt(72,25),controlPoint2:pt(61,58))
        p.curve(to:pt(11,18),controlPoint1:pt(4,58),controlPoint2:pt(-7,33))
        p.line(to:pt(6,3));p.line(to:pt(23,12));p.close()
        p.lineJoinStyle = .round
        return p
    }
    let back=bubble(0,28,false),front=bubble(38,11,true)
    ink.setStroke();back.lineWidth=6;back.stroke()
    let c=NSGraphicsContext.current!.cgContext
    c.saveGState();c.setBlendMode(.clear);front.lineWidth=17;front.fill();front.stroke();c.restoreGState()
    ink.setStroke();front.lineWidth=6;front.stroke()
    ink.setFill()
    NSBezierPath(roundedRect:NSRect(x:65.5,y:42,width:7,height:17),xRadius:3.5,yRadius:3.5).fill()
    NSBezierPath(ovalIn:NSRect(x:65,y:30,width:8,height:8)).fill()
}
func menuIcon()->NSImage {
    let image=NSImage(size:NSSize(width:21,height:19),flipped:false){_ in
        NSGraphicsContext.current!.cgContext.scaleBy(x:0.21,y:0.21)
        drawReminder(.black);return true
    }
    image.isTemplate=true
    image.accessibilityDescription="微信消息提醒"
    return image
}
#if ICON_BUILD
@main struct IconBuild {
 static func main() throws {
    for n in [16,32,128,256,512] {
        for scale in [1,2] {
            let size=n*scale, k=CGFloat(size)/128
            let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep)!
            let c=NSGraphicsContext.current!.cgContext
            c.scaleBy(x:k,y:k)
            let tile=NSBezierPath(roundedRect:NSRect(x:10,y:10,width:108,height:108),xRadius:25,yRadius:25)
            NSColor(white:0.97,alpha:1).setFill();tile.fill()
            c.beginTransparencyLayer(auxiliaryInfo:nil)
            c.translateBy(x:20,y:24);c.scaleBy(x:0.88,y:0.88)
            drawReminder(NSColor(white:0.09,alpha:1))
            c.endTransparencyLayer()
            NSGraphicsContext.restoreGraphicsState()
            let filename="work/AppIcon.iconset/icon_\(n)x\(n)"+(scale==2 ? "@2x":"")+".png"
            try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:filename))
        }
    }
 }
}
#endif
