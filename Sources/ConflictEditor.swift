import SwiftUI
import AppKit

struct ConflictEditorRequest:Identifiable {
    let id=UUID()
    let repo:String
    let path:String
    let files:[String]
}
private enum ConflictReviewMode:String,CaseIterable,Identifiable {case blocks="Conflits",versions="Versions intégrales";var id:String{rawValue}}
private enum ResultReviewMode:String,CaseIterable,Identifiable {case block="Bloc actif",file="Fichier fusionné",edit="Modifier";var id:String{rawValue}}

struct ConflictEditorView:View {
    let request:ConflictEditorRequest
    let onSave:(ConflictResolution,String?,@escaping(Bool,String)->Void)->Void
    let onClose:()->Void
    let onSwitch:(String)->Void
    @State private var snapshot:ConflictSnapshot?
    @State private var result=""
    @State private var choices:[Int:ConflictChoice]=[:]
    @State private var custom:[Int:ConflictLineSelection]=[:]
    @State private var confirmed=Set<Int>()
    @State private var whole:ConflictFileChoice?
    @State private var manual=false
    @State private var resultMode:ResultReviewMode = .block
    @State private var loading=true
    @State private var saving=false
    @State private var error=""
    @State private var mode:ConflictReviewMode = .blocks
    @State private var blockIndex=0
    @State private var showBase=false
    @State private var showOutline=true
    @State private var wrap=true
    @AppStorage("asternodMergeResultBelow") private var resultBelow=true
    @State private var confirmClose=false
    @State private var confirmRebuild=false
    @State private var pendingWhole:ConflictFileChoice?
    @State private var confirmWhole=false
    @State private var nextFile:String?
    @State private var confirmSwitch=false
    @State private var jumpToken=UUID()
    private let currentColor=Color(nsColor:.systemBlue)
    private let incomingColor=Color(nsColor:.systemOrange)
    private var blocks:[ConflictBlock]{snapshot?.document.blocks ?? []}
    private var resolved:Int{confirmed.count}
    private var validText:Bool{snapshot != nil && (try? ConflictDocument.validateResult(result)) != nil}
    private var valid:Bool{validText && (whole != nil || manual || confirmed.count==blocks.count)}
    private var active:ConflictBlock?{blocks.indices.contains(blockIndex) ? blocks[blockIndex]:nil}
    private var modified:Bool{snapshot.map{$0.raw != result} ?? false}
    private var nextFileCandidate:String?{request.files.first{$0 != request.path}}
    private var filename:String{URL(fileURLWithPath:request.path).lastPathComponent}

