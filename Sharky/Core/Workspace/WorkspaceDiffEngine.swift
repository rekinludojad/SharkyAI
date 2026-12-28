import Foundation

/// A lightweight, dependency-free line diff for reviewing proposed workspace edits.
/// The engine is intentionally read-only: it never touches project files.
enum SharkyDiffKind: String, Sendable {
    case context
    case addition
    case removal
}

struct SharkyDiffLine: Identifiable, Equatable, Sendable {
    let kind: SharkyDiffKind
    let text: String
    let oldLineNumber: Int?
    let newLineNumber: Int?

    var id: String {
        "\(kind.rawValue):\(oldLineNumber.map(String.init) ?? "-"):\(newLineNumber.map(String.init) ?? "-"):\(text)"
    }
}

struct SharkyDiffSummary: Equatable, Sendable {
    let lines: [SharkyDiffLine]
    let additions: Int
    let deletions: Int
    let usedCoarseFallback: Bool

    var hasChanges: Bool { additions > 0 || deletions > 0 }
}

/// Produces a deterministic line-level diff. For very large/highly divergent files,
/// it falls back to a safe single replacement block instead of allocating an
/// unbounded LCS matrix on an iPhone.
enum SharkyDiffEngine {
    static let defaultMaximumMatrixCells = 1_000_000

    static func compare(
        original: String,
        proposed: String,
        maximumMatrixCells: Int = defaultMaximumMatrixCells
    ) -> SharkyDiffSummary {
        let oldLines = splitLines(original)
        let newLines = splitLines(proposed)

        guard oldLines != newLines else {
            let context = oldLines.enumerated().map {
                SharkyDiffLine(kind: .context, text: $0.element, oldLineNumber: $0.offset + 1, newLineNumber: $0.offset + 1)
            }
            return SharkyDiffSummary(lines: context, additions: 0, deletions: 0, usedCoarseFallback: false)
        }

        let cells = (oldLines.count + 1).multipliedReportingOverflow(by: newLines.count + 1)
        guard maximumMatrixCells > 0, !cells.overflow, cells.partialValue <= maximumMatrixCells else {
            return coarseDiff(oldLines: oldLines, newLines: newLines)
        }

        let width = newLines.count + 1
        var lcs = Array(repeating: 0, count: (oldLines.count + 1) * width)
        if !oldLines.isEmpty && !newLines.isEmpty {
            for oldIndex in stride(from: oldLines.count - 1, through: 0, by: -1) {
                for newIndex in stride(from: newLines.count - 1, through: 0, by: -1) {
                    let index = oldIndex * width + newIndex
                    if oldLines[oldIndex] == newLines[newIndex] {
                        lcs[index] = 1 + lcs[(oldIndex + 1) * width + newIndex + 1]
                    } else {
                        lcs[index] = max(lcs[(oldIndex + 1) * width + newIndex], lcs[oldIndex * width + newIndex + 1])
                    }
                }
            }
        }

        var output: [SharkyDiffLine] = []
        var oldIndex = 0
        var newIndex = 0
        var additions = 0
        var deletions = 0

        while oldIndex < oldLines.count || newIndex < newLines.count {
            if oldIndex < oldLines.count, newIndex < newLines.count,
               oldLines[oldIndex] == newLines[newIndex] {
                output.append(SharkyDiffLine(kind: .context, text: oldLines[oldIndex], oldLineNumber: oldIndex + 1, newLineNumber: newIndex + 1))
                oldIndex += 1
                newIndex += 1
            } else if newIndex < newLines.count,
                      oldIndex == oldLines.count ||
                      lcs[oldIndex * width + newIndex + 1] >= lcs[(oldIndex + 1) * width + newIndex] {
                output.append(SharkyDiffLine(kind: .addition, text: newLines[newIndex], oldLineNumber: nil, newLineNumber: newIndex + 1))
                additions += 1
                newIndex += 1
            } else {
                output.append(SharkyDiffLine(kind: .removal, text: oldLines[oldIndex], oldLineNumber: oldIndex + 1, newLineNumber: nil))
                deletions += 1
                oldIndex += 1
            }
        }

        return SharkyDiffSummary(lines: output, additions: additions, deletions: deletions, usedCoarseFallback: false)
    }

    private static func splitLines(_ text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        var lines = text.components(separatedBy: "\n")
        if text.hasSuffix("\n") { lines.removeLast() }
        return lines
    }

    private static func coarseDiff(oldLines: [String], newLines: [String]) -> SharkyDiffSummary {
        var prefix = 0
        while prefix < oldLines.count, prefix < newLines.count, oldLines[prefix] == newLines[prefix] {
            prefix += 1
        }

        var suffix = 0
        while suffix < oldLines.count - prefix,
              suffix < newLines.count - prefix,
              oldLines[oldLines.count - 1 - suffix] == newLines[newLines.count - 1 - suffix] {
            suffix += 1
        }

        var output: [SharkyDiffLine] = []
        for index in 0..<prefix {
            output.append(SharkyDiffLine(kind: .context, text: oldLines[index], oldLineNumber: index + 1, newLineNumber: index + 1))
        }

        let oldEnd = oldLines.count - suffix
        if prefix < oldEnd {
            for index in prefix..<oldEnd {
                output.append(SharkyDiffLine(kind: .removal, text: oldLines[index], oldLineNumber: index + 1, newLineNumber: nil))
            }
        }
        let newEnd = newLines.count - suffix
        if prefix < newEnd {
            for index in prefix..<newEnd {
                output.append(SharkyDiffLine(kind: .addition, text: newLines[index], oldLineNumber: nil, newLineNumber: index + 1))
            }
        }

        if suffix > 0 {
            for offset in 0..<suffix {
                let oldIndex = oldEnd + offset
                let newIndex = newEnd + offset
                output.append(SharkyDiffLine(kind: .context, text: oldLines[oldIndex], oldLineNumber: oldIndex + 1, newLineNumber: newIndex + 1))
            }
        }

        return SharkyDiffSummary(
            lines: output,
            additions: max(0, newLines.count - prefix - suffix),
            deletions: max(0, oldLines.count - prefix - suffix),
            usedCoarseFallback: true
        )
    }
}
