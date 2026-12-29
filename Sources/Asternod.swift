import SwiftUI
import AppKit
import Combine

private let accent = Color(nsColor: NSColor(name:nil){ appearance in
    appearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? NSColor(srgbRed:0.67,green:0.63,blue:0.99,alpha:1) : NSColor(srgbRed:0.30,green:0.26,blue:0.76,alpha:1)
})
private let successColor = Color(nsColor:NSColor(name:nil){ a in a.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? NSColor(srgbRed:0.36,green:0.82,blue:0.67,alpha:1) : NSColor(srgbRed:0.1,green:0.49,blue:0.38,alpha:1) })
private let panelColor = Color(nsColor:.controlBackgroundColor)
struct LaneMark:View {
    var size:CGFloat=34
    var monochrome:Bool=false
    var body:some View {
        ZStack {
            if !monochrome { RoundedRectangle(cornerRadius:size*0.25).fill(LinearGradient(colors:[Color(red:0.20,green:0.21,blue:0.41),Color(red:0.07,green:0.08,blue:0.20)],startPoint:.topLeading,endPoint:.bottomTrailing)) }
            Canvas { ctx,s in
                let points:[CGPoint]=[CGPoint(x:0.5,y:0.52),CGPoint(x:0.5,y:0.17),CGPoint(x:0.80,y:0.39),CGPoint(x:0.69,y:0.80),CGPoint(x:0.31,y:0.80),CGPoint(x:0.20,y:0.39)]
                let color:Color=monochrome ? .primary : Color(red:0.81,green:0.82,blue:1)
                let scaled=points.map{CGPoint(x:$0.x*s.width,y:$0.y*s.height)}
                var path=Path(); for tip in scaled.dropFirst(){path.move(to:scaled[0]);path.addLine(to:tip)}
                ctx.stroke(path,with:.color(color.opacity(0.9)),style:StrokeStyle(lineWidth:s.width*0.058,lineCap:.round))
                for (i,p) in scaled.enumerated(){let r=s.width*(i==0 ? 0.083:0.060);ctx.fill(Path(ellipseIn:CGRect(x:p.x-r,y:p.y-r,width:2*r,height:2*r)),with:.color(color))}
            }
        }.frame(width:size,height:size).accessibilityHidden(true)
    }
}
enum RepoFilter:String,CaseIterable,Identifiable {case all="Tous",favorites="Favoris",dirty="Modifiés",sync="À sync.";var id:String{rawValue}}
struct HistoryLine:Identifiable {
    let id:Int;let sha:String?;let shortSHA:String;let title:String;let author:String;let date:String;let refs:[String]
    init(_ c:GraphCommit,index:Int){
        id=index;sha=c.hash;shortSHA=c.short;title=c.subject;author=c.author;refs=c.refs
        let formatter=RelativeDateTimeFormatter();formatter.locale=Locale(identifier:"fr_FR");formatter.unitsStyle = .short
        date=formatter.localizedString(for:Date(timeIntervalSince1970:c.timestamp),relativeTo:Date())
    }
}
struct TopologyGraph:View {
    let row:GraphRow;let width:CGFloat;let step:CGFloat;let rowHeight:CGFloat
    private let colors:[Color]=[accent,successColor,.orange,.purple,.cyan,.pink,.indigo,.mint]
    var body:some View{Canvas{ctx,size in
        let inset:CGFloat=13
        func x(_ lane:Int)->CGFloat{inset+CGFloat(lane)*step}
        for route in row.routes{
            let a=CGPoint(x:x(route.from),y:size.height*route.start),b=CGPoint(x:x(route.to),y:size.height*route.end)
            let bend=(b.y-a.y)*0.63
            var p=Path();p.move(to:a)
            if a.x==b.x{p.addLine(to:b)}else{p.addCurve(to:b,control1:CGPoint(x:a.x,y:a.y+bend),control2:CGPoint(x:b.x,y:b.y-bend))}
            ctx.stroke(p,with:.color(colors[route.color%colors.count].opacity(0.85)),style:StrokeStyle(lineWidth:1.75,lineCap:.round,lineJoin:.round))
        }
        let color=colors[row.color%colors.count],center=CGPoint(x:x(row.node),y:size.height/2)
        let r=max(2.2,min(4.5,step*0.35))
        let node=Path(ellipseIn:CGRect(x:center.x-r,y:center.y-r,width:r*2,height:r*2))
        if row.commit.head{let halo=r+3;ctx.fill(Path(ellipseIn:CGRect(x:center.x-halo,y:center.y-halo,width:halo*2,height:halo*2)),with:.color(successColor.opacity(0.22)))}
        ctx.fill(node,with:.color(row.commit.isMerge ? panelColor:color))
        ctx.stroke(node,with:.color(row.commit.isMerge ? color:panelColor),lineWidth:row.commit.isMerge ? 1.8:0.9)
    }.frame(width:width,height:rowHeight).accessibilityHidden(true)}
}
extension ChangeKind{
    var color:Color{switch self{case .added:return successColor;case .deleted:return .red;case .modified:return .blue;case .renamed,.copied:return .purple;case .untracked:return .teal;case .conflict:return .orange;case .typeChanged:return .yellow;case .other:return .secondary}}
    var symbol:String{switch self{case .added:return "plus.circle.fill";case .deleted:return "minus.circle.fill";case .modified:return "pencil.circle.fill";case .renamed:return "arrow.left.arrow.right.circle.fill";case .copied:return "doc.on.doc.fill";case .untracked:return "doc.badge.plus";case .conflict:return "exclamationmark.triangle.fill";case .typeChanged:return "arrow.triangle.2.circlepath.circle.fill";case .other:return "doc.circle.fill"}}
}
struct FileKindIcon:View {
    let kind:ChangeKind;var size:CGFloat=27
    var body:some View{ZStack{RoundedRectangle(cornerRadius:7).fill(kind.color.opacity(0.12));Image(systemName:kind.symbol).foregroundStyle(kind.color).font(.system(size:size*0.55,weight:.medium))}.frame(width:size,height:size).accessibilityLabel(kind.title)}
}
struct LineDelta:View {
    let adds:Int?;let deletes:Int?;var binary:Bool=false
    var body:some View{if binary{Text("Binaire").font(.caption2).foregroundStyle(.secondary)}else if adds != nil || deletes != nil{HStack(spacing:6){if let a=adds,a>0{Text("+\(a)").foregroundStyle(successColor)};if let d=deletes,d>0{Text("−\(d)").foregroundStyle(.red)}}.font(.caption2.monospaced().weight(.medium))}}
}
struct BinaryExplanation:View{
    let raw:String;var generated:GeneratedArtifact?=nil;var kind:ChangeKind?=nil
    @State private var details=false
    var body:some View{
        ScrollView{VStack(alignment:.leading,spacing:15){
            HStack(alignment:.top,spacing:14){
                Image(systemName:generated == nil ? "doc.zipper":"gearshape.2.fill").font(.system(size:26,weight:.medium)).foregroundStyle(accent).frame(width:52,height:52).background(accent.opacity(0.10),in:RoundedRectangle(cornerRadius:12))
                VStack(alignment:.leading,spacing:6){Text(generated?.title ?? "Fichier binaire").font(.title3.weight(.semibold));Text(generated?.explanation ?? "Ce fichier contient des données non textuelles. Git détecte qu’il a changé, mais ne peut pas afficher ses différences ligne par ligne.").font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}
            }
            if let kind{Label(kind == .untracked ? "Nouveau fichier local · pas dans le dépôt":kind == .added ? "Nouveau fichier":kind == .deleted ? "Fichier supprimé":"Fichier différent",systemImage:kind.symbol).foregroundStyle(kind.color).font(.subheadline.weight(.medium))}
            if generated != nil{Label("En règle générale, ne pas inclure ce fichier dans un commit.",systemImage:"info.circle").font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}
            if !raw.isEmpty{DisclosureGroup("Détails techniques Git",isExpanded:$details){Text(raw).font(.system(size:11,design:.monospaced)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading).padding(10)}.font(.caption.weight(.medium))}
        }.frame(maxWidth:510,alignment:.leading).padding(22).frame(maxWidth:.infinity,alignment:.topLeading)}
    }
}
struct DiffLegend:View{
    let adds:Int;let removes:Int
    var body:some View{HStack(spacing:12){Label("\(adds) ajoutée\(adds == 1 ? "":"s")",systemImage:"plus.circle.fill").foregroundStyle(successColor);Label("\(removes) supprimée\(removes == 1 ? "":"s")",systemImage:"minus.circle.fill").foregroundStyle(.red)}.font(.caption.weight(.medium))}
}
struct DiffDisplay:View {
    let diff:String
    var generated:GeneratedArtifact?=nil
    var kind:ChangeKind?=nil
    @AppStorage("diffSideBySide") private var split=false
    @AppStorage("diffFontSize") private var codeSize=11.0
    @AppStorage("diffLineNumbers") private var lineNumbers=true
    private var lines:[ReviewDiffLine]{ReviewDiff.lines(diff)}
    var body:some View{
        let source=lines
        VStack(spacing:0){
            if DiffExplanation.isBinary(diff){BinaryExplanation(raw:diff,generated:generated,kind:kind)}else{
            if source.contains(where:{$0.addition || $0.deletion || $0.context}){
                HStack{DiffLegend(adds:source.filter(\.addition).count,removes:source.filter(\.deletion).count);Spacer();Picker("Affichage",selection:$split){Text("Unifié").tag(false);Text("Côte à côte").tag(true)}.labelsHidden().pickerStyle(.segmented).frame(width:190)}.padding(.horizontal,9).padding(.vertical,6);Divider()
            }
            if split && source.contains(where:{$0.addition || $0.deletion || $0.context}){
                GeometryReader{geo in ScrollView{
                    let width=max(125,(geo.size.width-1)/2)
                    LazyVStack(alignment:.leading,spacing:0){HStack(spacing:1){Text("AVANT").frame(width:width,alignment:.leading).foregroundStyle(.red);Text("APRÈS").frame(width:width,alignment:.leading).foregroundStyle(successColor)}.font(.caption2.weight(.semibold)).padding(.vertical,6).background(.bar)
                        ForEach(ReviewDiff.pairs(source)){r in
                            if let header=r.header{Text(header.isEmpty ? " ":header).font(.system(size:10,design:.monospaced)).foregroundStyle(header.hasPrefix("@@") ? accent:.secondary).padding(.horizontal,8).padding(.vertical,4).frame(maxWidth:.infinity,alignment:.leading).background(accent.opacity(header.hasPrefix("@@") ? 0.06:0))}
                            else{HStack(alignment:.top,spacing:1){diffCell(r.left,left:true,width:width);diffCell(r.right,left:false,width:width)}.background(Color.primary.opacity(0.07))}
                        }
                    }
                }}
            }else{
                GeometryReader{geo in ScrollView([.vertical,.horizontal]){LazyVStack(alignment:.leading,spacing:0){ForEach(source){l in
                    let added=l.addition || (l.text.hasPrefix("+") && !l.text.hasPrefix("+++"))
                    let removed=l.deletion || (l.text.hasPrefix("-") && !l.text.hasPrefix("---"))
                    let hunk=l.text.hasPrefix("@@")
                    HStack(spacing:0){if lineNumbers && (!l.old.isEmpty || !l.new.isEmpty || hunk){Text(l.old).frame(width:36,alignment:.trailing);Text(l.new).frame(width:36,alignment:.trailing)}else{Color.clear.frame(width:6,height:1)};Text(l.text.isEmpty ? " ":l.text).foregroundStyle(added ? successColor:removed ? Color.red:hunk ? accent:.primary).padding(.leading,11).frame(minWidth:300,alignment:.leading).fixedSize(horizontal:true,vertical:false);Spacer(minLength:12)}.font(.system(size:CGFloat(AsternodPreferences.fontSize(codeSize)),design:.monospaced)).foregroundStyle(.secondary).frame(minWidth:geo.size.width,alignment:.leading).padding(.vertical,2).background(added ? successColor.opacity(0.10):removed ? Color.red.opacity(0.09):hunk ? accent.opacity(0.07):Color.clear)
                }}.frame(minWidth:geo.size.width,alignment:.leading).padding(.vertical,8)}}
            }
            }
        }.textSelection(.enabled)
    }
    func diffCell(_ l:ReviewDiffLine?,left:Bool,width:CGFloat)->some View {
        let changed=l?.addition == true || l?.deletion == true
        let color:Color=left ? .red:successColor
        return HStack(alignment:.top,spacing:5){if lineNumbers{Text(left ? l?.old ?? "":l?.new ?? "").font(.caption2.monospaced()).foregroundStyle(.secondary).frame(width:28,alignment:.trailing)};Text(l.map{String($0.text.dropFirst())} ?? " ").font(.system(size:CGFloat(AsternodPreferences.fontSize(codeSize)),design:.monospaced)).foregroundStyle(changed ? color:.primary).frame(maxWidth:.infinity,alignment:.leading).fixedSize(horizontal:false,vertical:true)}.padding(.vertical,3).padding(.trailing,5).frame(width:width,alignment:.leading).background(l==nil ? panelColor:changed ? color.opacity(0.09):panelColor)
    }
}
struct ReviewFileRow:View{
    let file:ReviewFile;let selected:Bool
    @AppStorage("arborDensity") private var density="normal"
    var body:some View{
        HStack(spacing:9){
            FileKindIcon(kind:file.kind)
            VStack(alignment:.leading,spacing:3){
                Text(URL(fileURLWithPath:file.path).lastPathComponent).font(.system(size:12,weight:.semibold)).lineLimit(1).truncationMode(.middle)
                if let old=file.oldPath{Text("\(old) →").font(.caption2).foregroundStyle(file.kind.color).lineLimit(1).truncationMode(.middle)}
                else{let dir=(file.path as NSString).deletingLastPathComponent;Text(dir.isEmpty ? file.kind.title:dir).font(.caption2).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)}
            }
            Spacer(minLength:1)
            VStack(alignment:.trailing,spacing:3){Text(file.kind.title).font(.caption2.weight(.medium)).foregroundStyle(file.kind.color);LineDelta(adds:file.additions,deletes:file.deletions,binary:file.binary)}
        }.padding(.horizontal,8).padding(.vertical,CGFloat(AsternodPreferences.rowPadding(density))).background(selected ? accent.opacity(0.12):Color.clear,in:RoundedRectangle(cornerRadius:8)).contentShape(Rectangle()).help(file.oldPath.map{"\($0) → \(file.path)"} ?? file.path)
    }
}
struct ReviewContent:View{
    let review:ReviewResult;let selected:ReviewFile?;let preview:String;let onSelect:(ReviewFile)->Void
    @Binding var focusDiff:Bool
    @AppStorage("reviewFileRatio") private var reviewRatio=0.36
    @State private var filter:ChangeKind?
    var kinds:[ChangeKind]{ChangeKind.allCases.filter{k in review.files.contains{$0.kind==k}}}
    var body:some View{
        VStack(spacing:0){
            HStack(spacing:7){
                ScrollView(.horizontal,showsIndicators:false){HStack(spacing:7){Button{filter=nil}label:{Text("Tous \(review.files.count)").font(.caption.weight(.semibold)).padding(.horizontal,8).padding(.vertical,5).background(filter==nil ? accent.opacity(0.16):Color.primary.opacity(0.045),in:Capsule()).foregroundStyle(filter==nil ? accent:.secondary)}.buttonStyle(.plain)
                ForEach(kinds,id:\.self){k in Button{filter=filter==k ? nil:k;if let filter,selected?.kind != filter,let first=review.files.first(where:{$0.kind==filter}){onSelect(first)}}label:{HStack(spacing:4){Image(systemName:k.symbol);Text(k.plural);Text("\(review.files.filter{$0.kind==k}.count)")}.font(.caption.weight(.medium)).padding(.horizontal,7).padding(.vertical,5).foregroundStyle(k.color).background(k.color.opacity(filter==k ? 0.22:0.09),in:Capsule())}.buttonStyle(.plain).help(k.plural)}
                }};Spacer(minLength:4);LineDelta(adds:review.added,deletes:review.deleted)
            }.padding(.horizontal,12).padding(.vertical,7).background(.bar)
            Divider()
            if review.files.isEmpty{ContentUnavailableView("Aucun fichier différent",systemImage:"checkmark.circle",description:Text("Les deux états contiennent les mêmes fichiers.")).frame(maxWidth:.infinity,maxHeight:.infinity)}
            else{ResizableSplit(axis:.horizontal,ratio:$reviewRatio,hideFirst:focusDiff,firstMin:225,secondMin:270,initial:0.36){
                ScrollView {LazyVStack(alignment:.leading,spacing:8){ForEach(kinds.filter{filter==nil || $0==filter},id:\.self){kind in
                    let group=review.files.filter{$0.kind==kind}
                    HStack{Text(kind.plural.uppercased()).font(.caption2.weight(.semibold)).tracking(0.7).foregroundStyle(kind.color);Spacer();Text("\(group.count)").font(.caption2.monospaced()).foregroundStyle(.secondary)}.padding(.horizontal,8).padding(.top,5)
                    ForEach(group){f in Button{onSelect(f)}label:{ReviewFileRow(file:f,selected:selected?.id==f.id)}.buttonStyle(.plain)}
                }}.padding(7)}.frame(maxWidth:.infinity,maxHeight:.infinity)
            } second: {
                VStack(alignment:.leading,spacing:0){
                    if let f=selected{
                        HStack(spacing:8){FileKindIcon(kind:f.kind,size:31);VStack(alignment:.leading,spacing:3){Text(URL(fileURLWithPath:f.path).lastPathComponent).font(.headline).lineLimit(1);Text(f.oldPath.map{"\($0) → \(f.path)"} ?? f.path).font(.caption2.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)};Spacer();Text(f.kind.title).font(.caption.weight(.semibold)).foregroundStyle(f.kind.color);LineDelta(adds:f.additions,deletes:f.deletions,binary:f.binary);FocusDiffButton(focused:$focusDiff)}.padding(10);Divider()
                        if f.binary {BinaryExplanation(raw:preview,generated:GeneratedArtifact.detect(f.path),kind:f.kind).id(f.id)}
                        else {DiffDisplay(diff:preview,kind:f.kind).id(f.id)}
                    }else{VStack(spacing:8){Image(systemName:"doc.text.magnifyingglass").font(.system(size:30,weight:.ultraLight)).foregroundStyle(accent);Text("Choisissez un fichier").font(.headline);Text("Inspectez les lignes ajoutées et supprimées.").font(.caption).foregroundStyle(.secondary)}.frame(maxWidth:.infinity,maxHeight:.infinity)}
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            }}
        }.onChange(of:review.target){_,_ in filter=nil}.onChange(of:review.base){_,_ in filter=nil}
    }
}
struct PartialReviewPanel:View{
    let patch:PartialPatch;let raw:String;let staged:Bool;let isBusy:Bool
    let onAction:(Set<Int>,PartialAction)->Void
    @State private var selected:Set<Int>=[]
    @AppStorage("partialCompareMode") private var compare=false
    @AppStorage("diffFontSize") private var codeSize=11.0
    @AppStorage("diffLineNumbers") private var lineNumbers=true
    var body:some View {
        VStack(spacing:0){
            HStack(spacing:8){
                Image(systemName:"checkmark.square").foregroundStyle(accent);Text("Choisir les lignes").font(.caption.weight(.semibold))
                Spacer();Text("\(selected.count) / \(patch.selectable.count) lignes").font(.caption.monospaced()).foregroundStyle(.secondary)
                Picker("Mode",selection:$compare){Text("Sélection").tag(false);Text("Comparer").tag(true)}.labelsHidden().pickerStyle(.segmented).frame(width:150)
            }.padding(.horizontal,10).padding(.vertical,7)
            if !compare{HStack{DiffLegend(adds:patch.hunks.flatMap(\.lines).filter{$0.kind == .added}.count,removes:patch.hunks.flatMap(\.lines).filter{$0.kind == .removed}.count);Spacer();if lineNumbers{Text("Ancienne → nouvelle ligne").font(.caption2).foregroundStyle(.secondary)}}.padding(.horizontal,10).padding(.bottom,6)}
            Divider()
            if compare {DiffDisplay(diff:raw)}
            else{GeometryReader{geo in ScrollView([.vertical,.horizontal]){LazyVStack(alignment:.leading,spacing:0){ForEach(patch.hunks){h in
                let all=h.selectable.isSubset(of:selected)
                HStack(spacing:8){Button{toggleHunk(h)}label:{Image(systemName:all ? "checkmark.square.fill":"square").foregroundStyle(all ? accent:.secondary)}.buttonStyle(.plain).help("Sélectionner toutes les lignes du bloc")
                    Text("Bloc \(hunksIndex(h)) · lignes \(h.newStart)–\(max(h.newStart,h.newStart+h.newCount-1))").font(.caption2.weight(.medium)).foregroundStyle(accent).help(h.title);Spacer(minLength:12)
                    Button(staged ? "Désindexer le bloc":"Indexer le bloc"){onAction(h.selectable,staged ? .unstage:.stage)}.buttonStyle(.bordered).controlSize(.small).disabled(isBusy)
                }.frame(minWidth:max(0,geo.size.width-18),alignment:.leading).padding(.horizontal,9).padding(.vertical,6).background(accent.opacity(0.08))
                ForEach(h.lines){l in
                    let chosen=selected.contains(l.id),color:Color=l.kind == .added ? successColor:l.kind == .removed ? .red:.secondary
                    HStack(spacing:0){Group{if l.changed{Button{toggle(l.id)}label:{Image(systemName:chosen ? "checkmark.square.fill":"square").foregroundStyle(chosen ? accent:color)}.buttonStyle(.plain).help(chosen ? "Désélectionner la ligne":"Sélectionner la ligne")}else{Color.clear.frame(width:12,height:12)}}.frame(width:31)
                        if lineNumbers{Text(l.old.map(String.init) ?? "").frame(width:34,alignment:.trailing).foregroundStyle(.secondary)
                        Text(l.new.map(String.init) ?? "").frame(width:34,alignment:.trailing).foregroundStyle(.secondary)}
                        Text(String(l.kind.rawValue)).foregroundStyle(color).frame(width:17)
                        Text(l.text.isEmpty ? " ":l.text).foregroundStyle(l.changed ? color:.primary).fixedSize(horizontal:true,vertical:false).padding(.leading,4)
                        Spacer(minLength:10)
                    }.font(.system(size:CGFloat(AsternodPreferences.fontSize(codeSize)),design:.monospaced)).frame(minWidth:geo.size.width,alignment:.leading).padding(.vertical,4).background(chosen ? accent.opacity(0.15):l.changed ? color.opacity(0.065):Color.clear).contentShape(Rectangle()).onTapGesture{if l.changed{toggle(l.id)}}
                }
            }}.frame(minWidth:geo.size.width,alignment:.leading).padding(.vertical,2)}}}
            Divider()
            HStack(spacing:8){
                Button(selected == patch.selectable ? "Tout désélectionner":"Tout sélectionner"){selected = selected == patch.selectable ? []:patch.selectable}.buttonStyle(.borderless)
                Spacer(minLength:4)
                if !staged {Button("Écarter…",role:.destructive){onAction(selected,.discard)}.disabled(selected.isEmpty || isBusy).help("Supprime définitivement les changements sélectionnés du fichier de travail après confirmation")}
                Button{onAction(selected,staged ? .unstage:.stage)}label:{Label(staged ? "Désindexer \(selected.count) ligne(s)":"Indexer \(selected.count) ligne(s)",systemImage:staged ? "minus.circle":"plus.circle")}.buttonStyle(.borderedProminent).disabled(selected.isEmpty || isBusy)
            }.padding(9).background(.bar)
        }.onChange(of:raw){_,_ in selected=[]}
    }
    func hunksIndex(_ h:PatchHunk)->Int{(patch.hunks.firstIndex(where:{$0.id==h.id}) ?? 0)+1}
    func toggle(_ id:Int){if selected.contains(id){selected.remove(id)}else{selected.insert(id)}}
    func toggleHunk(_ h:PatchHunk){if h.selectable.isSubset(of:selected){selected.subtract(h.selectable)}else{selected.formUnion(h.selectable)}}
}
struct ResizableSplit<First:View,Second:View>:View {
    let axis:Axis
    @Binding var ratio:Double
    var hideFirst:Bool=false
    var hideSecond:Bool=false
    let firstMin:CGFloat
    let secondMin:CGFloat
    let initial:Double
    @ViewBuilder let first:()->First
    @ViewBuilder let second:()->Second
    @State private var dragOrigin:CGFloat?
    @State private var hovering=false
    private let divider:CGFloat=8
    var body:some View {
        GeometryReader{geo in
            let length=max(0,(axis == .horizontal ? geo.size.width:geo.size.height)-((hideFirst || hideSecond) ? 0:divider))
            let minA=min(firstMin,length*0.42),minB=min(secondMin,length*0.42)
            let firstSize=hideFirst ? 0:hideSecond ? length:max(minA,min(length-minB,length*ratio))
            if axis == .horizontal{
                HStack(spacing:0){
                    first().frame(width:firstSize,height:geo.size.height).clipped().opacity(hideFirst ? 0:1).allowsHitTesting(!hideFirst).accessibilityHidden(hideFirst)
                    handle(length:length,firstSize:firstSize,minA:minA,minB:minB).frame(width:(hideFirst || hideSecond) ? 0:divider,height:geo.size.height).opacity(hideFirst || hideSecond ? 0:1).allowsHitTesting(!hideFirst && !hideSecond).accessibilityHidden(hideFirst || hideSecond)
                    second().frame(width:max(0,length-firstSize),height:geo.size.height).clipped().opacity(hideSecond ? 0:1).allowsHitTesting(!hideSecond).accessibilityHidden(hideSecond)
                }
            }else{
                VStack(spacing:0){
                    first().frame(width:geo.size.width,height:firstSize).clipped().opacity(hideFirst ? 0:1).allowsHitTesting(!hideFirst).accessibilityHidden(hideFirst)
                    handle(length:length,firstSize:firstSize,minA:minA,minB:minB).frame(width:geo.size.width,height:(hideFirst || hideSecond) ? 0:divider).opacity(hideFirst || hideSecond ? 0:1).allowsHitTesting(!hideFirst && !hideSecond).accessibilityHidden(hideFirst || hideSecond)
                    second().frame(width:geo.size.width,height:max(0,length-firstSize)).clipped().opacity(hideSecond ? 0:1).allowsHitTesting(!hideSecond).accessibilityHidden(hideSecond)
                }
            }
        }
    }
    func handle(length:CGFloat,firstSize:CGFloat,minA:CGFloat,minB:CGFloat)->some View {
        ZStack{
            Rectangle().fill(hovering || dragOrigin != nil ? accent.opacity(0.18):Color.primary.opacity(0.055))
            Capsule().fill(hovering || dragOrigin != nil ? accent:Color.secondary.opacity(0.48)).frame(width:axis == .horizontal ? 2:30,height:axis == .horizontal ? 30:2)
        }.contentShape(Rectangle()).onHover{inside in hovering=inside;if inside{if axis == .horizontal{NSCursor.resizeLeftRight.set()}else{NSCursor.resizeUpDown.set()}}else{NSCursor.arrow.set()}}
        .gesture(DragGesture(minimumDistance:1,coordinateSpace:.global).onChanged{value in
            if dragOrigin==nil {dragOrigin=firstSize}
            let shift=axis == .horizontal ? value.translation.width:value.translation.height
            let next=max(minA,min(length-minB,(dragOrigin ?? firstSize)+shift))
            if length>0{ratio=Double(next/length)}
        }.onEnded{_ in dragOrigin=nil})
        .onTapGesture(count:2){ratio=initial}
        .help("Glisser pour redimensionner · double-clic pour réinitialiser")
        .accessibilityLabel("Redimensionner les panneaux")
        .accessibilityValue("\(Int(ratio*100)) %")
        .accessibilityAdjustableAction{direction in
            let step=direction == .increment ? 0.05:-0.05
            ratio=max(0.15,min(0.85,ratio+step))
        }
    }
}
struct FocusDiffButton:View{
    @Binding var focused:Bool
    var body:some View{Button{withAnimation(.easeInOut(duration:0.14)){focused.toggle()}}label:{Label(focused ? "Réduire":"Agrandir",systemImage:focused ? "arrow.down.right.and.arrow.up.left":"arrow.up.left.and.arrow.down.right").font(.caption.weight(.medium))}.buttonStyle(.borderless).help(focused ? "Rétablir les panneaux": "Agrandir le fichier sur toute la fenêtre")}
}
struct RepoSummary:Sendable {let branch:String;let changes:Int;let ahead:Int;let behind:Int}
struct RepoEntry: Identifiable, Hashable { let path:String; var id:String{path}; var name:String{URL(fileURLWithPath:path).lastPathComponent} }
struct Pending: Identifiable {
    let id=UUID(); let repo:String; let branch:String; let head:String
    let title:String; let detail:String; let args:[String]; let clean:Bool; let noOperation:Bool; let dangerous:Bool; let expectedIndex:String?; var partial:PartialRequest? = nil; var discard:DiscardRequest? = nil; var stashAction:StashAction? = nil; var conflictAction:ConflictResolution? = nil; var conflictStagePath:String? = nil; var interactiveRebase:InteractiveRebasePlan? = nil
}
struct WorkspaceNavigationRequest:Identifiable,Equatable {
    let id=UUID()
    let action:ShortcutAction
}
@MainActor final class Workspace: ObservableObject {
    @Published var repos:[RepoEntry]=[]
    @Published private(set) var repositoryOrder=RepositoryOrder()
    @Published var selected:String? { didSet { if selected != oldValue { if let selected{repositoryOrder.visit(selected);saveRepositoryOrder()};UserDefaults.standard.set(selected,forKey:"selectedRepo"); snapshot=nil;message="";result="";failed=false;refresh() } } }
    @Published var snapshot:GitSnapshot?
    @Published var busy=false
    @Published var resolutionOpen=false
    private var resolutionCompletion:((Bool,String)->Void)?
    @Published var loading=false
    @Published var message=""
    @Published var result=""
    @Published var failed=false
    @Published var pending:Pending?
    @Published var refreshed:Date?
    @Published var scanning=false
    @Published var showClone=false
    @Published var showOnboarding=false
    @Published var navigationRequest:WorkspaceNavigationRequest?
    @Published var summaries:[String:RepoSummary]=[:]
    private var summaryLoading=false
    private var revision=0
    private var initialized=false
    init(){
        showOnboarding=OnboardingState.shouldPresentAutomatically()
        repositoryOrder=RepositoryOrder(favorites:UserDefaults.standard.stringArray(forKey:"favoriteRepos") ?? [],recent:UserDefaults.standard.stringArray(forKey:"recentRepos") ?? [])
        let saved=UserDefaults.standard.stringArray(forKey:"repos")
        repos=(saved ?? []).map{RepoEntry(path:$0)}
        selected=UserDefaults.standard.string(forKey:"selectedRepo").flatMap{p in repos.contains(where:{$0.path==p}) ? p:nil} ?? repos.first?.path
        if let selected{repositoryOrder.visit(selected);saveRepositoryOrder()}
        initialized=true
        refresh()
        refreshSummaries()
    }
    var name:String { selected.map{URL(fileURLWithPath:$0).lastPathComponent} ?? "Aucun dépôt" }
    var sortedRepos:[RepoEntry]{repositoryOrder.ordered(repos.map(\.path)).map{RepoEntry(path:$0)}}
    func requestNavigation(_ action:ShortcutAction){guard !busy,!resolutionOpen,pending==nil else{return};navigationRequest=WorkspaceNavigationRequest(action:action)}
    func saveRepositoryOrder(){UserDefaults.standard.set(repositoryOrder.favorites,forKey:"favoriteRepos");UserDefaults.standard.set(repositoryOrder.recent,forKey:"recentRepos")}
    func toggleFavorite(_ path:String){repositoryOrder.toggleFavorite(path);saveRepositoryOrder()}
    func save(){UserDefaults.standard.set(repos.map(\.path),forKey:"repos");refreshSummaries()}
    func select(_ path:String){guard !resolutionOpen,!busy,pending==nil else{return};if !repos.contains(where:{$0.path==path}){repos.append(RepoEntry(path:path));save()};selected=path}
    func remove(_ path:String){guard !busy else{return}; repos.removeAll{$0.path==path};repositoryOrder.remove(path);saveRepositoryOrder();save();if selected==path{selected=repos.first?.path}}
    func chooseFolder(scan:Bool){
        guard !resolutionOpen else{return}
        let panel=NSOpenPanel();panel.canChooseFiles=false;panel.canChooseDirectories=true;panel.allowsMultipleSelection = !scan;panel.prompt=scan ? "Rechercher" : "Ajouter";panel.message=scan ? "Sélectionnez un dossier contenant vos dépôts Git." : "Sélectionnez un dépôt local ou un worktree."
        NSApp.activate(ignoringOtherApps:true)
        panel.begin { response in
            guard response == .OK else{return}
            let paths=panel.urls.map(\.path)
            Task { @MainActor in
                self.scanning=true
                let roots=await Task.detached(priority:.userInitiated){ paths.flatMap{scan ? Git.discover($0,depth:3) : Git.topLevel($0).map{[$0]} ?? []} }.value
                self.scanning=false
                if roots.isEmpty {self.message="Aucun dépôt Git trouvé.";self.failed=true;return}
                let existing=Set(self.repos.map(\.path))
                self.repos += Array(Set(roots)).filter{!existing.contains($0)}.sorted().map{RepoEntry(path:$0)}
                self.save()
                if self.selected == nil || !scan {self.selected=roots[0]}
                self.message="\(roots.count) dépôt(s) détecté(s).";self.failed=false
            }
        }
    }
    func chooseInitFolder(){
        guard !busy,!resolutionOpen,pending==nil else{return}
        let panel=NSOpenPanel();panel.canChooseDirectories=true;panel.canChooseFiles=false;panel.canCreateDirectories=true;panel.prompt="Initialiser";panel.message="Choisissez un dossier qui ne fait pas encore partie d’un dépôt Git. Asternod y créera uniquement les métadonnées Git."
        panel.begin{response in
            guard response == .OK,let path=panel.url?.path else{return}
            Task{ @MainActor in
                guard !self.busy else{return};self.busy=true;self.message="Initialisation Git…"
                let result=await Task.detached(priority:.userInitiated){Result{try GitInit.execute(path)}}.value
                self.busy=false
                switch result{case .success(let root):self.select(root);self.message="Dépôt initialisé.";self.failed=false
                case .failure(let e):self.message=e.localizedDescription;self.failed=true}
            }
        }
    }
    func refreshSummaries(){
        guard !summaryLoading else{return};summaryLoading=true;let paths=repos.map(\.path)
        Task {let values=await Task.detached(priority:.background){() -> [String:RepoSummary] in
            var out:[String:RepoSummary]=[:]
            for path in paths {let r=Git.read(path,["status","--porcelain=v2","--branch","-z","--untracked-files=normal"]);guard r.ok else{continue};var b="",n=0,a=0,d=0
                for field in r.text.split(separator:"\0"){if field.hasPrefix("# branch.head "){b=String(field.dropFirst(14))}else if field.hasPrefix("# branch.ab "){let v=field.dropFirst(12).split(separator:" ");if v.count==2{a=Int(v[0].dropFirst()) ?? 0;d=Int(v[1].dropFirst()) ?? 0}}else if field.hasPrefix("1 ") || field.hasPrefix("2 ") || field.hasPrefix("u ") || field.hasPrefix("? "){n+=1}}
                out[path]=RepoSummary(branch:b,changes:n,ahead:a,behind:d)
            };return out}.value
            self.summaries=values;self.summaryLoading=false
        }
    }
    func refresh(){
        guard initialized, !busy, let repo=selected else{return}
        revision += 1; let token=revision; loading=true
        Task {
            let value=await Task.detached(priority:.utility){ Result{try GitSnapshot.load(repo)} }.value
            guard self.revision==token,self.selected==repo,!self.busy else{return}
            self.loading=false
            switch value {case .success(let s):self.snapshot=s;self.refreshed=Date();self.summaries[repo]=RepoSummary(branch:s.branch,changes:s.files.count,ahead:s.ahead,behind:s.behind)
            case .failure(let e): self.snapshot=nil; self.message=e.localizedDescription;self.failed=true}
        }
    }
    func proposal(title:String,detail:String,args:[String],clean:Bool=false,noOperation:Bool=true,dangerous:Bool=false){
        guard let repo=selected,let s=snapshot,!busy,!resolutionOpen,pending==nil else{return}
        present(Pending(repo:repo,branch:s.branch,head:s.head,title:title,detail:detail,args:args,clean:clean,noOperation:noOperation,dangerous:dangerous,expectedIndex:args.first == "commit" ? s.indexSummary:nil))
    }
    private func present(_ p:Pending){
        guard pending==nil,!busy else{return}
        pending=p
        // Both the window and menu-bar extra share this workspace. Present exactly once.
        Task { @MainActor in
            guard pending?.id==p.id else{return}
            let alert=NSAlert();alert.messageText=p.title
            alert.informativeText=p.detail+"\n\nDépôt : "+URL(fileURLWithPath:p.repo).lastPathComponent+" · "+p.branch
            alert.alertStyle=p.dangerous ? .warning:.informational
            let confirm=alert.addButton(withTitle:"Confirmer")
            let cancel=alert.addButton(withTitle:"Annuler");cancel.keyEquivalent="\u{1b}"
            if p.dangerous{confirm.keyEquivalent=""}
            NSApp.activate(ignoringOtherApps:true)
            let response=alert.runModal()
            guard pending?.id==p.id else{return}
            pending=nil
            if response == .alertFirstButtonReturn{perform(p)}else if p.conflictAction != nil{let completion=resolutionCompletion;resolutionCompletion=nil;completion?(false,"")}
        }
    }
    func immediate(title:String,args:[String],noOperation:Bool=false,clean:Bool=false,conflictStagePath:String?=nil){
        guard let repo=selected,let s=snapshot,!busy,!resolutionOpen,pending==nil else{return}
        perform(Pending(repo:repo,branch:s.branch,head:s.head,title:title,detail:"",args:args,clean:clean,noOperation:noOperation,dangerous:false,expectedIndex:nil,conflictStagePath:conflictStagePath))
    }
    func perform(_ p:Pending){
        guard !busy,selected==p.repo else{if p.conflictAction != nil{let completion=resolutionCompletion;resolutionCompletion=nil;completion?(false,"Le dépôt a changé.")};return}
        pending=nil;busy=true;revision+=1;loading=false;message=p.title+"…";failed=false;result=""
        Task {
            let response = await Task.detached(priority:.userInitiated){ () -> GitOutput in
                do {
                    guard Git.topLevel(p.repo)==p.repo else {throw GitFailure(message:"Le chemin du dépôt a changé. Réajoutez-le.")}
                    let now=try GitSnapshot.load(p.repo)
                    guard now.branch==p.branch,now.head==p.head else {throw GitFailure(message:"La branche ou HEAD a changé depuis votre sélection (autre outil Git). Actualisez avant de recommencer.")}
                    if let expected=p.expectedIndex, now.indexSummary != expected {throw GitFailure(message:"L’index a changé depuis la préparation du commit. Vérifiez à nouveau les fichiers indexés.")}
                    if p.clean && now.dirty {throw GitFailure(message:"Le dépôt contient des changements. Faites un commit ou un stash avant cette opération.")}
                    if p.noOperation && !now.operation.isEmpty {throw GitFailure(message:"Une opération \(now.operation) est déjà en cours. Terminez-la ou annulez-la d'abord.")}
                    if let request=p.partial {return try GitPartial.apply(p.repo,request:request)}
                    if let request=p.discard {return try GitDiscard.apply(p.repo,request:request)}
                    if let request=p.stashAction {return try GitSafety.applyStash(p.repo,action:request)}
                    if let request=p.conflictAction {return try GitConflict.apply(p.repo,resolution:request)}
                    if let request=p.interactiveRebase {return try GitInteractiveRebase.execute(p.repo,plan:request)}
                    if p.args==["add","-A"] && now.conflicts>0 {throw GitFailure(message:"Résolvez chaque fichier en conflit avant de tout indexer.")}
                    if let path=p.conflictStagePath {try GitConflict.validateManualStage(p.repo,path:path)}

                    return Git.run(p.repo,p.args)
                } catch {return GitOutput(status:-1,text:error.localizedDescription)}
            }.value
            self.busy=false;self.failed = !response.ok
            self.result=response.trimmed
            self.message=response.ok ? "\(p.title) : terminé." : "\(p.title) : à vérifier."
            self.refresh()
            if p.conflictAction != nil{let completion=self.resolutionCompletion;self.resolutionCompletion=nil;completion?(response.ok,response.trimmed)}
        }
    }
    func fetch(){immediate(title:"Fetch",args:["fetch","--all","--prune"],noOperation:false)}
    func pull(rebase:Bool=false){guard let s=snapshot,!s.upstream.isEmpty else {message="Aucune branche amont configurée.";failed=true;return}
        proposal(title:rebase ? "Pull avec rebase" : "Pull (fast-forward)",detail:"Mettre à jour \(s.branch) depuis \(s.upstream). Aucun merge implicite.",args:rebase ? ["pull","--rebase","--no-autostash"] : ["pull","--ff-only"],clean:true)}
    func push(force:Bool=false){
        guard let s=snapshot else{return}
        do {
            let (remote,ref)=try s.pushDestination()
            let refspec=s.upstream.isEmpty ? "refs/heads/\(s.branch):\(ref)" : "\(s.head):\(ref)"
            var args=["push","--porcelain"]
            if force {
                guard WorkspaceActions.canLease(s) else{throw GitFailure(message:"Push forcé indisponible sur cette branche. Un upstream avec une référence connue est obligatoire ; les branches principales sont protégées.")}
                args.append("--force-with-lease=\(ref):\(s.fetchedHead)")
            } else if s.upstream.isEmpty {args.append("--set-upstream")}
            args += [remote,refspec]
            proposal(title:force ? "Push forcé protégé (avec lease)" : "Push", detail:"\(s.branch) → \(remote)/\(ref.replacingOccurrences(of:"refs/heads/",with:""))"+(force ? "\nRéécrit l’historique distant uniquement si sa référence correspond encore à celle observée.":"\nSeule cette branche sera envoyée."),args:args,dangerous:force)
        }catch {message=error.localizedDescription;failed=true}
    }
    func startInteractiveRebase(_ plan:InteractiveRebasePlan){
        guard let repo=selected,let s=snapshot,!busy,!resolutionOpen,pending==nil,
              plan.repo==repo,plan.head==s.head,plan.branch==s.branch,
              plan.expectedIndex==s.indexSummary,!s.dirty,s.operation.isEmpty,s.conflicts==0 else{
            message="Le dépôt a changé depuis la préparation du rebase. Réouvrez le plan.";failed=true;return
        }
        present(Pending(repo:repo,branch:s.branch,head:s.head,title:"Rebase interactif",detail:plan.confirmationDetail,args:[],clean:true,noOperation:true,dangerous:true,expectedIndex:plan.expectedIndex,interactiveRebase:plan))
    }
    func switchBranch(_ b:GitBranch){
        proposal(title:"Changer de branche",detail:"Aller sur \(b.name). En présence de changements, Git ne sera pas lancé : faites d’abord un commit ou un stash.",args:b.remote ? ["switch","--track","--",b.name] : ["switch","--",b.name],clean:true)
    }
    func newBranch(_ name:String){guard !name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{return};proposal(title:"Créer une branche",detail:"Créer et sélectionner \(name) depuis HEAD.",args:["switch","-c",name],clean:true)}
    func rebase(_ name:String){proposal(title:"Rebase",detail:"Réappliquer les commits de la branche actuelle sur \(name). En cas de conflit, vous pourrez continuer ou annuler.",args:["rebase","--no-autostash","--",name],clean:true,dangerous:true)}
    func merge(_ name:String){proposal(title:"Merge",detail:"Fusionner \(name) dans la branche actuelle.",args:["merge","--no-edit","--",name],clean:true)}
    func stash(_ name:String){proposal(title:"Créer un stash",detail:"Mettre de côté les modifications suivies et non suivies. Les fichiers ignorés ne sont pas inclus.",args:["stash","push","-u","-m",name.isEmpty ? "Asternod":name])}
    func apply(_ st:GitStash,pop:Bool){
        guard let repo=selected,let s=snapshot,!busy,pending==nil else{return}
        let action=StashAction(stash:st,pop:pop)
        present(Pending(repo:repo,branch:s.branch,head:s.head,title:pop ? "Stash pop":"Appliquer le stash",detail:st.message+"\n"+(pop ? "Le stash sera retiré uniquement si son application réussit et si sa référence n’a pas changé.":"Le stash reste disponible."),args:[],clean:true,noOperation:true,dangerous:pop,expectedIndex:nil,stashAction:action))
    }
    func stage(_ f:GitFile){immediate(title:"Indexer \(f.path)",args:GitSafety.stageArgs(f),conflictStagePath:f.conflict ? f.path:nil)}
    func unstage(_ f:GitFile){immediate(title:"Désindexer \(f.path)",args:GitSafety.unstageArgs(f,unborn:snapshot?.head.isEmpty == true))}
    func stageAll(){guard snapshot?.conflicts==0 else{message="Résolvez les fichiers en conflit individuellement.";failed=true;return};proposal(title:"Tout indexer",detail:"Indexer toutes les modifications et les fichiers non suivis du dépôt, y compris les caches locaux visibles. Vérifiez la liste avant le commit.",args:["add","-A"],noOperation:false)}
    func commit(_ input:CommitMessage){guard input.isValid,let s=snapshot,s.files.contains(where:\.staged),s.conflicts==0,s.operation.isEmpty else{return};proposal(title:"Commit",detail:"Seuls les fichiers indexés seront inclus.\n\n"+input.text,args:input.arguments)}
    func applyPartial(file:GitFile,raw:String,selected:Set<Int>,action:PartialAction){
        guard let repo=selectedPathForPartial(),let s=snapshot,!busy,!selected.isEmpty,s.operation.isEmpty,!file.conflict,!file.untracked,file.oldPath==nil else{return}
        guard pending==nil else{return}
        let request=PartialRequest(path:file.path,raw:raw,selected:selected,action:action)
        let p=Pending(repo:repo,branch:s.branch,head:s.head,title:action.title,detail:"\(selected.count) ligne(s) sélectionnée(s) dans \(file.path). Cette action retire ces modifications non indexées du fichier de travail ; elle ne touche pas les modifications déjà indexées et ne peut pas être annulée par Git.",args:[],clean:false,noOperation:true,dangerous:action == .discard,expectedIndex:nil,partial:request)
        if action == .discard{present(p)}else{perform(p)}
    }
    func discardFile(_ f:GitFile,mode:DiscardMode){
        guard let repo=selected,let s=snapshot,!busy,pending==nil,s.operation.isEmpty,GitDiscard.canDiscard(f,mode:mode) else{return}
        busy=true
        Task{
            let value=await Task.detached(priority:.userInitiated){Result{try GitDiscard.prepare(repo,file:f,mode:mode,snapshot:GitSnapshot.load(repo))}}.value
            busy=false
            guard selected==repo else{return}
            switch value{
            case .success(let request):
                guard request.head==s.head else{message="HEAD a changé. Actualisez le dépôt.";failed=true;refresh();return}
                let title=f.untracked ? "Mettre le fichier à la Corbeille" : mode == .all ? "Abandonner toutes les modifications du fichier" : "Abandonner les modifications du fichier"
                let detail=f.untracked ? "Déplacer uniquement \(f.path) vers la Corbeille macOS. Le fichier n’est pas suivi par Git ; vous pourrez le restaurer depuis la Corbeille." : mode == .all ? "Restaurer \(f.path) depuis HEAD. Toutes ses modifications, indexées et non indexées, seront perdues. Aucun autre fichier ne sera modifié." : "Restaurer \(f.path) depuis l’index. Ses modifications non indexées seront perdues ; les changements indexés resteront intacts."
                present(Pending(repo:repo,branch:s.branch,head:s.head,title:title,detail:detail,args:[],clean:false,noOperation:true,dangerous:true,expectedIndex:nil,discard:request))
            case .failure(let e):message=e.localizedDescription;failed=true;refresh()
            }
        }
    }
    private func selectedPathForPartial()->String?{selected}
    func resolveConflict(_ resolution:ConflictResolution,completion:@escaping(Bool,String)->Void){
        let old=resolution.snapshot
        guard let repo=selected,repo==old.repo,let s=snapshot,!busy,pending==nil,s.branch==old.branch,s.head==old.head else{completion(false,"Le dépôt ou HEAD a changé. Réouvrez le conflit.");return}
        resolutionCompletion=completion
        present(Pending(repo:repo,branch:s.branch,head:s.head,title:"Enregistrer la résolution",detail:"Enregistrer et indexer uniquement "+old.file.path+".\nLa fusion ou le rebase restera en cours jusqu’à votre validation explicite.",args:[],clean:false,noOperation:false,dangerous:true,expectedIndex:nil,conflictAction:resolution))
    }
    func recoverCommit(_ entry:TimelineEntry,repo:String){
        guard selected==repo,let s=snapshot,!busy,s.operation.isEmpty,pending==nil else{return}
        let name=GitTimeline.recoveryName(entry.commit.hash)
        proposal(title:"Récupérer le commit",detail:"Créer la branche locale "+name+" au commit "+entry.commit.short+".\nLa branche actuelle, l’index et les fichiers resteront inchangés.",args:["branch","--",name,entry.commit.hash])
    }
    func resume(abort:Bool){guard let op=snapshot?.operation,!op.isEmpty else{return}
        proposal(title:abort ? "Annuler \(op)":"Continuer \(op)",detail:abort ? "Git abandonnera l’opération en cours. Les résolutions de conflit effectuées pendant l’opération peuvent être perdues.":"Poursuivre après avoir résolu et indexé les conflits.",args:[op,abort ? "--abort":"--continue"],noOperation:false,dangerous:abort)}
}

struct Badge:View {let title:String;let color:Color;var body:some View{Text(title).font(.caption.monospaced().weight(.semibold)).padding(.horizontal,7).padding(.vertical,4).background(color.opacity(0.13),in:Capsule()).foregroundStyle(color)}}
struct RepoRow:View {let repo:RepoEntry;let summary:RepoSummary?;var body:some View{HStack(spacing:10){Image(systemName:"folder").foregroundStyle(.secondary);VStack(alignment:.leading,spacing:3){Text(repo.name).lineLimit(1);Text(summary?.branch.isEmpty == false ? summary!.branch : repo.path.replacingOccurrences(of:FileManager.default.homeDirectoryForCurrentUser.path,with:"~")).font(.caption2.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)};Spacer(minLength:2);if let s=summary {if s.changes>0{Text("\(s.changes)").font(.caption2.monospaced().weight(.medium)).foregroundStyle(.orange).help("Modifications locales")};if s.ahead>0 || s.behind>0{Text("↑\(s.ahead) ↓\(s.behind)").font(.caption2.monospaced()).foregroundStyle(accent).help("Commits par rapport à la dernière référence distante")};if s.changes==0 && s.ahead==0 && s.behind==0{Circle().fill(accent.opacity(0.7)).frame(width:5,height:5)}}}.padding(.vertical,4)}}
private struct AdvancedPanelRequest:Identifiable {
    enum Kind {
        case rebase(GitSnapshot,String?)
        case comparison(String,String)
        case stash(GitStash)
    }
    let id=UUID()
    let repo:String
    let kind:Kind
}
private enum AdvancedPanelAction {
    case startRebase(InteractiveRebasePlan)
    case applyStash(repo:String,stash:GitStash,pop:Bool)
}
enum WorkspaceTab:String,CaseIterable,Identifiable {case changes="Modifications",branches="Branches",history="Historique",stash="Stash",worktrees="Worktrees";var id:String{rawValue};var icon:String{switch self{case .changes:return "doc.text";case .branches:return "arrow.triangle.branch";case .history:return "point.topleft.down.to.point.bottomright.curvepath";case .stash:return "tray.full";case .worktrees:return "square.stack"}}}
struct WorkspaceView:View {
    @ObservedObject var store:Workspace
    @State private var tab:WorkspaceTab = .changes
    @State private var filter=""
    @State private var repoFilter:RepoFilter = .all
    @State private var file:GitFile?
    @State private var diff=""
    @State private var diffStaged=false
    @State private var commitText=""
    @State private var commitBody=""
    @State private var commitDrafts:[String:(title:String,body:String)]=[:]
    @State private var workingFilter=""
    @AppStorage(ShortcutConfiguration.storageKey) private var shortcutData=""
    @AppStorage("asternodSettingsTab") private var settingsTab="general"
    @Environment(\.openSettings) private var openSettings
    private var shortcuts:ShortcutConfiguration{ShortcutConfiguration(raw:shortcutData)}
    @State private var quickOpen=false
    @State private var quickTarget:QuickTarget?
    @State private var advancedPanel:AdvancedPanelRequest?
    @State private var advancedAction:AdvancedPanelAction?
    @FocusState private var graphSearchFocus:Bool
    @State private var newName=""
    @State private var stashName=""
    @State private var branchSearch=""
    @State private var logVisible=false
    @State private var selectionToken=UUID()
    @State private var lastDiffKey=""
    @AppStorage("arborLocalRefresh") private var localRefresh=15
    @AppStorage("arborSummaryRefresh") private var summaryRefresh=60
    @AppStorage("arborDensity") private var density="normal"
    @AppStorage("arborGeneratedGroup") private var generatedGroup=true
    @AppStorage("autoOpenReviewFile") private var autoOpenReview=false
    @AppStorage("arborEditor") private var editor="system"
    @AppStorage("graphPageSize") private var rawPageSize=250
    @AppStorage("graphShowAuthor") private var graphShowAuthor=true
    @AppStorage("graphShowDate") private var graphShowDate=true
    @AppStorage("graphShowSHA") private var graphShowSHA=true
    @AppStorage("graphShowRefs") private var graphShowRefs=true
    private var pageSize:Int{AsternodPreferences.pageSize(rawPageSize)}
    private var graphRowHeight:CGFloat{CGFloat(AsternodPreferences.rowHeight(density))}

