import AppKit
let path=CommandLine.arguments[1]
let size:CGFloat=1024
let image=NSImage(size:NSSize(width:size,height:size),flipped:false){_ in
    let rect=NSRect(x:100,y:100,width:824,height:824)
    let tile=NSBezierPath(roundedRect:rect,xRadius:188,yRadius:188)
    let shadow=NSShadow();shadow.shadowColor=NSColor.black.withAlphaComponent(0.22);shadow.shadowOffset=NSSize(width:0,height:-14);shadow.shadowBlurRadius=36;shadow.set()
    NSColor(srgbRed:0.11,green:0.12,blue:0.27,alpha:1).setFill();tile.fill()
    NSGraphicsContext.saveGraphicsState();let clear=NSShadow();clear.shadowColor=NSColor.clear;clear.set();tile.addClip()
    NSGradient(starting:NSColor(srgbRed:0.24,green:0.25,blue:0.49,alpha:1),ending:NSColor(srgbRed:0.055,green:0.06,blue:0.18,alpha:1))!.draw(in:rect,angle:-75)
    NSGraphicsContext.restoreGraphicsState();clear.set()
    NSColor(srgbRed:0.48,green:0.50,blue:0.85,alpha:0.44).setStroke();tile.lineWidth=3;tile.stroke()
    let center=NSPoint(x:512,y:505)
    let tips=[NSPoint(x:512,y:755),NSPoint(x:750,y:587),NSPoint(x:659,y:302),NSPoint(x:365,y:302),NSPoint(x:274,y:587)]
    let ink=NSColor(srgbRed:0.84,green:0.84,blue:1,alpha:1)
    let glow=NSColor(srgbRed:0.43,green:0.43,blue:1,alpha:0.33);glow.setStroke()
    let graph=NSBezierPath();graph.lineWidth=68;graph.lineCapStyle = .round;for t in tips{graph.move(to:center);graph.line(to:t)};graph.stroke()
    ink.setStroke();graph.lineWidth=36;graph.stroke()
    ink.setFill();for t in tips{NSBezierPath(ovalIn:NSRect(x:t.x-39,y:t.y-39,width:78,height:78)).fill()}
    NSColor(srgbRed:0.94,green:0.94,blue:1,alpha:1).setFill();NSBezierPath(ovalIn:NSRect(x:center.x-55,y:center.y-55,width:110,height:110)).fill()
    return true
}
let rep=NSBitmapImageRep(data:image.tiffRepresentation!)!
try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
