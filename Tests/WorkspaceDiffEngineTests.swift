import Foundation

private func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct WorkspaceDiffEngineTests {
    static func main() {
        let unchanged = SharkyDiffEngine.compare(original: "one\ntwo\n", proposed: "one\ntwo\n")
        expect(!unchanged.hasChanges, "unchanged text must have no additions or deletions")
        expect(unchanged.lines.count == 2, "trailing newline must not create a phantom line")

        let inserted = SharkyDiffEngine.compare(original: "alpha\nomega", proposed: "alpha\nbeta\nomega")
        expect(inserted.additions == 1 && inserted.deletions == 0, "single insertion counts")
        expect(inserted.lines.contains(where: { $0.kind == .addition && $0.text == "beta" }), "inserted line is visible")

        let removed = SharkyDiffEngine.compare(original: "alpha\nbeta\nomega", proposed: "alpha\nomega")
        expect(removed.additions == 0 && removed.deletions == 1, "single deletion counts")

        let replaced = SharkyDiffEngine.compare(original: "before\nold\nafter", proposed: "before\nnew\nafter")
        expect(replaced.additions == 1 && replaced.deletions == 1, "replacement is represented as removal plus addition")
        expect(replaced.lines.first?.kind == .context && replaced.lines.last?.kind == .context, "surrounding context is retained")

        let empty = SharkyDiffEngine.compare(original: "", proposed: "created")
        expect(empty.additions == 1 && empty.deletions == 0, "empty-file creation is handled")
        let cleared = SharkyDiffEngine.compare(original: "deleted", proposed: "")
        expect(cleared.additions == 0 && cleared.deletions == 1, "empty-file replacement is handled")

        let fallback = SharkyDiffEngine.compare(
            original: "head\nold\ntail",
            proposed: "head\nnew\ntail",
            maximumMatrixCells: 1
        )
        expect(fallback.usedCoarseFallback, "oversized diff uses bounded fallback")
        expect(fallback.additions == 1 && fallback.deletions == 1, "fallback preserves change counts")
        expect(fallback.lines.first?.text == "head" && fallback.lines.last?.text == "tail", "fallback preserves common context")

        let multiple = SharkyDiffEngine.compare(original: "a\nb\nc\nd", proposed: "a\nB\nc\nD")
        expect(multiple.additions == 2 && multiple.deletions == 2, "multiple separated edits are counted")
        expect(multiple.lines.filter { $0.kind == .context }.map(\.text) == ["a", "c"], "unchanged lines remain context")

        print("PASS: 8 diff-engine scenarios")
    }
}