    @State private var selectedCommit:String?
    @State private var selectedHistory:HistoryLine?
    @State private var commitReview:ReviewResult?
    @State private var selectedCommitFile:ReviewFile?
    @State private var commitError=""
    @State private var selectedBranch:GitBranch?
    @State private var branchReview:ReviewResult?
    @State private var branchFile:ReviewFile?
    @State private var branchPreview=""
    @State private var branchError=""
    @State private var branchToken=UUID()
    @State private var branchScope=0
    @State private var focusDiff=false
    @State private var visibility:NavigationSplitViewVisibility = .all
    @State private var previousVisibility:NavigationSplitViewVisibility = .all
    @AppStorage("workingFileRatio") private var changesRatio=0.34
    @AppStorage("historyTopRatio") private var historyRatio=0.42
    @AppStorage("branchesTopRatio") private var branchRatio=0.40
    @AppStorage("gitlaneTheme") private var theme="system"
    @State private var commitPreview=""
    @State private var historyToken=UUID()
    @State private var graphResult:GraphResult?
    @State private var graphLoading=false
    @State private var graphError=""
    @State private var graphToken=UUID()
    @AppStorage("graphAllBranches") private var graphAll=true
    @State private var graphLimit=250
    @State private var graphSearch=""
    @State private var graphCursor = -1
    @State private var graphTarget:String?
    @State private var graphJump=UUID()
    @AppStorage("graphLaneScale") private var graphLaneScale=1.0
    @AppStorage("unifiedGraphRatio") private var unifiedGraphRatio=0.65
    @AppStorage("unifiedDiffRatio") private var unifiedDiffRatio=0.52
    @State private var repoPicker=false
    @AppStorage("arborLocalBranchesOpen") private var localBranchesOpen=true
    @AppStorage("arborRemoteBranchesOpen") private var remoteBranchesOpen=false
    @State private var createBranchOpen=false
    @State private var showDiff=false
    @State private var reviewFilter:ChangeKind?
    @State private var timelineRequest:TimelineRequest?
    @State private var assistantRequest:CommitAssistantRequest?
    @State private var conflictRequest:ConflictEditorRequest?
    @State private var conflictVisibility:NavigationSplitViewVisibility = .all

