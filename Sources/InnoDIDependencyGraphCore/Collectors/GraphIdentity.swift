enum GraphIdentity {
    /// A container's graph identity.
    ///
    /// Root-path analysis has no module names, so every identity names the
    /// declaring file: `<relative path>#<declaration path>`. Manifest-backed
    /// analysis passes the target as `moduleIdentity` and identifies a
    /// container as `<target>::<declaration path>`. When two declarations
    /// share that identity but Swift lets them coexist, because they are
    /// file-private in different files or belong to different Tuist modules
    /// of one fallback snapshot, `qualifiesByFile` gives each the root-path
    /// form instead, with the file's target-qualified source identity as the
    /// path: `<target>::<relative path>#<declaration path>`.
    static func makeContainerID(
        fileRelativePath: String,
        declarationPath: [String],
        moduleIdentity: String? = nil,
        qualifiesByFile: Bool = false
    ) -> String {
        let path = declarationPath.joined(separator: ".")
        if let moduleIdentity, !qualifiesByFile {
            return "\(moduleIdentity)::\(path)"
        }
        return "\(fileRelativePath)#\(path)"
    }
}
