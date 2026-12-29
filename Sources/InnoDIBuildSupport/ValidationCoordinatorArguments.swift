import Foundation

package enum XcodeValidationSourceKind: String, Sendable {
    case swift
    case clang
}

package enum ValidationCoordinatorInput: Equatable, Sendable {
    case rootPath(String)
    case analysisManifestPath(String)
}

package struct ValidationCoordinatorArguments: Equatable, Sendable {
    package let input: ValidationCoordinatorInput
    package let toolPath: String?
    package let stateDirectoryPath: String?
    package let outputDirectoryPath: String
    package let xcodeSourceKind: XcodeValidationSourceKind?
}

package enum ValidationCoordinatorArgumentError:
    LocalizedError,
    Equatable
{
    case missingValue(option: String)
    case unknownOption(String)
    case duplicateOption(String)
    case conflictingWorkspaceInputs
    case externalToolUnsupportedForManifest
    case conflictingOutputDirectories
    case invalidXcodeBuildSetting(String)
    case invalidXcodeSourceKind(String)
    case xcodeOutputRequiresManifest
    case missingRequiredArguments

    package var errorDescription: String? {
        switch self {
        case .missingValue(let option):
            return "Option \(option) requires a value."
        case .unknownOption(let option):
            return "Unknown option \(option)."
        case .duplicateOption(let option):
            return "Option \(option) may only be provided once."
        case .conflictingWorkspaceInputs:
            return "Options --root and --analysis-manifest are mutually exclusive."
        case .externalToolUnsupportedForManifest:
            return "Option --tool is not supported with --analysis-manifest; manifest-backed validation runs in process."
        case .conflictingOutputDirectories:
            return "Options --output-dir and --xcode-output-base are mutually exclusive."
        case .invalidXcodeBuildSetting(let name):
            return "Xcode build setting \(name) is missing or is not a safe path component."
        case .invalidXcodeSourceKind(let value):
            return "Xcode source kind must be swift or clang, got \(value)."
        case .xcodeOutputRequiresManifest:
            return "Xcode output options require --analysis-manifest and --xcode-output-base."
        case .missingRequiredArguments:
            return "Required options: exactly one of --root <path> or --analysis-manifest <path>, plus --output-dir <path>."
        }
    }
}

package func parseValidationCoordinatorArguments(
    _ rawArguments: [String] = Array(CommandLine.arguments.dropFirst()),
    environment: [String: String] = ProcessInfo.processInfo.environment
) throws -> ValidationCoordinatorArguments {
    var rootPath: String?
    var analysisManifestPath: String?
    var toolPath: String?
    var stateDirectoryPath: String?
    var outputDirectoryPath: String?
    var xcodeOutputBase: String?
    var xcodeSourceKind: XcodeValidationSourceKind?
    var seenOptions: Set<String> = []
    var index = 0

    func requireValue(for option: String) throws -> String {
        guard index + 1 < rawArguments.count else {
            throw ValidationCoordinatorArgumentError.missingValue(
                option: option
            )
        }
        let value = rawArguments[index + 1]
        guard !value.hasPrefix("-") else {
            throw ValidationCoordinatorArgumentError.missingValue(
                option: option
            )
        }
        return value
    }

    while index < rawArguments.count {
        let option = rawArguments[index]
        guard seenOptions.insert(option).inserted else {
            throw ValidationCoordinatorArgumentError.duplicateOption(option)
        }

        switch option {
        case "--root":
            rootPath = try requireValue(for: option)
        case "--analysis-manifest":
            analysisManifestPath = try requireValue(for: option)
        case "--tool":
            toolPath = try requireValue(for: option)
        case "--state-dir":
            stateDirectoryPath = try requireValue(for: option)
        case "--output-dir":
            outputDirectoryPath = try requireValue(for: option)
        case "--xcode-output-base":
            xcodeOutputBase = try requireValue(for: option)
        case "--xcode-source-kind":
            let value = try requireValue(for: option)
            guard let kind = XcodeValidationSourceKind(rawValue: value) else {
                throw ValidationCoordinatorArgumentError.invalidXcodeSourceKind(value)
            }
            xcodeSourceKind = kind
        default:
            throw ValidationCoordinatorArgumentError.unknownOption(option)
        }
        index += 2
    }

    if rootPath != nil, analysisManifestPath != nil {
        throw ValidationCoordinatorArgumentError.conflictingWorkspaceInputs
    }
    if let xcodeOutputBase {
        guard outputDirectoryPath == nil else {
            throw ValidationCoordinatorArgumentError.conflictingOutputDirectories
        }
        guard analysisManifestPath != nil else {
            throw ValidationCoordinatorArgumentError.xcodeOutputRequiresManifest
        }
        xcodeSourceKind = xcodeSourceKind ?? .swift
        outputDirectoryPath = try xcodePluginOutputDirectory(
            basePath: xcodeOutputBase,
            environment: environment
        ).path(percentEncoded: false)
    } else if xcodeSourceKind != nil {
        throw ValidationCoordinatorArgumentError.xcodeOutputRequiresManifest
    }
    guard let outputDirectoryPath else {
        throw ValidationCoordinatorArgumentError.missingRequiredArguments
    }

    let input: ValidationCoordinatorInput
    if let rootPath {
        input = .rootPath(rootPath)
    } else if let analysisManifestPath {
        guard toolPath == nil else {
            throw ValidationCoordinatorArgumentError
                .externalToolUnsupportedForManifest
        }
        input = .analysisManifestPath(analysisManifestPath)
    } else {
        throw ValidationCoordinatorArgumentError.missingRequiredArguments
    }

    return ValidationCoordinatorArguments(
        input: input,
        toolPath: toolPath,
        stateDirectoryPath: stateDirectoryPath,
        outputDirectoryPath: outputDirectoryPath,
        xcodeSourceKind: xcodeSourceKind
    )
}

/// The text `InnoDI-DAGValidationCoordinator` prints after `Error:` when a
/// run stops before producing a validation result. It is the error's
/// description, as the graph CLI prints it, rather than the raw value
/// (`unknownOption("--x")`). A Foundation error describes itself; a Swift
/// error without a description keeps its value so the detail is not lost.
package func validationCoordinatorFailureDescription(_ error: any Error) -> String {
    if let description = (error as? any LocalizedError)?.errorDescription {
        return description
    }
    let domain = (error as NSError).domain
    if domain == NSCocoaErrorDomain || domain == NSPOSIXErrorDomain {
        return error.localizedDescription
    }
    return String(describing: error)
}