    var body:some View {
        NavigationSplitView(columnVisibility:$visibility) {
            navigationRail.disabled(conflictRequest != nil)
                .navigationSplitViewColumnWidth(min:195,ideal:235,max:390)
        } detail: {
            if let request=conflictRequest{
                ConflictEditorView(request:request,onSave:{resolution,next,done in
                    store.resolveConflict(resolution){ok,message in
                        done(ok,message)
                        if ok{
                            let remaining=request.files.filter{$0 != request.path}
                            if let next,remaining.contains(next){
                                conflictRequest=ConflictEditorRequest(repo:request.repo,path:next,files:remaining)
                            }else{closeConflict()}
                        }
                    }
                },onClose:{closeConflict()},onSwitch:{path in
                    conflictRequest=ConflictEditorRequest(repo:request.repo,path:path,files:request.files)
                }).id(request.id)
            }else{
            VStack(alignment:.leading,spacing:0){
                header
                if let s=store.snapshot {
                    if !s.operation.isEmpty || s.conflicts>0 { HStack(spacing:12){Image(systemName:"exclamationmark.triangle.fill").foregroundStyle(.orange);VStack(alignment:.leading,spacing:3){Text(s.operation.isEmpty ? "Conflits à résoudre" : "\(s.operation.capitalized) en cours").font(.subheadline.weight(.semibold));Text(s.conflicts>0 ? "\(s.conflicts) fichier(s) en conflit · résoudre puis indexer" : "Les conflits sont résolus. Vous pouvez continuer.").font(.caption).foregroundStyle(.secondary)};Spacer();Button("Voir les fichiers"){selectWorking()};if !s.operation.isEmpty{Button("Annuler"){store.resume(abort:true)}.disabled(store.busy);Button("Continuer"){store.resume(abort:false)}.buttonStyle(.borderedProminent).disabled(s.conflicts>0 || store.busy)}}.padding(12).background(Color.orange.opacity(0.09),in:RoundedRectangle(cornerRadius:10)).padding(.horizontal,18).padding(.top,10) }
                    Divider()
                    unifiedWorkspace(s)
                }else{ContentUnavailableView(store.loading ? "Chargement…" : "Choisissez un dépôt",systemImage:"arrow.triangle.branch",description:Text(store.loading ? "Lecture de l'état Git local." : "Ajoutez un dossier Git ou sélectionnez un dépôt à gauche.")).frame(maxWidth:.infinity,maxHeight:.infinity)}
                Divider();footer
            }.frame(minWidth:840,minHeight:590)
            }
        }.navigationTitle(store.name).tint(accent).preferredColorScheme(theme=="light" ? .light:theme=="dark" ? .dark:nil)
        .onAppear{if let request=store.navigationRequest{handleNavigationRequest(request)}}
        .onChange(of:store.navigationRequest){_,request in if let request{handleNavigationRequest(request)}}
        .sheet(isPresented:$quickOpen,onDismiss:{if let target=quickTarget{quickTarget=nil;performQuick(target)}}){
            QuickPalette(entries:quickEntries,accent:accent,paletteShortcut:shortcuts.binding(.palette).label,onPick:{quickTarget=$0})
        }
        .sheet(item:$advancedPanel,onDismiss:{finishAdvancedPanel()}){request in
            advancedPanelView(request)
        }
        .sheet(isPresented:$store.showOnboarding){AsternodOnboardingView(store:store,onFinish:{store.showOnboarding=false})}
        .sheet(isPresented:$store.showClone){CloneRepositoryView(store:store)}
        .sheet(item:$assistantRequest){request in
            CommitAssistantView(request:request,onAccept:{message in
                guard store.selected==request.repo else{return}
                commitText=message.title;commitBody=message.body
            })
        }
        .sheet(item:$timelineRequest){request in
            TimelineView(request:request,canRecover:!store.busy && store.snapshot?.operation.isEmpty == true,onInspect:{entry in
                guard store.selected==request.repo else{return}
                timelineRequest=nil;inspectCommit(HistoryLine(entry.commit,index:0));jumpGraph(to:entry.commit.hash)
            },onRecover:{entry in
                timelineRequest=nil
                store.recoverCommit(entry,repo:request.repo)
            })
        }
        .task(id:localRefresh){
            let interval=AsternodPreferences.localInterval(localRefresh)
            guard interval>0 else{return}
            while !Task.isCancelled{
                do{try await Task.sleep(nanoseconds:UInt64(interval)*1_000_000_000)}catch{return}
                guard !Task.isCancelled else{return}
                if !store.loading && !store.busy{store.refresh()}
            }
        }
        .task(id:summaryRefresh){
            let interval=AsternodPreferences.summaryInterval(summaryRefresh)
            guard interval>0 else{return}
            while !Task.isCancelled{
                do{try await Task.sleep(nanoseconds:UInt64(interval)*1_000_000_000)}catch{return}
                guard !Task.isCancelled else{return}
                if !store.busy{store.refreshSummaries()}
            }
        }
         .onChange(of:focusDiff){_,new in if new{previousVisibility=visibility;visibility = .detailOnly}else{visibility=previousVisibility}}
        .onChange(of:tab){_,_ in if focusDiff{focusDiff=false};reviewFilter=nil}
        .onChange(of:store.selected){old,new in if let old{commitDrafts[old]=(commitText,commitBody)}; if conflictRequest != nil{closeConflict()};repoPicker=false;showDiff=false;reviewFilter=nil;graphToken=UUID();graphResult=nil;graphLoading=false;graphError="";graphLimit=pageSize;graphSearch="";graphCursor = -1;graphTarget=nil;focusDiff=false;file=nil;diff="";lastDiffKey="";commitText=new.flatMap{commitDrafts[$0]?.title} ?? "";commitBody=new.flatMap{commitDrafts[$0]?.body} ?? "";workingFilter="";selectedCommit=nil;selectedHistory=nil;commitReview=nil;selectedCommitFile=nil;commitPreview="";commitError="";selectedBranch=nil;branchReview=nil;branchFile=nil;branchPreview="";branchError="";tab = .changes}
        .onChange(of:store.refreshed){_,_ in if let f=file {if let updated=store.snapshot?.files.first(where:{$0.path==f.path}){if !f.staged && updated.staged && !updated.unstaged{diffStaged=true};if f.staged && !updated.staged && updated.unstaged{diffStaged=false};file=updated;loadDiff(updated)}else{file=nil;diff="";if tab == .changes{focusDiff=false;showDiff=false}}}}
        .onChange(of:store.message){_,new in if new=="Commit : terminé."{commitText="";commitBody="";if let repo=store.selected{commitDrafts.removeValue(forKey:repo)}}}
        .onChange(of:store.snapshot?.history){_,_ in if graphResult != nil,!graphLoading{reloadGraph()}}
        .onChange(of:graphAll){_,_ in graphLimit=pageSize;reloadGraph()}
        .onChange(of:rawPageSize){_,_ in graphLimit=pageSize;reloadGraph()}
        .onChange(of:graphSearch){_,_ in graphCursor = -1}
        .onChange(of:store.snapshot?.head){_,new in if new != nil,tab == .branches,let choice=selectedBranch{inspectBranch(choice)}}
    }
    var navigationRail:some View {
        VStack(alignment:.leading,spacing:0){
            HStack(spacing:8){
                LaneMark(size:31)
                Text("Asternod").font(.system(size:20,weight:.semibold,design:.rounded))
                Spacer()
                SettingsLink{Image(systemName:"gearshape").foregroundStyle(.secondary)}.buttonStyle(.borderless).frame(width:24).help("Réglages d’Asternod ⌘,").accessibilityLabel("Réglages")
            }.padding(.horizontal,13).padding(.top,13).padding(.bottom,10)
            Button{repoPicker.toggle()}label:{
                HStack(spacing:8){
                    Image(systemName:"folder.fill").foregroundStyle(accent).font(.system(size:15))
                    VStack(alignment:.leading,spacing:2){Text(store.name).font(.subheadline.weight(.semibold)).lineLimit(1);Text("\(store.repos.count) dépôts locaux").font(.caption2).foregroundStyle(.secondary)}
                    Spacer(minLength:4);Image(systemName:"chevron.up.chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                }.padding(9).background(Color.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:8)).contentShape(Rectangle())
            }.buttonStyle(.plain).padding(.horizontal,10).padding(.bottom,10).disabled(store.busy)
                .popover(isPresented:$repoPicker,arrowEdge:.bottom){repositoryChooser}
            Divider()
            if let snap=store.snapshot{
                Button{selectWorking()}label:{
                    HStack(spacing:8){Image(systemName:"square.and.pencil").foregroundStyle(tab == .changes ? accent:.secondary);Text("Modifications locales").font(.system(size:12,weight:.semibold));Spacer(minLength:2);ShortcutKeycap(label:shortcuts.binding(.changes).label);if snap.dirty{Badge(title:"\(snap.files.count)",color:.orange)}else{Image(systemName:"checkmark.circle").font(.caption).foregroundStyle(successColor)}}
                    .padding(9).background(tab == .changes ? accent.opacity(0.12):Color.clear,in:RoundedRectangle(cornerRadius:7)).contentShape(Rectangle())
                }.buttonStyle(.plain).padding(7)
                HStack{
                    Text("BRANCHES").font(.system(size:10,weight:.semibold)).tracking(0.8).foregroundStyle(.secondary)
                    Spacer()
                    Button{createBranchOpen.toggle()}label:{Image(systemName:"plus").font(.caption.weight(.semibold))}.buttonStyle(.borderless).help("Créer une branche").disabled(store.busy)
                        .popover(isPresented:$createBranchOpen){VStack(alignment:.leading,spacing:10){Text("Nouvelle branche").font(.headline);TextField("Nom de la branche",text:$newName).textFieldStyle(.roundedBorder);Button("Créer depuis HEAD"){createBranchOpen=false;store.newBranch(newName);newName=""}.buttonStyle(.borderedProminent).disabled(newName.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)}.padding(14).frame(width:260)}
                }.padding(.horizontal,13).padding(.vertical,7)
                HStack(spacing:6){Image(systemName:"magnifyingglass").foregroundStyle(.secondary);TextField("Filtrer les branches",text:$branchSearch).textFieldStyle(.plain).font(.caption);if !branchSearch.isEmpty{Button{branchSearch=""}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain).foregroundStyle(.secondary)}}.padding(7).background(Color.primary.opacity(0.05),in:RoundedRectangle(cornerRadius:6)).padding(.horizontal,10).padding(.bottom,8)
                VStack(alignment:.leading,spacing:4){
                    let locals=snap.branches.filter{!$0.remote && (branchSearch.isEmpty || $0.name.localizedCaseInsensitiveContains(branchSearch))}.sorted{a,b in if a.name==snap.branch && b.name != snap.branch{return true};if b.name==snap.branch && a.name != snap.branch{return false};return a.name.localizedStandardCompare(b.name) == .orderedAscending}
                    let remotes=snap.branches.filter{$0.remote && (branchSearch.isEmpty || $0.name.localizedCaseInsensitiveContains(branchSearch))}
                    branchDisclosure("Locales",icon:"arrow.triangle.branch",branches:locals,expanded:$localBranchesOpen,snapshot:snap)
                    branchDisclosure("Distantes",icon:"cloud",branches:remotes,expanded:$remoteBranchesOpen,snapshot:snap)
                    if !localBranchesOpen && !remoteBranchesOpen{Spacer()}
                }.padding(.horizontal,8).padding(.bottom,5).frame(maxHeight:.infinity,alignment:.top)
                    .onChange(of:branchSearch){_,new in if !new.isEmpty{localBranchesOpen=true;remoteBranchesOpen=true}}
                Divider()
                railUtility(.stash,count:snap.stashes.count)
                railUtility(.worktrees,count:snap.worktrees.count)
                Button{openRecovery()}label:{HStack(spacing:8){Image(systemName:"clock.arrow.circlepath").foregroundStyle(.secondary);Text("Récupération Git").font(.caption.weight(.medium));Spacer();ShortcutKeycap(label:shortcuts.binding(.recovery).label);Image(systemName:"chevron.right").font(.caption2).foregroundStyle(.secondary)}.padding(8).contentShape(Rectangle())}.buttonStyle(.plain).padding(.horizontal,7).padding(.vertical,2).help("Historique des mouvements de HEAD · reflog")
                Divider()
                HStack(spacing:5){Circle().fill(store.busy ? Color.orange:accent).frame(width:6,height:6);Text(store.loading ? "Chargement…":snap.branch).font(.caption.monospaced()).lineLimit(1);Spacer()}.foregroundStyle(.secondary).padding(11)
            }else{
                VStack(alignment:.leading,spacing:8){Text("Branches").font(.subheadline.weight(.semibold));Text(store.loading ? "Lecture du dépôt…":"Sélectionnez un dépôt.").font(.caption).foregroundStyle(.secondary)}.padding(12)
                Spacer()
            }
        }.frame(maxHeight:.infinity,alignment:.top)
    }
    var repositoryChooser:some View{
        VStack(alignment:.leading,spacing:8){
            HStack{Text("Dépôts locaux").font(.headline);Spacer();Button{repoPicker=false;quickOpen=true}label:{Label("Actions rapides",systemImage:"magnifyingglass").font(.caption)}.buttonStyle(.borderless);Button{repoPicker=false}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain).foregroundStyle(.secondary)}
            HStack(spacing:7){Image(systemName:"magnifyingglass").foregroundStyle(.secondary);TextField("Rechercher un dépôt",text:$filter).textFieldStyle(.plain)}.padding(8).background(Color.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:7))
            Picker("Filtre",selection:$repoFilter){ForEach(RepoFilter.allCases){f in Text(f.rawValue).tag(f)}}.labelsHidden().pickerStyle(.segmented)
            ScrollView{LazyVStack(alignment:.leading,spacing:3){
                ForEach(store.sortedRepos.filter{r in let summary=store.summaries[r.path];return (filter.isEmpty || r.name.localizedCaseInsensitiveContains(filter) || r.path.localizedCaseInsensitiveContains(filter)) && (repoFilter == .all || (repoFilter == .favorites && store.repositoryOrder.favorites.contains(r.path)) || (repoFilter == .dirty && (summary?.changes ?? 0)>0) || (repoFilter == .sync && ((summary?.ahead ?? 0)+(summary?.behind ?? 0)>0)))}){r in
                    HStack(spacing:3){
                        Button{store.select(r.path);repoPicker=false}label:{RepoRow(repo:r,summary:store.summaries[r.path]).padding(.horizontal,8).contentShape(Rectangle())}.buttonStyle(.plain)
                        Button{store.toggleFavorite(r.path)}label:{Image(systemName:store.repositoryOrder.favorites.contains(r.path) ? "star.fill":"star").font(.caption).foregroundStyle(store.repositoryOrder.favorites.contains(r.path) ? Color.orange:.secondary)}.buttonStyle(.borderless).help(store.repositoryOrder.favorites.contains(r.path) ? "Retirer des favoris":"Ajouter aux favoris")
                        Menu{Button("Ouvrir dans le Finder"){NSWorkspace.shared.selectFile(nil,inFileViewerRootedAtPath:r.path)};Button("Retirer de la liste",role:.destructive){store.remove(r.path)}}label:{Image(systemName:"ellipsis.circle")}.menuStyle(.borderlessButton).frame(width:22).help("Gérer le dépôt "+r.name)
                    }.background(store.selected==r.path ? accent.opacity(0.12):Color.clear,in:RoundedRectangle(cornerRadius:6))
                }
            }}.frame(maxHeight:340)
            Divider()
            HStack(spacing:10){Button{repoPicker=false;store.chooseFolder(scan:false)}label:{Label("Ajouter",systemImage:"plus")};Button{repoPicker=false;store.showClone=true}label:{Label("Cloner",systemImage:"arrow.down.to.line")};Spacer();Menu{Button("Scanner un dossier"){repoPicker=false;store.chooseFolder(scan:true)};Button("Initialiser un dépôt"){repoPicker=false;store.chooseInitFolder()}}label:{Image(systemName:"ellipsis.circle")}.menuStyle(.borderlessButton).frame(width:26)}.buttonStyle(.borderless).disabled(store.busy || store.scanning)
        }.padding(13).frame(width:340)
    }
    func branchDisclosure(_ title:String,icon:String,branches:[GitBranch],expanded:Binding<Bool>,snapshot:GitSnapshot)->some View {
        VStack(alignment:.leading,spacing:2){
            Button{withAnimation(.easeInOut(duration:0.14)){expanded.wrappedValue.toggle()}}label:{
                HStack(spacing:5){Image(systemName:expanded.wrappedValue ? "chevron.down":"chevron.right").font(.system(size:9,weight:.semibold));Image(systemName:icon).font(.caption);Text(title).font(.caption.weight(.semibold));Spacer();Text("\(branches.count)").font(.caption2.monospacedDigit())}.foregroundStyle(.secondary).padding(.vertical,6).padding(.horizontal,5).contentShape(Rectangle())
            }.buttonStyle(.plain)
            if expanded.wrappedValue{ScrollView{LazyVStack(alignment:.leading,spacing:2){ForEach(branches){b in branchRailRow(b,snapshot:snapshot)}}}.frame(maxHeight:.infinity)}
        }
    }
    func branchRailRow(_ b:GitBranch,snapshot:GitSnapshot)->some View{
        let current = !b.remote && snapshot.branch==b.name
        let selected = tab == .branches && selectedBranch==b
        return Button{inspectBranch(b)}label:{
            HStack(spacing:6){Image(systemName:current ? "checkmark.circle.fill":b.remote ? "cloud":"arrow.triangle.branch").font(.caption).foregroundStyle(current ? successColor:.secondary).frame(width:16);Text(b.name).font(.system(size:11,weight:current || selected ? .semibold:.regular,design:.monospaced)).lineLimit(1).truncationMode(.middle);Spacer(minLength:0);if current{Circle().fill(successColor).frame(width:5,height:5)}}
                .padding(.horizontal,6).padding(.vertical,CGFloat(AsternodPreferences.branchPadding(density))).background(selected ? accent.opacity(0.16):current ? accent.opacity(0.06):Color.clear,in:RoundedRectangle(cornerRadius:5)).contentShape(Rectangle())
        }.buttonStyle(.plain).help(b.name).contextMenu{
            Button("Comparer à HEAD"){inspectBranch(b)}
            Button("Comparer deux références…"){openReferenceComparison(right:qualifiedRef(b))}.disabled(!mayOpenAdvanced)
            if !current{Divider();Button("Basculer sur cette branche"){store.switchBranch(b)}.disabled(store.busy);Button("Fusionner dans la branche active"){store.merge(b.name)}.disabled(store.busy);Button("Rebase sur cette branche"){store.rebase(b.name)}.disabled(store.busy);Button("Rebase interactif sur cette branche…"){openInteractiveRebase(base:qualifiedRef(b))}.disabled(!mayPlanRebase)}
        }
    }
    func railUtility(_ kind:WorkspaceTab,count:Int)->some View{
        Button{tab=kind;showDiff=false;focusDiff=false}label:{
            HStack(spacing:8){Image(systemName:kind.icon).foregroundStyle(tab==kind ? accent:.secondary);Text(kind.rawValue).font(.caption.weight(.medium));Spacer();ShortcutKeycap(label:shortcuts.binding(kind == .stash ? .stash:.worktrees).label);Text("\(count)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)}
                .padding(8).background(tab==kind ? accent.opacity(0.12):Color.clear,in:RoundedRectangle(cornerRadius:6)).contentShape(Rectangle())
        }.buttonStyle(.plain).padding(.horizontal,7).padding(.vertical,2)
    }
    func unifiedWorkspace(_ snap:GitSnapshot)->some View{
        ResizableSplit(axis:.horizontal,ratio:$unifiedGraphRatio,hideSecond:focusDiff && showDiff,firstMin:340,secondMin:255,initial:0.65){
            centerPanel(snap)
        } second: {
            rightPanel(snap).background(panelColor.opacity(0.25))
        }
    }
    func centerPanel(_ snap:GitSnapshot)->some View{
        let visible=showDiff && (tab == .changes || tab == .history || tab == .branches)
        return ResizableSplit(axis:.vertical,ratio:$unifiedDiffRatio,hideFirst:focusDiff && visible,hideSecond:!visible,firstMin:175,secondMin:220,initial:0.52){
            GeometryReader{geo in graphPanel(snap,available:geo.size.width)}
        } second: {
            activeDiff(snap)
        }
    }
    @ViewBuilder func activeDiff(_ snap:GitSnapshot)->some View{
        VStack(alignment:.leading,spacing:0){
            HStack(spacing:8){Image(systemName:"doc.text.magnifyingglass").foregroundStyle(accent);Text("Détail du fichier").font(.caption.weight(.semibold));Spacer();Button{withAnimation(.easeInOut(duration:0.15)){showDiff=false;focusDiff=false}}label:{Image(systemName:"xmark").font(.caption.weight(.semibold))}.buttonStyle(.borderless).help("Fermer le détail du fichier")}
                .padding(.horizontal,10).padding(.vertical,7).background(.bar)
            Divider()
            if tab == .changes{workingDiff(snap)}
            else if let f=(tab == .branches ? branchFile:selectedCommitFile){
                HStack(spacing:8){FileKindIcon(kind:f.kind,size:26);VStack(alignment:.leading,spacing:3){Text(URL(fileURLWithPath:f.path).lastPathComponent).font(.subheadline.weight(.semibold)).lineLimit(1);Text(f.oldPath.map{"\($0) → \(f.path)"} ?? f.path).font(.caption2.monospaced()).foregroundStyle(.secondary).lineLimit(1)};Spacer(minLength:3);FocusDiffButton(focused:$focusDiff)}.padding(10)
                Divider()
                let raw=tab == .branches ? branchPreview:commitPreview
                if f.binary{BinaryExplanation(raw:raw,generated:GeneratedArtifact.detect(f.path),kind:f.kind).id(f.id)}else{DiffDisplay(diff:raw,kind:f.kind).id(f.id)}
            }else{ContentUnavailableView("Choisissez un fichier",systemImage:"doc.text.magnifyingglass").frame(maxWidth:.infinity,maxHeight:.infinity)}
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    @ViewBuilder func rightPanel(_ snap:GitSnapshot)->some View{
        VStack(alignment:.leading,spacing:0){
            if tab != .changes{
                HStack{Button{selectWorking()}label:{Label("Modifications locales",systemImage:"square.and.pencil")}.buttonStyle(.borderless).font(.caption.weight(.medium));Spacer();if snap.dirty{Badge(title:"\(snap.files.count)",color:.orange)}}.padding(10).background(.bar)
                Divider()
            }
            switch tab{
            case .changes:workingList(snap)
            case .history:commitSidebar
            case .branches:branchSidebar(snap)
            case .stash:stashSidebar(snap)
            case .worktrees:worktreeSidebar(snap)
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    var commitSidebar:some View{
        VStack(alignment:.leading,spacing:0){
            if let row=selectedHistory,let hash=row.sha{
                VStack(alignment:.leading,spacing:7){
                    HStack{Label("Commit",systemImage:"point.topleft.down.to.point.bottomright.curvepath").font(.caption.weight(.semibold)).foregroundStyle(accent);Spacer();Button{let pb=NSPasteboard.general;pb.clearContents();pb.setString(commitReview?.target ?? hash,forType:.string)}label:{Label(row.shortSHA,systemImage:"doc.on.doc").font(.caption2.monospaced())}.buttonStyle(.borderless).help("Copier le SHA complet")}
                    Text(row.title).font(.system(size:14,weight:.semibold)).lineLimit(3).help(row.title)
                    if let body=commitReview?.messageBody,!body.isEmpty{
                        Text("Description").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        ScrollView{
                            Text(body).font(.caption).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
                        }.frame(maxHeight:90)
                    }
                    Button{openReferenceComparison(left:hash,right:"HEAD")}label:{Label("Comparer avec une autre référence",systemImage:"rectangle.split.2x1").font(.caption)}.buttonStyle(.borderless).disabled(!mayOpenAdvanced)
                    Text(row.author+" · "+row.date).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    if !row.refs.isEmpty{Text(row.refs.joined(separator:" · ")).font(.caption2.monospaced()).foregroundStyle(accent).lineLimit(2)}
                }.padding(11)
                Divider()
                if !commitError.isEmpty{ContentUnavailableView("Commit indisponible",systemImage:"exclamationmark.triangle",description:Text(commitError)).frame(maxWidth:.infinity,maxHeight:.infinity)}
                else if let review=commitReview{reviewSidebar(review,selected:selectedCommitFile){f in showDiff=true;inspectCommitFile(f)}}
                else{ProgressView("Lecture du commit…").frame(maxWidth:.infinity,maxHeight:.infinity)}
            }else{ContentUnavailableView("Détail du commit",systemImage:"doc.text.magnifyingglass",description:Text("Sélectionnez un commit dans l’historique.")).frame(maxWidth:.infinity,maxHeight:.infinity)}
        }
    }
    func branchSidebar(_ snap:GitSnapshot)->some View{
        VStack(alignment:.leading,spacing:0){
            if let b=selectedBranch{
                VStack(alignment:.leading,spacing:8){
                    HStack{Label(b.remote ? "Branche distante":"Branche locale",systemImage:b.remote ? "cloud":"arrow.triangle.branch").font(.caption.weight(.medium)).foregroundStyle(accent);Spacer();if b.name==snap.branch && !b.remote{Badge(title:"ACTIVE",color:successColor)}}
                    Text(b.name).font(.system(size:14,weight:.semibold,design:.monospaced)).lineLimit(2).help(b.name)
                    Text("Comparaison depuis HEAD · \(snap.branch)").font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                    if let review=branchReview{HStack(spacing:6){Badge(title:"+\(review.ahead) commits",color:successColor);Badge(title:"−\(review.behind) commits",color:accent)}}
                    if b.remote || b.name != snap.branch{
                        HStack(spacing:7){Button("Basculer"){store.switchBranch(b)}.buttonStyle(.borderedProminent).disabled(store.busy);Menu("Actions"){Button("Comparer deux références…"){openReferenceComparison(right:qualifiedRef(b))};Button("Rebase sur cette branche"){store.rebase(b.name)};Button("Rebase interactif…"){openInteractiveRebase(base:qualifiedRef(b))}.disabled(!mayPlanRebase);Button("Fusionner cette branche"){store.merge(b.name)}}.disabled(store.busy)}
                    }else{Button("Voir les modifications"){selectWorking()}.buttonStyle(.borderless)}
                }.padding(11)
                Divider()
                if !branchError.isEmpty{ContentUnavailableView("Comparaison indisponible",systemImage:"exclamationmark.triangle",description:Text(branchError)).frame(maxWidth:.infinity,maxHeight:.infinity)}
                else if let review=branchReview{reviewSidebar(review,selected:branchFile){f in showDiff=true;inspectBranchFile(f)}}
                else{ProgressView("Lecture de la branche…").frame(maxWidth:.infinity,maxHeight:.infinity)}
            }else{ContentUnavailableView("Inspecter une branche",systemImage:"arrow.triangle.branch",description:Text("Sélectionnez une branche à gauche.")).frame(maxWidth:.infinity,maxHeight:.infinity)}
        }
    }
    func reviewSidebar(_ review:ReviewResult,selected:ReviewFile?,onSelect:@escaping(ReviewFile)->Void)->some View{
        let kinds=ChangeKind.allCases.filter{k in review.files.contains{$0.kind==k}}
        return VStack(alignment:.leading,spacing:0){
            HStack(spacing:4){Text("\(review.files.count) fichiers").font(.caption.weight(.semibold));Spacer();LineDelta(adds:review.added,deletes:review.deleted);Menu{Button("Tous"){reviewFilter=nil};ForEach(kinds,id:\.self){k in Button(k.plural){reviewFilter=k}}}label:{Image(systemName:"line.3.horizontal.decrease")}.menuStyle(.borderlessButton).frame(width:22).help("Filtrer les fichiers")}.padding(10)
            if review.files.isEmpty{ContentUnavailableView("Aucune différence",systemImage:"checkmark.circle",description:Text("Les deux états contiennent les mêmes fichiers.")).frame(maxWidth:.infinity,maxHeight:.infinity)}
            else{ScrollView{LazyVStack(alignment:.leading,spacing:5){ForEach(kinds.filter{reviewFilter==nil || $0==reviewFilter},id:\.self){k in
                let group=review.files.filter{$0.kind==k}
                HStack{Text(k.plural.uppercased()).font(.caption2.weight(.semibold)).tracking(0.6).foregroundStyle(k.color);Spacer();Text("\(group.count)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)}.padding(.horizontal,7).padding(.top,5)
                ForEach(group){f in Button{onSelect(f)}label:{ReviewFileRow(file:f,selected:selected?.id==f.id && showDiff)}.buttonStyle(.plain).contextMenu{Button("Historique du fichier…"){openFileHistory(f.path,ref:review.target)}}}
            }}.padding(7)}}
        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
    }
    func stashSidebar(_ snap:GitSnapshot)->some View{
        VStack(alignment:.leading,spacing:10){
            HStack{Text("Stash").font(.headline);Spacer();Text("\(snap.stashes.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)}
            TextField("Nom facultatif",text:$stashName).textFieldStyle(.roundedBorder)
            Button{store.stash(stashName)}label:{Label("Mettre de côté",systemImage:"tray.and.arrow.down").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent).disabled(!snap.dirty || store.busy || !snap.operation.isEmpty)
            Divider()
            if snap.stashes.isEmpty{ContentUnavailableView("Aucun stash",systemImage:"tray").frame(maxHeight:.infinity)}
            else{ScrollView{LazyVStack(alignment:.leading,spacing:6){
                Text("Sélectionnez un stash pour examiner les fichiers avant de l’appliquer.").font(.caption2).foregroundStyle(.secondary).padding(.bottom,5)
                ForEach(snap.stashes){st in
                    Button{openStashPreview(st)}label:{
                        HStack(alignment:.top,spacing:9){
                            Image(systemName:"tray.full").foregroundStyle(accent)
                            VStack(alignment:.leading,spacing:4){
                                Text(st.message).font(.caption.weight(.medium)).lineLimit(2)
                                Text(st.ref+" · "+String(st.oid.prefix(7))).font(.caption2.monospaced()).foregroundStyle(.secondary)
                                Text("Aperçu des fichiers").font(.caption2).foregroundStyle(accent)
                            }.frame(maxWidth:.infinity,alignment:.leading)
                            Image(systemName:"chevron.right").font(.caption2).foregroundStyle(.secondary)
                        }.padding(9).background(.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:7)).contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(!mayOpenAdvanced).contextMenu{
                        Button("Afficher l’aperçu…"){openStashPreview(st)}
                        Button("Appliquer"){store.apply(st,pop:false)}.disabled(store.busy || snap.dirty || !snap.operation.isEmpty)
                        Button("Appliquer et retirer (Pop)"){store.apply(st,pop:true)}.disabled(store.busy || snap.dirty || !snap.operation.isEmpty)
                    }
                }
            }}}
        }.padding(11)
    }
    func worktreeSidebar(_ snap:GitSnapshot)->some View{
        VStack(alignment:.leading,spacing:10){Text("Worktrees").font(.headline)
            ScrollView{VStack(alignment:.leading,spacing:10){ForEach(snap.worktrees){w in
                VStack(alignment:.leading,spacing:6){Text(URL(fileURLWithPath:w.path).lastPathComponent).font(.subheadline.weight(.semibold));Text(w.path).font(.caption2).foregroundStyle(.secondary).lineLimit(2);HStack{Text(w.branch).font(.caption.monospaced()).lineLimit(1);Spacer();if w.path==store.selected{Badge(title:"ACTIF",color:accent)}else{Button("Ouvrir"){store.select(w.path)}.disabled(store.busy)}};Divider()}
            }}}
        }.padding(11)
    }


    private func handleNavigationRequest(_ request:WorkspaceNavigationRequest){
        store.navigationRequest=nil
        guard !store.busy,!store.resolutionOpen,store.pending==nil,advancedPanel==nil,!quickOpen,assistantRequest==nil,timelineRequest==nil,!store.showClone,!store.showOnboarding,conflictRequest==nil else{return}
        switch request.action{
        case .palette:quickOpen=true
        case .changes:if store.snapshot != nil{selectWorking()}
        case .graphSearch:if store.snapshot != nil{graphSearchFocus=true}
        case .stash:if store.snapshot != nil{tab = .stash;showDiff=false;focusDiff=false}
        case .worktrees:if store.snapshot != nil{tab = .worktrees;showDiff=false;focusDiff=false}
        case .recovery:openRecovery()
        case .compare:openReferenceComparison()
        case .interactiveRebase:openInteractiveRebase()
        case .addRepo,.cloneRepo,.refresh:break // native commands own these actions
        }
    }
    private var mayOpenAdvanced:Bool{
        !store.busy && !store.resolutionOpen && store.pending==nil && store.selected != nil
    }
    private var mayPlanRebase:Bool{
        guard mayOpenAdvanced,let s=store.snapshot else{return false}
        return s.operation.isEmpty && s.conflicts==0 && !s.dirty && !s.head.isEmpty && s.branch != "HEAD détachée"
    }
    private func qualifiedRef(_ branch:GitBranch)->String{
        (branch.remote ? "refs/remotes/":"refs/heads/")+branch.name
    }
    private func openReferenceComparison(left:String="HEAD",right:String?=nil){
        guard mayOpenAdvanced,let repo=store.selected else{return}
        advancedPanel=AdvancedPanelRequest(repo:repo,kind:.comparison(left,right ?? store.snapshot?.upstream ?? ""))
    }
    private func openInteractiveRebase(base:String?=nil){
        guard mayPlanRebase,let repo=store.selected,let s=store.snapshot else{return}
        advancedPanel=AdvancedPanelRequest(repo:repo,kind:.rebase(s,base))
    }
    private func openStashPreview(_ stash:GitStash){
        guard mayOpenAdvanced,let repo=store.selected else{return}
        advancedPanel=AdvancedPanelRequest(repo:repo,kind:.stash(stash))
    }
    private func canApplyPreview(_ repo:String)->Bool{
        guard mayOpenAdvanced,store.selected==repo,let s=store.snapshot else{return false}
        return !s.dirty && s.operation.isEmpty && s.conflicts==0
    }
    @ViewBuilder private func advancedPanelView(_ request:AdvancedPanelRequest)->some View {
        switch request.kind{
        case .rebase(let snapshot,let base):
            InteractiveRebaseView(repo:request.repo,snapshot:snapshot,initialBase:base,onStart:{advancedAction = .startRebase($0)})
                .tint(accent)
        case .comparison(let left,let right):
            ReferenceComparisonView(repo:request.repo,initialLeft:left,initialRight:right).tint(accent)
        case .stash(let stash):
            StashPreviewView(request:StashPreviewRequest(repo:request.repo,stash:stash),canApply:canApplyPreview(request.repo),onApply:{saved,pop in
                advancedAction = .applyStash(repo:request.repo,stash:saved,pop:pop)
            }).tint(accent)
        }
    }
    private func finishAdvancedPanel(){
        guard let action=advancedAction else{return}
        advancedAction=nil
        switch action{
        case .startRebase(let plan):store.startInteractiveRebase(plan)
        case .applyStash(let repo,let stash,let pop):if canApplyPreview(repo){store.apply(stash,pop:pop)}
        }
    }
    private var quickEntries:[QuickEntry]{
        let snap=store.snapshot
        let available = !store.busy && !store.resolutionOpen && store.pending==nil
        func item(_ c:QuickCommand,_ title:String,_ detail:String,_ icon:String,_ words:String="",_ enabled:Bool=true)->QuickEntry{
            let mapped:ShortcutAction?
            switch c{
            case .changes:mapped = .changes
            case .search:mapped = .graphSearch
            case .compare:mapped = .compare
            case .interactiveRebase:mapped = .interactiveRebase
            case .stashPreview:mapped = .stash
            case .recovery:mapped = .recovery
            case .clone:mapped = .cloneRepo
            default:mapped=nil
            }
            return QuickEntry(target:.command(c),title:title,subtitle:detail,icon:icon,keywords:words,enabled:available && enabled,shortcutLabel:mapped.map{shortcuts.binding($0).label})
        }
        var entries=[
            item(.changes,"Modifications locales","Afficher les fichiers à indexer et le commit","square.and.pencil","working changes commit",snap != nil),
            item(.head,"Afficher HEAD","Dernier commit de la branche active","location.fill","graph historique",snap?.head.isEmpty == false),
            item(.search,"Rechercher un commit","Recherche dans le graphe affiché","magnifyingglass","historique SHA auteur",snap != nil),
            item(.compare,"Comparer deux références","Comparer branches, tags et commits sans changer HEAD","rectangle.split.2x1","diff compare",snap != nil),
            item(.interactiveRebase,"Rebase interactif","Réorganiser les commits avec aperçu et sauvegarde","arrow.triangle.branch","rebase squash fixup drop",mayPlanRebase),
            item(.stashPreview,"Inspecter les stashes","Voir les modifications mises de côté","tray.full","stash diff preview",snap?.stashes.isEmpty==false),
            item(.fetch,"Actualiser les références (Fetch)","Récupère les références distantes, sans modifier les fichiers","arrow.down.circle","sync remote",snap?.remotes.isEmpty == false),
            item(.pull,"Récupérer (Pull)",snap.flatMap{WorkspaceActions.pullUnavailableReason($0,rebase:false)} ?? "Mise à jour fast-forward uniquement","arrow.down.to.line","sync fast forward",snap.map{WorkspaceActions.canPull($0,rebase:false)} ?? false),
            item(.pullRebase,"Récupérer avec rebase",snap.flatMap{WorkspaceActions.pullUnavailableReason($0,rebase:true)} ?? "Réapplique les commits locaux sur la branche suivie","arrow.triangle.branch","pull rebase",snap.map{WorkspaceActions.canPull($0,rebase:true)} ?? false),
            item(.push,"Envoyer (Push)",snap.flatMap{WorkspaceActions.pushUnavailableReason($0)} ?? "Envoie les commits de la branche active","arrow.up.to.line","sync publier",snap.map{WorkspaceActions.canPush($0)} ?? false),
            item(.stash,"Mettre de côté (Stash)","Conserve les modifications localement","tray.and.arrow.down","stash",snap?.dirty == true && snap?.operation.isEmpty == true),
            item(.recovery,"Récupération Git","Consulter le reflog local","clock.arrow.circlepath","reflog undo",snap != nil),
            item(.newBranch,"Nouvelle branche","Créer une branche depuis HEAD","plus","branch",snap?.head.isEmpty == false && snap?.operation.isEmpty == true),
            item(.reveal,"Afficher dans le Finder","Ouvrir le dossier du dépôt","folder","finder",store.selected != nil),
            item(.clone,"Cloner un dépôt","Ajouter un dépôt à partir d’une URL","arrow.down.to.line","clone")
        ]
        for r in store.sortedRepos{
            let summary=store.summaries[r.path]
            let detail=(summary.map{$0.branch+" · "} ?? "")+r.path.replacingOccurrences(of:FileManager.default.homeDirectoryForCurrentUser.path,with:"~")
            entries.append(QuickEntry(target:.repository(r.path),title:r.name,subtitle:detail,icon:store.repositoryOrder.favorites.contains(r.path) ? "star.fill":"folder",keywords:"dépôt repository",enabled:available))
        }
        for b in snap?.branches ?? []{
            entries.append(QuickEntry(target:.branch(b),title:b.name,subtitle:b.remote ? "Branche distante · comparer à HEAD":"Branche locale · comparer à HEAD",icon:b.remote ? "cloud":"arrow.triangle.branch",keywords:"branche branch compare",enabled:available))
        }
        return entries
    }
    private func performQuick(_ target:QuickTarget){
        guard !store.busy,!store.resolutionOpen,store.pending==nil else{return}
        switch target{
        case .repository(let path):store.select(path)
        case .branch(let b):if store.snapshot?.branches.contains(b)==true{inspectBranch(b)}
        case .command(let command):
            switch command{
            case .changes:selectWorking()
            case .head:jumpToHead()
            case .search:graphSearchFocus=true
            case .compare:openReferenceComparison()
            case .interactiveRebase:openInteractiveRebase()
            case .stashPreview:tab = .stash;showDiff=false;focusDiff=false
            case .fetch:if store.snapshot?.remotes.isEmpty==false{store.fetch()}
            case .pull:if let s=store.snapshot,WorkspaceActions.canPull(s,rebase:false){store.pull()}
            case .pullRebase:if let s=store.snapshot,WorkspaceActions.canPull(s,rebase:true){store.pull(rebase:true)}
            case .push:if let s=store.snapshot,WorkspaceActions.canPush(s){store.push()}
            case .stash:if store.snapshot?.dirty==true,store.snapshot?.operation.isEmpty==true{store.stash("")}
            case .recovery:openRecovery()
            case .reveal:if let p=store.selected{NSWorkspace.shared.selectFile(nil,inFileViewerRootedAtPath:p)}
            case .clone:store.showClone=true
            case .newBranch:focusDiff=false;visibility = .all;createBranchOpen=true
            }
        }
    }
    private func jumpToHead(){
        guard let head=store.snapshot?.head,!head.isEmpty else{return}
        if let row=graphResult?.rows.first(where:{$0.id==head}){jumpGraph(to:row.id);inspectCommit(HistoryLine(row.commit,index:0))}
    }
    private func statusLabel(_ s:GitSnapshot)->some View {
        let state=RemoteState(s)
        let color:Color=state == .diverged || state == .detached ? .orange : state == .upToDate ? successColor:.secondary
        let counts=s.upstream.isEmpty ? "" : " · ↑\(s.ahead) ↓\(s.behind)"
        return Label(state.title+counts,systemImage:state.icon)
            .font(.caption2.weight(.medium)).foregroundStyle(color).lineLimit(1)
            .help("Comparaison avec la dernière référence distante connue : "+(s.upstream.isEmpty ? "aucune":s.upstream)+". Fetch actualise cette référence.")
    }
    private var pullHint:String{store.snapshot.flatMap{WorkspaceActions.pullUnavailableReason($0,rebase:true)} ?? "Récupérer les commits distants. Choisis avance rapide ou rebase."}
    private var pushHint:String{store.snapshot.flatMap{WorkspaceActions.pushUnavailableReason($0)} ?? "Envoyer les commits de cette branche ; Git refuse les historiques divergents."}
    private var gitActionsDisabled:Bool{store.busy || store.resolutionOpen || store.snapshot==nil}
    var header:some View {
        HStack(spacing:10){
            VStack(alignment:.leading,spacing:4){
                HStack(spacing:6){Text(store.name).font(.system(size:20,weight:.semibold,design:.rounded)).lineLimit(1);if store.loading{ProgressView().controlSize(.small)}}
                if let snap=store.snapshot{
                    HStack(spacing:6){Image(systemName:"arrow.triangle.branch").foregroundStyle(accent);Text(snap.branch).font(.caption.monospaced()).lineLimit(1);if !snap.head.isEmpty{Text(String(snap.head.prefix(8))).font(.caption2.monospaced()).foregroundStyle(.secondary)}}
                    statusLabel(snap)
                }
            }.frame(minWidth:140,alignment:.leading)
            Spacer(minLength:4)
            Button{quickOpen=true}label:{HStack(spacing:5){Image(systemName:"magnifyingglass");Text(shortcuts.binding(.palette).enabled ? shortcuts.binding(.palette).label:"Actions").font(.caption.monospaced())}}.buttonStyle(.bordered).help("Actions rapides, dépôts et branches · "+shortcuts.binding(.palette).label).disabled(store.busy || store.resolutionOpen)
            Button{store.refresh()}label:{Image(systemName:"arrow.clockwise")}.help("Actualiser l’état local "+shortcuts.binding(.refresh).label+" (sans contacter le distant)").disabled(store.busy || store.loading)
            Divider().frame(height:25)
            Button{store.fetch()}label:{Label("Fetch",systemImage:"arrow.down.circle")}.disabled(gitActionsDisabled || store.snapshot?.remotes.isEmpty != false).help("Actualiser les références distantes, sans changer tes fichiers.")
            Menu{
                Button("Pull · avance rapide uniquement"){store.pull()}.disabled(store.snapshot.map{!WorkspaceActions.canPull($0,rebase:false)} ?? true)
                Button("Pull avec rebase…"){store.pull(rebase:true)}.disabled(store.snapshot.map{!WorkspaceActions.canPull($0,rebase:true)} ?? true)
            }label:{Label("Pull",systemImage:"arrow.down.to.line")}.disabled(gitActionsDisabled || !(store.snapshot.map{WorkspaceActions.canPull($0,rebase:true)} ?? false)).help(pullHint)
            Button{store.push()}label:{Label(store.snapshot.map{RemoteState($0) == .unpublished} == true ? "Publier":"Push",systemImage:"arrow.up.to.line")}.buttonStyle(.borderedProminent).disabled(gitActionsDisabled || !(store.snapshot.map{WorkspaceActions.canPush($0)} ?? false)).help(pushHint)
            Menu{
                Button("Comparer deux références…"){openReferenceComparison()}.disabled(!mayOpenAdvanced)
                Button("Rebase interactif…"){openInteractiveRebase()}.disabled(!mayPlanRebase)
                Divider()
                Button("Push forcé protégé (avec lease)…"){store.push(force:true)}.disabled(gitActionsDisabled || !(store.snapshot.map{WorkspaceActions.canLease($0)} ?? false))
                Divider()
                Button("Cloner un dépôt…"){store.showClone=true}
                Button("Initialiser un dépôt…"){store.chooseInitFolder()}
                Divider()
                Button("Afficher dans Finder"){if let p=store.selected{NSWorkspace.shared.selectFile(nil,inFileViewerRootedAtPath:p)}}
            }label:{Image(systemName:"ellipsis.circle")}.menuStyle(.borderlessButton).frame(width:30).disabled(store.busy)
        }.controlSize(.regular).padding(.horizontal,15).padding(.vertical,10).background(.bar)
    }
    func fileRow(_ f:GitFile, staged:Bool, stat:ReviewStat?)->some View {
        let raw=staged ? String(f.code.prefix(1)):String(f.code.suffix(1))
        let kind:ChangeKind=f.conflict ? .conflict:f.untracked ? .untracked:ChangeKind(raw)
        let isSelected=file?.path==f.path && (f.conflict || diffStaged==staged)
        return HStack(spacing:8){
            Button{file=f;diffStaged=staged;showDiff=true;loadDiff(f)}label:{
                HStack(spacing:8){FileKindIcon(kind:kind,size:27)
                    VStack(alignment:.leading,spacing:3){Text(URL(fileURLWithPath:f.path).lastPathComponent).font(.system(size:12,weight:.semibold)).lineLimit(1);let dir=(f.path as NSString).deletingLastPathComponent;if let old=f.oldPath{Text("\(old) →").font(.caption2).foregroundStyle(kind.color).lineLimit(1).truncationMode(.middle)}else if !dir.isEmpty{Text(dir).font(.caption2).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)}}
                    Spacer(minLength:2);VStack(alignment:.trailing,spacing:3){Text(f.untracked && GeneratedArtifact.detect(f.path) != nil ? "Cache local":kind.title).font(.caption2.weight(.medium)).foregroundStyle(f.untracked && GeneratedArtifact.detect(f.path) != nil ? .secondary:kind.color);if let stat{LineDelta(adds:stat.adds,deletes:stat.deletes,binary:stat.binary)}}}
                .contentShape(Rectangle())
            }.buttonStyle(.plain)
            Button{if staged{store.unstage(f)}else{store.stage(f)}}label:{Image(systemName:staged ? "minus.circle":"plus.circle").font(.system(size:16)).foregroundStyle(staged ? .secondary:accent)}.buttonStyle(.plain).help(f.conflict ? "Indexer la résolution":staged ? "Désindexer":"Indexer").disabled(store.busy)
        }.padding(.horizontal,9).padding(.vertical,CGFloat(AsternodPreferences.rowPadding(density))).background(isSelected ? accent.opacity(0.12):Color.clear,in:RoundedRectangle(cornerRadius:7)).contextMenu{
            if f.conflict{Button("Résoudre le conflit…"){openConflict(f)}.disabled(store.busy)}
            Button("Ouvrir dans l’éditeur"){if let repo=store.selected{AsternodEditor.open(URL(fileURLWithPath:repo).appendingPathComponent(f.path),preferred:editor)}}
            Button("Afficher dans le Finder"){if let repo=store.selected{NSWorkspace.shared.selectFile(URL(fileURLWithPath:repo).appendingPathComponent(f.path).path,inFileViewerRootedAtPath:repo)}}
            if !f.untracked{Button("Historique du fichier…"){openFileHistory(f.oldPath ?? f.path,ref:"HEAD")}}
            Divider()
            if GitDiscard.canDiscard(f,mode:.working){Button(f.untracked ? "Mettre à la Corbeille…" : "Abandonner les modifications non indexées…",role:.destructive){store.discardFile(f,mode:.working)}.disabled(store.busy || store.snapshot?.operation.isEmpty != true)}
            if GitDiscard.canDiscard(f,mode:.all){Button("Abandonner toutes les modifications…",role:.destructive){store.discardFile(f,mode:.all)}.disabled(store.busy || store.snapshot?.operation.isEmpty != true)}
        }
    }
    func fileGroup(_ title:String,files:[GitFile],staged:Bool,color:Color,stats:[String:ReviewStat]=[:])->some View{
        VStack(alignment:.leading,spacing:3){
            HStack{Circle().fill(color).frame(width:6,height:6);Text(title).font(.caption.weight(.semibold));Spacer();Text("\(files.count)").font(.caption2.monospaced()).foregroundStyle(.secondary)}.padding(.horizontal,8).padding(.vertical,6)
            ForEach(files){f in fileRow(f,staged:staged,stat:stats[f.path])}
        }
    }
    private var commitMessageFields:some View{
        VStack(alignment:.leading,spacing:5){
            HStack{Text("Titre").font(.caption.weight(.semibold));Spacer();Text("\(commitText.count) car.").font(.caption2.monospacedDigit()).foregroundStyle(commitText.count>72 ? Color.orange:Color.secondary)}
            TextField("Résumer les changements…",text:$commitText).textFieldStyle(.roundedBorder)
            Text("Description (facultative)").font(.caption.weight(.medium)).foregroundStyle(.secondary)
            TextEditor(text:$commitBody).font(.body).scrollContentBackground(.hidden).padding(5).frame(height:58).background(.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:8)).overlay(RoundedRectangle(cornerRadius:8).strokeBorder(.primary.opacity(0.09))).overlay(alignment:.topLeading){if commitBody.isEmpty{Text("Préciser le quoi et le pourquoi…").font(.caption).foregroundStyle(.tertiary).padding(9).allowsHitTesting(false)}}
        }
    }
    @ViewBuilder func workingList(_ s:GitSnapshot)->some View {
        let allStaged=s.files.filter(\.staged)
        let visible=s.files.filter{f in workingFilter.isEmpty || f.path.localizedCaseInsensitiveContains(workingFilter) || f.oldPath?.localizedCaseInsensitiveContains(workingFilter)==true}
        let staged=visible.filter(\.staged)
        let generated=generatedGroup ? visible.filter{$0.untracked && GeneratedArtifact.detect($0.path) != nil}:[]
        let unstaged=visible.filter{$0.unstaged && !$0.conflict && !generated.contains($0)}
        let conflicts=visible.filter(\.conflict)
        let stagedStats=GitReview.parseStats(s.stagedNumstat)
        let workingStats=GitReview.parseStats(s.workingNumstat)
            VStack(alignment:.leading,spacing:0){
                HStack{VStack(alignment:.leading,spacing:3){Text("Modifications locales").font(.headline);Text("\(s.files.count) fichier(s) · \(allStaged.count) indexé(s)").font(.caption).foregroundStyle(.secondary)};Spacer();Button{store.stageAll()}label:{Label("Tout indexer",systemImage:"plus.square.on.square").font(.caption.weight(.medium))}.buttonStyle(.borderless).disabled(s.files.isEmpty || store.busy || s.conflicts>0)}.padding(11)
                if !s.files.isEmpty{
                    HStack(spacing:7){
                        Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                        TextField("Filtrer les fichiers…",text:$workingFilter).textFieldStyle(.plain).font(.caption)
                        if !workingFilter.isEmpty{Text("\(visible.count)/\(s.files.count)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary);Button{workingFilter=""}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain).foregroundStyle(.secondary)}
                    }.padding(7).background(.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:7)).padding(.horizontal,11).padding(.bottom,8)
                }
                Divider()
                if s.files.isEmpty {ContentUnavailableView("Aucune modification",systemImage:"checkmark.circle",description:Text("Votre arbre de travail est propre.")).frame(maxHeight:.infinity)}
                else if visible.isEmpty{ContentUnavailableView.search(text:workingFilter).frame(maxHeight:.infinity)}
                else{ScrollView{LazyVStack(alignment:.leading,spacing:12){if !conflicts.isEmpty{fileGroup("EN CONFLIT",files:conflicts,staged:false,color:.red)};if !unstaged.isEmpty{fileGroup("À AJOUTER AU COMMIT",files:unstaged,staged:false,color:.orange,stats:workingStats)};if !staged.isEmpty{fileGroup("PRÊTS POUR LE COMMIT",files:staged,staged:true,color:successColor,stats:stagedStats)};if !generated.isEmpty{VStack(alignment:.leading,spacing:4){fileGroup("GÉNÉRÉS AUTOMATIQUEMENT",files:generated,staged:false,color:.secondary);Text("Caches locaux · généralement à ignorer ou à mettre à la Corbeille.").font(.caption2).foregroundStyle(.secondary).padding(.horizontal,8)} }}.padding(7)}}
                Divider()
                VStack(alignment:.leading,spacing:9){HStack{Text("Commit").font(.headline);Spacer();Button{if let repo=store.selected{assistantRequest=CommitAssistantRequest(repo:repo)}}label:{Image(systemName:"sparkles")}.buttonStyle(.borderless).help("Proposer un message de commit avec l’IA").disabled(store.busy || allStaged.isEmpty || !s.operation.isEmpty || s.conflicts>0);Badge(title:"\(allStaged.count) indexé(s)",color:successColor)}
                    commitMessageFields
                    Button{store.commit(CommitMessage(title:commitText,body:commitBody))}label:{HStack{Image(systemName:"checkmark.circle");Text("Créer le commit");Spacer();Text("\(allStaged.count) fichier(s)").font(.caption)}}.buttonStyle(.borderedProminent).controlSize(.large).disabled(store.busy || !CommitMessage(title:commitText,body:commitBody).isValid || allStaged.isEmpty || !s.operation.isEmpty || s.conflicts>0)
                    Text(workingFilter.isEmpty ? "Seuls les fichiers indexés seront inclus.":"Le filtre est visuel : tous les fichiers indexés seront inclus.").font(.caption2).foregroundStyle(.secondary)
                }.padding(11).background(.bar)
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    @ViewBuilder func workingDiff(_ s:GitSnapshot)->some View {
            VStack(alignment:.leading,spacing:0){
                if let f=file {
                    HStack(spacing:10){VStack(alignment:.leading,spacing:3){Text(URL(fileURLWithPath:f.path).lastPathComponent).font(.headline).lineLimit(1);Text(f.path).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)};Spacer();FocusDiffButton(focused:$focusDiff);if !f.conflict && f.oldPath==nil && s.operation.isEmpty{Menu{if GitDiscard.canDiscard(f,mode:.working){Button(f.untracked ? "Mettre à la Corbeille…" : "Abandonner les modifications non indexées…",role:.destructive){store.discardFile(f,mode:.working)}};if GitDiscard.canDiscard(f,mode:.all){Button("Abandonner toutes les modifications…",role:.destructive){store.discardFile(f,mode:.all)}}}label:{Label(f.untracked ? "Corbeille":"Abandonner",systemImage:"trash").font(.caption.weight(.medium)).foregroundStyle(.red)}.menuStyle(.borderlessButton).fixedSize().disabled(store.busy)};if f.conflict{Button("Résoudre le conflit…"){openConflict(f)}.buttonStyle(.borderedProminent).disabled(store.busy)}else{Button{if let repo=store.selected{AsternodEditor.open(URL(fileURLWithPath:repo).appendingPathComponent(f.path),preferred:editor)}}label:{Image(systemName:"arrow.up.right.square")}.help("Ouvrir dans l’éditeur configuré");Menu{Button("Modifications locales"){diffStaged=false;loadDiff(f)};Button("Modifications indexées"){diffStaged=true;loadDiff(f)}}label:{Label(diffStaged ? "Indexé":"Local",systemImage:"arrow.left.arrow.right")}.menuStyle(.borderlessButton).fixedSize().disabled(f.untracked)}}.padding(14)
                    HStack(spacing:6){Image(systemName:f.untracked ? "doc.badge.plus":diffStaged ? "checkmark.circle.fill":"pencil.circle").foregroundStyle(diffStaged ? successColor:.secondary);Text(f.untracked ? "Nouveau fichier local · absent du prochain commit":diffStaged ? "Changements déjà inclus dans le prochain commit":"Changements locaux non inclus dans le prochain commit").font(.caption.weight(.medium)).foregroundStyle(.secondary);Spacer()}.padding(.horizontal,14).padding(.bottom,9)
                    if f.conflict{HStack{Image(systemName:"exclamationmark.triangle");Text("Choisissez les modifications à conserver dans l’éditeur de conflits, puis indexez le résultat.").font(.caption);Spacer()}.foregroundStyle(.orange).padding(10).background(Color.orange.opacity(0.1))}
                    Divider();if !f.conflict && !f.untracked && f.oldPath==nil && s.operation.isEmpty,let patch=try? PartialPatch.parse(diff){PartialReviewPanel(patch:patch,raw:diff,staged:diffStaged,isBusy:store.busy){selection,action in store.applyPartial(file:f,raw:diff,selected:selection,action:action)}.id(f.path+"-"+String(diffStaged))}else{DiffDisplay(diff:diff,generated:GeneratedArtifact.detect(f.path),kind:f.untracked ? .untracked:ChangeKind(diffStaged ? String(f.code.prefix(1)):String(f.code.suffix(1))))}
                }else{VStack(spacing:13){Image(systemName:"doc.text.magnifyingglass").font(.system(size:42,weight:.ultraLight)).foregroundStyle(accent.opacity(0.65));Text("Inspecter les changements").font(.title3.weight(.semibold));Text("Sélectionnez un fichier à droite pour comparer\nles modifications ligne par ligne.").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)}.frame(maxWidth:.infinity,maxHeight:.infinity)}
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    func loadDiff(_ f:GitFile){
        guard let repo=store.selected else{return};let token=UUID();selectionToken=token;let stage=diffStaged;let key=repo+"|"+f.path+"|"+String(stage);if lastDiffKey != key{lastDiffKey=key;diff="Chargement…"}
        Task {let output=await Task.detached(priority:.utility){() -> String in
            var args=["--literal-pathspecs","diff","--no-ext-diff","--no-textconv","--color=never"]
            if stage{args.append("--cached")}
            if f.untracked && !stage{args += ["--no-index","--","/dev/null",f.path]}else{args += ["--",f.path]; if let old=f.oldPath{args.append(old)}}
            let r=Git.read(repo,args)
            let t=String(r.text.prefix(120_000));return t.isEmpty ? "Aucune différence pour cette sélection.":t+(r.text.count>120_000 ? "\n… aperçu tronqué":"")
        }.value
        if selectionToken==token,store.selected==repo,diff != output {diff=output}}
    }
    func inspectBranch(_ branch:GitBranch){
        guard let repo=store.selected else{return};tab = .branches;showDiff=false;reviewFilter=nil;selectedBranch=branch;branchReview=nil;branchError="";branchFile=nil;branchPreview="";let token=UUID();branchToken=token
        Task{let result=await Task.detached(priority:.utility){Result{try GitReview.branch(repo,branch)}}.value
            guard branchToken==token,store.selected==repo else{return}
            switch result{case .success(let review):branchReview=review;if graphResult?.rows.contains(where:{$0.id==review.target}) == true{jumpGraph(to:review.target)};if let first=ChangeKind.allCases.compactMap({k in review.files.first(where:{$0.kind==k})}).first{if autoOpenReview && tab == .branches && selectedBranch==branch{showDiff=true};inspectBranchFile(first)}
            case .failure(let e):branchError=e.localizedDescription}
        }
    }
    func inspectBranchFile(_ file:ReviewFile){
        guard let repo=store.selected,let review=branchReview else{return};branchFile=file;branchPreview="Chargement…";let token=UUID();branchToken=token
        Task{let result=await Task.detached(priority:.utility){Result{try GitReview.file(repo,review:review,file:file,branch:true)}}.value
            guard branchToken==token,store.selected==repo else{return}
            switch result{case .success(let out):branchPreview=out.isEmpty ? "Aucun diff textuel.":String(out.prefix(150_000))+(out.count>150_000 ? "\n… aperçu tronqué":"")
            case .failure(let e):branchPreview=e.localizedDescription}
        }
    }
    func openConflict(_ f:GitFile){if let repo=store.selected,let s=store.snapshot{conflictVisibility=visibility;store.resolutionOpen=true;conflictRequest=ConflictEditorRequest(repo:repo,path:f.path,files:s.files.filter(\.conflict).map(\.path));visibility = .detailOnly}}
    func closeConflict(){conflictRequest=nil;store.resolutionOpen=false;visibility=conflictVisibility}
    func openRecovery(){if let repo=store.selected{timelineRequest=TimelineRequest(repo:repo,kind:.reflog)}}
    func openFileHistory(_ path:String,ref:String){if let repo=store.selected{timelineRequest=TimelineRequest(repo:repo,kind:.file(path:path,ref:ref))}}
    func jumpGraph(to target:String){graphTarget=target;graphJump=UUID()}
    func selectWorking(){tab = .changes;focusDiff=false;showDiff=false;jumpGraph(to:"working-tree")}
    var graphMatches:[GraphRow]{
        let query=graphSearch.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !query.isEmpty else{return []}
        return (graphResult?.rows ?? []).filter{r in
            ([r.commit.hash,r.commit.subject,r.commit.author]+r.commit.refs)
                .contains(where:{$0.localizedCaseInsensitiveContains(query)})
        }
    }
    func selectGraphMatch(_ delta:Int){
        let matches=graphMatches;guard !matches.isEmpty else{return}
        graphCursor=graphCursor<0 ? (delta<0 ? matches.count-1:0) : (graphCursor+delta+matches.count)%matches.count
        let row=matches[graphCursor];jumpGraph(to:row.id);inspectCommit(HistoryLine(row.commit,index:graphCursor))
    }
    func reloadGraph(){
        guard let repo=store.selected else{return}
        let token=UUID();graphToken=token;graphLoading=true;graphError=""
        let all=graphAll,limit=graphLimit
        Task{let result=await Task.detached(priority:.utility){Result{try GitGraph.load(repo,all:all,limit:limit)}}.value
            guard graphToken==token,store.selected==repo else{return}
            graphLoading=false
            switch result{
            case .success(let graph):
                graphResult=graph
                if let existing=selectedCommit,let row=graph.rows.first(where:{$0.id==existing}){selectedHistory=HistoryLine(row.commit,index:0)}
                else if tab == .history,let row=graph.rows.first{inspectCommit(HistoryLine(row.commit,index:0))}
                else{selectedHistory=nil;selectedCommit=nil;commitReview=nil}
                if !graphSearch.isEmpty && tab == .history{graphCursor = -1}
            case .failure(let e):graphError=e.localizedDescription
            }
        }
    }
    func graphRef(_ ref:String)->some View {
        let local=ref.hasPrefix("HEAD"),tag=ref.hasPrefix("tag: "),remote=store.snapshot?.branches.contains(where:{$0.remote && $0.name==ref}) == true || (ref.hasPrefix("origin/") && !local)
        let color:Color=local ? successColor:tag ? .orange:remote ? .secondary:accent
        return Label(ref.replacingOccurrences(of:"HEAD -> ",with:"").replacingOccurrences(of:"tag: ",with:""),systemImage:local ? "location.fill":tag ? "tag.fill":remote ? "cloud":"arrow.triangle.branch")
            .font(.system(size:10,weight:.medium,design:.monospaced)).foregroundStyle(color).lineLimit(1).padding(.horizontal,6).padding(.vertical,3).background(color.opacity(0.12),in:RoundedRectangle(cornerRadius:5)).help(ref)
    }
    func graphCommitRow(_ row:GraphRow,width:CGFloat,step:CGFloat,matched:Bool,wide:Bool)->some View {
        let line=HistoryLine(row.commit,index:0),selected=tab == .history && selectedCommit==row.id || tab == .branches && branchReview?.target==row.id
        return Button{inspectCommit(line)}label:{
            HStack(spacing:10){
                TopologyGraph(row:row,width:width,step:step,rowHeight:graphRowHeight)
                VStack(alignment:.leading,spacing:4){
                    HStack(spacing:5){if row.commit.isMerge{Image(systemName:"arrow.triangle.merge").font(.caption2).foregroundStyle(.secondary)};Text(line.title).font(.system(size:12,weight:selected ? .semibold:.medium)).lineLimit(1)}
                    if graphShowRefs && !line.refs.isEmpty{HStack(spacing:4){ForEach(Array(line.refs.prefix(4)),id:\.self){graphRef($0)};if line.refs.count>4{Text("+\(line.refs.count-4)").font(.caption2).foregroundStyle(.secondary).help(line.refs.joined(separator:"\n"))}}}
                }.frame(maxWidth:.infinity,alignment:.leading).help(line.title+"\n"+line.author+" · "+line.shortSHA)
                if wide && graphShowAuthor{Text(line.author).font(.caption).foregroundStyle(.secondary).lineLimit(1).frame(width:100,alignment:.leading)}
                if graphShowDate{Text(line.date).font(.caption2).foregroundStyle(.secondary).lineLimit(1).frame(width:65,alignment:.leading)}
                if wide && graphShowSHA{Text(line.shortSHA).font(.caption.monospaced()).foregroundStyle(selected ? accent:.secondary).frame(width:76,alignment:.trailing)}
            }.padding(.trailing,12).frame(height:graphRowHeight).contentShape(Rectangle()).background(selected ? accent.opacity(0.12):matched ? Color.orange.opacity(0.08):Color.clear)
                .overlay(alignment:.leading){if selected{Rectangle().fill(accent).frame(width:3)}}
                .overlay(alignment:.bottom){Rectangle().fill(Color.primary.opacity(0.055)).frame(height:1).padding(.leading,width)}
        }.buttonStyle(.plain).contextMenu{
            Button("Comparer avec HEAD…"){openReferenceComparison(left:row.id,right:"HEAD")}.disabled(!mayOpenAdvanced)
            Button("Rebase interactif depuis ce commit…"){openInteractiveRebase(base:row.id)}.disabled(!mayPlanRebase || row.id==store.snapshot?.head)
            Divider()
            Button("Copier le SHA"){let pb=NSPasteboard.general;pb.clearContents();pb.setString(row.id,forType:.string)}
        }
    }
    func graphPanel(_ s:GitSnapshot,available:CGFloat)->some View{
        let rows=graphResult?.rows ?? []
        let columns=graphResult?.columns ?? 1
        let wide=available>720
        let graphWidth=min(available*0.32,min(230,max(54,CGFloat(columns)*12+22)*graphLaneScale))
        let step=min(17,max(1.7,(graphWidth-26)/CGFloat(max(columns-1,1))))
        let matches=Set(graphMatches.map(\.id))
        return VStack(alignment:.leading,spacing:0){
                HStack(spacing:10){
                    VStack(alignment:.leading,spacing:3){Text("Historique").font(.headline);Text("\(rows.count) commits\(graphResult?.hasMore == true ? " affichés" : "") · \(columns) voie\(columns>1 ? "s":"")").font(.caption).foregroundStyle(.secondary)}
                    Spacer(minLength:6)
                    Button{openReferenceComparison()}label:{Image(systemName:"rectangle.split.2x1")}.buttonStyle(.borderless).help("Comparer deux références Git · "+shortcuts.binding(.compare).label).disabled(!mayOpenAdvanced)
                    Button{openInteractiveRebase()}label:{Image(systemName:"arrow.triangle.branch")}.buttonStyle(.borderless).help("Rebase interactif · "+shortcuts.binding(.interactiveRebase).label).disabled(!mayPlanRebase)
                    Button{jumpToHead()}label:{Label("HEAD",systemImage:"location").font(.caption)}.buttonStyle(.borderless).help("Aller au commit de la branche active").disabled(s.head.isEmpty)
                    Menu{Picker("Périmètre",selection:$graphAll){Text("Toutes les branches").tag(true);Text("Branche active").tag(false)}}label:{Label(graphAll ? "Toutes":"Active",systemImage:"line.3.horizontal.decrease")}.menuStyle(.borderlessButton).fixedSize()
                    Menu{Picker("Espacement des voies",selection:$graphLaneScale){Text("Compact").tag(0.75);Text("Normal").tag(1.0);Text("Large").tag(1.35)}}label:{Image(systemName:"slider.horizontal.3")}.menuStyle(.borderlessButton).frame(width:30).help("Espacement du graphe")
                    Button{reloadGraph()}label:{Image(systemName:"arrow.clockwise")}.buttonStyle(.borderless).help("Actualiser le graphe")
                }.padding(.horizontal,13).padding(.vertical,9)
                HStack(spacing:8){
                    Button{graphSearchFocus=true}label:{Image(systemName:"magnifyingglass").foregroundStyle(.secondary)}.buttonStyle(.plain).help("Rechercher un commit · "+shortcuts.binding(.graphSearch).label)
                    TextField("Rechercher un commit, une branche, un SHA…",text:$graphSearch).textFieldStyle(.plain).focused($graphSearchFocus).onSubmit{selectGraphMatch(0)}
                    if !graphSearch.isEmpty{Text(matches.isEmpty ? "Aucun résultat":graphCursor<0 ? "\(matches.count) résultat(s)":"\(graphCursor+1) / \(matches.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary);Button{selectGraphMatch(-1)}label:{Image(systemName:"chevron.up")}.buttonStyle(.borderless).disabled(matches.isEmpty);Button{selectGraphMatch(1)}label:{Image(systemName:"chevron.down")}.buttonStyle(.borderless).disabled(matches.isEmpty);Button{graphSearch=""}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain).foregroundStyle(.secondary)}
                }.padding(7).background(.primary.opacity(0.06),in:RoundedRectangle(cornerRadius:7)).padding(.horizontal,12).padding(.bottom,8)
                HStack(spacing:10){Text("GRAPHE").frame(width:graphWidth,alignment:.center);Text("COMMIT").frame(maxWidth:.infinity,alignment:.leading);if wide && graphShowAuthor{Text("AUTEUR").frame(width:100,alignment:.leading)};if graphShowDate{Text("DATE").frame(width:65,alignment:.leading)};if wide && graphShowSHA{Text("SHA").frame(width:76,alignment:.trailing)}}.font(.system(size:9,weight:.semibold)).tracking(0.55).foregroundStyle(.secondary).padding(.trailing,12).padding(.vertical,6).background(.primary.opacity(0.045))
                Divider()
                if !graphError.isEmpty{ContentUnavailableView("Historique indisponible",systemImage:"exclamationmark.triangle",description:Text(graphError)).frame(maxWidth:.infinity,maxHeight:.infinity)}
                else if graphLoading && rows.isEmpty{ProgressView("Lecture du graphe…").frame(maxWidth:.infinity,maxHeight:.infinity)}
                else if rows.isEmpty{ContentUnavailableView("Aucun commit",systemImage:"point.topleft.down.to.point.bottomright.curvepath").frame(maxWidth:.infinity,maxHeight:.infinity)}
                else{ScrollViewReader{proxy in ScrollView{
                    LazyVStack(alignment:.leading,spacing:0){
                        Button{selectWorking()}label:{HStack(spacing:10){Image(systemName:s.dirty ? "circle.dashed":"checkmark.circle").foregroundStyle(s.dirty ? .orange:successColor).frame(width:graphWidth);VStack(alignment:.leading,spacing:3){Text(s.dirty ? "Modifications en cours":"Arbre de travail").font(.system(size:12,weight:.semibold));Text(s.dirty ? "\(s.files.count) fichier(s) · \(s.files.filter(\.staged).count) indexé(s)":"Aucune modification locale").font(.caption2).foregroundStyle(.secondary)};Spacer();Image(systemName:"chevron.right").foregroundStyle(.secondary)}.padding(.trailing,12).frame(height:42).background(tab == .changes ? accent.opacity(0.13):Color.primary.opacity(0.035))}.buttonStyle(.plain).id("working-tree")
                        ForEach(rows){row in graphCommitRow(row,width:graphWidth,step:step,matched:matches.contains(row.id),wide:wide).id(row.id)}
                        if graphResult?.hasMore==true{HStack{Spacer();Button(graphLoading ? "Chargement…":graphLimit>=5000 ? "Limite de 5 000 commits":"Afficher \(pageSize) commits de plus"){graphLimit=AsternodPreferences.nextPage(graphLimit,page:pageSize);reloadGraph()}.buttonStyle(.bordered).disabled(graphLoading || graphLimit>=5000);Spacer()}.padding(12)}
                    }
                }.onChange(of:graphJump){_,_ in if let target=graphTarget{withAnimation(.easeInOut(duration:0.2)){proxy.scrollTo(target,anchor:target=="working-tree" ? .top:.center)}}}}}
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
        .onAppear{if graphResult==nil && !graphLoading{graphLimit=pageSize;reloadGraph()}}
    }
    func inspectCommit(_ row:HistoryLine){
        guard let repo=store.selected,let id=row.sha else{return};tab = .history;showDiff=false;reviewFilter=nil;selectedCommit=id;selectedHistory=row;commitReview=nil;commitError="";selectedCommitFile=nil;commitPreview="";let token=UUID();historyToken=token
        Task{let result=await Task.detached(priority:.utility){Result{try GitReview.commit(repo,id)}}.value
            guard historyToken==token,store.selected==repo else{return}
            switch result{case .success(let review):commitReview=review;if let first=ChangeKind.allCases.compactMap({k in review.files.first(where:{$0.kind==k})}).first{if autoOpenReview && tab == .history && selectedCommit==id{showDiff=true};inspectCommitFile(first)}
            case .failure(let e):commitError=e.localizedDescription}
        }
    }
    func inspectCommitFile(_ file:ReviewFile){
        guard let repo=store.selected,let review=commitReview else{return};selectedCommitFile=file;commitPreview="Chargement…";let token=UUID();historyToken=token
        Task{let result=await Task.detached(priority:.utility){Result{try GitReview.file(repo,review:review,file:file,branch:false)}}.value
            guard historyToken==token,store.selected==repo else{return}
            switch result{case .success(let out):commitPreview=out.isEmpty ? "Aucun diff textuel.":String(out.prefix(150_000))+(out.count>150_000 ? "\n… aperçu tronqué":"")
            case .failure(let e):commitPreview=e.localizedDescription}
        }
    }
    func stashes(_ s:GitSnapshot)->some View{VStack(alignment:.leading,spacing:12){HStack{TextField("Nom du stash (facultatif)",text:$stashName).textFieldStyle(.roundedBorder);Button{store.stash(stashName)}label:{Label("Stash des modifications",systemImage:"tray.and.arrow.down")}.buttonStyle(.borderedProminent).disabled(!s.dirty || store.busy)}.padding(16);if s.stashes.isEmpty {ContentUnavailableView("Aucun stash",systemImage:"tray",description:Text("Les modifications mises de côté apparaîtront ici.")).frame(maxHeight:.infinity)}else{List(s.stashes){st in HStack{VStack(alignment:.leading){Text(st.ref).font(.system(.subheadline,design:.monospaced));Text(st.message).font(.caption).foregroundStyle(.secondary)};Spacer();Button("Appliquer"){store.apply(st,pop:false)};Button("Appliquer et retirer"){store.apply(st,pop:true)}}.padding(.vertical,6).disabled(store.busy)}}}}
    func worktrees(_ s:GitSnapshot)->some View{List(s.worktrees){w in HStack{Image(systemName:"folder.badge.gearshape").foregroundStyle(accent);VStack(alignment:.leading,spacing:4){Text(URL(fileURLWithPath:w.path).lastPathComponent).font(.headline);Text(w.path).lineLimit(1).truncationMode(.middle).font(.caption).foregroundStyle(.secondary);Text(w.branch).font(.caption.monospaced())};Spacer();if w.path==store.selected{Badge(title:"ACTIF",color:accent)}else{Button("Ouvrir"){store.select(w.path)}.disabled(store.busy)}}.padding(.vertical,6)}}
    var footer:some View{VStack(alignment:.leading,spacing:0){HStack{if store.busy{ProgressView().controlSize(.small)}else{Circle().fill(store.failed ? Color.red:accent).frame(width:7,height:7)};Text(store.message.isEmpty ? "État local · aucune opération automatique":store.message).font(.caption).lineLimit(1).foregroundStyle(store.failed ? Color.red:.secondary);Spacer();Button{settingsTab="shortcuts";openSettings()}label:{Label("Raccourcis",systemImage:"keyboard").font(.caption)}.buttonStyle(.borderless).foregroundStyle(.secondary).help("Consulter et personnaliser les raccourcis");if let date=store.refreshed{Text(date,style:.time).font(.caption).foregroundStyle(.secondary)};if !store.result.isEmpty{Button(logVisible ? "Masquer":"Détails"){logVisible.toggle()}.buttonStyle(.borderless)}}.padding(.horizontal,16).padding(.vertical,9);if (logVisible || store.failed) && !store.result.isEmpty{ScrollView{Text(store.result).font(.system(size:11,design:.monospaced)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading).padding(10)}.frame(maxHeight:120).background(Color.primary.opacity(0.04))}}}
}

struct MenuPanel:View{
    @AppStorage("gitlaneTheme") private var theme="system"
    @ObservedObject var store:Workspace
    @Environment(\.openWindow) private var openWindow
    var body:some View{VStack(alignment:.leading,spacing:13){
        HStack(spacing:9){LaneMark(size:32);VStack(alignment:.leading,spacing:1){Text("Asternod").font(.system(size:17,weight:.semibold,design:.rounded));Text("Dépôts locaux").font(.caption2).foregroundStyle(.secondary)};Spacer();Button{store.refresh()}label:{Image(systemName:"arrow.clockwise")}.buttonStyle(.borderless)}
        Divider()
        Picker("Dépôt",selection:$store.selected){Text("Sélectionner…").tag(String?.none);ForEach(store.repos){r in Text(r.name).tag(Optional(r.path))}}.disabled(store.busy || store.resolutionOpen)
        if let s=store.snapshot{HStack{Label(s.branch,systemImage:"arrow.triangle.branch").font(.system(.subheadline,design:.monospaced)).lineLimit(1);Spacer();Badge(title:"↑\(s.ahead) ↓\(s.behind)",color:accent)};HStack{Badge(title:"\(s.files.count) modifié(s)",color:s.dirty ? .orange:successColor);Badge(title:"\(s.files.filter(\.staged).count) indexé(s)",color:.secondary);Spacer()};if !s.operation.isEmpty || s.conflicts>0{Label(s.operation.isEmpty ? "Conflits à résoudre":"\(s.operation) en cours",systemImage:"exclamationmark.triangle").foregroundStyle(.orange).font(.caption)}
            HStack(spacing:8){Button{store.fetch()}label:{Label("Fetch",systemImage:"arrow.clockwise").frame(maxWidth:.infinity)};Button{store.pull()}label:{Label("Pull",systemImage:"arrow.down").frame(maxWidth:.infinity)};Button{store.push()}label:{Label("Push",systemImage:"arrow.up").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent)}.controlSize(.large).disabled(store.busy)
            HStack{Menu("Branches"){ForEach(s.branches.filter{!$0.remote && $0.name != s.branch}){b in Button(b.name){store.switchBranch(b)}}}.disabled(store.busy);Button("Stash"){store.stash("")}.disabled(store.busy || !s.dirty);Button("Commit…"){openWindow(id:"workspace");NSApp.activate(ignoringOtherApps:true)}}
        }else{Text("Sélectionnez un dépôt local.").foregroundStyle(.secondary).font(.caption)}
        Divider()
        Button{openWindow(id:"workspace");NSApp.activate(ignoringOtherApps:true)}label:{Label("Ouvrir Asternod",systemImage:"rectangle.on.rectangle").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent).controlSize(.large)
        HStack{Button("Ajouter"){store.chooseFolder(scan:false)}.buttonStyle(.borderless);Button("Cloner"){openWindow(id:"workspace");NSApp.activate(ignoringOtherApps:true);store.showClone=true}.buttonStyle(.borderless);Spacer();SettingsLink{Label("Réglages",systemImage:"gearshape")}.buttonStyle(.borderless);Button("Quitter"){NSApp.terminate(nil)}.buttonStyle(.borderless).disabled(store.busy)}
        if !store.message.isEmpty{Text(store.message).font(.caption).lineLimit(2).foregroundStyle(store.failed ? Color.red:.secondary)}
    }.padding(17).frame(width:370).tint(accent).preferredColorScheme(theme=="light" ? .light:theme=="dark" ? .dark:nil).onAppear{if !store.busy{store.refresh()}}}
}
struct AsternodCommands:Commands{
    @ObservedObject var store:Workspace
    @Environment(\.openWindow) private var openWindow
    @AppStorage(ShortcutConfiguration.storageKey) private var shortcutData=""
    private var shortcuts:ShortcutConfiguration{ShortcutConfiguration(raw:shortcutData)}
    private func navigationButton(_ action:ShortcutAction,enabled:Bool=true)->some View {
        Button(action.title){
            openWindow(id:"workspace");NSApp.activate(ignoringOtherApps:true);store.requestNavigation(action)
        }.keyboardShortcut(shortcuts.binding(action).keyboardShortcut)
            .disabled(!enabled || store.busy || store.resolutionOpen || store.pending != nil)
    }
    var body:some Commands{
        CommandMenu("Dépôt"){
            Button("Ouvrir Asternod"){openWindow(id:"workspace");NSApp.activate(ignoringOtherApps:true)}
            Button("Assistant de configuration…"){openWindow(id:"workspace");NSApp.activate(ignoringOtherApps:true);store.showOnboarding=true}.disabled(store.busy || store.resolutionOpen)
            Divider()
            Button("Ajouter un dépôt…"){openWindow(id:"workspace");store.chooseFolder(scan:false)}.keyboardShortcut(shortcuts.binding(.addRepo).keyboardShortcut).disabled(store.busy)
            Button("Cloner un dépôt…"){openWindow(id:"workspace");NSApp.activate(ignoringOtherApps:true);store.showClone=true}.keyboardShortcut(shortcuts.binding(.cloneRepo).keyboardShortcut).disabled(store.busy)
            Button("Initialiser un dépôt…"){openWindow(id:"workspace");store.chooseInitFolder()}.disabled(store.busy)
            Button("Scanner un dossier…"){openWindow(id:"workspace");store.chooseFolder(scan:true)}.disabled(store.busy)
        }
        CommandMenu("Navigation"){
            navigationButton(.palette)
            Divider()
            navigationButton(.changes,enabled:store.snapshot != nil)
            navigationButton(.graphSearch,enabled:store.snapshot != nil)
            navigationButton(.stash,enabled:store.snapshot != nil)
            navigationButton(.worktrees,enabled:store.snapshot != nil)
            navigationButton(.recovery,enabled:store.snapshot != nil)
            Divider()
            navigationButton(.compare,enabled:store.snapshot != nil)
            navigationButton(.interactiveRebase,enabled:store.snapshot.map{!$0.dirty && $0.operation.isEmpty && $0.conflicts==0 && !$0.head.isEmpty && $0.branch != "HEAD détachée"} ?? false)
        }
        CommandMenu("Git"){
            Button("Actualiser l’état local"){store.refresh()}.keyboardShortcut(shortcuts.binding(.refresh).keyboardShortcut).disabled(store.loading || store.busy)
            Divider()
            Button("Fetch"){store.fetch()}.disabled(store.busy || store.resolutionOpen || store.snapshot==nil)
            Button("Pull (fast-forward)"){store.pull()}.disabled(store.busy || store.resolutionOpen || store.snapshot==nil)
            Button("Pull avec rebase"){store.pull(rebase:true)}.disabled(store.busy || store.resolutionOpen || store.snapshot==nil)
            Button("Push"){store.push()}.disabled(store.busy || store.resolutionOpen || store.snapshot==nil)
            Divider()
            Button("Mettre de côté (stash)"){store.stash("")}.disabled(store.busy || store.resolutionOpen || store.snapshot?.dirty != true)
        }
        CommandGroup(replacing:.appTermination){
            Button("Quitter Asternod"){NSApp.terminate(nil)}.keyboardShortcut("q",modifiers:.command).disabled(store.busy)
        }
    }
}
@main struct AsternodApp:App{
    static let statusIcon:NSImage = {let image=NSImage(size:NSSize(width:19,height:19),flipped:false){_ in
        NSColor.black.setStroke();NSColor.black.setFill();let points:[NSPoint]=[NSPoint(x:9.5,y:9),NSPoint(x:9.5,y:16),NSPoint(x:16,y:11.5),NSPoint(x:13.6,y:3),NSPoint(x:5.4,y:3),NSPoint(x:3,y:11.5)];let p=NSBezierPath();p.lineWidth=1.2;p.lineCapStyle = .round;for tip in points.dropFirst(){p.move(to:points[0]);p.line(to:tip)};p.stroke();for (i,tip) in points.enumerated(){let r:CGFloat=i==0 ? 1.65:1.35;NSBezierPath(ovalIn:NSRect(x:tip.x-r,y:tip.y-r,width:r*2,height:r*2)).fill()};return true};image.isTemplate=true;image.accessibilityDescription="Asternod";return image}()
    @StateObject private var store=Workspace()
    @AppStorage("arborMenuBarExtra") private var menuBarExtra=true
    var body:some Scene{
        Window("Asternod",id:"workspace"){WorkspaceView(store:store)}.defaultSize(width:1230,height:780).commands{AsternodCommands(store:store)}
        Settings{AsternodSettings(store:store)}
        MenuBarExtra(isInserted:$menuBarExtra){MenuPanel(store:store)}label:{Image(nsImage:Self.statusIcon)}.menuBarExtraStyle(.window)
    }
}
