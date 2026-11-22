import InnoDIWorkspaceAnalysis

/// Warnings for the Swift source links a root-path coordinator run did not
/// validate: a link whose destination lies outside the root, and a link whose
/// destination does not exist. `InnoDI-DependencyGraph --root` and
/// `InnoDI-DeferredAliasScan --root` print the same links on stderr; the
/// coordinator records them in its validation record, the way it records
/// `deferred-alias.workspace-finding`, so a run never loses a source without
/// a trace. They never fail the run. Manifest-backed runs list their sources
/// explicitly and have no such links.
enum SkippedSourceLinkIssues {
    static let code = "workspace.skipped-source-link"

    static func issues(
        external: [WorkspaceExternalSourceLink],
        dangling: [WorkspaceDanglingSourceLink]
    ) -> [ValidationIssue] {
        let outsideRoot = external.map { link in
            makeIssue(
                linkPath: link.relativePath,
                destinationPath: link.destinationPath,
                reason: "outside-root",
                message: "Skipped '\(link.relativePath)': the symbolic link resolves outside the workspace root to '\(link.destinationPath)', so its declarations are not validated.",
                remediation: "Validate the package that owns the destination, or move the source inside the workspace root."
            )
        }
        let missingDestination = dangling.map { link in
            makeIssue(
                linkPath: link.relativePath,
                destinationPath: link.destinationPath,
                reason: "missing-destination",
                message: "Skipped '\(link.relativePath)': the symbolic link's destination '\(link.destinationPath)' does not exist, so it is not validated.",
                remediation: "Restore the link's destination, or remove the link."
            )
        }
        return (outsideRoot + missingDestination)
            .sorted { $0.location.filePath < $1.location.filePath }
    }

    private static func makeIssue(
        linkPath: String,
        destinationPath: String,
        reason: String,
        message: String,
        remediation: String
    ) -> ValidationIssue {
        ValidationIssue(
            code: code,
            severity: .warning,
            message: message,
            location: ValidationIssueLocation(filePath: linkPath, line: 1, column: 1),
            remediation: remediation,
            metadata: [
                "linkPath": linkPath,
                "destinationPath": destinationPath,
                "reason": reason
            ]
        )
    }
}
