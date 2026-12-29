import Foundation
enum GeneratedArtifact:Sendable{
    case finderMetadata,pythonBytecode
    static func detect(_ path:String)->GeneratedArtifact?{
        let name=(path as NSString).lastPathComponent
        if name==".DS_Store"{return .finderMetadata}
        if name.hasSuffix(".pyc") || name.hasSuffix(".pyo"){return .pythonBytecode}
        return nil
    }
    var title:String{switch self{case .finderMetadata:return L10n.text("Métadonnées du Finder", "Finder metadata");case .pythonBytecode:return L10n.text("Cache de compilation Python", "Python compilation cache")}}
    var explanation:String{switch self{case .finderMetadata:return L10n.text("macOS crée .DS_Store pour mémoriser les réglages d’affichage d’un dossier. Ce n’est pas du code source.", "macOS creates .DS_Store to remember folder display settings. It is not source code.");case .pythonBytecode:return L10n.text("Python crée ce bytecode compilé lorsque des modules sont importés ou exécutés. Il peut être recréé à partir du code .py : ce fichier n’est pas le code source.", "Python creates compiled bytecode when importing or running modules. It can be recreated from .py files: it is not source code.")}}
}
enum DiffExplanation{
    static func isBinary(_ raw:String)->Bool{raw.split(separator:"\n").contains{$0.hasPrefix("Binary files ") || $0=="GIT binary patch"}}
}

