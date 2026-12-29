import SwiftUI

struct QuickPalette:View {
    let entries:[QuickEntry]
    let accent:Color
    let paletteShortcut:String
    let onPick:(QuickTarget)->Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var searchFocus:Bool
    @State private var query=""
    @State private var selection:QuickTarget?
    private var matches:[QuickEntry]{QuickSearch.matches(entries,query:query)}
    private var available:[QuickEntry]{matches.filter(\.enabled)}
    var body:some View {
        VStack(spacing:0){
            HStack(spacing:12){
                Image(systemName:"magnifyingglass").font(.title3).foregroundStyle(.secondary)
                TextField(L10n.text("Trouver un dépôt, une branche ou une commande…", "Find a repository, branch or command…"),text:$query).textFieldStyle(.plain).font(.system(size:16)).focused($searchFocus).onSubmit{activateSelection()}
                    .onKeyPress(.upArrow){move(-1);return .handled}
                    .onKeyPress(.downArrow){move(1);return .handled}
                Button(L10n.text("Échap", "Esc")){dismiss()}.buttonStyle(.borderless).font(.caption).foregroundStyle(.secondary)
            }.padding(16)
            Divider()
            if matches.isEmpty{
                ContentUnavailableView.search(text:query).frame(maxHeight:.infinity)
            }else{
                ScrollViewReader{proxy in
                    ScrollView{
                        LazyVStack(alignment:.leading,spacing:3){
                            ForEach(matches){entry in
                                Button{activate(entry)}label:{row(entry)}
                                    .buttonStyle(.plain).disabled(!entry.enabled).id(entry.id)
                            }
                        }.padding(8)
                    }.onChange(of:selection){_,value in if let value{proxy.scrollTo(value,anchor:.center)}}
                }
            }
            Divider()
            HStack{Text(L10n.text("↑ ↓  Sélectionner", "↑ ↓  Select")).font(.caption);Text(L10n.text("↵  Exécuter / ouvrir", "↵  Run / open")).font(.caption);Spacer();Text(paletteShortcut == "—" ? L10n.text("Actions rapides", "Quick actions"):paletteShortcut+L10n.text("  Actions rapides", "  Quick actions")).font(.caption)}
                .foregroundStyle(.secondary).padding(11)
        }.frame(width:580,height:440).tint(accent)
            .onAppear{selection=available.first?.id;searchFocus=true}
            .onChange(of:query){_,_ in selection=available.first?.id}
            .onExitCommand{dismiss()}
    }
    private func row(_ entry:QuickEntry)->some View {
        HStack(spacing:11){
            Image(systemName:entry.icon).font(.system(size:15,weight:.medium)).frame(width:28).foregroundStyle(selection==entry.id ? accent:.secondary)
            VStack(alignment:.leading,spacing:3){
                Text(entry.title).font(.system(size:13,weight:.medium)).lineLimit(1)
                Text(entry.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            if let key=entry.shortcutLabel{ShortcutKeycap(label:key)}
            if selection==entry.id{Image(systemName:"return").foregroundStyle(.secondary).font(.caption)}
            else if !entry.enabled{Image(systemName:"lock").foregroundStyle(.tertiary).font(.caption)}
        }.padding(8).frame(maxWidth:.infinity,alignment:.leading).background(selection==entry.id ? accent.opacity(0.13):Color.clear,in:RoundedRectangle(cornerRadius:7)).contentShape(Rectangle())
    }
    private func move(_ step:Int){
        guard !available.isEmpty else{return}
        if let selection,let index=available.firstIndex(where:{$0.id==selection}){
            self.selection=available[(index+step+available.count)%available.count].id
        }else{selection=available.first?.id}
    }
    private func activateSelection(){
        if let entry=available.first(where:{$0.id==selection}) ?? available.first{activate(entry)}
    }
    private func activate(_ entry:QuickEntry){
        guard entry.enabled else{return}
        onPick(entry.id)
        dismiss()
    }
}
