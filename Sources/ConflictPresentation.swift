import Foundation

struct ConflictComparisonRow:Identifiable,Equatable,Sendable {
    let id:Int
    let current:Int?
    let incoming:Int?
    let same:Bool
}
enum ConflictComparison {
    // Match identical lines, then pair only gaps. The index of a selectable line
    // remains its original index regardless of how the rows are aligned.
    static func align(_ current:[String],_ incoming:[String])->[ConflictComparisonRow]{
        let n=current.count,m=incoming.count
        var rows:[ConflictComparisonRow]=[]
        func gap(_ a:Range<Int>,_ b:Range<Int>){
            for k in 0..<max(a.count,b.count){
                rows.append(ConflictComparisonRow(id:rows.count,current:k<a.count ? a.lowerBound+k:nil,incoming:k<b.count ? b.lowerBound+k:nil,same:false))
            }
        }
        guard n>0,m>0,n<=350,m<=350 else{gap(0..<n,0..<m);return rows}
        var dp=Array(repeating:Array(repeating:0,count:m+1),count:n+1)
        for i in stride(from:n-1,through:0,by:-1){
            for j in stride(from:m-1,through:0,by:-1){
                dp[i][j]=current[i]==incoming[j] ? 1+dp[i+1][j+1]:max(dp[i+1][j],dp[i][j+1])
            }
        }
        var i=0,j=0,a=0,b=0
        while i<n && j<m{
            if current[i]==incoming[j]{
                gap(a..<i,b..<j)
                rows.append(ConflictComparisonRow(id:rows.count,current:i,incoming:j,same:true))
                i+=1;j+=1;a=i;b=j
            }else if dp[i+1][j]>=dp[i][j+1]{i+=1}else{j+=1}
        }
        gap(a..<n,b..<m)
        return rows
    }
    static func uniqueLineStart(_ fragment:[String],in full:String)->Int?{
        guard !fragment.isEmpty else{return nil}
        let source=full.components(separatedBy:"\n")
        // Cap work; repeated code does not get a fabricated line number.
        guard source.count>=fragment.count,source.count<=20_000,fragment.count<=350 else{return nil}
        var found:Int?
        for i in source.indices where i+fragment.count<=source.count && source[i]==fragment[0]{
            if source[i..<(i+fragment.count)].elementsEqual(fragment){
                if found != nil{return nil}
                found=i+1
            }
        }
        return found
    }
}
struct ConflictContext:Sendable {
    let before:[String]
    let after:[String]
    let labelCurrent:String
    let labelIncoming:String
    let labelBase:String?
}
struct ConflictPreviewSection:Identifiable,Sendable {
    let id:Int
    let blockID:Int?
    let lines:[String]?
    let firstLine:Int?
}
extension ConflictDocument{
    func context(for block:ConflictBlock,radius:Int=3)->ConflictContext {
        let i=segments.firstIndex{if case .block(let b)=$0{return b.id==block.id};return false}
        var before:[String]=[],after:[String]=[]
        if let i{
            if i>0,case .context(let lines)=segments[i-1]{before=Array(lines.suffix(radius))}
            if i+1<segments.count,case .context(let lines)=segments[i+1]{after=Array(lines.prefix(radius))}
        }
        func label(_ line:String,_ marker:Character)->String {
            String(line.drop(while:{$0==marker})).trimmingCharacters(in:.whitespacesAndNewlines)
        }
        let base=block.original.first{Self.marker($0,"|") != nil}.map{label($0,"|")}
        return ConflictContext(before:before,after:after,labelCurrent:label(block.original.first ?? "","<"),labelIncoming:label(block.original.last ?? "",">"),labelBase:base)
    }
    func preview(_ choices:[Int:ConflictChoice],custom:[Int:ConflictLineSelection]=[:])->[ConflictPreviewSection]{
        var output:[ConflictPreviewSection]=[],position:Int?=1
        for (i,s) in segments.enumerated(){
            switch s{
            case .context(let lines):
                output.append(ConflictPreviewSection(id:i,blockID:nil,lines:lines,firstLine:position))
                if let p=position{position=p+lines.count}
            case .block(let b):
                let choice=choices[b.id] ?? .unresolved
                let lines=custom[b.id]?.lines(in:b) ?? (choice == .unresolved ? nil:b.lines(choice:choice))
                output.append(ConflictPreviewSection(id:i,blockID:b.id,lines:lines,firstLine:position))
                if let p=position,let lines{position=p+lines.count}else{position=nil}
            }
        }
        return output
    }
}

enum ConflictOrigin:String,Sendable {
    case current,incoming,base
    var title:String{switch self{case .current:return L10n.text("ACTUEL", "CURRENT");case .incoming:return L10n.text("ENTRANT", "INCOMING");case .base:return "BASE"}}
}
struct ConflictOutputLine:Identifiable,Equatable,Sendable{
    let id:Int
    let text:String
    let origin:ConflictOrigin
}
extension ConflictBlock{
    func output(choice:ConflictChoice,custom:ConflictLineSelection?)->[ConflictOutputLine]?{
        var output:[ConflictOutputLine]=[]
        func add(_ lines:[String],origin:ConflictOrigin){for line in lines{output.append(ConflictOutputLine(id:output.count,text:line,origin:origin))}}
        if let custom{return custom.orderedOutput(in:self)}
        switch choice{
        case .unresolved:return nil
        case .current:add(current,origin:.current)
        case .incoming:add(incoming,origin:.incoming)
        case .both:add(current,origin:.current);add(incoming,origin:.incoming)
        case .base:guard let base else{return nil};add(base,origin:.base)
        }
        return output
    }
}

extension ConflictLineSelection{
    // Preserve the vertical order displayed in the comparison. If two
    // alternatives on the same row are selected, current precedes incoming.
    func orderedOutput(in block:ConflictBlock)->[ConflictOutputLine]{
        var lines:[ConflictOutputLine]=[]
        for row in ConflictComparison.align(block.current,block.incoming){
            if let i=row.current,current.contains(i){lines.append(ConflictOutputLine(id:lines.count,text:block.current[i],origin:.current))}
            if let i=row.incoming,incoming.contains(i){lines.append(ConflictOutputLine(id:lines.count,text:block.incoming[i],origin:.incoming))}
        }
        return lines
    }
}
