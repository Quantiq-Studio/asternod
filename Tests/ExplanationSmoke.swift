import Foundation
@main struct ExplanationSmoke{
 static func main()throws{
    let checks:[(Bool,String)]=[
        (GeneratedArtifact.detect(".DS_Store") == .finderMetadata,"Finder metadata detected"),
        (GeneratedArtifact.detect("apps/__pycache__/test.cpython-314.pyc") == .pythonBytecode,"Python cache detected"),
        (GeneratedArtifact.detect("code.py") == nil,"Python source not flagged"),
        (GeneratedArtifact.detect("README.md") == nil,"ordinary file not flagged"),
        (DiffExplanation.isBinary("diff --git a/file b/file\nBinary files a/file and b/file differ"),"binary diff"),
        (DiffExplanation.isBinary("GIT binary patch\nliteral 4"),"binary patch"),
        (!DiffExplanation.isBinary("@@ -1 +1 @@\n+Binary files example\n-Binary files old"),"text content not misclassified")
    ]
    for (ok,name) in checks{guard ok else{throw GitFailure(message:"FAIL "+name)};print("PASS "+name)}
 }
}
