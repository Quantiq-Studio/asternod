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
        let formatter=RelativeDateTimeFormatter();formatter.locale=L10n.locale;formatter.unitsStyle = .short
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
    @AppStorage(L10n.storageKey) private var interfaceLanguage=InterfaceLanguage.french
    var body:some View{let _ = interfaceLanguage;ZStack{RoundedRectangle(cornerRadius:7).fill(kind.color.opacity(0.12));Image(systemName:kind.symbol).foregroundStyle(kind.color).font(.system(size:size*0.55,weight:.medium))}.frame(width:size,height:size).accessibilityLabel(kind.title)}
}
struct LineDelta:View {
    let adds:Int?;let deletes:Int?;var binary:Bool=false
    var body:some View{if binary{Text(L10n.text("Binaire", "Binary")).font(.caption2).foregroundStyle(.secondary)}else if adds != nil || deletes != nil{HStack(spacing:6){if let a=adds,a>0{Text("+\(a)").foregroundStyle(successColor)};if let d=deletes,d>0{Text("−\(d)").foregroundStyle(.red)}}.font(.caption2.monospaced().weight(.medium))}}
}
struct BinaryExplanation:View{
    let raw:String;var generated:GeneratedArtifact?=nil;var kind:ChangeKind?=nil
    @State private var details=false
    var body:some View{
        ScrollView{VStack(alignment:.leading,spacing:15){
            HStack(alignment:.top,spacing:14){
                Image(systemName:generated == nil ? "doc.zipper":"gearshape.2.fill").font(.system(size:26,weight:.medium)).foregroundStyle(accent).frame(width:52,height:52).background(accent.opacity(0.10),in:RoundedRectangle(cornerRadius:12))
                VStack(alignment:.leading,spacing:6){Text(generated?.title ?? L10n.text("Fichier binaire", "Binary file")).font(.title3.weight(.semibold));Text(generated?.explanation ?? L10n.text("Ce fichier contient des données non textuelles. Git détecte qu’il a changé, mais ne peut pas afficher ses différences ligne par ligne.", "This file contains non-text data. Git detects changes but cannot show a line-by-line diff.")).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}
            }
            if let kind{Label(kind == .untracked ? L10n.text("Nouveau fichier local · pas dans le dépôt", "New local file · not in repository"):kind == .added ? L10n.text("Nouveau fichier", "New file"):kind == .deleted ? L10n.text("Fichier supprimé", "Deleted file"):L10n.text("Fichier différent", "Changed file"),systemImage:kind.symbol).foregroundStyle(kind.color).font(.subheadline.weight(.medium))}
            if generated != nil{Label(L10n.text("En règle générale, ne pas inclure ce fichier dans un commit.", "Generally, do not include this file in a commit."),systemImage:"info.circle").font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}
            if !raw.isEmpty{DisclosureGroup(L10n.text("Détails techniques Git", "Git technical details"),isExpanded:$details){Text(raw).font(.system(size:11,design:.monospaced)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading).padding(10)}.font(.caption.weight(.medium))}
        }.frame(maxWidth:510,alignment:.leading).padding(22).frame(maxWidth:.infinity,alignment:.topLeading)}
    }
}
struct DiffLegend:View{
    let adds:Int;let removes:Int
    var body:some View{HStack(spacing:12){Label(L10n.text("\(adds) ajoutée\(adds == 1 ? "":"s")", "\(adds) added"),systemImage:"plus.circle.fill").foregroundStyle(successColor);Label(L10n.text("\(removes) supprimée\(removes == 1 ? "":"s")", "\(removes) removed"),systemImage:"minus.circle.fill").foregroundStyle(.red)}.font(.caption.weight(.medium))}
}
/// A tiny first-responder bridge: Copy is a native edit-menu action even when
/// the visible rows are SwiftUI buttons. It never captures typing elsewhere.
private struct ReviewCopyFocus:NSViewRepresentable {
    let request:Int
    let canCopy:Bool
    let onCopy:()->Void
    let onClear:()->Void
    final class Responder:NSView,NSUserInterfaceValidations {
        var request=0
        var canCopy=false
        var onCopy:(()->Void)?
        var onClear:(()->Void)?
        override var acceptsFirstResponder:Bool{true}
        @objc func copy(_ sender:Any?){if canCopy{onCopy?()}}
        func validateUserInterfaceItem(_ item:NSValidatedUserInterfaceItem)->Bool {
            item.action == #selector(copy(_:)) && canCopy
        }
        override func keyDown(with event:NSEvent){
            if event.keyCode==53{onClear?();return}
            super.keyDown(with:event)
        }
    }
    func makeNSView(context:Context)->Responder {
        let v=Responder();v.request=request;return v
    }
    func updateNSView(_ v:Responder,context:Context){
        v.canCopy=canCopy;v.onCopy=onCopy;v.onClear=onClear
        guard v.request != request else{return}
        v.request=request
        DispatchQueue.main.async{[weak v] in
            guard let v,v.request==request else{return}
            v.window?.makeFirstResponder(v)
        }
    }
}
struct DiffDisplay:View {
    let diff:String
    var generated:GeneratedArtifact?=nil
    var kind:ChangeKind?=nil
    @AppStorage("diffSideBySide") private var split=false
    @AppStorage("diffFontSize") private var codeSize=11.0
    @AppStorage("diffLineNumbers") private var lineNumbers=true
    @AppStorage(L10n.storageKey) private var interfaceLanguage=InterfaceLanguage.french
    @State private var prepared:ReviewDiffPresentation?
    @State private var selection=ReviewLineSelection()
    @State private var copied=false
    @State private var focusRequest=0
    private var preparationKey:ReviewDiffPresentation.Key{ReviewDiffPresentation.Key(raw:diff,sideBySide:split)}
    var body:some View{
        let _ = interfaceLanguage
        Group{
            if let prepared,prepared.key==preparationKey{rendered(prepared)}
            else{ProgressView().frame(maxWidth:.infinity,maxHeight:.infinity)}
        }.task(id:preparationKey){
            let key=preparationKey,previous=prepared
            let worker=Task.detached(priority:.utility){ReviewDiffPresentation.prepare(key,reusing:previous)}
            let result=await worker.value
            if !Task.isCancelled{prepared=result}
        }.onChange(of:diff){_,_ in selection.clear();copied=false}
    }
    private func copy(_ text:String){
        // Empty source lines are valid clipboard selections.
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text,forType:.string)
        copied=true
    }
    private func choose(_ line:ReviewDiffLine,scope:ReviewSelectionScope,data:ReviewDiffPresentation){
        let modifiers=(NSApp.currentEvent?.modifierFlags ?? []).union(NSEvent.modifierFlags)
        // Each row has an explicit selection mark; a normal click toggles it
        // too, so selecting multiple lines never depends on holding a key.
        selection.click(line.id,in:data.lines,scope:scope,extend:modifiers.contains(.shift),toggle:modifiers.contains(.command) || !modifiers.contains(.shift))
        copied=false
        focusRequest &+= 1
    }
    private func select(_ lines:[ReviewDiffLine]){
        selection.replace(with:lines)
        copied=false
        focusRequest &+= 1
    }
    private func copySelection(_ data:ReviewDiffPresentation,markers:Bool=false,ids:Set<Int>?=nil){
        copy(selection.copyText(from:data.lines,withMarkers:markers,only:ids))
    }
    @ViewBuilder private func rowActions(_ line:ReviewDiffLine,data:ReviewDiffPresentation)->some View {
        let ids=selection.ids.contains(line.id) ? selection.ids:[line.id]
        Button(L10n.text("Copier le code", "Copy code")){copySelection(data,ids:ids)}
        Button(L10n.text("Copier avec + / −", "Copy with + / −")){copySelection(data,markers:true,ids:ids)}
        Divider()
        Button(L10n.text("Copier le diff affiché", "Copy displayed diff")){copy(diff)}
        Button(L10n.text("Sélectionner toutes les modifications", "Select all changes")){select(data.lines.filter{$0.addition || $0.deletion})}
        Button(L10n.text("Effacer la sélection", "Clear selection")){selection.clear();copied=false}.disabled(selection.ids.isEmpty)
    }
    private func actionBar(_ data:ReviewDiffPresentation)->some View{
        HStack(spacing:8){
            Image(systemName:selection.ids.isEmpty ? "cursorarrow.click.2":"checkmark.square.fill").foregroundStyle(selection.ids.isEmpty ? Color.secondary:accent)
            Text(selection.ids.isEmpty ? L10n.text("Cliquer pour sélectionner", "Click to select lines"):L10n.text("\(selection.ids.count) sélectionnée(s)", "\(selection.ids.count) selected"))
                .font(.caption.weight(.medium)).lineLimit(1)
                .help(L10n.text("Clic : ajouter/retirer une ligne · ⇧ clic : plage. En côte à côte, ⇧ sélectionne dans une colonne.", "Click: add/remove a line · Shift-click: range. In side-by-side mode, Shift selects within one column."))
            Spacer(minLength:2)
            if !selection.ids.isEmpty{
                Button{selection.clear();copied=false}label:{Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary)}
                    .buttonStyle(.borderless).iconHelp(L10n.text("Effacer la sélection", "Clear selection"))
            }
            Menu {
                Button(L10n.text("Toutes les modifications", "All changes")){select(data.lines.filter{$0.addition || $0.deletion})}
                Button(L10n.text("Tous les ajouts", "All additions")){select(data.lines.filter(\.addition))}.disabled(data.additions==0)
                Button(L10n.text("Toutes les suppressions", "All deletions")){select(data.lines.filter(\.deletion))}.disabled(data.deletions==0)
                Button(L10n.text("Toutes les lignes affichées", "All displayed lines")){select(data.lines)}
                Divider()
                Button(L10n.text("Effacer la sélection", "Clear selection")){selection.clear();copied=false}.disabled(selection.ids.isEmpty)
            } label:{Image(systemName:"checklist")}
                .menuStyle(.borderlessButton).fixedSize().iconHelp(L10n.text("Options de sélection", "Selection options"))
            Menu {
                Button(L10n.text("Copier le code sélectionné (⌘C)", "Copy selected code (⌘C)")){copySelection(data)}.disabled(selection.ids.isEmpty)
                Button(L10n.text("Copier la sélection avec + / −", "Copy selection with + / −")){copySelection(data,markers:true)}.disabled(selection.ids.isEmpty)
                Divider()
                Button(L10n.text("Copier tous les ajouts", "Copy all additions")){copySelection(data,ids:Set(data.lines.filter(\.addition).map(\.id)))}.disabled(data.additions==0)
                Button(L10n.text("Copier toutes les suppressions", "Copy all deletions")){copySelection(data,ids:Set(data.lines.filter(\.deletion).map(\.id)))}.disabled(data.deletions==0)
                Button(L10n.text("Copier le diff affiché", "Copy displayed diff")){copy(diff)}
            }label:{Label(copied ? L10n.text("Copié", "Copied"):L10n.text("Copier", "Copy"),systemImage:copied ? "checkmark":"doc.on.doc").font(.caption.weight(.medium))}
                .menuStyle(.borderlessButton).fixedSize().help(L10n.text("Copier le code ou les différences", "Copy code or diff"))
        }.padding(.horizontal,9).padding(.vertical,6).background(.bar)
    }
    private func rendered(_ data:ReviewDiffPresentation)->some View{
        VStack(spacing:0){
            if data.binary{BinaryExplanation(raw:diff,generated:generated,kind:kind)}else{
                if data.hasTextChanges{
                    HStack{
                        DiffLegend(adds:data.additions,removes:data.deletions)
                        Spacer(minLength:3)
                        Picker(L10n.text("Affichage", "Display"),selection:$split){
                            Text(L10n.text("Unifié", "Unified")).tag(false)
                            Text(L10n.text("Côte à côte", "Side by side")).tag(true)
                        }.labelsHidden().pickerStyle(.segmented).frame(width:190)
                    }.padding(.horizontal,9).padding(.vertical,6)
                    Divider()
                    actionBar(data)
                    Divider()
                }else if !diff.isEmpty{
                    HStack{Spacer();Button{copy(diff)}label:{Label(copied ? L10n.text("Copié", "Copied"):L10n.text("Copier le diff affiché", "Copy displayed diff"),systemImage:"doc.on.doc")}.buttonStyle(.borderless).font(.caption)}.padding(7);Divider()
                }
                if data.key.sideBySide && data.hasTextChanges{splitRows(data)}
                else{unifiedRows(data)}
            }
        }
        .background(alignment:.topLeading){
            ReviewCopyFocus(request:focusRequest,canCopy:!selection.ids.isEmpty,onCopy:{copySelection(data)},onClear:{selection.clear();copied=false})
                .frame(width:1,height:1).allowsHitTesting(false).accessibilityHidden(true)
        }
    }
    private func splitRows(_ data:ReviewDiffPresentation)->some View{
        GeometryReader{geo in ScrollView{
            let width=max(125,(geo.size.width-1)/2)
            LazyVStack(alignment:.leading,spacing:0){
                HStack(spacing:1){Text(L10n.text("AVANT", "BEFORE")).frame(width:width,alignment:.leading).foregroundStyle(.red);Text(L10n.text("APRÈS", "AFTER")).frame(width:width,alignment:.leading).foregroundStyle(successColor)}.font(.caption2.weight(.semibold)).padding(.vertical,6).background(.bar)
                ForEach(data.pairs){r in
                    if let header=r.header{Text(header.isEmpty ? " ":header).font(.system(size:10,design:.monospaced)).foregroundStyle(header.hasPrefix("@@") ? accent:.secondary).padding(.horizontal,8).padding(.vertical,4).frame(maxWidth:.infinity,alignment:.leading).background(accent.opacity(header.hasPrefix("@@") ? 0.06:0))}
                    else{HStack(alignment:.top,spacing:1){diffCell(r.left,left:true,width:width,data:data);diffCell(r.right,left:false,width:width,data:data)}.background(Color.primary.opacity(0.07))}
                }
            }
        }}
    }
    private func unifiedRows(_ data:ReviewDiffPresentation)->some View{
        GeometryReader{geo in ScrollView([.vertical,.horizontal]){
            LazyVStack(alignment:.leading,spacing:0){ForEach(data.lines){l in
                if l.selectable{
                    Button{choose(l,scope:.unified,data:data)}label:{unifiedLine(l,width:geo.size.width)}
                        .buttonStyle(.plain)
                        .accessibilityValue(selection.ids.contains(l.id) ? L10n.text("Sélectionnée", "Selected"):L10n.text("Non sélectionnée", "Not selected"))
                        .contextMenu{rowActions(l,data:data)}
                }else{unifiedLine(l,width:geo.size.width).textSelection(.enabled)}
            }}.frame(minWidth:geo.size.width,alignment:.leading).padding(.vertical,8)
        }}
    }
    private func unifiedLine(_ l:ReviewDiffLine,width:CGFloat)->some View{
        let added=l.addition,removed=l.deletion,hunk=l.text.hasPrefix("@@")
        let chosen=selection.ids.contains(l.id)
        return HStack(spacing:0){
            selectionMark(chosen,available:l.selectable)
            if lineNumbers && (l.selectable || hunk){Text(l.old).frame(width:36,alignment:.trailing);Text(l.new).frame(width:36,alignment:.trailing)}
            else{Color.clear.frame(width:6,height:1)}
            Text(l.text.isEmpty ? " ":l.text).foregroundStyle(added ? successColor:removed ? Color.red:hunk ? accent:.primary).padding(.leading,11).frame(minWidth:300,alignment:.leading).fixedSize(horizontal:true,vertical:false)
            Spacer(minLength:12)
        }.font(.system(size:CGFloat(AsternodPreferences.fontSize(codeSize)),design:.monospaced)).foregroundStyle(.secondary)
            .frame(minWidth:width,alignment:.leading).padding(.vertical,2)
            .background(chosen ? accent.opacity(0.20):added ? successColor.opacity(0.10):removed ? Color.red.opacity(0.09):hunk ? accent.opacity(0.07):Color.clear)
            .contentShape(Rectangle())
    }
    private func selectionMark(_ selected:Bool,available:Bool)->some View{
        Group{if available{Image(systemName:selected ? "checkmark.circle.fill":"circle").font(.system(size:10)).foregroundStyle(selected ? accent:Color.secondary.opacity(0.36))}else{Color.clear}}
            .frame(width:20,height:12).accessibilityHidden(true)
    }
    @ViewBuilder private func diffCell(_ l:ReviewDiffLine?,left:Bool,width:CGFloat,data:ReviewDiffPresentation)->some View{
        if let l,l.selectable{
            Button{choose(l,scope:left ? .before:.after,data:data)}label:{cellContent(l,left:left,width:width)}
                .buttonStyle(.plain).accessibilityValue(selection.ids.contains(l.id) ? L10n.text("Sélectionnée", "Selected"):L10n.text("Non sélectionnée", "Not selected"))
                .contextMenu{rowActions(l,data:data)}
        }else{cellContent(l,left:left,width:width)}
    }
    private func cellContent(_ l:ReviewDiffLine?,left:Bool,width:CGFloat)->some View {
        let changed=l?.addition == true || l?.deletion == true
        let color:Color=left ? .red:successColor
        let chosen=l.map{selection.ids.contains($0.id)} ?? false
        return HStack(alignment:.top,spacing:5){
            selectionMark(chosen,available:l?.selectable == true)
            if lineNumbers{Text(left ? l?.old ?? "":l?.new ?? "").font(.caption2.monospaced()).foregroundStyle(.secondary).frame(width:28,alignment:.trailing)}
            Text(l.map{String($0.text.dropFirst())} ?? " ").font(.system(size:CGFloat(AsternodPreferences.fontSize(codeSize)),design:.monospaced)).foregroundStyle(changed ? color:.primary).frame(maxWidth:.infinity,alignment:.leading).fixedSize(horizontal:false,vertical:true)
        }.padding(.vertical,3).padding(.trailing,5).frame(width:width,alignment:.leading).background(chosen ? accent.opacity(0.20):l==nil ? panelColor:changed ? color.opacity(0.09):panelColor).contentShape(Rectangle())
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
                ScrollView(.horizontal,showsIndicators:false){HStack(spacing:7){Button{filter=nil}label:{Text(L10n.text("Tous \(review.files.count)", "All \(review.files.count)")).font(.caption.weight(.semibold)).padding(.horizontal,8).padding(.vertical,5).background(filter==nil ? accent.opacity(0.16):Color.primary.opacity(0.045),in:Capsule()).foregroundStyle(filter==nil ? accent:.secondary)}.buttonStyle(.plain)
                ForEach(kinds,id:\.self){k in Button{filter=filter==k ? nil:k;if let filter,selected?.kind != filter,let first=review.files.first(where:{$0.kind==filter}){onSelect(first)}}label:{HStack(spacing:4){Image(systemName:k.symbol);Text(k.plural);Text("\(review.files.filter{$0.kind==k}.count)")}.font(.caption.weight(.medium)).padding(.horizontal,7).padding(.vertical,5).foregroundStyle(k.color).background(k.color.opacity(filter==k ? 0.22:0.09),in:Capsule())}.buttonStyle(.plain).help(k.plural)}
                }};Spacer(minLength:4);LineDelta(adds:review.added,deletes:review.deleted)
            }.padding(.horizontal,12).padding(.vertical,7).background(.bar)
            Divider()
            if review.files.isEmpty{ContentUnavailableView(L10n.text("Aucun fichier différent", "No changed files"),systemImage:"checkmark.circle",description:Text(L10n.text("Les deux états contiennent les mêmes fichiers.", "Both states contain the same files."))).frame(maxWidth:.infinity,maxHeight:.infinity)}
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
                        else {DiffDisplay(diff:preview,kind:f.kind).id((review.base ?? "")+review.target+f.id)}
                    }else{VStack(spacing:8){Image(systemName:"doc.text.magnifyingglass").font(.system(size:30,weight:.ultraLight)).foregroundStyle(accent);Text(L10n.text("Choisissez un fichier", "Choose a file")).font(.headline);Text(L10n.text("Inspectez les lignes ajoutées et supprimées.", "Inspect added and deleted lines.")).font(.caption).foregroundStyle(.secondary)}.frame(maxWidth:.infinity,maxHeight:.infinity)}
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
                Image(systemName:"checkmark.square").foregroundStyle(accent);Text(L10n.text("Choisir les lignes", "Choose lines")).font(.caption.weight(.semibold))
                Spacer();Text(L10n.text("\(selected.count) / \(patch.selectable.count) lignes", "\(selected.count) / \(patch.selectable.count) lines")).font(.caption.monospaced()).foregroundStyle(.secondary)
                Picker("Mode",selection:$compare){Text(L10n.text("Sélection", "Selection")).tag(false);Text(L10n.text("Comparer", "Compare")).tag(true)}.labelsHidden().pickerStyle(.segmented).frame(width:150)
            }.padding(.horizontal,10).padding(.vertical,7)
            if !compare{HStack{DiffLegend(adds:patch.hunks.flatMap(\.lines).filter{$0.kind == .added}.count,removes:patch.hunks.flatMap(\.lines).filter{$0.kind == .removed}.count);Spacer();if lineNumbers{Text(L10n.text("Ancienne → nouvelle ligne", "Old → new line")).font(.caption2).foregroundStyle(.secondary)}}.padding(.horizontal,10).padding(.bottom,6)}
            Divider()
            if compare {DiffDisplay(diff:raw)}
            else{GeometryReader{geo in ScrollView([.vertical,.horizontal]){LazyVStack(alignment:.leading,spacing:0){ForEach(patch.hunks){h in
                let all=h.selectable.isSubset(of:selected)
                HStack(spacing:8){Button{toggleHunk(h)}label:{Image(systemName:all ? "checkmark.square.fill":"square").foregroundStyle(all ? accent:.secondary)}.buttonStyle(.plain).iconHelp(all ? L10n.text("Désélectionner toutes les lignes du bloc", "Deselect all lines in block"):L10n.text("Sélectionner toutes les lignes du bloc", "Select all lines in block"))
                    Text(L10n.text("Bloc \(hunksIndex(h)) · lignes \(h.newStart)–\(max(h.newStart,h.newStart+h.newCount-1))", "Block \(hunksIndex(h)) · lines \(h.newStart)–\(max(h.newStart,h.newStart+h.newCount-1))")).font(.caption2.weight(.medium)).foregroundStyle(accent).help(h.title);Spacer(minLength:12)
                    Button(staged ? L10n.text("Désindexer le bloc", "Unstage block"):L10n.text("Indexer le bloc", "Stage block")){onAction(h.selectable,staged ? .unstage:.stage)}.buttonStyle(.bordered).controlSize(.small).disabled(isBusy)
                }.frame(minWidth:max(0,geo.size.width-18),alignment:.leading).padding(.horizontal,9).padding(.vertical,6).background(accent.opacity(0.08))
                ForEach(h.lines){l in
                    let chosen=selected.contains(l.id),color:Color=l.kind == .added ? successColor:l.kind == .removed ? .red:.secondary
                    HStack(spacing:0){Group{if l.changed{Button{toggle(l.id)}label:{Image(systemName:chosen ? "checkmark.square.fill":"square").foregroundStyle(chosen ? accent:color)}.buttonStyle(.plain).iconHelp(chosen ? L10n.text("Désélectionner la ligne", "Deselect line"):L10n.text("Sélectionner la ligne", "Select line"))}else{Color.clear.frame(width:12,height:12)}}.frame(width:31)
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
                Button(selected == patch.selectable ? L10n.text("Tout désélectionner", "Deselect all"):L10n.text("Tout sélectionner", "Select all")){selected = selected == patch.selectable ? []:patch.selectable}.buttonStyle(.borderless)
                Spacer(minLength:4)
                if !staged {Button(L10n.text("Écarter…", "Discard…"),role:.destructive){onAction(selected,.discard)}.disabled(selected.isEmpty || isBusy).help(L10n.text("Supprime définitivement les changements sélectionnés du fichier de travail après confirmation", "Permanently discards selected working file changes after confirmation"))}
                Button{onAction(selected,staged ? .unstage:.stage)}label:{Label(staged ? L10n.text("Désindexer \(selected.count) ligne(s)", "Unstage \(selected.count) line(s)"):L10n.text("Indexer \(selected.count) ligne(s)", "Stage \(selected.count) line(s)"),systemImage:staged ? "minus.circle":"plus.circle")}.buttonStyle(.borderedProminent).disabled(selected.isEmpty || isBusy)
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
        .help(L10n.text("Glisser pour redimensionner · double-clic pour réinitialiser", "Drag to resize · double-click to reset"))
        .accessibilityLabel(L10n.text("Redimensionner les panneaux", "Resize panes"))
        .accessibilityValue("\(Int(ratio*100)) %")
        .accessibilityAdjustableAction{direction in
            let step=direction == .increment ? 0.05:-0.05
            ratio=max(0.15,min(0.85,ratio+step))
        }
    }
}
struct FocusDiffButton:View{
    @Binding var focused:Bool
    var body:some View{Button{withAnimation(.easeInOut(duration:0.14)){focused.toggle()}}label:{Label(focused ? L10n.text("Réduire", "Minimize"):"Agrandir",systemImage:focused ? "arrow.down.right.and.arrow.up.left":"arrow.up.left.and.arrow.down.right").font(.caption.weight(.medium))}.buttonStyle(.borderless).help(focused ? L10n.text("Rétablir les panneaux", "Restore panes"): L10n.text("Agrandir le fichier sur toute la fenêtre", "Expand file to full window"))}
}
struct RepoSummary:Equatable,Sendable {let branch:String;let changes:Int;let ahead:Int;let behind:Int}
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
    @Published var selected:String? { didSet { if selected != oldValue { if let selected{repositoryOrder.visit(selected);saveRepositoryOrder()};UserDefaults.standard.set(selected,forKey:"selectedRepo"); revision+=1;loading=false;snapshot=nil;message="";result="";failed=false;if let selected,let detail=accessRecovery.blocked[selected]{showAccessFailure(detail,repo:selected)}else{refresh()} } } }
    @Published var snapshot:GitSnapshot?
    @Published var busy=false
    @Published var resolutionOpen=false
    private var resolutionCompletion:((Bool,String)->Void)?
    @Published var loading=false
    @Published var message=""
    @Published var completedCommitID:UUID?
    @Published var result=""
    @Published var failed=false
    @Published var pending:Pending?
    @Published var refreshed:Date?
    @Published var scanning=false
    @Published private(set) var accessRecovery=RepositoryAccessRecovery()
    @Published private(set) var authorizingRepository=false
    var accessDiagnostic:String?{selected.flatMap{accessRecovery.blocked[$0]}}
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
    var name:String { selected.map{URL(fileURLWithPath:$0).lastPathComponent} ?? L10n.text("Aucun dépôt", "No repository") }
    var sortedRepos:[RepoEntry]{repositoryOrder.ordered(repos.map(\.path)).map{RepoEntry(path:$0)}}
    func requestNavigation(_ action:ShortcutAction){guard !busy,!resolutionOpen,pending==nil else{return};navigationRequest=WorkspaceNavigationRequest(action:action)}
    func saveRepositoryOrder(){UserDefaults.standard.set(repositoryOrder.favorites,forKey:"favoriteRepos");UserDefaults.standard.set(repositoryOrder.recent,forKey:"recentRepos")}
    func toggleFavorite(_ path:String){repositoryOrder.toggleFavorite(path);saveRepositoryOrder()}
    func save(){UserDefaults.standard.set(repos.map(\.path),forKey:"repos");refreshSummaries()}
    func select(_ path:String){guard !resolutionOpen,!busy,pending==nil else{return};if !repos.contains(where:{$0.path==path}){repos.append(RepoEntry(path:path));save()};selected=path}
    func remove(_ path:String){guard !busy else{return}; repos.removeAll{$0.path==path};accessRecovery.recovered(path);repositoryOrder.remove(path);saveRepositoryOrder();save();if selected==path{selected=repos.first?.path}}
    func chooseFolder(scan:Bool){
        guard !resolutionOpen else{return}
        let panel=NSOpenPanel();panel.canChooseFiles=false;panel.canChooseDirectories=true;panel.allowsMultipleSelection = !scan;panel.prompt=scan ? "Rechercher" : L10n.text("Ajouter", "Add");panel.message=scan ? L10n.text("Sélectionnez un dossier contenant vos dépôts Git.", "Select a folder containing your Git repositories.") : L10n.text("Sélectionnez un dépôt local ou un worktree.", "Select a local repository or worktree.")
        NSApp.activate(ignoringOtherApps:true)
        panel.begin { response in
            guard response == .OK else{return}
            let paths=panel.urls.map(\.path)
            Task { @MainActor in
                self.scanning=true
                let roots=await Task.detached(priority:.userInitiated){ paths.flatMap{scan ? Git.discover($0,depth:3) : Git.topLevel($0).map{[$0]} ?? []} }.value
                self.scanning=false
                if roots.isEmpty {self.message=L10n.text("Aucun dépôt Git trouvé.", "No Git repository found.");self.failed=true;return}
                let existing=Set(self.repos.map(\.path))
                self.repos += Array(Set(roots)).filter{!existing.contains($0)}.sorted().map{RepoEntry(path:$0)}
                self.save()
                if self.selected == nil || !scan {self.selected=roots[0]}
                self.message=L10n.text("\(roots.count) dépôt(s) détecté(s).", "\(roots.count) repository(s) detected.");self.failed=false
            }
        }
    }
    func chooseInitFolder(){
        guard !busy,!resolutionOpen,pending==nil else{return}
        let panel=NSOpenPanel();panel.canChooseDirectories=true;panel.canChooseFiles=false;panel.canCreateDirectories=true;panel.prompt=L10n.text("Initialiser", "Initialize");panel.message=L10n.text("Choisissez un dossier qui ne fait pas encore partie d’un dépôt Git. Asternod y créera uniquement les métadonnées Git.", "Choose a folder outside an existing Git repository. Asternod will only create Git metadata there.")
        panel.begin{response in
            guard response == .OK,let path=panel.url?.path else{return}
            Task{ @MainActor in
                guard !self.busy else{return};self.busy=true;self.message=L10n.text("Initialisation Git…", "Initializing Git…")
                let result=await Task.detached(priority:.userInitiated){Result{try GitInit.execute(path)}}.value
                self.busy=false
                switch result{case .success(let root):self.select(root);self.message=L10n.text("Dépôt initialisé.", "Repository initialized.");self.failed=false
                case .failure(let e):self.message=e.localizedDescription;self.failed=true}
            }
        }
    }
    private func showAccessFailure(_ detail:String,repo:String){
        accessRecovery.record(detail,for:repo)
        summaries.removeValue(forKey:repo)
        guard selected==repo else{return}
        snapshot=nil;failed=true;result=detail
        message=L10n.text("Accès au dépôt refusé par le système.", "The system denied access to the repository.")
    }
    func retryRepositoryAccess(){
        guard !busy,!loading,!authorizingRepository,!resolutionOpen,pending==nil else{return}
        refresh(explicitRetry:true)
    }
    func authorizeRepositoryAgain(){
        guard let repo=selected,accessDiagnostic != nil,!busy,!loading,!authorizingRepository,!resolutionOpen,pending==nil else{return}
        authorizingRepository=true
        let panel=NSOpenPanel();panel.canChooseDirectories=true;panel.canChooseFiles=false;panel.allowsMultipleSelection=false;panel.canCreateDirectories=false
        panel.directoryURL=URL(fileURLWithPath:repo,isDirectory:true)
        panel.prompt=L10n.text("Autoriser ce dépôt", "Allow this repository")
        panel.message=L10n.text("Sélectionnez le dossier du dépôt déjà enregistré. Aucun autre dossier ne sera ajouté.", "Select the folder of the existing repository. No other folder will be added.")
        NSApp.activate(ignoringOtherApps:true)
        panel.begin { response in
            Task { @MainActor in
                self.authorizingRepository=false
                guard self.selected==repo,response == .OK,let url=panel.url else{return}
                let expected=URL(fileURLWithPath:repo).standardizedFileURL.resolvingSymlinksInPath()
                guard url.standardizedFileURL.resolvingSymlinksInPath()==expected else{
                    self.message=L10n.text("Ce dossier est différent du dépôt enregistré. Réessayez en sélectionnant le même dépôt.", "This is a different folder. Select the existing repository and try again.");return
                }
                // NSOpenPanel records the user's explicit intent. The actual read
                // below determines whether macOS granted access to the Git process.
                self.retryRepositoryAccess()
            }
        }
    }
    func openFolderPrivacySettings(){
        if let url=URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders"){NSWorkspace.shared.open(url)}
    }
    func refreshSummaries(){
        guard !summaryLoading else{return};summaryLoading=true
        let paths=repos.map(\.path).filter{$0 != selected && accessRecovery.mayRead($0)}
        Task {let values=await Task.detached(priority:.background){() -> ([String:RepoSummary],[String:String]) in
            var out:[String:RepoSummary]=[:],denied:[String:String]=[:]
            for path in paths {let r=Git.read(path,["status","--porcelain=v2","--branch","-z","--untracked-files=normal"]);guard r.ok else{if RepositoryAccessIssue.classify(r.text) != nil{denied[path]=r.trimmed};continue};let parsed=GitSnapshot.parseSummary(r.text);out[path]=RepoSummary(branch:parsed.branch,changes:parsed.changes,ahead:parsed.ahead,behind:parsed.behind)}
            return (out,denied)}.value
            for (path,detail) in values.1 where path != self.selected && self.repos.contains(where:{$0.path==path}){self.showAccessFailure(detail,repo:path)}
            // Do not overwrite the selected repository's more precise snapshot or
            // restore a stale badge for a repository blocked by another read.
            for (path,summary) in values.0 where path != self.selected && self.accessRecovery.mayRead(path) && self.repos.contains(where:{$0.path==path}){self.summaries[path]=summary}
            self.summaries=self.summaries.filter{key,_ in self.repos.contains(where:{$0.path==key}) && self.accessRecovery.mayRead(key)}
            self.summaryLoading=false
        }
    }
    func refresh(explicitRetry:Bool=false){
        guard initialized, !busy, !authorizingRepository, let repo=selected,accessRecovery.mayRead(repo,explicitRetry:explicitRetry) else{return}
        revision += 1; let token=revision; loading=true
        Task {
            let value=await Task.detached(priority:.utility){ Result{try GitSnapshot.load(repo)} }.value
            guard self.revision==token,self.selected==repo,!self.busy else{return}
            self.loading=false
            switch value {case .success(let s):
                let recovered=self.accessRecovery.blocked[repo] != nil
                self.accessRecovery.recovered(repo)
                if recovered{self.message=L10n.text("Accès rétabli. État Git actualisé ; aucune opération précédente n'a été relancée.", "Access restored. Git state refreshed; no previous operation was replayed.");self.result="";self.failed=false}
                if self.snapshot != s{self.snapshot=s};self.refreshed=Date();let summary=RepoSummary(branch:s.branch,changes:s.files.count,ahead:s.ahead,behind:s.behind);if self.summaries[repo] != summary{self.summaries[repo]=summary}
            case .failure(let e):
                let detail=e.localizedDescription
                if RepositoryAccessIssue.classify(detail) != nil{self.showAccessFailure(detail,repo:repo)}
                else{self.accessRecovery.recovered(repo);self.snapshot=nil;self.message=detail;self.failed=true}
            }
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
            alert.informativeText=p.detail+L10n.text("\n\nDépôt : ", "\n\nRepository: ")+URL(fileURLWithPath:p.repo).lastPathComponent+" · "+p.branch
            alert.alertStyle=p.dangerous ? .warning:.informational
            let confirm=alert.addButton(withTitle:"Confirmer")
            let cancel=alert.addButton(withTitle:L10n.text("Annuler", "Cancel"));cancel.keyEquivalent="\u{1b}"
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
        guard !busy,selected==p.repo else{if p.conflictAction != nil{let completion=resolutionCompletion;resolutionCompletion=nil;completion?(false,L10n.text("Le dépôt a changé.", "The repository has changed."))};return}
        pending=nil;busy=true;revision+=1;loading=false;message=p.title+"…";failed=false;result=""
        Task {
            let response = await Task.detached(priority:.userInitiated){ () -> GitOutput in
                do {
                    guard try Git.checked(p.repo,["rev-parse","--show-toplevel"],read:true).trimmingCharacters(in:.whitespacesAndNewlines)==p.repo else {throw GitFailure(message:L10n.text("Le chemin du dépôt a changé. Réajoutez-le.", "The repository path has changed. Add it again."))}
                    let now=try GitSnapshot.load(p.repo)
                    guard now.branch==p.branch,now.head==p.head else {throw GitFailure(message:L10n.text("La branche ou HEAD a changé depuis votre sélection (autre outil Git). Actualisez avant de recommencer.", "The branch or HEAD changed since selection (another Git tool). Refresh before retrying."))}
                    if let expected=p.expectedIndex, now.indexSummary != expected {throw GitFailure(message:L10n.text("L’index a changé depuis la préparation du commit. Vérifiez à nouveau les fichiers indexés.", "The index changed since commit preparation. Review the staged files again."))}
                    if p.clean && now.dirty {throw GitFailure(message:L10n.text("Le dépôt contient des changements. Faites un commit ou un stash avant cette opération.", "The repository has changes. Commit or stash them before continuing."))}
                    if p.noOperation && !now.operation.isEmpty {throw GitFailure(message:L10n.text("Une opération \(now.operation) est déjà en cours. Terminez-la ou annulez-la d'abord.", "A \(now.operation) operation is already in progress. Finish or abort it first."))}
                    if let request=p.partial {return try GitPartial.apply(p.repo,request:request)}
                    if let request=p.discard {return try GitDiscard.apply(p.repo,request:request)}
                    if let request=p.stashAction {return try GitSafety.applyStash(p.repo,action:request)}
                    if let request=p.conflictAction {return try GitConflict.apply(p.repo,resolution:request)}
                    if let request=p.interactiveRebase {return try GitInteractiveRebase.execute(p.repo,plan:request)}
                    if p.args==["add","-A"] && now.conflicts>0 {throw GitFailure(message:L10n.text("Résolvez chaque fichier en conflit avant de tout indexer.", "Resolve each conflicting file before staging everything."))}
                    if let path=p.conflictStagePath {try GitConflict.validateManualStage(p.repo,path:path)}

                    return Git.run(p.repo,p.args)
                } catch {return GitOutput(status:-1,text:error.localizedDescription)}
            }.value
            self.busy=false;self.failed = !response.ok
            self.result=response.trimmed
            if WorkspaceActions.didFinishCommit(args:p.args,status:response.status){self.completedCommitID=UUID()}
            self.message=response.ok ? L10n.text("\(p.title) : terminé.", "\(p.title): complete.") : L10n.text("\(p.title) : à vérifier.", "\(p.title): review required.")
            if !response.ok,RepositoryAccessIssue.classify(response.text) != nil{self.showAccessFailure(response.trimmed,repo:p.repo)}else{self.refresh()}
            if p.conflictAction != nil{let completion=self.resolutionCompletion;self.resolutionCompletion=nil;completion?(response.ok,response.trimmed)}
        }
    }
    func fetch(){immediate(title:"Fetch",args:["fetch","--all","--prune"],noOperation:false)}
    func pull(rebase:Bool=false){guard let s=snapshot,!s.upstream.isEmpty else {message=L10n.text("Aucune branche amont configurée.", "No upstream branch configured.");failed=true;return}
        proposal(title:rebase ? L10n.text("Pull avec rebase", "Pull with rebase") : "Pull (fast-forward)",detail:L10n.text("Mettre à jour \(s.branch) depuis \(s.upstream). Aucun merge implicite.", "Update \(s.branch) from \(s.upstream). No implicit merge."),args:rebase ? ["pull","--rebase","--no-autostash"] : ["pull","--ff-only"],clean:true)}
    func push(force:Bool=false){
        guard let s=snapshot else{return}
        do {
            let (remote,ref)=try s.pushDestination()
            let refspec=s.upstream.isEmpty ? "refs/heads/\(s.branch):\(ref)" : "\(s.head):\(ref)"
            var args=["push","--porcelain"]
            if force {
                guard WorkspaceActions.canLease(s) else{throw GitFailure(message:L10n.text("Push forcé indisponible sur cette branche. Un upstream avec une référence connue est obligatoire ; les branches principales sont protégées.", "Force push unavailable on this branch. An upstream with a known reference is required; main branches are protected."))}
                args.append("--force-with-lease=\(ref):\(s.fetchedHead)")
            } else if s.upstream.isEmpty {args.append("--set-upstream")}
            args += [remote,refspec]
            proposal(title:force ? L10n.text("Push forcé protégé (avec lease)", "Protected force push (with lease)") : "Push", detail:"\(s.branch) → \(remote)/\(ref.replacingOccurrences(of:"refs/heads/",with:""))"+(force ? "\nRéécrit l’historique distant uniquement si sa référence correspond encore à celle observée.":"\nSeule cette branche sera envoyée."),args:args,dangerous:force)
        }catch {message=error.localizedDescription;failed=true}
    }
    func startInteractiveRebase(_ plan:InteractiveRebasePlan){
        guard let repo=selected,let s=snapshot,!busy,!resolutionOpen,pending==nil,
              plan.repo==repo,plan.head==s.head,plan.branch==s.branch,
              plan.expectedIndex==s.indexSummary,!s.dirty,s.operation.isEmpty,s.conflicts==0 else{
            message=L10n.text("Le dépôt a changé depuis la préparation du rebase. Réouvrez le plan.", "The repository changed since rebase preparation. Reopen the plan.");failed=true;return
        }
        present(Pending(repo:repo,branch:s.branch,head:s.head,title:L10n.text("Rebase interactif", "Interactive rebase"),detail:plan.confirmationDetail,args:[],clean:true,noOperation:true,dangerous:true,expectedIndex:plan.expectedIndex,interactiveRebase:plan))
    }
    func switchBranch(_ b:GitBranch){
        proposal(title:L10n.text("Changer de branche", "Switch branch"),detail:L10n.text("Aller sur \(b.name). En présence de changements, Git ne sera pas lancé : faites d’abord un commit ou un stash.", "Switch to \(b.name). If changes exist, Git will not run: commit or stash first."),args:b.remote ? ["switch","--track","--",b.name] : ["switch","--",b.name],clean:true)
    }
    func newBranch(_ name:String){guard !name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{return};proposal(title:L10n.text("Créer une branche", "Create branch"),detail:L10n.text("Créer et sélectionner \(name) depuis HEAD.", "Create and switch to \(name) from HEAD."),args:["switch","-c",name],clean:true)}
    func rebase(_ name:String){proposal(title:"Rebase",detail:L10n.text("Réappliquer les commits de la branche actuelle sur \(name). En cas de conflit, vous pourrez continuer ou annuler.", "Replay current branch commits onto \(name). If conflicts occur, continue or abort."),args:["rebase","--no-autostash","--",name],clean:true,dangerous:true)}
    func merge(_ name:String){proposal(title:"Merge",detail:L10n.text("Fusionner \(name) dans la branche actuelle.", "Merge \(name) into the current branch."),args:["merge","--no-edit","--",name],clean:true)}
    func stash(_ name:String){proposal(title:L10n.text("Créer un stash", "Create stash"),detail:L10n.text("Mettre de côté les modifications suivies et non suivies. Les fichiers ignorés ne sont pas inclus.", "Stash tracked and untracked changes. Ignored files are excluded."),args:["stash","push","-u","-m",name.isEmpty ? "Asternod":name])}
    func apply(_ st:GitStash,pop:Bool){
        guard let repo=selected,let s=snapshot,!busy,pending==nil else{return}
        let action=StashAction(stash:st,pop:pop)
        present(Pending(repo:repo,branch:s.branch,head:s.head,title:pop ? "Stash pop":L10n.text("Appliquer le stash", "Apply stash"),detail:st.message+"\n"+(pop ? L10n.text("Le stash sera retiré uniquement si son application réussit et si sa référence n’a pas changé.", "The stash will be dropped only if it applies successfully and its reference is unchanged."):"Le stash reste disponible."),args:[],clean:true,noOperation:true,dangerous:pop,expectedIndex:nil,stashAction:action))
    }
    func stage(_ f:GitFile){immediate(title:"Indexer \(f.path)",args:GitSafety.stageArgs(f),conflictStagePath:f.conflict ? f.path:nil)}
    func unstage(_ f:GitFile){immediate(title:L10n.text("Désindexer \(f.path)", "Unstage \(f.path)"),args:GitSafety.unstageArgs(f,unborn:snapshot?.head.isEmpty == true))}
    func stageAll(){guard snapshot?.conflicts==0 else{message=L10n.text("Résolvez les fichiers en conflit individuellement.", "Resolve conflicting files individually.");failed=true;return};proposal(title:L10n.text("Tout indexer", "Stage all"),detail:L10n.text("Indexer toutes les modifications et les fichiers non suivis du dépôt, y compris les caches locaux visibles. Vérifiez la liste avant le commit.", "Stage all changes and untracked repository files, including visible local caches. Review the list before committing."),args:["add","-A"],noOperation:false)}
    func commit(_ input:CommitMessage){guard input.isValid,let s=snapshot,s.files.contains(where:\.staged),s.conflicts==0,s.operation.isEmpty else{return};proposal(title:"Commit",detail:L10n.text("Seuls les fichiers indexés seront inclus.\n\n", "Only staged files will be included.\n\n")+input.text,args:input.arguments)}
    func applyPartial(file:GitFile,raw:String,selected:Set<Int>,action:PartialAction){
        guard let repo=selectedPathForPartial(),let s=snapshot,!busy,!selected.isEmpty,s.operation.isEmpty,!file.conflict,!file.untracked,file.oldPath==nil else{return}
        guard pending==nil else{return}
        let request=PartialRequest(path:file.path,raw:raw,selected:selected,action:action)
        let p=Pending(repo:repo,branch:s.branch,head:s.head,title:action.title,detail:L10n.text("\(selected.count) ligne(s) sélectionnée(s) dans \(file.path). Cette action retire ces modifications non indexées du fichier de travail ; elle ne touche pas les modifications déjà indexées et ne peut pas être annulée par Git.", "\(selected.count) selected line(s) in \(file.path). This removes unstaged changes from the working file; staged changes are unaffected and Git cannot undo this."),args:[],clean:false,noOperation:true,dangerous:action == .discard,expectedIndex:nil,partial:request)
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
                guard request.head==s.head else{message=L10n.text("HEAD a changé. Actualisez le dépôt.", "HEAD changed. Refresh the repository.");failed=true;refresh();return}
                let title=f.untracked ? L10n.text("Mettre le fichier à la Corbeille", "Move file to Trash") : mode == .all ? L10n.text("Abandonner toutes les modifications du fichier", "Discard all file changes") : L10n.text("Abandonner les modifications du fichier", "Discard file changes")
                let detail=f.untracked ? L10n.text("Déplacer uniquement \(f.path) vers la Corbeille macOS. Le fichier n’est pas suivi par Git ; vous pourrez le restaurer depuis la Corbeille.", "Move only \(f.path) to macOS Trash. The file is untracked and can be restored from Trash.") : mode == .all ? L10n.text("Restaurer \(f.path) depuis HEAD. Toutes ses modifications, indexées et non indexées, seront perdues. Aucun autre fichier ne sera modifié.", "Restore \(f.path) from HEAD. All staged and unstaged changes will be lost. No other file will be modified.") : L10n.text("Restaurer \(f.path) depuis l’index. Ses modifications non indexées seront perdues ; les changements indexés resteront intacts.", "Restore \(f.path) from the index. Unstaged changes will be lost; staged changes remain intact.")
                present(Pending(repo:repo,branch:s.branch,head:s.head,title:title,detail:detail,args:[],clean:false,noOperation:true,dangerous:true,expectedIndex:nil,discard:request))
            case .failure(let e):message=e.localizedDescription;failed=true;refresh()
            }
        }
    }
    private func selectedPathForPartial()->String?{selected}
    func resolveConflict(_ resolution:ConflictResolution,completion:@escaping(Bool,String)->Void){
        let old=resolution.snapshot
        guard let repo=selected,repo==old.repo,let s=snapshot,!busy,pending==nil,s.branch==old.branch,s.head==old.head else{completion(false,L10n.text("Le dépôt ou HEAD a changé. Réouvrez le conflit.", "The repository or HEAD changed. Reopen the conflict."));return}
        resolutionCompletion=completion
        present(Pending(repo:repo,branch:s.branch,head:s.head,title:L10n.text("Enregistrer la résolution", "Save resolution"),detail:"Enregistrer et indexer uniquement "+old.file.path+".\nLa fusion ou le rebase restera en cours jusqu’à votre validation explicite.",args:[],clean:false,noOperation:false,dangerous:true,expectedIndex:nil,conflictAction:resolution))
    }
    func recoverCommit(_ entry:TimelineEntry,repo:String){
        guard selected==repo,let s=snapshot,!busy,s.operation.isEmpty,pending==nil else{return}
        let name=GitTimeline.recoveryName(entry.commit.hash)
        proposal(title:L10n.text("Récupérer le commit", "Recover commit"),detail:"Créer la branche locale "+name+" au commit "+entry.commit.short+".\nLa branche actuelle, l’index et les fichiers resteront inchangés.",args:["branch","--",name,entry.commit.hash])
    }
    func resume(abort:Bool){guard let op=snapshot?.operation,!op.isEmpty else{return}
        proposal(title:abort ? "Annuler \(op)":"Continuer \(op)",detail:abort ? L10n.text("Git abandonnera l’opération en cours. Les résolutions de conflit effectuées pendant l’opération peuvent être perdues.", "Git will abort the current operation. Conflict resolutions made during it may be lost."):L10n.text("Poursuivre après avoir résolu et indexé les conflits.", "Continue after resolving and staging conflicts."),args:[op,abort ? "--abort":"--continue"],noOperation:false,dangerous:abort)}
}

struct Badge:View {let title:String;let color:Color;var body:some View{Text(title).font(.caption.monospaced().weight(.semibold)).padding(.horizontal,7).padding(.vertical,4).background(color.opacity(0.13),in:Capsule()).foregroundStyle(color)}}
struct RepoRow:View {let repo:RepoEntry;let summary:RepoSummary?;var body:some View{HStack(spacing:10){Image(systemName:"folder").foregroundStyle(.secondary);VStack(alignment:.leading,spacing:3){Text(repo.name).lineLimit(1);Text(summary?.branch.isEmpty == false ? summary!.branch : repo.path.replacingOccurrences(of:FileManager.default.homeDirectoryForCurrentUser.path,with:"~")).font(.caption2.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)};Spacer(minLength:2);if let s=summary {if s.changes>0{Text("\(s.changes)").font(.caption2.monospaced().weight(.medium)).foregroundStyle(.orange).help(L10n.text("Modifications locales", "Local changes"))};if s.ahead>0 || s.behind>0{Text("↑\(s.ahead) ↓\(s.behind)").font(.caption2.monospaced()).foregroundStyle(accent).help(L10n.text("Commits par rapport à la dernière référence distante", "Commits relative to last known remote reference"))};if s.changes==0 && s.ahead==0 && s.behind==0{Circle().fill(accent.opacity(0.7)).frame(width:5,height:5)}}}.padding(.vertical,4)}}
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
    @AppStorage(L10n.storageKey) private var interfaceLanguage=InterfaceLanguage.french
    @ObservedObject var store:Workspace
    @State private var tab:WorkspaceTab = .changes
    @State private var filter=""
    @State private var repoFilter:RepoFilter = .all
    @State private var file:GitFile?
    @State private var diff=""
    @State private var preparedPartial:PartialPatch?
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
    @State private var branchTip:BranchTip?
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
    @State private var graphScopedTip:String?
    @State private var graphScopeName:String?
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
        let _ = interfaceLanguage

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
                    if !s.operation.isEmpty || s.conflicts>0 { HStack(spacing:12){Image(systemName:"exclamationmark.triangle.fill").foregroundStyle(.orange);VStack(alignment:.leading,spacing:3){Text(s.operation.isEmpty ? L10n.text("Conflits à résoudre", "Conflicts to resolve") : L10n.text("\(s.operation.capitalized) en cours", "\(s.operation.capitalized) in progress")).font(.subheadline.weight(.semibold));Text(s.conflicts>0 ? L10n.text("\(s.conflicts) fichier(s) en conflit · résoudre puis indexer", "\(s.conflicts) conflicting file(s) · resolve then stage") : L10n.text("Les conflits sont résolus. Vous pouvez continuer.", "Conflicts are resolved. You can continue.")).font(.caption).foregroundStyle(.secondary)};Spacer();Button(L10n.text("Voir les fichiers", "Show files")){selectWorking()};if !s.operation.isEmpty{Button(L10n.text("Annuler", "Cancel")){store.resume(abort:true)}.disabled(store.busy);Button(L10n.text("Continuer", "Continue")){store.resume(abort:false)}.buttonStyle(.borderedProminent).disabled(s.conflicts>0 || store.busy)}}.padding(12).background(Color.orange.opacity(0.09),in:RoundedRectangle(cornerRadius:10)).padding(.horizontal,18).padding(.top,10) }
                    Divider()
                    unifiedWorkspace(s)
                }else if store.accessDiagnostic != nil{repositoryAccessPanel}
                else{ContentUnavailableView(store.loading ? L10n.text("Chargement…", "Loading…") : L10n.text("Choisissez un dépôt", "Choose a repository"),systemImage:"arrow.triangle.branch",description:Text(store.loading ? L10n.text("Lecture de l'état Git local.", "Reading local Git state.") : L10n.text("Ajoutez un dossier Git ou sélectionnez un dépôt à gauche.", "Add a Git folder or choose a repository on the left."))).frame(maxWidth:.infinity,maxHeight:.infinity)}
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
                if canPollVisibleWorkspace && !store.loading && !store.busy{store.refresh()}
            }
        }
        .task(id:summaryRefresh){
            let interval=AsternodPreferences.summaryInterval(summaryRefresh)
            guard interval>0 else{return}
            while !Task.isCancelled{
                do{try await Task.sleep(nanoseconds:UInt64(interval)*1_000_000_000)}catch{return}
                guard !Task.isCancelled else{return}
                if canPollVisibleWorkspace && !store.busy{store.refreshSummaries()}
            }
        }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in refreshVisibleWorkspace()}
        .onReceive(NotificationCenter.default.publisher(for:NSWindow.didDeminiaturizeNotification)){_ in refreshVisibleWorkspace()}
         .onChange(of:focusDiff){_,new in if new{previousVisibility=visibility;visibility = .detailOnly}else{visibility=previousVisibility}}
        .onChange(of:tab){_,_ in if focusDiff{focusDiff=false};reviewFilter=nil}
        .onChange(of:store.selected){old,new in if let old{commitDrafts[old]=(commitText,commitBody)}; if conflictRequest != nil{closeConflict()};repoPicker=false;showDiff=false;reviewFilter=nil;graphToken=UUID();graphResult=nil;graphLoading=false;graphError="";graphLimit=pageSize;graphScopedTip=nil;graphScopeName=nil;graphSearch="";graphCursor = -1;graphTarget=nil;focusDiff=false;file=nil;diff="";preparedPartial=nil;lastDiffKey="";commitText=new.flatMap{commitDrafts[$0]?.title} ?? "";commitBody=new.flatMap{commitDrafts[$0]?.body} ?? "";workingFilter="";selectedCommit=nil;selectedHistory=nil;commitReview=nil;selectedCommitFile=nil;commitPreview="";commitError="";selectedBranch=nil;branchTip=nil;branchReview=nil;branchFile=nil;branchPreview="";branchError="";tab = .changes}
        .onChange(of:store.refreshed){_,_ in if let f=file {if let updated=store.snapshot?.files.first(where:{$0.path==f.path}){if !f.staged && updated.staged && !updated.unstaged{diffStaged=true};if f.staged && !updated.staged && updated.unstaged{diffStaged=false};file=updated;if tab == .changes && showDiff{loadDiff(updated)}}else{file=nil;diff="";preparedPartial=nil;if tab == .changes{focusDiff=false;showDiff=false}}}}
        .onChange(of:store.completedCommitID){_,new in if new != nil{commitText="";commitBody="";if let repo=store.selected{commitDrafts.removeValue(forKey:repo)}}}
        .onChange(of:store.snapshot?.graphRevision){_,new in if new != nil,tab == .branches,let choice=selectedBranch{inspectBranch(choice,focusGraph:false,refreshGraph:true)}else if graphResult != nil || graphLoading{reloadGraph()}}
        .onChange(of:graphAll){_,_ in graphScopedTip=nil;graphScopeName=nil;graphLimit=pageSize;reloadGraph()}
        .onChange(of:rawPageSize){_,_ in graphLimit=pageSize;reloadGraph()}
        .onChange(of:graphSearch){_,_ in graphCursor = -1}
    }
    private var canPollVisibleWorkspace:Bool{
        NSApp.isActive || NSApp.windows.contains{$0.isVisible && !$0.isMiniaturized && $0.occlusionState.contains(.visible)}
    }
    private func refreshVisibleWorkspace(){
        guard !store.busy else{return}
        if localRefresh>0,!store.loading{store.refresh()}
        if summaryRefresh>0{store.refreshSummaries()}
    }
    var navigationRail:some View {
        VStack(alignment:.leading,spacing:0){
            HStack(spacing:8){
                LaneMark(size:31)
                Text("Asternod").font(.system(size:20,weight:.semibold,design:.rounded))
                Spacer()
                SettingsLink{Image(systemName:"gearshape").foregroundStyle(.secondary)}.buttonStyle(.borderless).frame(width:24).iconHelp(L10n.text("Réglages d’Asternod ⌘,", "Asternod Settings ⌘,"))
            }.padding(.horizontal,13).padding(.top,13).padding(.bottom,10)
            Button{repoPicker.toggle()}label:{
                HStack(spacing:8){
                    Image(systemName:"folder.fill").foregroundStyle(accent).font(.system(size:15))
                    VStack(alignment:.leading,spacing:2){Text(store.name).font(.subheadline.weight(.semibold)).lineLimit(1);Text(L10n.text("\(store.repos.count) dépôts locaux", "\(store.repos.count) local repositories")).font(.caption2).foregroundStyle(.secondary)}
                    Spacer(minLength:4);Image(systemName:"chevron.up.chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                }.padding(9).background(Color.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:8)).contentShape(Rectangle())
            }.buttonStyle(.plain).padding(.horizontal,10).padding(.bottom,10).disabled(store.busy)
                .popover(isPresented:$repoPicker,arrowEdge:.bottom){repositoryChooser}
            Divider()
            if let snap=store.snapshot{
                Button{selectWorking()}label:{
                    HStack(spacing:8){Image(systemName:"square.and.pencil").foregroundStyle(tab == .changes ? accent:.secondary);Text(L10n.text("Modifications locales", "Local changes")).font(.system(size:12,weight:.semibold));Spacer(minLength:2);ShortcutKeycap(label:shortcuts.binding(.changes).label);if snap.dirty{Badge(title:"\(snap.files.count)",color:.orange)}else{Image(systemName:"checkmark.circle").font(.caption).foregroundStyle(successColor)}}
                    .padding(9).background(tab == .changes ? accent.opacity(0.12):Color.clear,in:RoundedRectangle(cornerRadius:7)).contentShape(Rectangle())
                }.buttonStyle(.plain).padding(7)
                HStack{
                    Text(L10n.text("BRANCHES", "BRANCHES")).font(.system(size:10,weight:.semibold)).tracking(0.8).foregroundStyle(.secondary)
                    Spacer()
                    Button{createBranchOpen.toggle()}label:{Image(systemName:"plus").font(.caption.weight(.semibold))}.buttonStyle(.borderless).disabled(store.busy).iconHelp(L10n.text("Créer une branche", "Create branch"))
                        .popover(isPresented:$createBranchOpen){VStack(alignment:.leading,spacing:10){Text(L10n.text("Nouvelle branche", "New branch")).font(.headline);TextField(L10n.text("Nom de la branche", "Branch name"),text:$newName).textFieldStyle(.roundedBorder);Button(L10n.text("Créer depuis HEAD", "Create from HEAD")){createBranchOpen=false;store.newBranch(newName);newName=""}.buttonStyle(.borderedProminent).disabled(newName.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)}.padding(14).frame(width:260)}
                }.padding(.horizontal,13).padding(.vertical,7)
                HStack(spacing:6){Image(systemName:"magnifyingglass").foregroundStyle(.secondary);TextField(L10n.text("Filtrer les branches", "Filter branches"),text:$branchSearch).textFieldStyle(.plain).font(.caption);if !branchSearch.isEmpty{Button{branchSearch=""}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain).foregroundStyle(.secondary).iconHelp(L10n.text("Effacer le filtre des branches", "Clear branch filter"))}}.padding(7).background(Color.primary.opacity(0.05),in:RoundedRectangle(cornerRadius:6)).padding(.horizontal,10).padding(.bottom,8)
                VStack(alignment:.leading,spacing:4){
                    let locals=snap.branches.filter{!$0.remote && (branchSearch.isEmpty || $0.name.localizedCaseInsensitiveContains(branchSearch))}.sorted{a,b in if a.name==snap.branch && b.name != snap.branch{return true};if b.name==snap.branch && a.name != snap.branch{return false};return a.name.localizedStandardCompare(b.name) == .orderedAscending}
                    let remotes=snap.branches.filter{$0.remote && (branchSearch.isEmpty || $0.name.localizedCaseInsensitiveContains(branchSearch))}
                    branchDisclosure(L10n.text("Locales", "Local"),icon:"arrow.triangle.branch",branches:locals,expanded:$localBranchesOpen,snapshot:snap)
                    branchDisclosure(L10n.text("Distantes", "Remote"),icon:"cloud",branches:remotes,expanded:$remoteBranchesOpen,snapshot:snap)
                    if !localBranchesOpen && !remoteBranchesOpen{Spacer()}
                }.padding(.horizontal,8).padding(.bottom,5).frame(maxHeight:.infinity,alignment:.top)
                    .onChange(of:branchSearch){_,new in if !new.isEmpty{localBranchesOpen=true;remoteBranchesOpen=true}}
                Divider()
                railUtility(.stash,count:snap.stashes.count)
                railUtility(.worktrees,count:snap.worktrees.count)
                Button{openRecovery()}label:{HStack(spacing:8){Image(systemName:"clock.arrow.circlepath").foregroundStyle(.secondary);Text(L10n.text("Récupération Git", "Git recovery")).font(.caption.weight(.medium));Spacer();ShortcutKeycap(label:shortcuts.binding(.recovery).label);Image(systemName:"chevron.right").font(.caption2).foregroundStyle(.secondary)}.padding(8).contentShape(Rectangle())}.buttonStyle(.plain).padding(.horizontal,7).padding(.vertical,2).help(L10n.text("Historique des mouvements de HEAD · reflog", "HEAD movement history · reflog"))
                Divider()
                HStack(spacing:5){Circle().fill(store.busy ? Color.orange:accent).frame(width:6,height:6);Text(store.loading ? L10n.text("Chargement…", "Loading…"):snap.branch).font(.caption.monospaced()).lineLimit(1);Spacer()}.foregroundStyle(.secondary).padding(11)
            }else{
                VStack(alignment:.leading,spacing:8){Text("Branches").font(.subheadline.weight(.semibold));Text(store.loading ? L10n.text("Lecture du dépôt…", "Reading repository…"):L10n.text("Sélectionnez un dépôt.", "Select a repository.")).font(.caption).foregroundStyle(.secondary)}.padding(12)
                Spacer()
            }
        }.frame(maxHeight:.infinity,alignment:.top)
    }
    var repositoryChooser:some View{
        VStack(alignment:.leading,spacing:8){
            HStack{Text(L10n.text("Dépôts locaux", "Local repositories")).font(.headline);Spacer();Button{repoPicker=false;quickOpen=true}label:{Label(L10n.text("Actions rapides", "Quick actions"),systemImage:"magnifyingglass").font(.caption)}.buttonStyle(.borderless);Button{repoPicker=false}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain).foregroundStyle(.secondary).iconHelp(L10n.text("Fermer la liste des dépôts", "Close repository list"))}
            HStack(spacing:7){Image(systemName:"magnifyingglass").foregroundStyle(.secondary);TextField(L10n.text("Rechercher un dépôt", "Search repositories"),text:$filter).textFieldStyle(.plain)}.padding(8).background(Color.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:7))
            Picker(L10n.text("Filtre", "Filter"),selection:$repoFilter){ForEach(RepoFilter.allCases){f in Text(L10n.label(f.rawValue)).tag(f)}}.labelsHidden().pickerStyle(.segmented)
            ScrollView{LazyVStack(alignment:.leading,spacing:3){
                ForEach(store.sortedRepos.filter{r in let summary=store.summaries[r.path];return (filter.isEmpty || r.name.localizedCaseInsensitiveContains(filter) || r.path.localizedCaseInsensitiveContains(filter)) && (repoFilter == .all || (repoFilter == .favorites && store.repositoryOrder.favorites.contains(r.path)) || (repoFilter == .dirty && (summary?.changes ?? 0)>0) || (repoFilter == .sync && ((summary?.ahead ?? 0)+(summary?.behind ?? 0)>0)))}){r in
                    HStack(spacing:3){
                        Button{store.select(r.path);repoPicker=false}label:{RepoRow(repo:r,summary:store.summaries[r.path]).padding(.horizontal,8).contentShape(Rectangle())}.buttonStyle(.plain)
                        Button{store.toggleFavorite(r.path)}label:{Image(systemName:store.repositoryOrder.favorites.contains(r.path) ? "star.fill":"star").font(.caption).foregroundStyle(store.repositoryOrder.favorites.contains(r.path) ? Color.orange:.secondary)}.buttonStyle(.borderless).iconHelp(store.repositoryOrder.favorites.contains(r.path) ? L10n.text("Retirer des favoris", "Remove from favorites"):L10n.text("Ajouter aux favoris", "Add to favorites"))
                        Menu{Button(L10n.text("Ouvrir dans le Finder", "Open in Finder")){NSWorkspace.shared.selectFile(nil,inFileViewerRootedAtPath:r.path)};Button(L10n.text("Retirer de la liste", "Remove from list"),role:.destructive){store.remove(r.path)}}label:{Image(systemName:"ellipsis.circle")}.menuStyle(.borderlessButton).frame(width:22).iconHelp(L10n.text("Gérer le dépôt ", "Manage repository ")+r.name)
                    }.background(store.selected==r.path ? accent.opacity(0.12):Color.clear,in:RoundedRectangle(cornerRadius:6))
                }
            }}.frame(maxHeight:340)
            Divider()
            HStack(spacing:10){Button{repoPicker=false;store.chooseFolder(scan:false)}label:{Label(L10n.text("Ajouter", "Add"),systemImage:"plus")};Button{repoPicker=false;store.showClone=true}label:{Label(L10n.text("Cloner", "Clone"),systemImage:"arrow.down.to.line")};Spacer();Menu{Button(L10n.text("Scanner un dossier", "Scan folder")){repoPicker=false;store.chooseFolder(scan:true)};Button(L10n.text("Initialiser un dépôt", "Initialize repository")){repoPicker=false;store.chooseInitFolder()}}label:{Image(systemName:"ellipsis.circle")}.menuStyle(.borderlessButton).frame(width:26).iconHelp(L10n.text("Autres options de dépôt", "More repository options"))}.buttonStyle(.borderless).disabled(store.busy || store.scanning)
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
            Button(L10n.text("Comparer à HEAD", "Compare to HEAD")){inspectBranch(b)}
            Button(L10n.text("Comparer deux références…", "Compare two references…")){openReferenceComparison(right:qualifiedRef(b))}.disabled(!mayOpenAdvanced)
            if !current{Divider();Button(L10n.text("Basculer sur cette branche", "Switch to this branch")){store.switchBranch(b)}.disabled(store.busy);Button(L10n.text("Fusionner dans la branche active", "Merge into active branch")){store.merge(b.name)}.disabled(store.busy);Button(L10n.text("Rebase sur cette branche", "Rebase onto this branch")){store.rebase(b.name)}.disabled(store.busy);Button(L10n.text("Rebase interactif sur cette branche…", "Interactive rebase onto this branch…")){openInteractiveRebase(base:qualifiedRef(b))}.disabled(!mayPlanRebase)}
        }
    }
    func railUtility(_ kind:WorkspaceTab,count:Int)->some View{
        Button{tab=kind;showDiff=false;focusDiff=false}label:{
            HStack(spacing:8){Image(systemName:kind.icon).foregroundStyle(tab==kind ? accent:.secondary);Text(L10n.label(kind.rawValue)).font(.caption.weight(.medium));Spacer();ShortcutKeycap(label:shortcuts.binding(kind == .stash ? .stash:.worktrees).label);Text("\(count)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)}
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
            HStack(spacing:8){Image(systemName:"doc.text.magnifyingglass").foregroundStyle(accent);Text(L10n.text("Détail du fichier", "File details")).font(.caption.weight(.semibold));Spacer();Button{withAnimation(.easeInOut(duration:0.15)){showDiff=false;focusDiff=false}}label:{Image(systemName:"xmark").font(.caption.weight(.semibold))}.buttonStyle(.borderless).iconHelp(L10n.text("Fermer le détail du fichier", "Close file details"))}
                .padding(.horizontal,10).padding(.vertical,7).background(.bar)
            Divider()
            if tab == .changes{workingDiff(snap)}
            else if let f=(tab == .branches ? branchFile:selectedCommitFile){
                HStack(spacing:8){FileKindIcon(kind:f.kind,size:26);VStack(alignment:.leading,spacing:3){Text(URL(fileURLWithPath:f.path).lastPathComponent).font(.subheadline.weight(.semibold)).lineLimit(1);Text(f.oldPath.map{"\($0) → \(f.path)"} ?? f.path).font(.caption2.monospaced()).foregroundStyle(.secondary).lineLimit(1)};Spacer(minLength:3);FocusDiffButton(focused:$focusDiff)}.padding(10)
                Divider()
                let raw=tab == .branches ? branchPreview:commitPreview
                if f.binary{BinaryExplanation(raw:raw,generated:GeneratedArtifact.detect(f.path),kind:f.kind).id(f.id)}else{DiffDisplay(diff:raw,kind:f.kind).id((tab == .branches ? (branchReview?.base ?? "")+(branchReview?.target ?? ""):(commitReview?.target ?? ""))+f.id)}
            }else{ContentUnavailableView(L10n.text("Choisissez un fichier", "Choose a file"),systemImage:"doc.text.magnifyingglass").frame(maxWidth:.infinity,maxHeight:.infinity)}
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    @ViewBuilder func rightPanel(_ snap:GitSnapshot)->some View{
        VStack(alignment:.leading,spacing:0){
            if tab != .changes{
                HStack{Button{selectWorking()}label:{Label(L10n.text("Modifications locales", "Local changes"),systemImage:"square.and.pencil")}.buttonStyle(.borderless).font(.caption.weight(.medium));Spacer();if snap.dirty{Badge(title:"\(snap.files.count)",color:.orange)}}.padding(10).background(.bar)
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
                    HStack{Label("Commit",systemImage:"point.topleft.down.to.point.bottomright.curvepath").font(.caption.weight(.semibold)).foregroundStyle(accent);Spacer();Button{let pb=NSPasteboard.general;pb.clearContents();pb.setString(commitReview?.target ?? hash,forType:.string)}label:{Label(row.shortSHA,systemImage:"doc.on.doc").font(.caption2.monospaced())}.buttonStyle(.borderless).help(L10n.text("Copier le SHA complet", "Copy full SHA"))}
                    Text(row.title).font(.system(size:14,weight:.semibold)).lineLimit(3).help(row.title)
                    if let body=commitReview?.messageBody,!body.isEmpty{
                        Text("Description").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        ScrollView{
                            Text(body).font(.caption).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
                        }.frame(maxHeight:90)
                    }
                    Button{openReferenceComparison(left:hash,right:"HEAD")}label:{Label(L10n.text("Comparer avec une autre référence", "Compare with another reference"),systemImage:"rectangle.split.2x1").font(.caption)}.buttonStyle(.borderless).disabled(!mayOpenAdvanced)
                    Text(row.author+" · "+row.date).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    if !row.refs.isEmpty{Text(row.refs.joined(separator:" · ")).font(.caption2.monospaced()).foregroundStyle(accent).lineLimit(2)}
                }.padding(11)
                Divider()
                if !commitError.isEmpty{ContentUnavailableView(L10n.text("Commit indisponible", "Commit unavailable"),systemImage:"exclamationmark.triangle",description:Text(commitError)).frame(maxWidth:.infinity,maxHeight:.infinity)}
                else if let review=commitReview{reviewSidebar(review,selected:selectedCommitFile){f in showDiff=true;inspectCommitFile(f)}}
                else{ProgressView(L10n.text("Lecture du commit…", "Reading commit…")).frame(maxWidth:.infinity,maxHeight:.infinity)}
            }else{ContentUnavailableView(L10n.text("Détail du commit", "Commit details"),systemImage:"doc.text.magnifyingglass",description:Text(L10n.text("Sélectionnez un commit dans l’historique.", "Select a commit in history."))).frame(maxWidth:.infinity,maxHeight:.infinity)}
        }
    }
    func branchSidebar(_ snap:GitSnapshot)->some View{
        VStack(alignment:.leading,spacing:0){
            if let b=selectedBranch{
                VStack(alignment:.leading,spacing:8){
                    HStack{Label(b.remote ? L10n.text("Branche distante", "Remote branch"):L10n.text("Branche locale", "Local branch"),systemImage:b.remote ? "cloud":"arrow.triangle.branch").font(.caption.weight(.medium)).foregroundStyle(accent);Spacer();if b.name==snap.branch && !b.remote{Badge(title:"ACTIVE",color:successColor)}}
                    Text(b.name).font(.system(size:14,weight:.semibold,design:.monospaced)).lineLimit(2).help(b.name)
                    Text(L10n.text("Comparaison depuis HEAD · \(snap.branch)", "Comparison from HEAD · \(snap.branch)")).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                    if let tip=branchTip{branchTipDetails(tip)}
                    if let review=branchReview{HStack(spacing:6){Badge(title:"+\(review.ahead) commits",color:successColor);Badge(title:"−\(review.behind) commits",color:accent)}}
                    if b.remote || b.name != snap.branch{
                        HStack(spacing:7){Button(L10n.text("Basculer", "Switch")){store.switchBranch(b)}.buttonStyle(.borderedProminent).disabled(store.busy);Menu("Actions"){Button(L10n.text("Comparer deux références…", "Compare two references…")){openReferenceComparison(right:qualifiedRef(b))};Button(L10n.text("Rebase sur cette branche", "Rebase onto this branch")){store.rebase(b.name)};Button(L10n.text("Rebase interactif…", "Interactive rebase…")){openInteractiveRebase(base:qualifiedRef(b))}.disabled(!mayPlanRebase);Button(L10n.text("Fusionner cette branche", "Merge this branch")){store.merge(b.name)}}.disabled(store.busy)}
                    }else{Button(L10n.text("Voir les modifications", "View changes")){selectWorking()}.buttonStyle(.borderless)}
                }.padding(11)
                Divider()
                if !branchError.isEmpty{ContentUnavailableView(L10n.text("Comparaison indisponible", "Comparison unavailable"),systemImage:"exclamationmark.triangle",description:Text(branchError)).frame(maxWidth:.infinity,maxHeight:.infinity)}
                else if let review=branchReview{reviewSidebar(review,selected:branchFile){f in showDiff=true;inspectBranchFile(f)}}
                else{ProgressView(L10n.text("Lecture de la branche…", "Reading branch…")).frame(maxWidth:.infinity,maxHeight:.infinity)}
            }else{ContentUnavailableView(L10n.text("Inspecter une branche", "Inspect a branch"),systemImage:"arrow.triangle.branch",description:Text(L10n.text("Sélectionnez une branche à gauche.", "Select a branch on the left."))).frame(maxWidth:.infinity,maxHeight:.infinity)}
        }
    }
    private func branchTipDetails(_ tip:BranchTip)->some View {
        let formatter=DateFormatter()
        formatter.locale=L10n.locale;formatter.dateStyle = .medium;formatter.timeStyle = .short
        let date=formatter.string(from:tip.committedAt)
        return VStack(alignment:.leading,spacing:4){
            HStack(spacing:5){Image(systemName:"clock").foregroundStyle(accent);Text(L10n.text("Dernier commit", "Last commit")).font(.caption.weight(.medium));Spacer(minLength:2)}
            Text(date).font(.caption.monospacedDigit()).foregroundStyle(.primary)
            Text(tip.subject).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
            HStack(spacing:5){
                Text(tip.author).lineLimit(1);Text("·");Text(String(tip.hash.prefix(8))).font(.caption2.monospaced());Spacer(minLength:2)
                Button{if let repo=store.selected,let branch=selectedBranch{focusBranchInGraph(tip,branch:branch,repo:repo)}}label:{Image(systemName:"location").foregroundStyle(accent)}
                    .buttonStyle(.borderless).iconHelp(L10n.text("Centrer le graphe sur ce commit", "Center graph on this commit"))
            }.font(.caption2).foregroundStyle(.secondary)
        }.padding(9).frame(maxWidth:.infinity,alignment:.leading).background(Color.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:7))
            .help(L10n.text("Date d’enregistrement du dernier commit (heure locale). Git ne conserve pas systématiquement la date de création d’une branche.", "Last commit's committer date (local time). Git does not reliably retain branch creation dates."))
    }
    func reviewSidebar(_ review:ReviewResult,selected:ReviewFile?,onSelect:@escaping(ReviewFile)->Void)->some View{
        let kinds=ChangeKind.allCases.filter{k in review.files.contains{$0.kind==k}}
        return VStack(alignment:.leading,spacing:0){
            HStack(spacing:4){Text(L10n.text("\(review.files.count) fichiers", "\(review.files.count) files")).font(.caption.weight(.semibold));Spacer();LineDelta(adds:review.added,deletes:review.deleted);Menu{Button(L10n.text("Tous", "All")){reviewFilter=nil};ForEach(kinds,id:\.self){k in Button(k.plural){reviewFilter=k}}}label:{Image(systemName:"line.3.horizontal.decrease")}.menuStyle(.borderlessButton).frame(width:22).iconHelp(L10n.text("Filtrer les fichiers", "Filter files"))}.padding(10)
            if review.files.isEmpty{ContentUnavailableView(L10n.text("Aucune différence", "No differences"),systemImage:"checkmark.circle",description:Text(L10n.text("Les deux états contiennent les mêmes fichiers.", "Both states contain the same files."))).frame(maxWidth:.infinity,maxHeight:.infinity)}
            else{ScrollView{LazyVStack(alignment:.leading,spacing:5){ForEach(kinds.filter{reviewFilter==nil || $0==reviewFilter},id:\.self){k in
                let group=review.files.filter{$0.kind==k}
                HStack{Text(k.plural.uppercased()).font(.caption2.weight(.semibold)).tracking(0.6).foregroundStyle(k.color);Spacer();Text("\(group.count)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)}.padding(.horizontal,7).padding(.top,5)
                ForEach(group){f in Button{onSelect(f)}label:{ReviewFileRow(file:f,selected:selected?.id==f.id && showDiff)}.buttonStyle(.plain).contextMenu{Button(L10n.text("Historique du fichier…", "File history…")){openFileHistory(f.path,ref:review.target)}}}
            }}.padding(7)}}
        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
    }
    func stashSidebar(_ snap:GitSnapshot)->some View{
        VStack(alignment:.leading,spacing:10){
            HStack{Text("Stash").font(.headline);Spacer();Text("\(snap.stashes.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)}
            TextField(L10n.text("Nom facultatif", "Optional name"),text:$stashName).textFieldStyle(.roundedBorder)
            Button{store.stash(stashName)}label:{Label(L10n.text("Mettre de côté", "Stash"),systemImage:"tray.and.arrow.down").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent).disabled(!snap.dirty || store.busy || !snap.operation.isEmpty)
            Divider()
            if snap.stashes.isEmpty{ContentUnavailableView(L10n.text("Aucun stash", "No stashes"),systemImage:"tray").frame(maxHeight:.infinity)}
            else{ScrollView{LazyVStack(alignment:.leading,spacing:6){
                Text(L10n.text("Sélectionnez un stash pour examiner les fichiers avant de l’appliquer.", "Select a stash to inspect files before applying it.")).font(.caption2).foregroundStyle(.secondary).padding(.bottom,5)
                ForEach(snap.stashes){st in
                    Button{openStashPreview(st)}label:{
                        HStack(alignment:.top,spacing:9){
                            Image(systemName:"tray.full").foregroundStyle(accent)
                            VStack(alignment:.leading,spacing:4){
                                Text(st.message).font(.caption.weight(.medium)).lineLimit(2)
                                Text(st.ref+" · "+String(st.oid.prefix(7))).font(.caption2.monospaced()).foregroundStyle(.secondary)
                                Text(L10n.text("Aperçu des fichiers", "File preview")).font(.caption2).foregroundStyle(accent)
                            }.frame(maxWidth:.infinity,alignment:.leading)
                            Image(systemName:"chevron.right").font(.caption2).foregroundStyle(.secondary)
                        }.padding(9).background(.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:7)).contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(!mayOpenAdvanced).contextMenu{
                        Button(L10n.text("Afficher l’aperçu…", "Show preview…")){openStashPreview(st)}
                        Button(L10n.text("Appliquer", "Apply")){store.apply(st,pop:false)}.disabled(store.busy || snap.dirty || !snap.operation.isEmpty)
                        Button(L10n.text("Appliquer et retirer (Pop)", "Apply and drop (Pop)")){store.apply(st,pop:true)}.disabled(store.busy || snap.dirty || !snap.operation.isEmpty)
                    }
                }
            }}}
        }.padding(11)
    }
    func worktreeSidebar(_ snap:GitSnapshot)->some View{
        VStack(alignment:.leading,spacing:10){Text("Worktrees").font(.headline)
            ScrollView{VStack(alignment:.leading,spacing:10){ForEach(snap.worktrees){w in
                VStack(alignment:.leading,spacing:6){Text(URL(fileURLWithPath:w.path).lastPathComponent).font(.subheadline.weight(.semibold));Text(w.path).font(.caption2).foregroundStyle(.secondary).lineLimit(2);HStack{Text(w.branch).font(.caption.monospaced()).lineLimit(1);Spacer();if w.path==store.selected{Badge(title:L10n.text("ACTIF", "ACTIVE"),color:accent)}else{Button(L10n.text("Ouvrir", "Open")){store.select(w.path)}.disabled(store.busy)}};Divider()}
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
    private func shortcutHint(_ action:ShortcutAction)->String{
        let binding=shortcuts.binding(action)
        return binding.enabled ? " · "+binding.label:""
    }
    private func rebaseUnavailableHint(_ s:GitSnapshot)->String?{
        if mayPlanRebase{return nil}
        if !mayOpenAdvanced || !s.operation.isEmpty || s.conflicts>0{return L10n.text("Terminez d’abord l’opération ou les conflits en cours.", "Finish the current operation or conflicts first.")}
        if s.dirty{return L10n.text("Enregistrez ou mettez de côté vos modifications locales.", "Commit or stash local changes first.")}
        return L10n.text("Sélectionnez une branche avec des commits.", "Select a branch with commits.")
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
            item(.changes,L10n.text("Modifications locales", "Local changes"),L10n.text("Afficher les fichiers à indexer et le commit", "Show files to stage and commit"),"square.and.pencil","working changes commit",snap != nil),
            item(.head,L10n.text("Afficher HEAD", "Show HEAD"),L10n.text("Dernier commit de la branche active", "Latest commit on active branch"),"location.fill","graph historique",snap?.head.isEmpty == false),
            item(.search,L10n.text("Rechercher un commit", "Search commits"),L10n.text("Recherche dans le graphe affiché", "Search visible graph"),"magnifyingglass","historique SHA auteur",snap != nil),
            item(.compare,L10n.text("Comparer deux références", "Compare two references"),L10n.text("Comparer branches, tags et commits sans changer HEAD", "Compare branches, tags and commits without changing HEAD"),"rectangle.split.2x1","diff compare",snap != nil),
            item(.interactiveRebase,L10n.text("Rebase interactif", "Interactive rebase"),L10n.text("Réorganiser les commits avec aperçu et sauvegarde", "Reorder commits with preview and backup"),"arrow.triangle.branch","rebase squash fixup drop",mayPlanRebase),
            item(.stashPreview,L10n.text("Inspecter les stashes", "Inspect stashes"),L10n.text("Voir les modifications mises de côté", "View stashed changes"),"tray.full","stash diff preview",snap?.stashes.isEmpty==false),
            item(.fetch,L10n.text("Actualiser les références (Fetch)", "Refresh references (Fetch)"),L10n.text("Récupère les références distantes, sans modifier les fichiers", "Fetches remote references without changing files"),"arrow.down.circle","sync remote",snap?.remotes.isEmpty == false),
            item(.pull,L10n.text("Récupérer (Pull)", "Update (Pull)"),snap.flatMap{WorkspaceActions.pullUnavailableReason($0,rebase:false)} ?? L10n.text("Mise à jour fast-forward uniquement", "Fast-forward update only"),"arrow.down.to.line","sync fast forward",snap.map{WorkspaceActions.canPull($0,rebase:false)} ?? false),
            item(.pullRebase,L10n.text("Récupérer avec rebase", "Pull with rebase"),snap.flatMap{WorkspaceActions.pullUnavailableReason($0,rebase:true)} ?? L10n.text("Réapplique les commits locaux sur la branche suivie", "Replays local commits on the tracked branch"),"arrow.triangle.branch","pull rebase",snap.map{WorkspaceActions.canPull($0,rebase:true)} ?? false),
            item(.push,L10n.text("Envoyer (Push)", "Push"),snap.flatMap{WorkspaceActions.pushUnavailableReason($0)} ?? L10n.text("Envoie les commits de la branche active", "Pushes commits from active branch"),"arrow.up.to.line","sync publier",snap.map{WorkspaceActions.canPush($0)} ?? false),
            item(.stash,L10n.text("Mettre de côté (Stash)", "Stash changes"),L10n.text("Conserve les modifications localement", "Keeps changes locally"),"tray.and.arrow.down","stash",snap?.dirty == true && snap?.operation.isEmpty == true),
            item(.recovery,L10n.text("Récupération Git", "Git recovery"),L10n.text("Consulter le reflog local", "View local reflog"),"clock.arrow.circlepath","reflog undo",snap != nil),
            item(.newBranch,L10n.text("Nouvelle branche", "New branch"),L10n.text("Créer une branche depuis HEAD", "Create branch from HEAD"),"plus","branch",snap?.head.isEmpty == false && snap?.operation.isEmpty == true),
            item(.reveal,L10n.text("Afficher dans le Finder", "Show in Finder"),L10n.text("Ouvrir le dossier du dépôt", "Open repository folder"),"folder","finder",store.selected != nil),
            item(.clone,L10n.text("Cloner un dépôt", "Clone repository"),L10n.text("Ajouter un dépôt à partir d’une URL", "Add a repository from a URL"),"arrow.down.to.line","clone")
        ]
        for r in store.sortedRepos{
            let summary=store.summaries[r.path]
            let detail=(summary.map{$0.branch+" · "} ?? "")+r.path.replacingOccurrences(of:FileManager.default.homeDirectoryForCurrentUser.path,with:"~")
            entries.append(QuickEntry(target:.repository(r.path),title:r.name,subtitle:detail,icon:store.repositoryOrder.favorites.contains(r.path) ? "star.fill":"folder",keywords:"dépôt repository",enabled:available))
        }
        for b in snap?.branches ?? []{
            entries.append(QuickEntry(target:.branch(b),title:b.name,subtitle:b.remote ? L10n.text("Branche distante · comparer à HEAD", "Remote branch · compare to HEAD"):L10n.text("Branche locale · comparer à HEAD", "Local branch · compare to HEAD"),icon:b.remote ? "cloud":"arrow.triangle.branch",keywords:"branche branch compare",enabled:available))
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
        if let row=graphResult?.rows.first(where:{$0.id==head}){jumpGraph(to:row.id);inspectCommit(HistoryLine(row.commit,index:0))}else{resetGraphScope(jumpToHead:true)}
    }
    private func statusLabel(_ s:GitSnapshot)->some View {
        let state=RemoteState(s)
        let color:Color=state == .diverged || state == .detached ? .orange : state == .upToDate ? successColor:.secondary
        let counts=s.upstream.isEmpty ? "" : " · ↑\(s.ahead) ↓\(s.behind)"
        return Label(state.title+counts,systemImage:state.icon)
            .font(.caption2.weight(.medium)).foregroundStyle(color).lineLimit(1)
            .help(L10n.text("Comparaison avec la dernière référence distante connue : ", "Comparison with last known remote reference: ")+(s.upstream.isEmpty ? L10n.text("aucune", "none"):s.upstream)+L10n.text(". Fetch actualise cette référence.", ". Fetch updates this reference."))
    }
    private var pullHint:String{store.snapshot.flatMap{WorkspaceActions.pullUnavailableReason($0,rebase:true)} ?? L10n.text("Récupérer les commits distants. Choisis avance rapide ou rebase.", "Retrieve remote commits. Choose fast-forward or rebase.")}
    private var pushHint:String{store.snapshot.flatMap{WorkspaceActions.pushUnavailableReason($0)} ?? L10n.text("Envoyer les commits de cette branche ; Git refuse les historiques divergents.", "Push commits on this branch; Git rejects divergent histories.")}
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
            Button{quickOpen=true}label:{HStack(spacing:5){Image(systemName:"magnifyingglass");Text(shortcuts.binding(.palette).enabled ? shortcuts.binding(.palette).label:"Actions").font(.caption.monospaced())}}.buttonStyle(.bordered).help(L10n.text("Actions rapides, dépôts et branches · ", "Quick actions, repositories and branches · ")+shortcuts.binding(.palette).label).disabled(store.busy || store.resolutionOpen)
            Button{store.retryRepositoryAccess()}label:{Image(systemName:"arrow.clockwise")}.disabled(store.busy || store.loading).iconHelp(L10n.text("Actualiser l’état local (sans contacter le distant)", "Refresh local state (without contacting remote)")+shortcutHint(.refresh))
            Divider().frame(height:25)
            Button{store.fetch()}label:{Label("Fetch",systemImage:"arrow.down.circle")}.disabled(gitActionsDisabled || store.snapshot?.remotes.isEmpty != false).help(L10n.text("Actualiser les références distantes, sans changer tes fichiers.", "Refresh remote references without changing your files."))
            Menu{
                Button(L10n.text("Pull · avance rapide uniquement", "Pull · fast-forward only")){store.pull()}.disabled(store.snapshot.map{!WorkspaceActions.canPull($0,rebase:false)} ?? true)
                Button(L10n.text("Pull avec rebase…", "Pull with rebase…")){store.pull(rebase:true)}.disabled(store.snapshot.map{!WorkspaceActions.canPull($0,rebase:true)} ?? true)
            }label:{Label("Pull",systemImage:"arrow.down.to.line")}.disabled(gitActionsDisabled || !(store.snapshot.map{WorkspaceActions.canPull($0,rebase:true)} ?? false)).help(pullHint)
            Button{store.push()}label:{Label(store.snapshot.map{RemoteState($0) == .unpublished} == true ? "Publier":"Push",systemImage:"arrow.up.to.line")}.buttonStyle(.borderedProminent).disabled(gitActionsDisabled || !(store.snapshot.map{WorkspaceActions.canPush($0)} ?? false)).help(pushHint)
            Menu{
                Button(L10n.text("Comparer deux références…", "Compare two references…")){openReferenceComparison()}.disabled(!mayOpenAdvanced)
                Button(L10n.text("Rebase interactif…", "Interactive rebase…")){openInteractiveRebase()}.disabled(!mayPlanRebase)
                Divider()
                Button(L10n.text("Push forcé protégé (avec lease)…", "Protected force push (with lease)…")){store.push(force:true)}.disabled(gitActionsDisabled || !(store.snapshot.map{WorkspaceActions.canLease($0)} ?? false))
                Divider()
                Button(L10n.text("Cloner un dépôt…", "Clone repository…")){store.showClone=true}
                Button(L10n.text("Initialiser un dépôt…", "Initialize repository…")){store.chooseInitFolder()}
                Divider()
                Button(L10n.text("Afficher dans Finder", "Show in Finder")){if let p=store.selected{NSWorkspace.shared.selectFile(nil,inFileViewerRootedAtPath:p)}}
            }label:{Image(systemName:"ellipsis.circle")}.menuStyle(.borderlessButton).frame(width:30).disabled(store.busy).iconHelp(L10n.text("Autres actions Git", "More Git actions"))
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
            Button{if staged{store.unstage(f)}else{store.stage(f)}}label:{Image(systemName:staged ? "minus.circle":"plus.circle").font(.system(size:16)).foregroundStyle(staged ? .secondary:accent)}.buttonStyle(.plain).disabled(store.busy).iconHelp(f.conflict ? L10n.text("Indexer la résolution", "Stage resolution"):staged ? L10n.text("Désindexer le fichier", "Unstage file"):L10n.text("Indexer le fichier", "Stage file"))
        }.padding(.horizontal,9).padding(.vertical,CGFloat(AsternodPreferences.rowPadding(density))).background(isSelected ? accent.opacity(0.12):Color.clear,in:RoundedRectangle(cornerRadius:7)).contextMenu{
            if f.conflict{Button(L10n.text("Résoudre le conflit…", "Resolve conflict…")){openConflict(f)}.disabled(store.busy)}
            Button(L10n.text("Ouvrir dans l’éditeur", "Open in editor")){if let repo=store.selected{AsternodEditor.open(URL(fileURLWithPath:repo).appendingPathComponent(f.path),preferred:editor)}}
            Button(L10n.text("Afficher dans le Finder", "Show in Finder")){if let repo=store.selected{NSWorkspace.shared.selectFile(URL(fileURLWithPath:repo).appendingPathComponent(f.path).path,inFileViewerRootedAtPath:repo)}}
            if !f.untracked{Button(L10n.text("Historique du fichier…", "File history…")){openFileHistory(f.oldPath ?? f.path,ref:"HEAD")}}
            Divider()
            if GitDiscard.canDiscard(f,mode:.working){Button(f.untracked ? L10n.text("Mettre à la Corbeille…", "Move to Trash…") : L10n.text("Abandonner les modifications non indexées…", "Discard unstaged changes…"),role:.destructive){store.discardFile(f,mode:.working)}.disabled(store.busy || store.snapshot?.operation.isEmpty != true)}
            if GitDiscard.canDiscard(f,mode:.all){Button(L10n.text("Abandonner toutes les modifications…", "Discard all changes…"),role:.destructive){store.discardFile(f,mode:.all)}.disabled(store.busy || store.snapshot?.operation.isEmpty != true)}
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
            HStack{Text(L10n.text("Titre", "Title")).font(.caption.weight(.semibold));Spacer();Text(L10n.text("\(commitText.count) car.", "\(commitText.count) chars")).font(.caption2.monospacedDigit()).foregroundStyle(commitText.count>72 ? Color.orange:Color.secondary)}
            TextField(L10n.text("Résumer les changements…", "Summarize changes…"),text:$commitText).textFieldStyle(.roundedBorder)
            Text(L10n.text("Description (facultative)", "Description (optional)")).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            TextEditor(text:$commitBody).font(.body).scrollContentBackground(.hidden).padding(5).frame(height:58).background(.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:8)).overlay(RoundedRectangle(cornerRadius:8).strokeBorder(.primary.opacity(0.09))).overlay(alignment:.topLeading){if commitBody.isEmpty{Text(L10n.text("Préciser le quoi et le pourquoi…", "Describe what changed and why…")).font(.caption).foregroundStyle(.tertiary).padding(9).allowsHitTesting(false)}}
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
                HStack{VStack(alignment:.leading,spacing:3){Text(L10n.text("Modifications locales", "Local changes")).font(.headline);Text(L10n.text("\(s.files.count) fichier(s) · \(allStaged.count) indexé(s)", "\(s.files.count) file(s) · \(allStaged.count) staged")).font(.caption).foregroundStyle(.secondary)};Spacer();Button{store.stageAll()}label:{Label(L10n.text("Tout indexer", "Stage all"),systemImage:"plus.square.on.square").font(.caption.weight(.medium))}.buttonStyle(.borderless).disabled(s.files.isEmpty || store.busy || s.conflicts>0)}.padding(11)
                if !s.files.isEmpty{
                    HStack(spacing:7){
                        Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                        TextField(L10n.text("Filtrer les fichiers…", "Filter files…"),text:$workingFilter).textFieldStyle(.plain).font(.caption)
                        if !workingFilter.isEmpty{Text("\(visible.count)/\(s.files.count)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary);Button{workingFilter=""}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain).foregroundStyle(.secondary).iconHelp(L10n.text("Effacer le filtre des modifications", "Clear changes filter"))}
                    }.padding(7).background(.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:7)).padding(.horizontal,11).padding(.bottom,8)
                }
                Divider()
                if s.files.isEmpty {ContentUnavailableView(L10n.text("Aucune modification", "No changes"),systemImage:"checkmark.circle",description:Text(L10n.text("Votre arbre de travail est propre.", "Your working tree is clean."))).frame(maxHeight:.infinity)}
                else if visible.isEmpty{ContentUnavailableView.search(text:workingFilter).frame(maxHeight:.infinity)}
                else{ScrollView{LazyVStack(alignment:.leading,spacing:12){if !conflicts.isEmpty{fileGroup(L10n.text("EN CONFLIT", "CONFLICTED"),files:conflicts,staged:false,color:.red)};if !unstaged.isEmpty{fileGroup(L10n.text("À AJOUTER AU COMMIT", "TO STAGE"),files:unstaged,staged:false,color:.orange,stats:workingStats)};if !staged.isEmpty{fileGroup(L10n.text("PRÊTS POUR LE COMMIT", "READY TO COMMIT"),files:staged,staged:true,color:successColor,stats:stagedStats)};if !generated.isEmpty{VStack(alignment:.leading,spacing:4){fileGroup(L10n.text("GÉNÉRÉS AUTOMATIQUEMENT", "AUTOMATICALLY GENERATED"),files:generated,staged:false,color:.secondary);Text(L10n.text("Caches locaux · généralement à ignorer ou à mettre à la Corbeille.", "Local caches · generally ignore or move to Trash.")).font(.caption2).foregroundStyle(.secondary).padding(.horizontal,8)} }}.padding(7)}}
                Divider()
                VStack(alignment:.leading,spacing:9){HStack{Text("Commit").font(.headline);Spacer();Button{if let repo=store.selected{assistantRequest=CommitAssistantRequest(repo:repo)}}label:{Image(systemName:"sparkles")}.buttonStyle(.borderless).disabled(store.busy || allStaged.isEmpty || !s.operation.isEmpty || s.conflicts>0).iconHelp(L10n.text("Proposer un message de commit avec l’IA", "Suggest commit message with AI"), disabledReason:allStaged.isEmpty ? L10n.text("Indexez au moins un fichier.", "Stage at least one file."):nil);Badge(title:L10n.text("\(allStaged.count) indexé(s)", "\(allStaged.count) staged"),color:successColor)}
                    commitMessageFields
                    Button{store.commit(CommitMessage(title:commitText,body:commitBody))}label:{HStack{Image(systemName:"checkmark.circle");Text(L10n.text("Créer le commit", "Create commit"));Spacer();Text(L10n.text("\(allStaged.count) fichier(s)", "\(allStaged.count) file(s)")).font(.caption)}}.buttonStyle(.borderedProminent).controlSize(.large).disabled(store.busy || !CommitMessage(title:commitText,body:commitBody).isValid || allStaged.isEmpty || !s.operation.isEmpty || s.conflicts>0)
                    Text(workingFilter.isEmpty ? L10n.text("Seuls les fichiers indexés seront inclus.", "Only staged files will be included."):L10n.text("Le filtre est visuel : tous les fichiers indexés seront inclus.", "The filter is visual only: all staged files will be included.")).font(.caption2).foregroundStyle(.secondary)
                }.padding(11).background(.bar)
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    @ViewBuilder func workingDiff(_ s:GitSnapshot)->some View {
            VStack(alignment:.leading,spacing:0){
                if let f=file {
                    HStack(spacing:10){VStack(alignment:.leading,spacing:3){Text(URL(fileURLWithPath:f.path).lastPathComponent).font(.headline).lineLimit(1);Text(f.path).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)};Spacer();FocusDiffButton(focused:$focusDiff);if !f.conflict && f.oldPath==nil && s.operation.isEmpty{Menu{if GitDiscard.canDiscard(f,mode:.working){Button(f.untracked ? L10n.text("Mettre à la Corbeille…", "Move to Trash…") : L10n.text("Abandonner les modifications non indexées…", "Discard unstaged changes…"),role:.destructive){store.discardFile(f,mode:.working)}};if GitDiscard.canDiscard(f,mode:.all){Button(L10n.text("Abandonner toutes les modifications…", "Discard all changes…"),role:.destructive){store.discardFile(f,mode:.all)}}}label:{Label(f.untracked ? L10n.text("Corbeille", "Trash"):L10n.text("Abandonner", "Discard"),systemImage:"trash").font(.caption.weight(.medium)).foregroundStyle(.red)}.menuStyle(.borderlessButton).fixedSize().disabled(store.busy)};if f.conflict{Button(L10n.text("Résoudre le conflit…", "Resolve conflict…")){openConflict(f)}.buttonStyle(.borderedProminent).disabled(store.busy)}else{Button{if let repo=store.selected{AsternodEditor.open(URL(fileURLWithPath:repo).appendingPathComponent(f.path),preferred:editor)}}label:{Image(systemName:"arrow.up.right.square")}.iconHelp(L10n.text("Ouvrir dans l’éditeur configuré", "Open in configured editor"));Menu{Button(L10n.text("Modifications locales", "Local changes")){diffStaged=false;loadDiff(f)};Button(L10n.text("Modifications indexées", "Staged changes")){diffStaged=true;loadDiff(f)}}label:{Label(diffStaged ? L10n.text("Indexé", "Staged"):"Local",systemImage:"arrow.left.arrow.right")}.menuStyle(.borderlessButton).fixedSize().disabled(f.untracked)}}.padding(14)
                    HStack(spacing:6){Image(systemName:f.untracked ? "doc.badge.plus":diffStaged ? "checkmark.circle.fill":"pencil.circle").foregroundStyle(diffStaged ? successColor:.secondary);Text(f.untracked ? L10n.text("Nouveau fichier local · absent du prochain commit", "New local file · excluded from next commit"):diffStaged ? L10n.text("Changements déjà inclus dans le prochain commit", "Changes already included in next commit"):L10n.text("Changements locaux non inclus dans le prochain commit", "Local changes excluded from next commit")).font(.caption.weight(.medium)).foregroundStyle(.secondary);Spacer()}.padding(.horizontal,14).padding(.bottom,9)
                    if f.conflict{HStack{Image(systemName:"exclamationmark.triangle");Text(L10n.text("Choisissez les modifications à conserver dans l’éditeur de conflits, puis indexez le résultat.", "Choose changes to keep in the conflict editor, then stage the result.")).font(.caption);Spacer()}.foregroundStyle(.orange).padding(10).background(Color.orange.opacity(0.1))}
                    Divider();if !f.conflict && !f.untracked && f.oldPath==nil && s.operation.isEmpty,let patch=preparedPartial{PartialReviewPanel(patch:patch,raw:diff,staged:diffStaged,isBusy:store.busy){selection,action in store.applyPartial(file:f,raw:diff,selected:selection,action:action)}.id(f.path+"-"+String(diffStaged))}else{DiffDisplay(diff:diff,generated:GeneratedArtifact.detect(f.path),kind:f.untracked ? .untracked:ChangeKind(diffStaged ? String(f.code.prefix(1)):String(f.code.suffix(1))))}
                }else{VStack(spacing:13){Image(systemName:"doc.text.magnifyingglass").font(.system(size:42,weight:.ultraLight)).foregroundStyle(accent.opacity(0.65));Text(L10n.text("Inspecter les changements", "Inspect changes")).font(.title3.weight(.semibold));Text(L10n.text("Sélectionnez un fichier à droite pour comparer\nles modifications ligne par ligne.", "Select a file on the right to compare\nchanges line by line.")).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)}.frame(maxWidth:.infinity,maxHeight:.infinity)}
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    func loadDiff(_ f:GitFile){
        guard let repo=store.selected else{return};let token=UUID();selectionToken=token;let stage=diffStaged;let key=repo+"|"+f.path+"|"+String(stage);if lastDiffKey != key{lastDiffKey=key;diff=L10n.text("Chargement…", "Loading…");preparedPartial=nil}
        Task {let prepared=await Task.detached(priority:.utility){() -> (String,PartialPatch?) in
            var args=["--literal-pathspecs","diff","--no-ext-diff","--no-textconv","--color=never"]
            if stage{args.append("--cached")}
            if f.untracked && !stage{args += ["--no-index","--","/dev/null",f.path]}else{args += ["--",f.path]; if let old=f.oldPath{args.append(old)}}
            let r=Git.read(repo,args)
            let t=String(r.text.prefix(120_000))
            let output=t.isEmpty ? L10n.text("Aucune différence pour cette sélection.", "No differences for this selection."):t+(r.text.count>120_000 ? L10n.text("\n… aperçu tronqué", "\n… truncated preview"):"")
            let patch:PartialPatch?=f.conflict || f.untracked || f.oldPath != nil ? nil:try? PartialPatch.parse(output)
            return (output,patch)
        }.value
        if selectionToken==token,store.selected==repo,diff != prepared.0 {diff=prepared.0;preparedPartial=prepared.1}}
    }
    func inspectBranch(_ branch:GitBranch,focusGraph:Bool=true,refreshGraph:Bool=false){
        guard let repo=store.selected else{return}
        tab = .branches;showDiff=false;reviewFilter=nil;selectedBranch=branch;branchTip=nil;branchReview=nil;branchError="";branchFile=nil;branchPreview=""
        let token=UUID();branchToken=token
        Task{
            let tipResult=await Task.detached(priority:.utility){Result{try GitReview.branchTip(repo,branch)}}.value
            guard branchToken==token,store.selected==repo,tab == .branches,selectedBranch==branch else{return}
            switch tipResult{
            case .failure(let e):branchError=e.localizedDescription
            case .success(let tip):
                branchTip=tip
                // The lightweight tip is available before a potentially huge file comparison.
                if focusGraph{focusBranchInGraph(tip,branch:branch,repo:repo)}
                else if refreshGraph{
                    if graphScopedTip != nil{graphScopedTip=tip.hash;graphScopeName=branch.name}
                    reloadGraph()
                }
                let result=await Task.detached(priority:.utility){Result{try GitReview.branch(repo,branch,tip:tip)}}.value
                guard branchToken==token,store.selected==repo,tab == .branches,selectedBranch==branch else{return}
                switch result{
                case .success(let review):
                    branchReview=review
                    if let first=ChangeKind.allCases.compactMap({k in review.files.first(where:{$0.kind==k})}).first{
                        if autoOpenReview{showDiff=true;inspectBranchFile(first)}else{branchFile=first}
                    }
                case .failure(let e):branchError=e.localizedDescription
                }
            }
        }
    }
    private func focusBranchInGraph(_ tip:BranchTip,branch:GitBranch,repo:String){
        guard store.selected==repo,tab == .branches,selectedBranch==branch else{return}
        focusDiff=false
        if let rows=graphResult?.rows,rows.contains(where:{$0.id==tip.hash}),
           graphScopedTip==nil || graphScopedTip==tip.hash, !graphLoading{
            jumpGraph(to:tip.hash);return
        }
        let token=UUID();graphToken=token;graphLoading=true;graphError=""
        let all=graphAll,limit=graphLimit,page=pageSize
        Task{
            let result=await Task.detached(priority:.utility){Result{try GitGraph.focus(repo,target:tip.hash,all:all,currentLimit:limit,pageSize:page)}}.value
            guard graphToken==token,store.selected==repo else{return}
            graphLoading=false
            guard tab == .branches,selectedBranch==branch,branchTip?.hash==tip.hash else{return}
            switch result{
            case .success(let focused):
                graphScopedTip=focused.scopedTip;graphScopeName=focused.scopedTip == nil ? nil:branch.name
                graphLimit=focused.limit;graphResult=focused.graph
                Task{@MainActor in
                    await Task.yield()
                    if graphToken==token,store.selected==repo,tab == .branches,selectedBranch==branch{jumpGraph(to:tip.hash)}
                }
            case .failure(let e):graphError=e.localizedDescription
            }
        }
    }
    private func resetGraphScope(jumpToHead:Bool=false){
        graphScopedTip=nil;graphScopeName=nil;graphLimit=pageSize
        reloadGraph(jumpToHead:jumpToHead)
    }
    func inspectBranchFile(_ file:ReviewFile){
        guard let repo=store.selected,let review=branchReview else{return};branchFile=file;branchPreview=L10n.text("Chargement…", "Loading…");let token=UUID();branchToken=token
        Task{let result=await Task.detached(priority:.utility){Result{try GitReview.file(repo,review:review,file:file,branch:true)}}.value
            guard branchToken==token,store.selected==repo else{return}
            switch result{case .success(let out):branchPreview=out.isEmpty ? L10n.text("Aucun diff textuel.", "No text diff."):String(out.prefix(150_000))+(out.count>150_000 ? L10n.text("\n… aperçu tronqué", "\n… truncated preview"):"")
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
    func reloadGraph(jumpToHead:Bool=false){
        guard let repo=store.selected else{return}
        let token=UUID();graphToken=token;graphLoading=true;graphError=""
        let all=graphAll,limit=graphLimit,scopedTip=graphScopedTip
        Task{let result=await Task.detached(priority:.utility){Result{try GitGraph.load(repo,all:all,limit:limit,scopedTip:scopedTip)}}.value
            guard graphToken==token,store.selected==repo else{return}
            graphLoading=false
            switch result{
            case .success(let graph):
                graphResult=graph
                if jumpToHead,let head=store.snapshot?.head,let row=graph.rows.first(where:{$0.id==head}){
                    inspectCommit(HistoryLine(row.commit,index:0))
                    Task{@MainActor in await Task.yield();if graphToken==token{jumpGraph(to:head)}}
                    return
                }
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
        let line=HistoryLine(row.commit,index:0),selected=tab == .history && selectedCommit==row.id || tab == .branches && branchTip?.hash==row.id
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
            Button(L10n.text("Comparer avec HEAD…", "Compare with HEAD…")){openReferenceComparison(left:row.id,right:"HEAD")}.disabled(!mayOpenAdvanced)
            Button(L10n.text("Rebase interactif depuis ce commit…", "Interactive rebase from this commit…")){openInteractiveRebase(base:row.id)}.disabled(!mayPlanRebase || row.id==store.snapshot?.head)
            Divider()
            Button(L10n.text("Copier le SHA", "Copy SHA")){let pb=NSPasteboard.general;pb.clearContents();pb.setString(row.id,forType:.string)}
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
                    VStack(alignment:.leading,spacing:3){Text(L10n.text("Historique", "History")).font(.headline);Text(L10n.text("\(rows.count) commits\(graphResult?.hasMore == true ? " affichés" : "") · \(columns) voie\(columns>1 ? "s":"")", "\(rows.count) commits\(graphResult?.hasMore == true ? " shown" : "") · \(columns) lane\(columns>1 ? "s":"")")).font(.caption).foregroundStyle(.secondary)}
                    Spacer(minLength:6)
                    Button{openReferenceComparison()}label:{Image(systemName:"rectangle.split.2x1")}.buttonStyle(.borderless).disabled(!mayOpenAdvanced).iconHelp(L10n.text("Comparer deux références Git", "Compare two Git references")+shortcutHint(.compare), disabledReason:mayOpenAdvanced ? nil:L10n.text("Indisponible pendant une autre opération.", "Unavailable during another operation."))
                    Button{openInteractiveRebase()}label:{Image(systemName:"arrow.triangle.branch")}.buttonStyle(.borderless).disabled(!mayPlanRebase).iconHelp(L10n.text("Rebase interactif", "Interactive rebase")+shortcutHint(.interactiveRebase), disabledReason:rebaseUnavailableHint(s))
                    Button{jumpToHead()}label:{Label("HEAD",systemImage:"location").font(.caption)}.buttonStyle(.borderless).help(L10n.text("Aller au commit de la branche active", "Go to active branch commit")).disabled(s.head.isEmpty)
                    Menu{Picker(L10n.text("Périmètre", "Scope"),selection:$graphAll){Text(L10n.text("Toutes les branches", "All branches")).tag(true);Text(L10n.text("Branche active", "Active branch")).tag(false)}}label:{Label(graphAll ? L10n.text("Toutes", "All"):L10n.text("Active", "Active"),systemImage:"line.3.horizontal.decrease")}.menuStyle(.borderlessButton).fixedSize().iconHelp(L10n.text("Choisir les branches affichées", "Choose which branches are shown"))
                    Menu{Picker(L10n.text("Espacement des voies", "Lane spacing"),selection:$graphLaneScale){Text("Compact").tag(0.75);Text("Normal").tag(1.0);Text(L10n.text("Large", "Wide")).tag(1.35)}}label:{Image(systemName:"slider.horizontal.3")}.menuStyle(.borderlessButton).frame(width:30).iconHelp(L10n.text("Espacement des voies du graphe", "Graph lane spacing"))
                    Button{reloadGraph()}label:{Image(systemName:"arrow.clockwise")}.buttonStyle(.borderless).iconHelp(L10n.text("Actualiser le graphe", "Refresh graph"))
                }.padding(.horizontal,13).padding(.vertical,9)
                if let name=graphScopeName{
                    HStack(spacing:6){
                        Image(systemName:"location.fill").foregroundStyle(accent)
                        Text(L10n.text("Historique ciblé : ", "Focused history: ")+name).lineLimit(1).font(.caption2.monospaced()).help(name)
                        Spacer(minLength:4)
                        Button(L10n.text("Revenir au graphe", "Return to graph")){resetGraphScope()}.buttonStyle(.borderless).font(.caption2)
                    }.padding(.horizontal,12).padding(.bottom,5)
                }
                HStack(spacing:8){
                    Button{graphSearchFocus=true}label:{Image(systemName:"magnifyingglass").foregroundStyle(.secondary)}.buttonStyle(.plain).iconHelp(L10n.text("Rechercher un commit", "Search commits")+shortcutHint(.graphSearch))
                    TextField(L10n.text("Rechercher un commit, une branche, un SHA…", "Search commit, branch or SHA…"),text:$graphSearch).textFieldStyle(.plain).focused($graphSearchFocus).onSubmit{selectGraphMatch(0)}
                    if !graphSearch.isEmpty{Text(matches.isEmpty ? L10n.text("Aucun résultat", "No results"):graphCursor<0 ? L10n.text("\(matches.count) résultat(s)", "\(matches.count) result(s)"):"\(graphCursor+1) / \(matches.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary);Button{selectGraphMatch(-1)}label:{Image(systemName:"chevron.up")}.buttonStyle(.borderless).disabled(matches.isEmpty).iconHelp(L10n.text("Résultat précédent", "Previous result"));Button{selectGraphMatch(1)}label:{Image(systemName:"chevron.down")}.buttonStyle(.borderless).disabled(matches.isEmpty).iconHelp(L10n.text("Résultat suivant", "Next result"));Button{graphSearch=""}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain).foregroundStyle(.secondary).iconHelp(L10n.text("Effacer la recherche de commits", "Clear commit search"))}
                }.padding(7).background(.primary.opacity(0.06),in:RoundedRectangle(cornerRadius:7)).padding(.horizontal,12).padding(.bottom,8)
                HStack(spacing:10){Text(L10n.text("GRAPHE", "GRAPH")).frame(width:graphWidth,alignment:.center);Text("COMMIT").frame(maxWidth:.infinity,alignment:.leading);if wide && graphShowAuthor{Text(L10n.text("AUTEUR", "AUTHOR")).frame(width:100,alignment:.leading)};if graphShowDate{Text("DATE").frame(width:65,alignment:.leading)};if wide && graphShowSHA{Text("SHA").frame(width:76,alignment:.trailing)}}.font(.system(size:9,weight:.semibold)).tracking(0.55).foregroundStyle(.secondary).padding(.trailing,12).padding(.vertical,6).background(.primary.opacity(0.045))
                Divider()
                if !graphError.isEmpty{ContentUnavailableView(L10n.text("Historique indisponible", "History unavailable"),systemImage:"exclamationmark.triangle",description:Text(graphError)).frame(maxWidth:.infinity,maxHeight:.infinity)}
                else if graphLoading && rows.isEmpty{ProgressView(L10n.text("Lecture du graphe…", "Reading graph…")).frame(maxWidth:.infinity,maxHeight:.infinity)}
                else if rows.isEmpty{ContentUnavailableView(L10n.text("Aucun commit", "No commits"),systemImage:"point.topleft.down.to.point.bottomright.curvepath").frame(maxWidth:.infinity,maxHeight:.infinity)}
                else{ScrollViewReader{proxy in ScrollView{
                    LazyVStack(alignment:.leading,spacing:0){
                        Button{selectWorking()}label:{HStack(spacing:10){Image(systemName:s.dirty ? "circle.dashed":"checkmark.circle").foregroundStyle(s.dirty ? .orange:successColor).frame(width:graphWidth);VStack(alignment:.leading,spacing:3){Text(s.dirty ? L10n.text("Modifications en cours", "Changes in progress"):L10n.text("Arbre de travail", "Working tree")).font(.system(size:12,weight:.semibold));Text(s.dirty ? L10n.text("\(s.files.count) fichier(s) · \(s.files.filter(\.staged).count) indexé(s)", "\(s.files.count) file(s) · \(s.files.filter(\.staged).count) staged"):L10n.text("Aucune modification locale", "No local changes")).font(.caption2).foregroundStyle(.secondary)};Spacer();Image(systemName:"chevron.right").foregroundStyle(.secondary)}.padding(.trailing,12).frame(height:42).background(tab == .changes ? accent.opacity(0.13):Color.primary.opacity(0.035))}.buttonStyle(.plain).id("working-tree")
                        ForEach(rows){row in graphCommitRow(row,width:graphWidth,step:step,matched:matches.contains(row.id),wide:wide).id(row.id)}
                        if graphResult?.hasMore==true{HStack{Spacer();Button(graphLoading ? L10n.text("Chargement…", "Loading…"):graphLimit>=5000 ? L10n.text("Limite de 5 000 commits", "5,000 commit limit"):L10n.text("Afficher \(pageSize) commits de plus", "Show \(pageSize) more commits")){graphLimit=AsternodPreferences.nextPage(graphLimit,page:pageSize);reloadGraph()}.buttonStyle(.bordered).disabled(graphLoading || graphLimit>=5000);Spacer()}.padding(12)}
                    }
                }.onChange(of:graphJump){_,_ in if let target=graphTarget{withAnimation(.easeInOut(duration:0.2)){proxy.scrollTo(target,anchor:target=="working-tree" ? .top:.center)}}}.onAppear{if let target=graphTarget{proxy.scrollTo(target,anchor:target=="working-tree" ? .top:.center)}}}}
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
        .onAppear{if graphResult==nil && !graphLoading{graphLimit=pageSize;reloadGraph()}}
    }
    func inspectCommit(_ row:HistoryLine){
        guard let repo=store.selected,let id=row.sha else{return};tab = .history;showDiff=false;reviewFilter=nil;selectedCommit=id;selectedHistory=row;commitReview=nil;commitError="";selectedCommitFile=nil;commitPreview="";let token=UUID();historyToken=token
        Task{let result=await Task.detached(priority:.utility){Result{try GitReview.commit(repo,id)}}.value
            guard historyToken==token,store.selected==repo else{return}
            switch result{case .success(let review):commitReview=review;if let first=ChangeKind.allCases.compactMap({k in review.files.first(where:{$0.kind==k})}).first{if autoOpenReview && tab == .history && selectedCommit==id{showDiff=true;inspectCommitFile(first)}else{selectedCommitFile=first}}
            case .failure(let e):commitError=e.localizedDescription}
        }
    }
    func inspectCommitFile(_ file:ReviewFile){
        guard let repo=store.selected,let review=commitReview else{return};selectedCommitFile=file;commitPreview=L10n.text("Chargement…", "Loading…");let token=UUID();historyToken=token
        Task{let result=await Task.detached(priority:.utility){Result{try GitReview.file(repo,review:review,file:file,branch:false)}}.value
            guard historyToken==token,store.selected==repo else{return}
            switch result{case .success(let out):commitPreview=out.isEmpty ? L10n.text("Aucun diff textuel.", "No text diff."):String(out.prefix(150_000))+(out.count>150_000 ? L10n.text("\n… aperçu tronqué", "\n… truncated preview"):"")
            case .failure(let e):commitPreview=e.localizedDescription}
        }
    }
    func stashes(_ s:GitSnapshot)->some View{VStack(alignment:.leading,spacing:12){HStack{TextField(L10n.text("Nom du stash (facultatif)", "Stash name (optional)"),text:$stashName).textFieldStyle(.roundedBorder);Button{store.stash(stashName)}label:{Label(L10n.text("Stash des modifications", "Stashed changes"),systemImage:"tray.and.arrow.down")}.buttonStyle(.borderedProminent).disabled(!s.dirty || store.busy)}.padding(16);if s.stashes.isEmpty {ContentUnavailableView(L10n.text("Aucun stash", "No stashes"),systemImage:"tray",description:Text(L10n.text("Les modifications mises de côté apparaîtront ici.", "Stashed changes will appear here."))).frame(maxHeight:.infinity)}else{List(s.stashes){st in HStack{VStack(alignment:.leading){Text(st.ref).font(.system(.subheadline,design:.monospaced));Text(st.message).font(.caption).foregroundStyle(.secondary)};Spacer();Button(L10n.text("Appliquer", "Apply")){store.apply(st,pop:false)};Button(L10n.text("Appliquer et retirer", "Apply and drop")){store.apply(st,pop:true)}}.padding(.vertical,6).disabled(store.busy)}}}}
    func worktrees(_ s:GitSnapshot)->some View{List(s.worktrees){w in HStack{Image(systemName:"folder.badge.gearshape").foregroundStyle(accent);VStack(alignment:.leading,spacing:4){Text(URL(fileURLWithPath:w.path).lastPathComponent).font(.headline);Text(w.path).lineLimit(1).truncationMode(.middle).font(.caption).foregroundStyle(.secondary);Text(w.branch).font(.caption.monospaced())};Spacer();if w.path==store.selected{Badge(title:L10n.text("ACTIF", "ACTIVE"),color:accent)}else{Button(L10n.text("Ouvrir", "Open")){store.select(w.path)}.disabled(store.busy)}}.padding(.vertical,6)}}
    var repositoryAccessPanel:some View{
        VStack(spacing:16){
            Image(systemName:"folder.badge.questionmark").font(.system(size:44)).foregroundStyle(.orange)
            Text(L10n.text("Accès au dépôt refusé", "Repository access denied")).font(.title2.weight(.semibold))
            if let repo=store.selected{Text(repo).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled).lineLimit(2)}
            Text(L10n.text("macOS peut demander une autorisation après une mise à jour. Sélectionnez à nouveau ce dossier. Si l'accès est toujours refusé, autorisez Asternod dans Confidentialité et sécurité → Fichiers et dossiers, puis réessayez.", "macOS may request permission after an update. Select this folder again. If access is still denied, allow Asternod in Privacy & Security → Files and Folders, then retry.")).multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth:510)
            HStack(spacing:10){
                Button{store.authorizeRepositoryAgain()}label:{Label(L10n.text("Réautoriser le dossier", "Allow folder again"),systemImage:"folder.badge.plus")}.buttonStyle(.borderedProminent)
                Button{store.openFolderPrivacySettings()}label:{Label(L10n.text("Réglages macOS", "macOS Settings"),systemImage:"gearshape")}.buttonStyle(.bordered)
                Button{store.retryRepositoryAccess()}label:{Label(L10n.text("Réessayer", "Retry"),systemImage:"arrow.clockwise")}.buttonStyle(.bordered)
            }.disabled(store.loading || store.authorizingRepository || store.busy)
            Text(L10n.text("Les actualisations automatiques sont suspendues pour ce dépôt. Aucun commit, pull ou push n'est relancé automatiquement.", "Automatic refresh is paused for this repository. No commit, pull or push is automatically replayed.")).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }.padding(32).frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    var footer:some View{VStack(alignment:.leading,spacing:0){HStack{if store.busy{ProgressView().controlSize(.small)}else{Circle().fill(store.failed ? Color.red:accent).frame(width:7,height:7)};Text(store.message.isEmpty ? L10n.text("État local · aucune opération automatique", "Local state · no automatic operation"):store.message).font(.caption).lineLimit(1).foregroundStyle(store.failed ? Color.red:.secondary);Spacer();Button{settingsTab="shortcuts";openSettings()}label:{Label(L10n.text("Raccourcis", "Shortcuts"),systemImage:"keyboard").font(.caption)}.buttonStyle(.borderless).foregroundStyle(.secondary).help(L10n.text("Consulter et personnaliser les raccourcis", "View and customize shortcuts"));if let date=store.refreshed{Text(date,style:.time).font(.caption).foregroundStyle(.secondary)};if !store.result.isEmpty{Button(logVisible ? L10n.text("Masquer", "Hide"):L10n.text("Détails", "Details")){logVisible.toggle()}.buttonStyle(.borderless)}}.padding(.horizontal,16).padding(.vertical,9);if (logVisible || store.failed) && !store.result.isEmpty{ScrollView{Text(store.result).font(.system(size:11,design:.monospaced)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading).padding(10)}.frame(maxHeight:120).background(Color.primary.opacity(0.04))}}}
}

struct MenuPanel:View{
    @AppStorage(L10n.storageKey) private var interfaceLanguage=InterfaceLanguage.french
    @AppStorage("gitlaneTheme") private var theme="system"
    @ObservedObject var store:Workspace
    @Environment(\.openWindow) private var openWindow
    var body:some View{
        let _ = interfaceLanguage
        VStack(alignment:.leading,spacing:13){
        HStack(spacing:9){LaneMark(size:32);VStack(alignment:.leading,spacing:1){Text("Asternod").font(.system(size:17,weight:.semibold,design:.rounded));Text(L10n.text("Dépôts locaux", "Local repositories")).font(.caption2).foregroundStyle(.secondary)};Spacer();Button{store.retryRepositoryAccess()}label:{Image(systemName:"arrow.clockwise")}.buttonStyle(.borderless).iconHelp(L10n.text("Actualiser l’état local", "Refresh local state"))}
        Divider()
        Picker(L10n.text("Dépôt", "Repository"),selection:$store.selected){Text(L10n.text("Sélectionner…", "Select…")).tag(String?.none);ForEach(store.repos){r in Text(r.name).tag(Optional(r.path))}}.disabled(store.busy || store.resolutionOpen)
        if let s=store.snapshot{HStack{Label(s.branch,systemImage:"arrow.triangle.branch").font(.system(.subheadline,design:.monospaced)).lineLimit(1);Spacer();Badge(title:"↑\(s.ahead) ↓\(s.behind)",color:accent)};HStack{Badge(title:L10n.text("\(s.files.count) modifié(s)", "\(s.files.count) modified"),color:s.dirty ? .orange:successColor);Badge(title:L10n.text("\(s.files.filter(\.staged).count) indexé(s)", "\(s.files.filter(\.staged).count) staged"),color:.secondary);Spacer()};if !s.operation.isEmpty || s.conflicts>0{Label(s.operation.isEmpty ? L10n.text("Conflits à résoudre", "Conflicts to resolve"):"\(s.operation) en cours",systemImage:"exclamationmark.triangle").foregroundStyle(.orange).font(.caption)}
            HStack(spacing:8){Button{store.fetch()}label:{Label("Fetch",systemImage:"arrow.clockwise").frame(maxWidth:.infinity)};Button{store.pull()}label:{Label("Pull",systemImage:"arrow.down").frame(maxWidth:.infinity)};Button{store.push()}label:{Label("Push",systemImage:"arrow.up").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent)}.controlSize(.large).disabled(store.busy)
            HStack{Menu("Branches"){ForEach(s.branches.filter{!$0.remote && $0.name != s.branch}){b in Button(b.name){store.switchBranch(b)}}}.disabled(store.busy);Button("Stash"){store.stash("")}.disabled(store.busy || !s.dirty);Button("Commit…"){openWindow(id:"workspace");NSApp.activate(ignoringOtherApps:true)}}
        }else if store.accessDiagnostic != nil{Text(L10n.text("Accès au dépôt refusé", "Repository access denied")).foregroundStyle(.orange).font(.caption);Button(L10n.text("Réautoriser le dossier", "Allow folder again")){store.authorizeRepositoryAgain()}.disabled(store.loading || store.authorizingRepository);Button(L10n.text("Réglages macOS", "macOS Settings")){store.openFolderPrivacySettings()}.buttonStyle(.borderless)}else{Text(L10n.text("Sélectionnez un dépôt local.", "Select a local repository.")).foregroundStyle(.secondary).font(.caption)}
        Divider()
        Button{openWindow(id:"workspace");NSApp.activate(ignoringOtherApps:true)}label:{Label(L10n.text("Ouvrir Asternod", "Open Asternod"),systemImage:"rectangle.on.rectangle").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent).controlSize(.large)
        HStack{Button(L10n.text("Ajouter", "Add")){store.chooseFolder(scan:false)}.buttonStyle(.borderless);Button(L10n.text("Cloner", "Clone")){openWindow(id:"workspace");NSApp.activate(ignoringOtherApps:true);store.showClone=true}.buttonStyle(.borderless);Spacer();SettingsLink{Label(L10n.text("Réglages", "Settings"),systemImage:"gearshape")}.buttonStyle(.borderless);Button(L10n.text("Quitter", "Quit")){NSApp.terminate(nil)}.buttonStyle(.borderless).disabled(store.busy)}
        if !store.message.isEmpty{Text(store.message).font(.caption).lineLimit(2).foregroundStyle(store.failed ? Color.red:.secondary)}
    }.padding(17).frame(width:370).tint(accent).preferredColorScheme(theme=="light" ? .light:theme=="dark" ? .dark:nil).onAppear{if !store.busy{store.refresh()}}}
}
struct AsternodCommands:Commands{
    @AppStorage(L10n.storageKey) private var interfaceLanguage=InterfaceLanguage.french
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
        let _ = interfaceLanguage

        CommandMenu(L10n.text("Dépôt", "Repository")){
            Button(L10n.text("Ouvrir Asternod", "Open Asternod")){openWindow(id:"workspace");NSApp.activate(ignoringOtherApps:true)}
            Button(L10n.text("Assistant de configuration…", "Setup assistant…")){openWindow(id:"workspace");NSApp.activate(ignoringOtherApps:true);store.showOnboarding=true}.disabled(store.busy || store.resolutionOpen)
            Divider()
            Button(L10n.text("Ajouter un dépôt…", "Add repository…")){openWindow(id:"workspace");store.chooseFolder(scan:false)}.keyboardShortcut(shortcuts.binding(.addRepo).keyboardShortcut).disabled(store.busy)
            Button(L10n.text("Cloner un dépôt…", "Clone repository…")){openWindow(id:"workspace");NSApp.activate(ignoringOtherApps:true);store.showClone=true}.keyboardShortcut(shortcuts.binding(.cloneRepo).keyboardShortcut).disabled(store.busy)
            Button(L10n.text("Initialiser un dépôt…", "Initialize repository…")){openWindow(id:"workspace");store.chooseInitFolder()}.disabled(store.busy)
            Button(L10n.text("Scanner un dossier…", "Scan folder…")){openWindow(id:"workspace");store.chooseFolder(scan:true)}.disabled(store.busy)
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
            Button(L10n.text("Actualiser l’état local", "Refresh local state")){store.retryRepositoryAccess()}.keyboardShortcut(shortcuts.binding(.refresh).keyboardShortcut).disabled(store.loading || store.busy)
            Divider()
            Button("Fetch"){store.fetch()}.disabled(store.busy || store.resolutionOpen || store.snapshot==nil)
            Button("Pull (fast-forward)"){store.pull()}.disabled(store.busy || store.resolutionOpen || store.snapshot==nil)
            Button(L10n.text("Pull avec rebase", "Pull with rebase")){store.pull(rebase:true)}.disabled(store.busy || store.resolutionOpen || store.snapshot==nil)
            Button("Push"){store.push()}.disabled(store.busy || store.resolutionOpen || store.snapshot==nil)
            Divider()
            Button(L10n.text("Mettre de côté (stash)", "Stash changes")){store.stash("")}.disabled(store.busy || store.resolutionOpen || store.snapshot?.dirty != true)
        }
        CommandGroup(replacing:.appTermination){
            Button(L10n.text("Quitter Asternod", "Quit Asternod")){NSApp.terminate(nil)}.keyboardShortcut("q",modifiers:.command).disabled(store.busy)
        }
    }
}
@main struct AsternodApp:App{
    static let statusIcon:NSImage = {let image=NSImage(size:NSSize(width:19,height:19),flipped:false){_ in
        NSColor.black.setStroke();NSColor.black.setFill();let points:[NSPoint]=[NSPoint(x:9.5,y:9),NSPoint(x:9.5,y:16),NSPoint(x:16,y:11.5),NSPoint(x:13.6,y:3),NSPoint(x:5.4,y:3),NSPoint(x:3,y:11.5)];let p=NSBezierPath();p.lineWidth=1.2;p.lineCapStyle = .round;for tip in points.dropFirst(){p.move(to:points[0]);p.line(to:tip)};p.stroke();for (i,tip) in points.enumerated(){let r:CGFloat=i==0 ? 1.65:1.35;NSBezierPath(ovalIn:NSRect(x:tip.x-r,y:tip.y-r,width:r*2,height:r*2)).fill()};return true};image.isTemplate=true;image.accessibilityDescription="Asternod";return image}()
    @StateObject private var store=Workspace()
    @AppStorage("arborMenuBarExtra") private var menuBarExtra=true
    @AppStorage(L10n.storageKey) private var interfaceLanguage=InterfaceLanguage.french
    var body:some Scene{
        Window("Asternod",id:"workspace"){WorkspaceView(store:store).environment(\.locale,interfaceLanguage.locale)}.defaultSize(width:1230,height:780).commands{AsternodCommands(store:store)}
        Settings{AsternodSettings(store:store).environment(\.locale,interfaceLanguage.locale)}
        MenuBarExtra(isInserted:$menuBarExtra){MenuPanel(store:store).environment(\.locale,interfaceLanguage.locale)}label:{Image(nsImage:Self.statusIcon)}.menuBarExtraStyle(.window)
    }
}
