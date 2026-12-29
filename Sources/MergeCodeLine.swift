import SwiftUI
import AppKit

enum MergeSyntax {
    private static let regex=try? NSRegularExpression(pattern:"//[^\\r\\n]*|#[^\\r\\n]*|\\\"(?:\\\\.|[^\\\"\\\\])*\\\"|'(?:\\\\.|[^'\\\\])*'|\\b(?:let|var|func|struct|class|enum|import|return|if|else|guard|switch|case|for|while|private|public|static|const|function|def|from|true|false|null|nil|async|await|try|throw|throws)\\b|\\b[0-9]+(?:\\.[0-9]+)?\\b")
    static func color(_ line:String)->AttributedString{
        var value=AttributedString(line.isEmpty ? " ":line)
        guard let regex else{return value}
        for match in regex.matches(in:line,range:NSRange(line.startIndex...,in:line)){
            guard let r=Range(match.range,in:line),let a=AttributedString.Index(r.lowerBound,within:value),let b=AttributedString.Index(r.upperBound,within:value) else{continue}
            let token=line[r]
            let color:Color
            if token.hasPrefix("//") || token.hasPrefix("#"){color = .secondary}
            else if token.hasPrefix("\"") || token.hasPrefix("'"){color = Color(nsColor:.systemGreen)}
            else if token.first?.isNumber==true{color = Color(nsColor:.systemTeal)}
            else{color = Color(nsColor:.systemPurple)}
            value[a..<b].foregroundColor=color
        }
        return value
    }
}
struct MergeCodeLine:View {
    let text:String
    let number:Int?
    var color:Color?=nil
    var wrapped=true
    var selected:Bool?=nil
    var action:(()->Void)?=nil
    @AppStorage("diffFontSize") private var font=11.0
    var body:some View {
        if let action{Button(action:action){content}.buttonStyle(.plain).accessibilityLabel((number.map{"Ligne \($0), "} ?? "")+text+(selected==true ? ", retenue":", non retenue"))}
        else{content.textSelection(.enabled)}
    }
    private var content:some View {
        HStack(alignment:.top,spacing:0){
            if let selected{Image(systemName:selected ? "checkmark.square.fill":"square").font(.system(size:12,weight:.medium)).foregroundStyle(selected ? color ?? .accentColor:.secondary).frame(width:24,alignment:.center)}
            Text(number.map(String.init) ?? "·").font(.system(size:10,design:.monospaced)).foregroundStyle(.secondary).frame(width:35,alignment:.trailing).padding(.trailing,8)
            Text(MergeSyntax.color(text)).font(.system(size:CGFloat(AsternodPreferences.fontSize(font)),design:.monospaced)).lineLimit(wrapped ? nil:1).fixedSize(horizontal:!wrapped,vertical:true).frame(maxWidth:.infinity,alignment:.leading).padding(.trailing,7)
        }.padding(.vertical,4).frame(maxWidth:.infinity,alignment:.leading).background(selected==true ? (color ?? .accentColor).opacity(0.13) : Color.clear).contentShape(Rectangle()).help(text)
    }
}
