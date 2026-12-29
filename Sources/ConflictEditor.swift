import SwiftUI
import AppKit

struct ConflictEditorRequest:Identifiable {let id=UUID();let repo:String;let path:String}
private enum ConflictReviewMode:String,CaseIterable,Identifiable {case blocks="Par bloc et lignes",versions="Fichiers complets";var id:String{rawValue}}

struct ConflictEditorView:View {
    let request:ConflictEditorRequest
    let onSave:(ConflictResolution)->Void
    let onClose:()->Void
    @State private var snapshot:ConflictSnapshot?
    @State private var result=""
    @State private var choices:[Int:ConflictChoice]=[:]
    @State private var custom:[Int:ConflictLineSelection]=[:]
    @State private var whole:ConflictFileChoice?
    @State private var manual=false
    @State private var loading=true
    @State private var error=""
    @State private var mode:ConflictReviewMode = .blocks
    @State private var blockIndex=0
    @State private var showBase=false
    @State private var confirmClose=false
    @State private var confirmRebuild=false
    @State private var pendingWhole:ConflictFileChoice?
    @State private var confirmWhole=false
    private var blocks:[ConflictBlock]{snapshot?.document.blocks ?? []}
    private var resolved:Int{blocks.filter{custom[$0.id] != nil || (choices[$0.id] ?? .unresolved) != .unresolved}.count}
    private var valid:Bool{snapshot != nil && (try? ConflictDocument.validateResult(result)) != nil}
    private var active:ConflictBlock?{blocks.indices.contains(blockIndex) ? blocks[blockIndex]:nil}
    private var modified:Bool{snapshot.map{$0.raw != result} ?? false}

    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            header
            Divider()
            if loading{ProgressView("Lecture du conflit…").frame(maxWidth:.infinity,maxHeight:.infinity)}
            else if let snapshot{editor(snapshot)}
            else{ContentUnavailableView("Éditeur interne indisponible",systemImage:"exclamationmark.triangle",description:Text(error)).frame(maxWidth:.infinity,maxHeight:.infinity)}
            Divider()
            footer
        }.frame(minWidth:830,minHeight:590).background(Color(nsColor:.windowBackgroundColor))
        .task(id:request.id){
            let repo=request.repo,path=request.path
            let loaded=await Task.detached(priority:.utility){Result{try GitConflict.prepare(repo,path:path)}}.value
            guard !Task.isCancelled else{return}
            loading=false
            switch loaded{case .success(let value):snapshot=value;result=value.raw
            case .failure(let e):error=e.localizedDescription}
        }
        .alert("Quitter sans enregistrer ?",isPresented:$confirmClose){Button("Rester",role:.cancel){};Button("Quitter",role:.destructive){onClose()}}message:{Text("Vos choix et retouches dans l’éditeur ne seront pas enregistrés. Le fichier Git reste inchangé.")}
        .alert("Remplacer les retouches ?",isPresented:$confirmRebuild){Button("Annuler",role:.cancel){};Button("Recalculer"){manual=false;whole=nil;rebuild()}}message:{Text("Le résultat sera reconstruit uniquement à partir des choix par bloc et lignes.")}
        .alert("Remplacer par le fichier complet ?",isPresented:$confirmWhole){Button("Annuler",role:.cancel){pendingWhole=nil};Button("Remplacer"){if let pendingWhole{applyWhole(pendingWhole)};pendingWhole=nil}}message:{Text("Vos retouches manuelles seront remplacées par cette version entière du fichier.")}
    }
    private var header:some View{
        HStack(spacing:12){
            LaneMark(size:34)
            Button{leave()}label:{Label("Retour",systemImage:"chevron.left").font(.subheadline.weight(.medium))}.buttonStyle(.borderless)
            Divider().frame(height:30)
            VStack(alignment:.leading,spacing:4){
                Text("Résoudre le conflit").font(.system(size:20,weight:.semibold,design:.rounded))
                Text(request.path).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).help(request.path)
            }
            Spacer()
            if let snapshot{Label(snapshot.operation.isEmpty ? "CONFLIT":snapshot.operation.uppercased(),systemImage:"arrow.triangle.merge").font(.caption.weight(.semibold)).foregroundStyle(.orange).padding(.horizontal,10).padding(.vertical,6).background(.orange.opacity(0.10),in:Capsule())}
            if !blocks.isEmpty{progressBadge}
        }.padding(.horizontal,18).padding(.vertical,14).background(.bar)
    }
    private var progressBadge:some View{
        VStack(alignment:.trailing,spacing:5){
            Text(whole != nil ? "Fichier complet" : "\(resolved)/\(blocks.count) blocs résolus").font(.caption.weight(.semibold))
            ProgressView(value:whole != nil ? 1:Double(resolved)/Double(max(1,blocks.count))).progressViewStyle(.linear).frame(width:120)
        }.foregroundStyle(valid ? .green:.secondary)
    }
    private func editor(_ value:ConflictSnapshot)->some View {
        VStack(spacing:0){
            toolbar(value)
            Divider()
            HSplitView{
                if mode == .blocks{blockWorkspace(value).frame(minWidth:420)}
                else{fullVersions(value).frame(minWidth:420)}
                resultPanel.frame(minWidth:330)
            }
        }
    }
    private func toolbar(_ value:ConflictSnapshot)->some View{
        VStack(alignment:.leading,spacing:9){
            HStack(spacing:10){
                Picker("Mode",selection:$mode){ForEach(ConflictReviewMode.allCases){m in Text(m.rawValue).tag(m)}}.labelsHidden().pickerStyle(.segmented).frame(width:300)
                Spacer()
                Menu{Button("Tout le fichier actuel"){chooseWhole(.current)};Button("Tout le fichier entrant"){chooseWhole(.incoming)};if value.base != nil{Button("Tout le fichier de base"){chooseWhole(.base)}}}label:{Label("Garder un fichier entier",systemImage:"doc.on.doc")}.fixedSize()
            }
            Text(value.operation=="rebase" ? "Rebase : ACTUEL = destination et commits déjà rejoués. ENTRANT = commit en cours de réapplication." : "ACTUEL = version de HEAD. ENTRANT = version à intégrer. BASE = ancêtre commun.").font(.caption).foregroundStyle(.secondary)
        }.padding(.horizontal,16).padding(.vertical,11)
    }
    private func blockWorkspace(_ value:ConflictSnapshot)->some View {
        VStack(alignment:.leading,spacing:0){
            if blocks.isEmpty{
                ContentUnavailableView("Aucun bloc de conflit",systemImage:"checkmark.circle",description:Text("Vérifiez le résultat à droite, ou sélectionnez l’un des fichiers complets.")).frame(maxWidth:.infinity,maxHeight:.infinity)
            }else if let block=active{
                navigation
                Divider()
                blockActions(block)
                Divider()
                HSplitView{
                    sidePane(block,side:.current)
                    sidePane(block,side:.incoming)
                }.frame(maxHeight:.infinity)
                if showBase{basePanel(block).padding(10)}
                Divider()
                HStack{Image(systemName:"info.circle").foregroundStyle(.secondary);Text("Cliquez sur les lignes à conserver. Elles sont assemblées dans l’ordre actuel, puis entrant ; modifiez ou réordonnez le résultat à droite.").font(.caption).foregroundStyle(.secondary);Spacer()}
                    .padding(11)
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    private var navigation:some View {
        VStack(alignment:.leading,spacing:9){
            HStack{Text("BLOCS DE CONFLIT").font(.caption2.weight(.semibold)).tracking(0.8).foregroundStyle(.secondary);Spacer();Button{blockIndex=max(0,blockIndex-1)}label:{Image(systemName:"chevron.left")}.disabled(blockIndex==0);Text("\(blockIndex+1) / \(blocks.count)").font(.caption.monospacedDigit());Button{blockIndex=min(blocks.count-1,blockIndex+1)}label:{Image(systemName:"chevron.right")}.disabled(blockIndex>=blocks.count-1);Button("Suivant non résolu"){nextUnresolved()}.disabled(resolved==blocks.count)}.buttonStyle(.borderless)
            ScrollView(.horizontal,showsIndicators:false){HStack(spacing:6){ForEach(blocks){block in blockChip(block)}}}
        }.padding(11)
    }
    private func blockChip(_ block:ConflictBlock)->some View{
        let complete=custom[block.id] != nil || (choices[block.id] ?? .unresolved) != .unresolved
        let isSelected=active?.id==block.id
        return Button{blockIndex=block.id}label:{HStack(spacing:5){Image(systemName:complete ? "checkmark.circle.fill":"circle.dashed").foregroundStyle(complete ? Color.green:Color.orange);Text("\(block.id+1)").font(.caption.monospacedDigit().weight(.medium))}.padding(.horizontal,10).padding(.vertical,6).background(isSelected ? Color.accentColor.opacity(0.14):Color.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:6)).overlay(RoundedRectangle(cornerRadius:6).strokeBorder(isSelected ? Color.accentColor.opacity(0.65):Color.clear))}.buttonStyle(.plain)
    }
    private func blockActions(_ block:ConflictBlock)->some View{
        VStack(alignment:.leading,spacing:8){
            HStack{Text("Conflit \(block.id+1)").font(.headline);Spacer();Text(choiceLabel(block)).font(.caption.weight(.medium)).foregroundStyle(custom[block.id] == nil && (choices[block.id] ?? .unresolved) == .unresolved ? Color.orange:Color.green)}
            HStack(spacing:8){
                Button("Les deux"){chooseBlock(block,.both)}
                if block.base != nil{Button("Garder la base"){chooseBlock(block,.base)}}
                Button("Supprimer le bloc"){custom[block.id]=ConflictLineSelection();applyBlockEdits()}
                Spacer()
                if block.base != nil{Button(showBase ? "Masquer base":"Voir base"){showBase.toggle()}.buttonStyle(.borderless)}
                Button{chooseBlock(block,.unresolved)}label:{Image(systemName:"arrow.counterclockwise")}.help("Réinitialiser ce bloc")
            }.controlSize(.small)
        }.padding(10)
    }
    private enum Side {case current,incoming;var title:String{self == .current ? "ACTUEL":"ENTRANT"};var color:Color{self == .current ? Color.blue:Color.orange};var choice:ConflictChoice{self == .current ? .current:.incoming}}
    private func sidePane(_ block:ConflictBlock,side:Side)->some View{
        let lines=side == .current ? block.current:block.incoming
        let selection=lineSelection(block)
        let selected=side == .current ? selection.current:selection.incoming
        return VStack(alignment:.leading,spacing:0){
            HStack{VStack(alignment:.leading,spacing:4){Label(side.title,systemImage:"arrow.triangle.branch").font(.caption.weight(.semibold)).foregroundStyle(side.color);Text("\(selected.count)/\(lines.count) lignes").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)};Spacer();Button{chooseBlock(block,side.choice)}label:{Label("Tout",systemImage:"checkmark.square")}.buttonStyle(.bordered).tint(side.color).help("Garder tout ce côté pour ce bloc")}
                .padding(11).background(side.color.opacity(0.09))
            Divider()
            if lines.isEmpty{Text("Aucune ligne de ce côté").font(.caption).foregroundStyle(.secondary).padding(15);Spacer()}
            else{ScrollView([.vertical,.horizontal]){LazyVStack(alignment:.leading,spacing:1){ForEach(Array(lines.enumerated()),id:\.offset){idx,text in lineRow(idx,text:text,selected:selected.contains(idx),color:side.color){toggle(block,side:side,index:idx)}}}.padding(.vertical,7).frame(minWidth:200,alignment:.leading)}}
        }.frame(minWidth:185,maxWidth:.infinity,maxHeight:.infinity).background(Color(nsColor:.controlBackgroundColor))
    }
    private func lineRow(_ index:Int,text:String,selected:Bool,color:Color,action:@escaping()->Void)->some View{
        Button(action:action){HStack(alignment:.top,spacing:7){Image(systemName:selected ? "checkmark.square.fill":"square").foregroundStyle(selected ? color:.secondary).frame(width:17);Text(String(index+1)).font(.caption2.monospacedDigit()).foregroundStyle(.secondary).frame(width:25,alignment:.trailing);Text(text.isEmpty ? " ":text).font(.system(.caption,design:.monospaced)).foregroundStyle(.primary).fixedSize(horizontal:true,vertical:false);Spacer(minLength:8)}.padding(.vertical,5).padding(.horizontal,8).frame(maxWidth:.infinity,alignment:.leading).background(selected ? color.opacity(0.13):Color.clear).contentShape(Rectangle())}.buttonStyle(.plain).accessibilityLabel("Ligne \(index+1), "+text+(selected ? ", retenue":", non retenue"))
    }
    private func basePanel(_ block:ConflictBlock)->some View{
        VStack(alignment:.leading,spacing:6){Text("BASE COMMUNE").font(.caption2.weight(.semibold)).foregroundStyle(.secondary);ScrollView([.vertical,.horizontal]){Text(block.base?.joined(separator:"\n") ?? "(aucune base)").font(.system(.caption,design:.monospaced)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}.frame(maxHeight:110)}
            .padding(9).background(.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:7))
    }
    private func fullVersions(_ value:ConflictSnapshot)->some View {
        VStack(alignment:.leading,spacing:0){
            HStack{Text("VERSIONS INTÉGRALES").font(.caption2.weight(.semibold)).tracking(0.8).foregroundStyle(.secondary);Spacer();Text("En choisissant un fichier entier, les blocs ne sont plus combinés.").font(.caption2).foregroundStyle(.secondary)}.padding(11)
            Divider()
            HSplitView{
                fullPane("ACTUEL",choice:.current,text:value.current,color:.blue)
                fullPane("ENTRANT",choice:.incoming,text:value.incoming,color:.orange)
                if let base=value.base{fullPane("BASE",choice:.base,text:base,color:.secondary)}
            }
        }
    }
    private func fullPane(_ title:String,choice:ConflictFileChoice,text:String,color:Color)->some View{
        VStack(alignment:.leading,spacing:0){
            VStack(alignment:.leading,spacing:7){Text(title).font(.caption.weight(.semibold)).foregroundStyle(color);Button{chooseWhole(choice)}label:{Label(whole==choice ? "Retenu":"Garder entier",systemImage:whole==choice ? "checkmark.circle.fill":"doc.on.doc")}.buttonStyle(.bordered).tint(color)}.padding(9).frame(maxWidth:.infinity,alignment:.leading).background(color.opacity(0.08))
            Divider()
            ScrollView([.vertical,.horizontal]){Text(text.isEmpty ? "(vide)":text).font(.system(.caption,design:.monospaced)).textSelection(.enabled).fixedSize(horizontal:true,vertical:false).padding(8).frame(maxWidth:.infinity,alignment:.leading)}
        }.frame(minWidth:125,maxWidth:.infinity,maxHeight:.infinity)
    }
    private var resultPanel:some View{
        VStack(alignment:.leading,spacing:0){
            HStack{VStack(alignment:.leading,spacing:4){Label("Résultat final",systemImage:"doc.badge.checkmark").font(.headline);Text(manual ? "Retouches manuelles":whole?.title ?? "Aperçu synchronisé").font(.caption).foregroundStyle(.secondary)};Spacer();Label(valid ? "Prêt":"À résoudre",systemImage:valid ? "checkmark.circle.fill":"exclamationmark.triangle.fill").font(.caption.weight(.medium)).foregroundStyle(valid ? Color.green:Color.orange)}.padding(12)
            if manual || whole != nil{HStack{Text(manual ? "Les choix ne remplacent pas vos retouches." : "Vous avez choisi le fichier entier.").font(.caption).foregroundStyle(.secondary);Spacer();Button(manual ? "Recalculer…":"Revenir aux blocs"){if manual{confirmRebuild=true}else{whole=nil;rebuild();mode = .blocks}}.buttonStyle(.borderless)}.padding(9).background(Color.accentColor.opacity(0.08))}
            Divider()
            TextEditor(text:Binding(get:{result},set:{new in result=new;manual=true})).font(.system(.body,design:.monospaced)).scrollContentBackground(.hidden).padding(9).background(Color(nsColor:.textBackgroundColor))
            Divider()
            HStack{Text("\(result.components(separatedBy:"\n").count) lignes").font(.caption.monospacedDigit()).foregroundStyle(.secondary);Spacer();Text("Modifiable avant validation").font(.caption).foregroundStyle(.secondary)}.padding(10)
        }
    }
    private var footer:some View{
        HStack(spacing:12){
            Button{AsternodEditor.open(URL(fileURLWithPath:request.repo).appendingPathComponent(request.path),preferred:UserDefaults.standard.string(forKey:"arborEditor") ?? "system")}label:{Label("Éditeur externe",systemImage:"arrow.up.right.square")}.buttonStyle(.borderless)
            Spacer()
            Text("Seul ce fichier sera indexé.").font(.caption).foregroundStyle(.secondary)
            Button("Annuler"){leave()}.keyboardShortcut(.cancelAction)
            Button("Enregistrer et indexer…"){if let snapshot{onSave(ConflictResolution(snapshot:snapshot,result:result))}}.buttonStyle(.borderedProminent).disabled(!valid || loading)
        }.padding(12).background(.bar)
    }
    private func lineSelection(_ block:ConflictBlock)->ConflictLineSelection {
        custom[block.id] ?? ConflictLineSelection(block:block,choice:choices[block.id] ?? .unresolved)
    }
    private func choiceLabel(_ block:ConflictBlock)->String{
        if let c=custom[block.id]{return "\(c.current.count+c.incoming.count) ligne(s) retenue(s)"}
        return (choices[block.id] ?? .unresolved).title
    }
    private func toggle(_ block:ConflictBlock,side:Side,index:Int){
        var c=lineSelection(block)
        if side == .current{if c.current.contains(index){c.current.remove(index)}else{c.current.insert(index)}}
        else{if c.incoming.contains(index){c.incoming.remove(index)}else{c.incoming.insert(index)}}
        custom[block.id]=c;applyBlockEdits()
    }
    private func chooseBlock(_ block:ConflictBlock,_ choice:ConflictChoice){custom.removeValue(forKey:block.id);choices[block.id]=choice;applyBlockEdits()}
    private func applyBlockEdits(){whole=nil;if !manual{rebuild()}}
    private func rebuild(){if let snapshot{result=snapshot.document.assemble(choices,custom:custom)}}
    private func chooseWhole(_ choice:ConflictFileChoice){if manual{pendingWhole=choice;confirmWhole=true}else{applyWhole(choice)}}
    private func applyWhole(_ choice:ConflictFileChoice){if let text=snapshot?.wholeFile(choice){whole=choice;manual=false;result=text;mode = .versions}}
    private func nextUnresolved(){let order=Array(blocks.dropFirst(blockIndex+1))+Array(blocks.prefix(blockIndex+1));if let next=order.first(where:{custom[$0.id]==nil && (choices[$0.id] ?? .unresolved) == .unresolved}){blockIndex=next.id}}
    private func leave(){if modified{confirmClose=true}else{onClose()}}
}
