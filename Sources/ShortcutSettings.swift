import SwiftUI

extension ShortcutBinding {
    var keyboardShortcut:KeyboardShortcut? {
        guard enabled,let character=key.first else{return nil}
        let modifiers:EventModifiers
        switch modifier{
        case .command:modifiers = .command
        case .commandShift:modifiers = [.command,.shift]
        case .commandOption:modifiers = [.command,.option]
        case .commandOptionShift:modifiers = [.command,.option,.shift]
        }
        return KeyboardShortcut(KeyEquivalent(character),modifiers:modifiers)
    }
}
struct ShortcutKeycap:View {
    let label:String
    var body:some View {
        if label != "—" && !label.isEmpty{
            Text(label).font(.system(size:10,weight:.medium,design:.monospaced)).foregroundStyle(.secondary)
                .padding(.horizontal,5).padding(.vertical,3)
                .background(.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:4))
        }
    }
}
struct ShortcutSettingsView:View {
    @AppStorage(ShortcutConfiguration.storageKey) private var raw=""
    @State private var selected:ShortcutAction?
    @State private var proposed=ShortcutBinding(key:"k")
    private var configuration:ShortcutConfiguration{ShortcutConfiguration(raw:raw)}
    var body:some View {
        Form{
            Section{
                Text(L10n.text("Adaptez les raccourcis à votre façon de travailler. Les changements s’appliquent immédiatement. Une combinaison déjà prise est refusée pour éviter les conflits.", "Customize shortcuts to suit your workflow. Changes apply immediately. Existing bindings are rejected to prevent conflicts."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Navigation"){
                ForEach(Array(ShortcutAction.allCases.prefix(8))){row($0)}
            }
            Section(L10n.text("Dépôts et Git", "Repositories and Git")){
                ForEach(Array(ShortcutAction.allCases.suffix(3))){row($0)}
            }
            Section(L10n.text("Raccourcis système et contextuels", "System and contextual shortcuts")){
                fixed(L10n.text("Réglages", "Settings"),"⌘,")
                fixed(L10n.text("Quitter Asternod", "Quit Asternod"),"⌘Q")
                fixed(L10n.text("Fermer une fenêtre", "Close a window"),"⌘W")
                fixed(L10n.text("Fermer ou annuler un dialogue", "Close or cancel a dialog"),L10n.text("Échap", "Esc"))
                fixed(L10n.text("Naviguer dans les actions rapides", "Navigate quick actions"),"↑ ↓")
                fixed(L10n.text("Ouvrir l’action sélectionnée", "Open selected action"),"↵")
                Text(L10n.text("Ces raccourcis suivent les conventions macOS ou sont propres au dialogue actif. Ils restent fixes.", "These shortcuts follow macOS conventions or belong to the active dialog. They remain fixed.")).font(.caption).foregroundStyle(.secondary)
            }
            Section{
                Button(L10n.text("Rétablir les raccourcis par défaut", "Restore default shortcuts")){raw=""}
                    .disabled(raw.isEmpty)
            }
        }.formStyle(.grouped)
            .sheet(item:$selected){action in editSheet(action)}
    }
    private func row(_ action:ShortcutAction)->some View {
        HStack(spacing:8){
            VStack(alignment:.leading,spacing:3){
                Text(action.title).font(.subheadline.weight(.medium))
                Text(action.explanation).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength:12)
            ShortcutKeycap(label:configuration.binding(action).label)
            if !configuration.binding(action).enabled{Text(L10n.text("Désactivé", "Disabled")).font(.caption).foregroundStyle(.secondary)}
            Button(L10n.text("Modifier", "Edit")){proposed=configuration.binding(action);selected=action}.buttonStyle(.borderless)
        }.padding(.vertical,3)
    }
    private func fixed(_ title:String,_ keys:String)->some View{
        HStack{Text(title).font(.caption);Spacer();ShortcutKeycap(label:keys);Image(systemName:"lock").font(.caption2).foregroundStyle(.tertiary)}
    }
    private func editSheet(_ action:ShortcutAction)->some View{
        VStack(alignment:.leading,spacing:14){
            VStack(alignment:.leading,spacing:5){
                Text(action.title).font(.title2.weight(.semibold))
                Text(action.explanation).font(.subheadline).foregroundStyle(.secondary)
            }
            Toggle("Activer ce raccourci",isOn:$proposed.enabled)
            HStack{
                Picker(L10n.text("Modificateurs", "Modifiers"),selection:$proposed.modifier){
                    ForEach(ShortcutModifier.allCases){m in Text(m.label).tag(m)}
                }.frame(maxWidth:200)
                Picker(L10n.text("Touche", "Key"),selection:$proposed.key){
                    ForEach(ShortcutConfiguration.allowedKeys,id:\.self){k in Text(k.uppercased()).tag(k)}
                }.frame(maxWidth:140)
            }.disabled(!proposed.enabled)
            HStack{Text(L10n.text("Aperçu", "Preview")).font(.caption).foregroundStyle(.secondary);Spacer();ShortcutKeycap(label:proposed.label)}
            if let error=configuration.validationError(proposed,for:action){Label(error,systemImage:"exclamationmark.triangle").font(.caption).foregroundStyle(.orange)}
            Divider()
            HStack{
                Button(L10n.text("Par défaut", "Default")){proposed=action.defaultBinding}.buttonStyle(.borderless)
                Spacer()
                Button(L10n.text("Annuler", "Cancel")){selected=nil}
                Button(L10n.text("Enregistrer", "Save")){
                    var updated=configuration
                    if (try? updated.set(proposed,for:action)) != nil{raw=updated.raw;selected=nil}
                }.buttonStyle(.borderedProminent).disabled(configuration.validationError(proposed,for:action) != nil)
            }
        }.padding(20).frame(width:420)
    }
}
