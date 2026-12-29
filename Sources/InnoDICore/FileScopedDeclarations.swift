import SwiftSyntax

/// Whether these modifiers limit a declaration to its own file: `private`
/// or `fileprivate`. A declaration nested in such a type is limited the same
/// way; callers track the enclosing types.
package func modifiersLimitDeclarationToFile(
    _ modifiers: DeclModifierListSyntax
) -> Bool {
    modifiers.contains { modifier in
        modifier.name.tokenKind == .keyword(.private)
            || modifier.name.tokenKind == .keyword(.fileprivate)
    }
}

/// The same-named declarations of one module that a reference written in
/// `referencingFile` can see, by Swift's rule for file-private types: a
/// `private` or `fileprivate` declaration, or one nested in such a type, is
/// visible only in its own file and shadows the module's other namesakes
/// there. Swift accepts such namesakes in different files of one module.
///
/// - Parameters:
///   - fileScopedDeclaringFile: the declaring file of a file-private
///     candidate, `nil` for any other candidate. Spell files as
///     `referencingFile` does.
/// - Returns: the referencing file's own file-private candidates when it has
///   any (`inReferencingFile` is `true`); otherwise every candidate that is
///   not file-private, which is empty when all of them belong to other files.
package func fileScopeVisibleCandidates<Candidate>(
    _ candidates: [Candidate],
    referencingFile: String,
    fileScopedDeclaringFile: (Candidate) -> String?
) -> (candidates: [Candidate], inReferencingFile: Bool) {
    let sameFile = candidates.filter {
        fileScopedDeclaringFile($0) == referencingFile
    }
    if !sameFile.isEmpty {
        return (sameFile, true)
    }
    return (candidates.filter { fileScopedDeclaringFile($0) == nil }, false)
}
