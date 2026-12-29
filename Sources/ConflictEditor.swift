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
        let a=AnyView(editorBody.alert("Quitter sans enregistrer ?",isPresented:$confirmClose){Button("Rester",role:.cancel){};Button("Quitter",role:.destructive){onClose()}}message:{Text("Les choix et retouches de cette page seront perdus. Le fichier Git reste inchangé.")})
        let b=AnyView(a.alert("Remplacer les retouches ?",isPresented:$confirmRebuild){Button("Annuler",role:.cancel){};Button("Recalculer"){manual=false;whole=nil;resultMode = .block;rebuild()}}message:{Text("Le résultat sera reconstruit uniquement à partir des choix par bloc et lignes.")})
        let c=AnyView(b.alert("Remplacer par le fichier complet ?",isPresented:$confirmWhole){Button("Annuler",role:.cancel){pendingWhole=nil};Button("Remplacer"){if let pendingWhole{applyWhole(pendingWhole)};pendingWhole=nil}}message:{Text("Vos retouches manuelles seront remplacées par cette version entière du fichier.")})
        return c.alert("Changer de fichier sans enregistrer ?",isPresented:$confirmSwitch){Button("Rester",role:.cancel){nextFile=nil};Button("Changer",role:.destructive){if let nextFile{onSwitch(nextFile)}}}message:{Text("La résolution actuelle ne sera pas enregistrée.")}
    }
    private var editorBody:some View {
        VStack(alignment:.leading,spacing:0){
            header
            Divider()
            if loading{ProgressView("Lecture du conflit…").frame(maxWidth:.infinity,maxHeight:.infinity)}
            else if let snapshot{workspace(snapshot)}
            else{ContentUnavailableView("Éditeur interne indisponible",systemImage:"exclamationmark.triangle",description:Text(error)).frame(maxWidth:.infinity,maxHeight:.infinity)}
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
            Button{leave()}label:{Label("Dépôt",systemImage:"chevron.left").font(.subheadline.weight(.medium))}.buttonStyle(.borderless)
            Divider().frame(height:30)
            VStack(alignment:.leading,spacing:3){
                Text(filename).font(.system(size:17,weight:.semibold,design:.rounded))
                Text(request.path).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).help(request.path)
            }
            Spacer(minLength:6)
            if let snapshot{Label(snapshot.operation.isEmpty ? "CONFLIT":snapshot.operation.uppercased(),systemImage:"arrow.triangle.merge").font(.caption.weight(.semibold)).foregroundStyle(.orange).padding(.horizontal,10).padding(.vertical,6).background(.orange.opacity(0.10),in:Capsule())}
            if !blocks.isEmpty{progressBadge}
            Button{showOutline.toggle()}label:{Image(systemName:"sidebar.left")}.buttonStyle(.borderless).help("Afficher ou masquer la navigation des conflits")
        }.padding(.horizontal,15).padding(.vertical,11).background(.bar)
    }
    private var progressBadge:some View{
        VStack(alignment:.trailing,spacing:5){
            Text(whole != nil ? "Fichier entier" : "\(resolved)/\(blocks.count) blocs validés").font(.caption.weight(.semibold))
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
            HStack{Text("FICHIERS EN CONFLIT").font(.caption2.weight(.semibold)).tracking(0.5).foregroundStyle(.secondary);Spacer();Text("\(request.files.count)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)}.padding(12)
            ScrollView{LazyVStack(alignment:.leading,spacing:3){ForEach(request.files,id:\.self){path in fileItem(path)}}.padding(.horizontal,7)}
                .frame(maxHeight:160)
            Divider()
            HStack{Text("BLOCS DU FICHIER").font(.caption2.weight(.semibold)).tracking(0.5).foregroundStyle(.secondary);Spacer();Text("\(blocks.count)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)}.padding(12)
            ScrollView{LazyVStack(alignment:.leading,spacing:3){ForEach(blocks){block in blockItem(value,block)}}.padding(.horizontal,7)}
            Spacer(minLength:0)
            VStack(alignment:.leading,spacing:5){Label("En attente",systemImage:"circle.dashed").foregroundStyle(.orange);Label("Choix à valider",systemImage:"circle.lefthalf.filled").foregroundStyle(Color.accentColor);Label("Validé",systemImage:"checkmark.circle.fill").foregroundStyle(.green)}.font(.caption2).padding(12)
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
        let title=context.before.last(where:{!$0.trimmingCharacters(in:.whitespaces).isEmpty})?.trimmingCharacters(in:.whitespaces) ?? "Bloc de modifications"
        return Button{navigate(block.id)}label:{HStack(alignment:.top,spacing:7){Image(systemName:state.icon).foregroundStyle(state.color);VStack(alignment:.leading,spacing:3){Text("Conflit \(block.id+1)").font(.caption.weight(.semibold));Text(title).font(.caption2).foregroundStyle(.secondary).lineLimit(1)};Spacer(minLength:2)}.padding(8).background(selected ? Color.accentColor.opacity(0.12):Color.clear,in:RoundedRectangle(cornerRadius:7)).contentShape(Rectangle())}.buttonStyle(.plain)
    }
    private func blockState(_ block:ConflictBlock)->(icon:String,color:Color){
        if confirmed.contains(block.id){return("checkmark.circle.fill",.green)}
        if custom[block.id] != nil || (choices[block.id] ?? .unresolved) != .unresolved{return("circle.lefthalf.filled",Color.accentColor)}
        return("circle.dashed",.orange)
    }
    private func toolbar(_ value:ConflictSnapshot)->some View{
        HStack(spacing:10){
            Picker("Mode",selection:$mode){ForEach(ConflictReviewMode.allCases){m in Text(m.rawValue).tag(m)}}.labelsHidden().pickerStyle(.segmented).frame(width:230)
            Spacer(minLength:4)
            Button{wrap.toggle()}label:{Label("Retour ligne",systemImage:"text.word.spacing")}.buttonStyle(.borderless).foregroundStyle(wrap ? Color.accentColor:.secondary).help("Activer/désactiver le retour à la ligne")
            Button{resultBelow.toggle()}label:{Image(systemName:resultBelow ? "rectangle.split.2x1":"rectangle.split.1x2")}.buttonStyle(.borderless).help(resultBelow ? "Résultat à droite":"Résultat en dessous")
            Menu{Button("Tout le fichier actuel"){chooseWhole(.current)};Button("Tout le fichier entrant"){chooseWhole(.incoming)};if value.base != nil{Button("Tout le fichier de base"){chooseWhole(.base)}}}label:{Label("Fichier entier",systemImage:"doc.on.doc")}.fixedSize()
        }.padding(9).background(Color(nsColor:.controlBackgroundColor))
    }
    @ViewBuilder private func comparison(_ value:ConflictSnapshot)->some View{
        if mode == .versions{fullVersions(value)}
        else if let block=active{blockComparison(value,block)}
        else{ContentUnavailableView("Aucun marqueur de conflit",systemImage:"checkmark.circle",description:Text("Vérifiez le résultat ou choisissez l’une des versions intégrales.")).frame(maxWidth:.infinity,maxHeight:.infinity)}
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
            Button{navigate(blockIndex-1)}label:{Image(systemName:"chevron.left")}.disabled(blockIndex==0)
            Text("Bloc \(block.id+1)/\(blocks.count)").font(.caption.weight(.semibold)).monospacedDigit()
            Button{navigate(blockIndex+1)}label:{Image(systemName:"chevron.right")}.disabled(blockIndex+1>=blocks.count)
            Divider().frame(height:18)
            Button("Les deux"){chooseBlock(block,.both)}
            if block.base != nil{Button("Garder la base"){chooseBlock(block,.base)};Button{showBase.toggle()}label:{Image(systemName:"eye")}.help("Afficher la base commune")}
            Menu{Button("Supprimer le bloc"){custom[block.id]=ConflictLineSelection();confirmed.insert(block.id);applyBlockEdits()};Button("Réinitialiser le bloc"){chooseBlock(block,.unresolved)}}label:{Image(systemName:"ellipsis.circle")}.fixedSize()
            Spacer(minLength:4)
            if confirmed.contains(block.id){Label("Validé",systemImage:"checkmark.circle.fill").font(.caption).foregroundStyle(.green)}
            else if custom[block.id] != nil{Button("Valider ce bloc"){confirmed.insert(block.id)}.buttonStyle(.borderedProminent).controlSize(.small)}
            else{Text("Cochez les lignes à conserver").font(.caption).foregroundStyle(.secondary)}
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
    private enum Side {case current,incoming;var title:String{self == .current ? "ACTUEL":"À INTÉGRER"};var choice:ConflictChoice{self == .current ? .current:.incoming}}
    private func sideHeader(_ block:ConflictBlock,side:Side,label:String,rebase:Bool)->some View{
        let selection=lineSelection(block)
        let selected=side == .current ? selection.current.count:selection.incoming.count
        let total=side == .current ? block.current.count:block.incoming.count
        let color=side == .current ? currentColor:incomingColor
        return HStack(spacing:6){VStack(alignment:.leading,spacing:3){Text(side.title+" · "+(label.isEmpty ? (rebase ? "commit rejoué":"autre version"):label)).font(.caption.weight(.semibold)).foregroundStyle(color).lineLimit(1).help(side.title+" · "+label);Text((rebase && side == .current ? "Destination du rebase · ":"")+"\(selected)/\(total) lignes retenues").font(.caption2).foregroundStyle(.secondary).lineLimit(1)};Spacer(minLength:3);Button{chooseBlock(block,side.choice)}label:{Label("Garder ce bloc",systemImage:"checkmark").font(.caption.weight(.medium))}.buttonStyle(.bordered).tint(color).controlSize(.small)}.padding(9).frame(maxWidth:.infinity,alignment:.leading).background(color.opacity(0.075))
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
                    HStack{Label("ZONE DE CONFLIT",systemImage:"exclamationmark.circle").font(.caption2.weight(.semibold)).foregroundStyle(.orange);Spacer()}.padding(.horizontal,9).padding(.vertical,5).background(.orange.opacity(0.06))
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
        VStack(alignment:.leading,spacing:5){Text("BASE COMMUNE").font(.caption2.weight(.semibold)).foregroundStyle(.secondary);ScrollView([.vertical,.horizontal]){Text(block.base?.joined(separator:"\n") ?? "(aucune base)").font(.system(.caption,design:.monospaced)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}.frame(maxHeight:85)}.padding(8).background(Color.primary.opacity(0.04),in:RoundedRectangle(cornerRadius:6))
    }
    private func fullVersions(_ value:ConflictSnapshot)->some View{
        HSplitView{
            fullPane("ACTUEL",choice:.current,text:value.current,color:currentColor)
            fullPane("ENTRANT",choice:.incoming,text:value.incoming,color:incomingColor)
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
            HStack{Text(manual ? "Retouches manuelles préservées" : whole?.title ?? "Aperçu du fichier fusionné").font(.caption2).foregroundStyle(.secondary);Spacer();Text(valid ? "Prêt à indexer":"Validation requise").font(.caption2.weight(.medium)).foregroundStyle(valid ? .green:.orange)}.padding(8)
        }.background(Color(nsColor:.textBackgroundColor))
    }
    private var resultHeader:some View{
        HStack(spacing:8){Label("RÉSULTAT DE LA FUSION",systemImage:"doc.badge.checkmark").font(.caption.weight(.semibold));Label(valid ? "Prêt à enregistrer":"Non validé",systemImage:valid ? "checkmark.circle.fill":"exclamationmark.circle.fill").font(.caption2.weight(.medium)).foregroundStyle(valid ? Color.green:Color.orange)
            Spacer(minLength:4)
            if manual || whole != nil{Button(manual ? "Recalculer…":"Revenir aux blocs"){if manual{confirmRebuild=true}else{whole=nil;rebuild();mode = .blocks;resultMode = .block}}.buttonStyle(.borderless).controlSize(.small)}
            Picker("Résultat",selection:$resultMode){ForEach(ResultReviewMode.allCases){m in Text(m.rawValue).tag(m)}}.labelsHidden().pickerStyle(.segmented).frame(width:300)
        }.padding(8).background(Color(nsColor:.controlBackgroundColor))
    }
    private func activeResult(_ value:ConflictSnapshot,_ block:ConflictBlock)->some View{
        let lines=block.output(choice:choices[block.id] ?? .unresolved,custom:custom[block.id])
        let context=value.document.context(for:block)
        let first=value.document.preview(choices,custom:custom).first{$0.blockID==block.id}?.firstLine
        return VStack(alignment:.leading,spacing:0){
            HStack(spacing:8){
                Text("Conflit \(block.id+1) · sélection fusionnée").font(.caption.weight(.semibold))
                Spacer()
                if let lines{originBadge(.current,count:lines.filter{$0.origin == .current}.count);originBadge(.incoming,count:lines.filter{$0.origin == .incoming}.count);if lines.contains(where:{$0.origin == .base}){originBadge(.base,count:lines.filter{$0.origin == .base}.count)}}
                Text(confirmed.contains(block.id) ? "Validé":lines==nil ? "À choisir":"À valider").font(.caption.weight(.medium)).foregroundStyle(confirmed.contains(block.id) ? Color.green:Color.orange)
            }.padding(9).background(Color.accentColor.opacity(0.06))
            Divider()
            GeometryReader{geo in ScrollView(wrap ? .vertical:[.vertical,.horizontal]){
                VStack(alignment:.leading,spacing:0){
                    contextRows(context.before.filter{!$0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty})
                    if let lines{
                        if lines.isEmpty{Label("Ce bloc sera supprimé du résultat.",systemImage:"minus.circle").font(.caption).foregroundStyle(.orange).padding(10)}
                        else{VStack(alignment:.leading,spacing:1){ForEach(lines){line in outputRow(line,number:first.map{$0+line.id})}}}
                    }else{
                        VStack(alignment:.leading,spacing:5){Label("Aucune version retenue pour ce bloc",systemImage:"circle.dashed").font(.subheadline.weight(.semibold)).foregroundStyle(.orange);Text("Cochez les lignes à conserver : elles apparaîtront ici dans leur ordre d’origine, avec leur provenance.").font(.caption).foregroundStyle(.secondary)}.padding(14).frame(maxWidth:.infinity,alignment:.leading).background(.orange.opacity(0.055))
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
                    HStack{Image(systemName:confirmed.contains(id) ? "checkmark.circle.fill":section.lines==nil ? "circle.dashed":"circle.lefthalf.filled");Text("Conflit \(id+1) · "+(confirmed.contains(id) ? "validé":section.lines==nil ? "à résoudre":"choix à valider")).font(.caption2.weight(.medium));Spacer()}
                        .foregroundStyle(confirmed.contains(id) ? Color.green:Color.orange).padding(6).background(activeBlock ? Color.accentColor.opacity(0.12):Color.primary.opacity(0.045))
                }.buttonStyle(.plain)
            }
            if let lines=section.lines{
                if let id=section.blockID,let block=blocks.first(where:{$0.id==id}),let output=block.output(choice:choices[id] ?? .unresolved,custom:custom[id]){
                    ForEach(output){line in outputRow(line,number:section.firstLine.map{$0+line.id})}
                }else{ForEach(Array(lines.enumerated()),id:\.offset){idx,text in MergeCodeLine(text:text,number:section.firstLine.map{$0+idx},wrapped:wrap)}}
                if lines.isEmpty{Text("Bloc supprimé").font(.caption).foregroundStyle(.secondary).padding(6)}
            }else{
                Text("Choisissez les lignes du bloc ci-dessus.").font(.caption).foregroundStyle(.secondary).padding(9).background(.orange.opacity(0.06))
            }
        }.background(section.blockID != nil && section.lines != nil ? Color.green.opacity(0.055):Color.clear)
    }
    private var footer:some View{
        HStack(spacing:9){
            Button{AsternodEditor.open(URL(fileURLWithPath:request.repo).appendingPathComponent(request.path),preferred:UserDefaults.standard.string(forKey:"arborEditor") ?? "system")}label:{Label("Éditeur externe",systemImage:"arrow.up.right.square")}.buttonStyle(.borderless).disabled(saving)
            Spacer()
            if saving{ProgressView().controlSize(.small)}
            Text(valid ? "Aucun autre fichier ne sera modifié." : "Validez chaque bloc, ou corrigez le résultat manuellement.").font(.caption).foregroundStyle(.secondary)
            Button("Annuler"){leave()}.keyboardShortcut(.cancelAction).disabled(saving)
            if nextFileCandidate != nil{Button("Enregistrer et revenir…"){save(next:nil)}.disabled(!valid || saving)}
            if let next=nextFileCandidate{Button("Enregistrer et suivant…"){save(next:next)}.buttonStyle(.borderedProminent).disabled(!valid || saving)}
            else{Button("Enregistrer et indexer…"){save(next:nil)}.buttonStyle(.borderedProminent).disabled(!valid || saving)}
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