    var body:some View {
        let a=AnyView(editorBody.alert(L10n.text("Quitter sans enregistrer ?", "Quit without saving?"),isPresented:$confirmClose){Button(L10n.text("Rester", "Stay"),role:.cancel){};Button(L10n.text("Quitter", "Quit"),role:.destructive){onClose()}}message:{Text(L10n.text("Les choix et retouches de cette page seront perdus. Le fichier Git reste inchangé.", "Choices and edits on this page will be lost. The Git file stays unchanged."))})
        let b=AnyView(a.alert(L10n.text("Remplacer les retouches ?", "Replace manual edits?"),isPresented:$confirmRebuild){Button(L10n.text("Annuler", "Cancel"),role:.cancel){};Button(L10n.text("Recalculer", "Recalculate")){manual=false;whole=nil;resultMode = .block;rebuild()}}message:{Text(L10n.text("Le résultat sera reconstruit uniquement à partir des choix par bloc et lignes.", "The result will be rebuilt using block and line choices only."))})
        let c=AnyView(b.alert(L10n.text("Remplacer par le fichier complet ?", "Replace with entire file?"),isPresented:$confirmWhole){Button(L10n.text("Annuler", "Cancel"),role:.cancel){pendingWhole=nil};Button(L10n.text("Remplacer", "Replace")){if let pendingWhole{applyWhole(pendingWhole)};pendingWhole=nil}}message:{Text(L10n.text("Vos retouches manuelles seront remplacées par cette version entière du fichier.", "Your manual edits will be replaced by this entire file version."))})
        return c.alert(L10n.text("Changer de fichier sans enregistrer ?", "Switch file without saving?"),isPresented:$confirmSwitch){Button(L10n.text("Rester", "Stay"),role:.cancel){nextFile=nil};Button(L10n.text("Changer", "Switch"),role:.destructive){if let nextFile{onSwitch(nextFile)}}}message:{Text(L10n.text("La résolution actuelle ne sera pas enregistrée.", "The current resolution will not be saved."))}
    }
    private var editorBody:some View {
        VStack(alignment:.leading,spacing:0){
            header
            Divider()
            if loading{ProgressView(L10n.text("Lecture du conflit…", "Reading conflict…")).frame(maxWidth:.infinity,maxHeight:.infinity)}
            else if let snapshot{workspace(snapshot)}
            else{ContentUnavailableView(L10n.text("Éditeur interne indisponible", "Built-in editor unavailable"),systemImage:"exclamationmark.triangle",description:Text(error)).frame(maxWidth:.infinity,maxHeight:.infinity)}
            if snapshot != nil && !error.isEmpty{Label(error,systemImage:"exclamationmark.triangle").font(.caption).foregroundStyle(.red).padding(10)}
            Divider()
            footer
        }.frame(minWidth:830,minHeight:590).background(Color(nsColor:.windowBackgroundColor))
        .task(id:request.id){await load()}
    }
    private func load()async{
        let repo=request.repo,path=request.path
        let loaded=await Task.detached(priority:.utility){Result{try GitConflict.prepare(repo,path:path)}}.value
        guard !Task.isCancelled else{return}
        loading=false
        switch loaded{case .success(let value):snapshot=value;result=value.raw
        case .failure(let e):error=e.localizedDescription}
    }
    private var header:some View{
        HStack(spacing:12){
            LaneMark(size:30)
            Button{leave()}label:{Label(L10n.text("Dépôt", "Repository"),systemImage:"chevron.left").font(.subheadline.weight(.medium))}.buttonStyle(.borderless)
            Divider().frame(height:30)
            VStack(alignment:.leading,spacing:3){
                Text(filename).font(.system(size:17,weight:.semibold,design:.rounded))
                Text(request.path).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).help(request.path)
            }
            Spacer(minLength:6)
            if let snapshot{Label(snapshot.operation.isEmpty ? "CONFLIT":snapshot.operation.uppercased(),systemImage:"arrow.triangle.merge").font(.caption.weight(.semibold)).foregroundStyle(.orange).padding(.horizontal,10).padding(.vertical,6).background(.orange.opacity(0.10),in:Capsule())}
            if !blocks.isEmpty{progressBadge}
            Button{showOutline.toggle()}label:{Image(systemName:"sidebar.left")}.buttonStyle(.borderless).iconHelp(showOutline ? L10n.text("Masquer la navigation des conflits", "Hide conflict navigation"):L10n.text("Afficher la navigation des conflits", "Show conflict navigation"))
        }.padding(.horizontal,15).padding(.vertical,11).background(.bar)
    }
    private var progressBadge:some View{
        VStack(alignment:.trailing,spacing:5){
            Text(whole != nil ? L10n.text("Fichier entier", "Entire file") : L10n.text("\(resolved)/\(blocks.count) blocs validés", "\(resolved)/\(blocks.count) blocks confirmed")).font(.caption.weight(.semibold))
            ProgressView(value:whole != nil ? 1:Double(resolved)/Double(max(1,blocks.count))).frame(width:120)
        }.foregroundStyle(valid ? .green:.secondary)
    }
    private func workspace(_ value:ConflictSnapshot)->some View {
        HStack(spacing:0){
            if showOutline{outline(value).frame(width:190);Divider()}
            VStack(spacing:0){
                toolbar(value)
                Divider()
                if resultBelow{
                    VSplitView{comparison(value).frame(minHeight:270);resultPanel.frame(minHeight:180)}
                }else{
                    HSplitView{comparison(value).frame(minWidth:350);resultPanel.frame(minWidth:280)}
                }
            }
        }.disabled(saving)
    }
    private func outline(_ value:ConflictSnapshot)->some View{
        VStack(alignment:.leading,spacing:0){
            HStack{Text(L10n.text("FICHIERS EN CONFLIT", "CONFLICTING FILES")).font(.caption2.weight(.semibold)).tracking(0.5).foregroundStyle(.secondary);Spacer();Text("\(request.files.count)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)}.padding(12)
            ScrollView{LazyVStack(alignment:.leading,spacing:3){ForEach(request.files,id:\.self){path in fileItem(path)}}.padding(.horizontal,7)}
                .frame(maxHeight:160)
            Divider()
            HStack{Text(L10n.text("BLOCS DU FICHIER", "FILE BLOCKS")).font(.caption2.weight(.semibold)).tracking(0.5).foregroundStyle(.secondary);Spacer();Text("\(blocks.count)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)}.padding(12)
            ScrollView{LazyVStack(alignment:.leading,spacing:3){ForEach(blocks){block in blockItem(value,block)}}.padding(.horizontal,7)}
            Spacer(minLength:0)
            VStack(alignment:.leading,spacing:5){Label(L10n.text("En attente", "Pending"),systemImage:"circle.dashed").foregroundStyle(.orange);Label(L10n.text("Choix à valider", "Pending choice"),systemImage:"circle.lefthalf.filled").foregroundStyle(Color.accentColor);Label(L10n.text("Validé", "Confirmed"),systemImage:"checkmark.circle.fill").foregroundStyle(.green)}.font(.caption2).padding(12)
        }.background(Color(nsColor:.controlBackgroundColor))
    }
    private func fileItem(_ path:String)->some View {
        let active=path==request.path
        return Button{if !active{switchFile(path)}}label:{HStack(spacing:6){Image(systemName:active ? "doc.text.fill":"doc.text").foregroundStyle(active ? Color.accentColor:.orange);VStack(alignment:.leading,spacing:3){Text(URL(fileURLWithPath:path).lastPathComponent).font(.caption.weight(active ? .semibold:.regular)).lineLimit(1);Text(path).font(.caption2.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)};Spacer(minLength:1)}.padding(7).background(active ? Color.accentColor.opacity(0.12):Color.clear,in:RoundedRectangle(cornerRadius:7)).contentShape(Rectangle())}.buttonStyle(.plain)
    }
    private func blockItem(_ value:ConflictSnapshot,_ block:ConflictBlock)->some View{
        let selected=active?.id==block.id
        let state=blockState(block)
        let context=value.document.context(for:block)
        let title=context.before.last(where:{!$0.trimmingCharacters(in:.whitespaces).isEmpty})?.trimmingCharacters(in:.whitespaces) ?? L10n.text("Bloc de modifications", "Change block")
        return Button{navigate(block.id)}label:{HStack(alignment:.top,spacing:7){Image(systemName:state.icon).foregroundStyle(state.color);VStack(alignment:.leading,spacing:3){Text(L10n.text("Conflit \(block.id+1)", "Conflict \(block.id+1)")).font(.caption.weight(.semibold));Text(title).font(.caption2).foregroundStyle(.secondary).lineLimit(1)};Spacer(minLength:2)}.padding(8).background(selected ? Color.accentColor.opacity(0.12):Color.clear,in:RoundedRectangle(cornerRadius:7)).contentShape(Rectangle())}.buttonStyle(.plain)
    }
    private func blockState(_ block:ConflictBlock)->(icon:String,color:Color){
        if confirmed.contains(block.id){return("checkmark.circle.fill",.green)}
        if custom[block.id] != nil || (choices[block.id] ?? .unresolved) != .unresolved{return("circle.lefthalf.filled",Color.accentColor)}
        return("circle.dashed",.orange)
    }
    private func toolbar(_ value:ConflictSnapshot)->some View{
        HStack(spacing:10){
            Picker("Mode",selection:$mode){ForEach(ConflictReviewMode.allCases){m in Text(L10n.label(m.rawValue)).tag(m)}}.labelsHidden().pickerStyle(.segmented).frame(width:230)
            Spacer(minLength:4)
            Button{wrap.toggle()}label:{Label(L10n.text("Retour ligne", "Wrap lines"),systemImage:"text.word.spacing")}.buttonStyle(.borderless).foregroundStyle(wrap ? Color.accentColor:.secondary).help(L10n.text("Activer/désactiver le retour à la ligne", "Toggle line wrapping"))
            Button{resultBelow.toggle()}label:{Image(systemName:resultBelow ? "rectangle.split.2x1":"rectangle.split.1x2")}.buttonStyle(.borderless).iconHelp(resultBelow ? L10n.text("Placer le résultat à droite", "Place result on right"):L10n.text("Placer le résultat en dessous", "Place result below"))
            Menu{Button(L10n.text("Tout le fichier actuel", "Entire current file")){chooseWhole(.current)};Button(L10n.text("Tout le fichier entrant", "Entire incoming file")){chooseWhole(.incoming)};if value.base != nil{Button(L10n.text("Tout le fichier de base", "Entire base file")){chooseWhole(.base)}}}label:{Label(L10n.text("Fichier entier", "Entire file"),systemImage:"doc.on.doc")}.fixedSize()
        }.padding(9).background(Color(nsColor:.controlBackgroundColor))
    }
    @ViewBuilder private func comparison(_ value:ConflictSnapshot)->some View{
        if mode == .versions{fullVersions(value)}
        else if let block=active{blockComparison(value,block)}
        else{ContentUnavailableView(L10n.text("Aucun marqueur de conflit", "No conflict markers"),systemImage:"checkmark.circle",description:Text(L10n.text("Vérifiez le résultat ou choisissez l’une des versions intégrales.", "Review the result or choose an entire file version."))).frame(maxWidth:.infinity,maxHeight:.infinity)}
    }
    private func blockComparison(_ value:ConflictSnapshot,_ block:ConflictBlock)->some View{
        VStack(alignment:.leading,spacing:0){
            blockToolbar(block)
            Divider()
            comparisonHeaders(value,block).frame(height:46)
            Divider()
            alignedRows(value,block)
            if showBase{basePanel(block).padding(8)}
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    private func blockToolbar(_ block:ConflictBlock)->some View{
        HStack(spacing:8){
            Button{navigate(blockIndex-1)}label:{Image(systemName:"chevron.left")}.disabled(blockIndex==0).iconHelp(L10n.text("Bloc de conflit précédent", "Previous conflict block"))
            Text(L10n.text("Bloc \(block.id+1)/\(blocks.count)", "Block \(block.id+1)/\(blocks.count)")).font(.caption.weight(.semibold)).monospacedDigit()
            Button{navigate(blockIndex+1)}label:{Image(systemName:"chevron.right")}.disabled(blockIndex+1>=blocks.count).iconHelp(L10n.text("Bloc de conflit suivant", "Next conflict block"))
            Divider().frame(height:18)
            Button(L10n.text("Les deux", "Both")){chooseBlock(block,.both)}
            if block.base != nil{Button(L10n.text("Garder la base", "Keep base")){chooseBlock(block,.base)};Button{showBase.toggle()}label:{Image(systemName:"eye")}.iconHelp(showBase ? L10n.text("Masquer la base commune", "Hide common base"):L10n.text("Afficher la base commune", "Show common base"))}
            Menu{Button(L10n.text("Supprimer le bloc", "Remove block")){custom[block.id]=ConflictLineSelection();confirmed.insert(block.id);applyBlockEdits()};Button(L10n.text("Réinitialiser le bloc", "Reset block")){chooseBlock(block,.unresolved)}}label:{Image(systemName:"ellipsis.circle")}.fixedSize().iconHelp(L10n.text("Autres actions sur ce bloc", "More actions for this block"))
            Spacer(minLength:4)
            if confirmed.contains(block.id){Label(L10n.text("Validé", "Confirmed"),systemImage:"checkmark.circle.fill").font(.caption).foregroundStyle(.green)}
            else if custom[block.id] != nil{Button(L10n.text("Valider ce bloc", "Confirm block")){confirmed.insert(block.id)}.buttonStyle(.borderedProminent).controlSize(.small)}
            else{Text(L10n.text("Cochez les lignes à conserver", "Select lines to keep")).font(.caption).foregroundStyle(.secondary)}
        }.buttonStyle(.borderless).controlSize(.small).padding(9)
    }
    private func comparisonHeaders(_ value:ConflictSnapshot,_ block:ConflictBlock)->some View{
        let context=value.document.context(for:block)
        return HStack(spacing:0){
            sideHeader(block,side:.current,label:context.labelCurrent.isEmpty || context.labelCurrent=="HEAD" ? value.branch:context.labelCurrent,rebase:value.operation=="rebase")
            Divider().frame(height:46)
            sideHeader(block,side:.incoming,label:context.labelIncoming,rebase:value.operation=="rebase")
        }
    }
    private enum Side {case current,incoming;var title:String{self == .current ? L10n.text("ACTUEL", "CURRENT"):L10n.text("À INTÉGRER", "INCOMING")};var choice:ConflictChoice{self == .current ? .current:.incoming}}
    private func sideHeader(_ block:ConflictBlock,side:Side,label:String,rebase:Bool)->some View{
        let selection=lineSelection(block)
        let selected=side == .current ? selection.current.count:selection.incoming.count
        let total=side == .current ? block.current.count:block.incoming.count
        let color=side == .current ? currentColor:incomingColor
        return HStack(spacing:6){VStack(alignment:.leading,spacing:3){Text(side.title+" · "+(label.isEmpty ? (rebase ? L10n.text("commit rejoué", "replayed commit"):"autre version"):label)).font(.caption.weight(.semibold)).foregroundStyle(color).lineLimit(1).help(side.title+" · "+label);Text((rebase && side == .current ? L10n.text("Destination du rebase · ", "Rebase destination · "):"")+"\(selected)/\(total) lignes retenues").font(.caption2).foregroundStyle(.secondary).lineLimit(1)};Spacer(minLength:3);Button{chooseBlock(block,side.choice)}label:{Label(L10n.text("Garder ce bloc", "Keep this block"),systemImage:"checkmark").font(.caption.weight(.medium))}.buttonStyle(.bordered).tint(color).controlSize(.small)}.padding(9).frame(maxWidth:.infinity,alignment:.leading).background(color.opacity(0.075))
    }
    private func alignedRows(_ value:ConflictSnapshot,_ block:ConflictBlock)->some View{
        let context=value.document.context(for:block)
        let comparison=ConflictComparison.align(block.current,block.incoming)
        let a=ConflictComparison.uniqueLineStart(block.current,in:value.current)
        let b=ConflictComparison.uniqueLineStart(block.incoming,in:value.incoming)
        return GeometryReader{geo in
            ScrollView(wrap ? .vertical:[.vertical,.horizontal]){
                VStack(alignment:.leading,spacing:0){
                    contextRows(context.before.filter{!$0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}).id("before-"+String(block.id))
                    HStack{Label(L10n.text("ZONE DE CONFLIT", "CONFLICT AREA"),systemImage:"exclamationmark.circle").font(.caption2.weight(.semibold)).foregroundStyle(.orange);Spacer()}.padding(.horizontal,9).padding(.vertical,5).background(.orange.opacity(0.06))
                    LazyVStack(alignment:.leading,spacing:0){
                        ForEach(comparison){row in
                            HStack(alignment:.top,spacing:0){
                                cell(block,index:row.current,side:.current,start:a).frame(width:max(160,(geo.size.width-1)/2),alignment:.leading)
                                Rectangle().fill(Color.primary.opacity(0.12)).frame(width:1,height:25)
                                cell(block,index:row.incoming,side:.incoming,start:b).frame(width:max(160,(geo.size.width-1)/2),alignment:.leading)
                            }.frame(minHeight:24).fixedSize(horizontal:false,vertical:true).background(row.same ? Color.primary.opacity(0.025):Color.orange.opacity(0.028))
                        }
                    }.id("comparison-"+String(block.id))
                    contextRows(context.after.filter{!$0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}).id("after-"+String(block.id))
                }.frame(minWidth:geo.size.width,alignment:.leading).padding(.vertical,4)
            }
        }.background(Color(nsColor:.textBackgroundColor))
    }
    private func contextRows(_ lines:[String])->some View{
        VStack(alignment:.leading,spacing:0){
            ForEach(Array(lines.enumerated()),id:\.offset){_,line in
                HStack(alignment:.top,spacing:8){Image(systemName:"equal").font(.caption2).foregroundStyle(.tertiary).frame(width:22);Text(MergeSyntax.color(line)).font(.system(.caption,design:.monospaced)).foregroundStyle(.secondary).lineLimit(wrap ? nil:1);Spacer(minLength:4)}.padding(.horizontal,8).padding(.vertical,3).background(Color.primary.opacity(0.024))
            }
        }
    }
    @ViewBuilder private func cell(_ block:ConflictBlock,index:Int?,side:Side,start:Int?)->some View{
        if let index{
            let lines=side == .current ? block.current:block.incoming
            let selection=lineSelection(block)
            let selected=(side == .current ? selection.current:selection.incoming).contains(index)
            MergeCodeLine(text:lines[index],number:start.map{$0+index},color:side == .current ? currentColor:incomingColor,wrapped:wrap,selected:selected,action:{toggle(block,side:side,index:index)})
        }else{HStack{Spacer();Text("—").foregroundStyle(.tertiary).font(.caption);Spacer()}.frame(minHeight:24)}
    }
    private func basePanel(_ block:ConflictBlock)->some View{
        VStack(alignment:.leading,spacing:5){Text(L10n.text("BASE COMMUNE", "COMMON BASE")).font(.caption2.weight(.semibold)).foregroundStyle(.secondary);ScrollView([.vertical,.horizontal]){Text(block.base?.joined(separator:"\n") ?? "(aucune base)").font(.system(.caption,design:.monospaced)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}.frame(maxHeight:85)}.padding(8).background(Color.primary.opacity(0.04),in:RoundedRectangle(cornerRadius:6))
    }
    private func fullVersions(_ value:ConflictSnapshot)->some View{
        HSplitView{
            fullPane(L10n.text("ACTUEL", "CURRENT"),choice:.current,text:value.current,color:currentColor)
            fullPane(L10n.text("ENTRANT", "INCOMING"),choice:.incoming,text:value.incoming,color:incomingColor)
            if let base=value.base{fullPane("BASE",choice:.base,text:base,color:.secondary)}
        }
    }
    private func fullPane(_ title:String,choice:ConflictFileChoice,text:String,color:Color)->some View{
        VStack(alignment:.leading,spacing:0){HStack{Text(title).font(.caption.weight(.semibold)).foregroundStyle(color);Spacer();Button(whole==choice ? "Retenu":"Garder entier"){chooseWhole(choice)}.controlSize(.small).buttonStyle(.bordered).tint(color)}.padding(8).background(color.opacity(0.07));Divider();numberedText(text)}
            .frame(minWidth:125,maxWidth:.infinity,maxHeight:.infinity)
    }
    private func numberedText(_ text:String)->some View{
        GeometryReader{geo in ScrollView(wrap ? .vertical:[.vertical,.horizontal]){LazyVStack(alignment:.leading,spacing:0){ForEach(Array(text.components(separatedBy:"\n").enumerated()),id:\.offset){i,line in MergeCodeLine(text:line,number:i+1,wrapped:wrap)}}.frame(minWidth:geo.size.width,alignment:.leading).padding(.vertical,5)}}

    }
    private var resultPanel:some View{
        VStack(alignment:.leading,spacing:0){
            resultHeader
            Divider()
            if resultMode == .edit{
                TextEditor(text:Binding(get:{result},set:{new in result=new;manual=true})).font(.system(.body,design:.monospaced)).scrollContentBackground(.hidden).padding(8).background(Color(nsColor:.textBackgroundColor))
            }else if whole != nil || manual{numberedText(result)}
            else if let snapshot, resultMode == .block,let active{activeResult(snapshot,active)}
            else if let snapshot{structuredResult(snapshot)}
            Divider()
            HStack{Text(manual ? L10n.text("Retouches manuelles préservées", "Manual edits preserved") : whole?.title ?? L10n.text("Aperçu du fichier fusionné", "Merged file preview")).font(.caption2).foregroundStyle(.secondary);Spacer();Text(valid ? L10n.text("Prêt à indexer", "Ready to stage"):"Validation requise").font(.caption2.weight(.medium)).foregroundStyle(valid ? .green:.orange)}.padding(8)
        }.background(Color(nsColor:.textBackgroundColor))
    }
    private var resultHeader:some View{
        HStack(spacing:8){Label(L10n.text("RÉSULTAT DE LA FUSION", "MERGE RESULT"),systemImage:"doc.badge.checkmark").font(.caption.weight(.semibold));Label(valid ? L10n.text("Prêt à enregistrer", "Ready to save"):L10n.text("Non validé", "Unconfirmed"),systemImage:valid ? "checkmark.circle.fill":"exclamationmark.circle.fill").font(.caption2.weight(.medium)).foregroundStyle(valid ? Color.green:Color.orange)
            Spacer(minLength:4)
            if manual || whole != nil{Button(manual ? L10n.text("Recalculer…", "Recalculate…"):"Revenir aux blocs"){if manual{confirmRebuild=true}else{whole=nil;rebuild();mode = .blocks;resultMode = .block}}.buttonStyle(.borderless).controlSize(.small)}
            Picker(L10n.text("Résultat", "Result"),selection:$resultMode){ForEach(ResultReviewMode.allCases){m in Text(L10n.label(m.rawValue)).tag(m)}}.labelsHidden().pickerStyle(.segmented).frame(width:300)
        }.padding(8).background(Color(nsColor:.controlBackgroundColor))
    }
    private func activeResult(_ value:ConflictSnapshot,_ block:ConflictBlock)->some View{
        let lines=block.output(choice:choices[block.id] ?? .unresolved,custom:custom[block.id])
        let context=value.document.context(for:block)
        let first=value.document.preview(choices,custom:custom).first{$0.blockID==block.id}?.firstLine
        return VStack(alignment:.leading,spacing:0){
            HStack(spacing:8){
                Text(L10n.text("Conflit \(block.id+1) · sélection fusionnée", "Conflict \(block.id+1) · merged selection")).font(.caption.weight(.semibold))
                Spacer()
                if let lines{originBadge(.current,count:lines.filter{$0.origin == .current}.count);originBadge(.incoming,count:lines.filter{$0.origin == .incoming}.count);if lines.contains(where:{$0.origin == .base}){originBadge(.base,count:lines.filter{$0.origin == .base}.count)}}
                Text(confirmed.contains(block.id) ? L10n.text("Validé", "Confirmed"):lines==nil ? L10n.text("À choisir", "Choose"):L10n.text("À valider", "Confirm")).font(.caption.weight(.medium)).foregroundStyle(confirmed.contains(block.id) ? Color.green:Color.orange)
            }.padding(9).background(Color.accentColor.opacity(0.06))
            Divider()
            GeometryReader{geo in ScrollView(wrap ? .vertical:[.vertical,.horizontal]){
                VStack(alignment:.leading,spacing:0){
                    contextRows(context.before.filter{!$0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty})
                    if let lines{
                        if lines.isEmpty{Label(L10n.text("Ce bloc sera supprimé du résultat.", "This block will be removed from the result."),systemImage:"minus.circle").font(.caption).foregroundStyle(.orange).padding(10)}
                        else{VStack(alignment:.leading,spacing:1){ForEach(lines){line in outputRow(line,number:first.map{$0+line.id})}}}
                    }else{
                        VStack(alignment:.leading,spacing:5){Label(L10n.text("Aucune version retenue pour ce bloc", "No version selected for this block"),systemImage:"circle.dashed").font(.subheadline.weight(.semibold)).foregroundStyle(.orange);Text(L10n.text("Cochez les lignes à conserver : elles apparaîtront ici dans leur ordre d’origine, avec leur provenance.", "Select lines to keep: they appear here in original order with their source.")).font(.caption).foregroundStyle(.secondary)}.padding(14).frame(maxWidth:.infinity,alignment:.leading).background(.orange.opacity(0.055))
                    }
                    contextRows(context.after.filter{!$0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty})
                }.frame(minWidth:geo.size.width,alignment:.leading).padding(.vertical,4)
            }}
        }
    }
    private func sourceColor(_ origin:ConflictOrigin)->Color{switch origin{case .current:return currentColor;case .incoming:return incomingColor;case .base:return .secondary}}
    private func originBadge(_ origin:ConflictOrigin,count:Int)->some View{
        Text("\(count) "+origin.title.lowercased()).font(.caption2.weight(.semibold)).foregroundStyle(sourceColor(origin)).padding(.horizontal,7).padding(.vertical,4).background(sourceColor(origin).opacity(0.11),in:Capsule())
    }
    private func outputRow(_ line:ConflictOutputLine,number:Int?)->some View{
        let color=sourceColor(line.origin)
        return HStack(alignment:.top,spacing:4){
            Rectangle().fill(color).frame(width:3)
            Text(line.origin.title).font(.system(size:9,weight:.semibold,design:.monospaced)).foregroundStyle(color).frame(width:66,alignment:.leading).padding(.top,5)
            MergeCodeLine(text:line.text,number:number,wrapped:wrap)
        }.fixedSize(horizontal:false,vertical:true).background(color.opacity(0.095))
    }
    private func structuredResult(_ value:ConflictSnapshot)->some View{
        let sections=value.document.preview(choices,custom:custom)
        return GeometryReader{geo in ScrollViewReader{proxy in
            ScrollView(wrap ? .vertical:[.vertical,.horizontal]){LazyVStack(alignment:.leading,spacing:0){
                ForEach(sections){section in previewSection(section).frame(minWidth:geo.size.width,alignment:.leading).id(section.id)}
            }.frame(minWidth:geo.size.width,alignment:.leading).padding(.vertical,5)}
                .onChange(of:jumpToken){_,_ in if let id=sections.first(where:{$0.blockID==active?.id && $0.blockID != nil})?.id{withAnimation(.easeInOut(duration:0.16)){proxy.scrollTo(id,anchor:.center)}}}
        }}
    }
    private func previewSection(_ section:ConflictPreviewSection)->some View{
        let activeBlock=section.blockID != nil && section.blockID==active?.id
        return VStack(alignment:.leading,spacing:0){
            if let id=section.blockID{
                Button{navigate(id)}label:{
                    HStack{Image(systemName:confirmed.contains(id) ? "checkmark.circle.fill":section.lines==nil ? "circle.dashed":"circle.lefthalf.filled");Text(L10n.text("Conflit \(id+1) · ", "Conflict \(id+1) · ")+(confirmed.contains(id) ? L10n.text("validé", "confirmed"):section.lines==nil ? L10n.text("à résoudre", "to resolve"):L10n.text("choix à valider", "pending choice"))).font(.caption2.weight(.medium));Spacer()}
                        .foregroundStyle(confirmed.contains(id) ? Color.green:Color.orange).padding(6).background(activeBlock ? Color.accentColor.opacity(0.12):Color.primary.opacity(0.045))
                }.buttonStyle(.plain)
            }
            if let lines=section.lines{
                if let id=section.blockID,let block=blocks.first(where:{$0.id==id}),let output=block.output(choice:choices[id] ?? .unresolved,custom:custom[id]){
                    ForEach(output){line in outputRow(line,number:section.firstLine.map{$0+line.id})}
                }else{ForEach(Array(lines.enumerated()),id:\.offset){idx,text in MergeCodeLine(text:text,number:section.firstLine.map{$0+idx},wrapped:wrap)}}
                if lines.isEmpty{Text(L10n.text("Bloc supprimé", "Block removed")).font(.caption).foregroundStyle(.secondary).padding(6)}
            }else{
                Text(L10n.text("Choisissez les lignes du bloc ci-dessus.", "Choose lines in the block above.")).font(.caption).foregroundStyle(.secondary).padding(9).background(.orange.opacity(0.06))
            }
        }.background(section.blockID != nil && section.lines != nil ? Color.green.opacity(0.055):Color.clear)
    }
    private var footer:some View{
        HStack(spacing:9){
            Button{AsternodEditor.open(URL(fileURLWithPath:request.repo).appendingPathComponent(request.path),preferred:UserDefaults.standard.string(forKey:"arborEditor") ?? "system")}label:{Label(L10n.text("Éditeur externe", "External editor"),systemImage:"arrow.up.right.square")}.buttonStyle(.borderless).disabled(saving)
            Spacer()
            if saving{ProgressView().controlSize(.small)}
            Text(valid ? L10n.text("Aucun autre fichier ne sera modifié.", "No other file will be modified.") : L10n.text("Validez chaque bloc, ou corrigez le résultat manuellement.", "Confirm each block or edit the result manually.")).font(.caption).foregroundStyle(.secondary)
            Button(L10n.text("Annuler", "Cancel")){leave()}.keyboardShortcut(.cancelAction).disabled(saving)
            if nextFileCandidate != nil{Button(L10n.text("Enregistrer et revenir…", "Save and go back…")){save(next:nil)}.disabled(!valid || saving)}
            if let next=nextFileCandidate{Button(L10n.text("Enregistrer et suivant…", "Save and next…")){save(next:next)}.buttonStyle(.borderedProminent).disabled(!valid || saving)}
            else{Button(L10n.text("Enregistrer et indexer…", "Save and stage…")){save(next:nil)}.buttonStyle(.borderedProminent).disabled(!valid || saving)}
        }.padding(11).background(.bar)
    }
    private func lineSelection(_ block:ConflictBlock)->ConflictLineSelection{custom[block.id] ?? ConflictLineSelection(block:block,choice:choices[block.id] ?? .unresolved)}
    private func toggle(_ block:ConflictBlock,side:Side,index:Int){
        var c=lineSelection(block)
        if side == .current{if c.current.contains(index){c.current.remove(index)}else{c.current.insert(index)}}
        else{if c.incoming.contains(index){c.incoming.remove(index)}else{c.incoming.insert(index)}}
        custom[block.id]=c;confirmed.remove(block.id);applyBlockEdits()
    }
    private func chooseBlock(_ block:ConflictBlock,_ choice:ConflictChoice){custom.removeValue(forKey:block.id);choices[block.id]=choice;if choice == .unresolved{confirmed.remove(block.id)}else{confirmed.insert(block.id)};applyBlockEdits()}
    private func applyBlockEdits(){whole=nil;if !manual{rebuild()}}
    private func rebuild(){if let snapshot{result=snapshot.document.assemble(choices,custom:custom)}}
    private func chooseWhole(_ choice:ConflictFileChoice){if manual{pendingWhole=choice;confirmWhole=true}else{applyWhole(choice)}}
    private func applyWhole(_ choice:ConflictFileChoice){if let text=snapshot?.wholeFile(choice){whole=choice;manual=false;resultMode = .file;result=text;mode = .versions}}
    private func navigate(_ index:Int){guard blocks.indices.contains(index) else{return};blockIndex=index;mode = .blocks;if !manual && whole==nil{resultMode = .block};jumpToken=UUID()}
    private func nextUnresolved(){let order=Array(blocks.dropFirst(blockIndex+1))+Array(blocks.prefix(blockIndex+1));if let next=order.first(where:{!confirmed.contains($0.id)}){navigate(next.id)}}
    private func switchFile(_ path:String){if modified{nextFile=path;confirmSwitch=true}else{onSwitch(path)}}
    private func leave(){if modified{confirmClose=true}else{onClose()}}
    private func save(next:String?){guard let snapshot,valid,!saving else{return};saving=true;error="";onSave(ConflictResolution(snapshot:snapshot,result:result),next,{ok,message in saving=false;if !ok{error=message}})}
}
