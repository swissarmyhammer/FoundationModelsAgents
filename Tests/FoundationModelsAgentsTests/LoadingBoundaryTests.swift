import Testing

/// Guards the loading boundary of this package: the raw work of loading an
/// agent lives in `FoundationModelsExtras`, and this package keeps only the
/// work of the agent schema.
///
/// The rule, in one table:
///
/// | the work | where it lives |
/// |---|---|
/// | fetch a marketplace and materialize a layer root | Extras, `Marketplace` |
/// | find a file in the combined view of the layers | Extras, `DotfolderStack` |
/// | say that a layer root changed | Extras, `DotfolderStackWatch` |
/// | split the frontmatter from the body | Extras, `FrontmatterDocumentStack` |
/// | render with Stencil, with the trust of the layer | Extras, `StenciledDotfolderStack` |
/// | everything above: the agent schema | here |
///
/// This suite gives `SwiftSourceScan` a test of a line, and that reader walks
/// every Swift file under `Sources/FoundationModelsAgents/`. The walk reads
/// the full text of each file, comments included, thus a stale doc comment
/// fails it as well as a line of code.
///
/// ``rules`` is the table, and each row states one rule: the text that no
/// line may hold, why the boundary forbids it, and the files that may hold it
/// all the same. An exemption that exempts no line is dead, and the suite
/// fails on it.
@Suite("Loading boundary")
struct LoadingBoundaryTests {
    /// The directory of this package's own source, relative to the package
    /// root.
    private static let sourcesPath = "Sources/FoundationModelsAgents"

    /// A file that the sample rule exempts. The exemption tests below read
    /// it; no such file is in the package.
    private static let sampleExemptFile = "\(sourcesPath)/Sample/ExemptFile.swift"

    /// A file that the sample rule does not exempt.
    private static let sampleOtherFile = "\(sourcesPath)/Sample/OtherFile.swift"

    /// The rule that the exemption tests below read. It is not in ``rules``.
    /// It has one exemption, thus it shows each path of the exemption check.
    private static let sampleRule = Rule(
        name: "SampleForbiddenName",
        reason: "the exemption tests of this suite read this rule",
        exemptFiles: [sampleExemptFile])

    /// The rule of the byte reader of Foundation, which the scan tests below
    /// read as one real row of ``rules``.
    private static let fileHandleRule = Rule(
        name: "FileHandle",
        reason: "the stack of Extras reads the bytes of a file",
        exemptFiles: [])

    /// One rule of the loading boundary.
    struct Rule: Sendable, CustomStringConvertible {
        /// The character that stands between the path of a reported line and
        /// the number of that line.
        private static let lineNumberSeparator = ":"

        /// The text that no line of a guarded file may hold.
        let name: String

        /// Why the loading boundary forbids the name.
        let reason: String

        /// The files that may hold the name all the same, by path relative to
        /// the package root.
        let exemptFiles: [String]

        /// Whether only a whole identifier breaks the rule. `false` (the
        /// default) makes each occurrence of the text break it, thus a name
        /// that opens a longer name, for example `DispatchSource` in
        /// `DispatchSourceFileSystemObject`, breaks it too. `true` lets an
        /// identifier that only holds the name, for example
        /// `runTemplateContext`, stay.
        var wholeIdentifier = false

        /// The name of the rule, which names the test case in a report.
        var description: String { name }

        /// Tells whether `line` breaks this rule.
        ///
        /// - Parameter line: The line to read.
        /// - Returns: `true` when the line holds ``name``, or with
        ///   ``wholeIdentifier``, when it holds ``name`` as a whole identifier.
        func isBroken(by line: String) -> Bool {
            guard wholeIdentifier else { return line.contains(name) }
            var searchStart = line.startIndex
            while let match = line.range(of: name, range: searchStart..<line.endIndex) {
                let before = match.lowerBound == line.startIndex ? nil : line[line.index(before: match.lowerBound)]
                let after = match.upperBound == line.endIndex ? nil : line[match.upperBound]
                if !Self.isIdentifierCharacter(before) && !Self.isIdentifierCharacter(after) {
                    return true
                }
                searchStart = match.upperBound
            }
            return false
        }

        /// Tells whether `character` can stand in a Swift identifier.
        ///
        /// - Parameter character: The character next to a match, or `nil` at
        ///   an end of the line.
        /// - Returns: `true` for a letter, a digit, or `_`.
        private static func isIdentifierCharacter(_ character: Character?) -> Bool {
            guard let character else { return false }
            return character.isLetter || character.isNumber || character == "_"
        }

        /// Tells whether an exempt file holds `reportedLine`.
        ///
        /// - Parameter reportedLine: One reported line, in the form
        ///   `<path>:<line number>`.
        /// - Returns: `true` when ``exemptFiles`` holds the path of the line.
        func exempts(_ reportedLine: String) -> Bool {
            exemptFiles.contains { Self.isLine(reportedLine, of: $0) }
        }

        /// Finds each exempt file that holds none of `reportedLines`.
        ///
        /// - Parameter reportedLines: Each reported line of the rule, the
        ///   exempt files included, in the form `<path>:<line number>`.
        /// - Returns: Each exempt file that exempts no line. Such an exemption
        ///   is dead.
        func unusedExemptions(in reportedLines: [String]) -> [String] {
            exemptFiles.filter { exemptFile in
                !reportedLines.contains { Self.isLine($0, of: exemptFile) }
            }
        }

        /// Tells whether `reportedLine` is a line of `file`.
        ///
        /// - Parameters:
        ///   - reportedLine: One reported line, in the form
        ///     `<path>:<line number>`.
        ///   - file: A file path relative to the package root.
        /// - Returns: `true` when the path of the line is `file`, and not
        ///   only a path that starts with the text of `file`.
        private static func isLine(_ reportedLine: String, of file: String) -> Bool {
            reportedLine.hasPrefix(file + lineNumberSeparator)
        }
    }

    /// The file of the task prompt record of a run. The record is a file beside the `index.md`
    /// of a session in the recording root, not a file of an agent, thus the loading boundary
    /// does not reach it. Neither Extras nor the Router has an API that writes or reads it.
    private static let taskPromptRecordFile = "\(sourcesPath)/Run/AgentTaskPromptRecord.swift"

    /// The file of the machines files of the user layer
    /// (`<user layer root>/machines/<id>.json`). A machines file is not a
    /// file of an agent or of a schedule: the stack of Extras does not load
    /// it, and Extras has no API that writes or reads it. Extras advised a
    /// plain atomic write of the file of each Mac and a list of the folder,
    /// with nothing from Extras (card ^hg814f5, 2026-12-08).
    private static let machineFilesFile = "\(sourcesPath)/Schedule/ScheduleMachineFiles.swift"

    /// Every rule of the loading boundary, with the reason of each one.
    static let rules: [Rule] = [
        Rule(
            name: "FileManager",
            reason: "the stack of Extras opens each directory and each file of an agent",
            // The writers of agents (AG-9) and of schedules make and delete
            // folders in a coordinated write, and `FileCoordination` holds
            // that one write and delete. Extras has no write API, and a
            // writer reads no file this way: it finds each item with the
            // scan of the catalog build. The task prompt record of a run is
            // a file of a recording, not of an agent
            // (``taskPromptRecordFile``). A machines file is not a file of an
            // agent (``machineFilesFile``).
            exemptFiles: [
                "Sources/FoundationModelsAgents/Registry/FileCoordination.swift",
                taskPromptRecordFile,
                machineFilesFile,
            ]),
        fileHandleRule,
        Rule(
            name: "String(contentsOf",
            reason: "FrontmatterDocumentStack of Extras reads the text of each agents/<id>/AGENT.md",
            exemptFiles: []),
        Rule(
            name: "Data(contentsOf",
            reason: "the stack of Extras loads each file, thus this package loads no whole file",
            exemptFiles: [taskPromptRecordFile, machineFilesFile]),
        Rule(
            name: "resourceValues",
            reason: "the stack of Extras reads the attributes of a file",
            exemptFiles: []),
        Rule(
            name: "contentsOfDirectory",
            reason: "the stack of Extras gives the union of the paths of the layers",
            exemptFiles: [machineFilesFile]),
        Rule(
            name: "DispatchSource",
            reason: "DotfolderStackWatch of Extras holds the watch of each layer root",
            exemptFiles: []),
        Rule(
            name: "O_EVTONLY",
            reason: "DotfolderStackWatch of Extras watches each layer root through FolderWatch",
            exemptFiles: []),
        Rule(
            name: "resolvingSymlinksInPath",
            reason: "the stack of Extras confines each path and resolves each link",
            exemptFiles: []),
        Rule(
            name: "FrontmatterDocument.split",
            reason: "FrontmatterDocumentStack of Extras splits the frontmatter from the body",
            // The writer splits the text that it writes, to change some keys
            // and keep the others, for the `agents` endpoint (D190) and the
            // `agents` tool. The text comes from the stack of Extras; this is
            // not a load. The schedule writer does the same for a
            // `SCHEDULE.md`: it splits the text to change some keys, and it
            // splits each new text to check it with the schedule rules.
            exemptFiles: [
                "Sources/FoundationModelsAgents/Registry/AgentWriter+Fields.swift",
                "Sources/FoundationModelsAgents/Schedule/ScheduleFileRead.swift",
                "Sources/FoundationModelsAgents/Schedule/ScheduleFileText.swift",
            ]),
        Rule(
            name: "TemplateEngine",
            reason: "StenciledDotfolderStack of Extras runs each render",
            exemptFiles: []),
        Rule(
            name: "TemplateContext",
            reason: "the stenciled stack of Extras builds the context of a render",
            exemptFiles: [],
            // `runTemplateContext` of the environment names a closure of the
            // host, not the Extras type.
            wholeIdentifier: true),
        Rule(
            name: "TemplateValue",
            reason: "the stenciled stack of Extras carries each quarantined span as a value",
            // The registry keeps the host's template context, and the
            // renderer gives it to the stenciled stack as `values:`. The
            // session API of the runner, and the run template context of the
            // environment, take a context from the host and give it to the
            // renderer. None builds a value or a context of its own.
            exemptFiles: [
                "Sources/FoundationModelsAgents/Registry/AgentRegistry.swift",
                "Sources/FoundationModelsAgents/Run/AgentEnvironment.swift",
                "Sources/FoundationModelsAgents/Run/AgentBodyRenderer.swift",
                "Sources/FoundationModelsAgents/Run/AgentRunner+DefaultAgent.swift"
            ]),
        Rule(
            name: "WellKnownValues",
            reason: "the stenciled stack of Extras holds the lowest step of the variable ladder",
            exemptFiles: []),
        Rule(
            name: "import Stencil",
            reason: "Extras holds the one dependency on Stencil",
            exemptFiles: []),
        Rule(
            name: "import libgit2",
            reason: "the Marketplace module of Extras holds the one dependency on libgit2",
            exemptFiles: [])
    ]

    @Test(arguments: LoadingBoundaryTests.rules)
    func noFileOfThisPackageBreaksTheRule(rule: Rule) throws {
        let offenders = try Self.reportedLines(of: rule).filter { !rule.exempts($0) }

        #expect(
            offenders.isEmpty,
            """
            No file under \(Self.sourcesPath)/ may name \(rule.name): \(rule.reason). \
            Found: \(offenders.joined(separator: ", "))
            """)
    }

    @Test(arguments: LoadingBoundaryTests.rules)
    func eachExemptFileOfTheRuleNamesIt(rule: Rule) throws {
        let unused = rule.unusedExemptions(in: try Self.reportedLines(of: rule))

        #expect(
            unused.isEmpty,
            """
            \(unused.joined(separator: ", ")) is exempt from \(rule.name), and it names \
            \(rule.name) nowhere. An exemption that exempts nothing is dead; take it out of the table.
            """)
    }

    @Test func anExemptionThatExemptsNoLineIsUnused() {
        let reported = ["\(Self.sampleOtherFile):7"]

        #expect(Self.sampleRule.unusedExemptions(in: reported) == [Self.sampleExemptFile])
    }

    @Test func anExemptionThatExemptsALineIsUsed() {
        let reported = ["\(Self.sampleOtherFile):7", "\(Self.sampleExemptFile):32"]

        #expect(Self.sampleRule.unusedExemptions(in: reported).isEmpty)
    }

    @Test func aLineOfAFileWhoseNameOnlyOpensAnExemptNameDoesNotUseTheExemption() {
        let reported = ["\(Self.sampleExemptFile)Extra.swift:32"]

        #expect(Self.sampleRule.unusedExemptions(in: reported) == [Self.sampleExemptFile])
    }

    @Test func aLineOfAnExemptFileIsNotReported() {
        #expect(Self.sampleRule.exempts("\(Self.sampleExemptFile):32"))
    }

    @Test func aLineOfAnotherFileIsReported() {
        #expect(!Self.sampleRule.exempts("\(Self.sampleOtherFile):32"))
    }

    @Test func aLineOfAFileWhoseNameOnlyOpensAnExemptNameIsReported() {
        #expect(!Self.sampleRule.exempts("\(Self.sampleExemptFile)Extra.swift:32"))
    }

    @Test func aWholeIdentifierRuleIsBrokenByTheNameAlone() {
        let rule = Rule(name: "TemplateContext", reason: "a test", exemptFiles: [], wholeIdentifier: true)

        #expect(rule.isBroken(by: "let context = TemplateContext(values: values)"))
        #expect(rule.isBroken(by: "let runTemplateContext: [TemplateContext]"))
    }

    @Test func aWholeIdentifierRuleIsNotBrokenByALongerName() {
        let rule = Rule(name: "TemplateContext", reason: "a test", exemptFiles: [], wholeIdentifier: true)

        #expect(!rule.isBroken(by: "public let runTemplateContext: RunTemplateContext?"))
        #expect(!rule.isBroken(by: "let x = TemplateContextual()"))
    }

    @Test func aTextRuleIsBrokenByALongerName() {
        #expect(Self.fileHandleRule.isBroken(by: "let handle = FileHandleStream()"))
    }

    @Test func theScanFindsAForbiddenNameInAListOfLines() {
        let lines = [
            "import Foundation",
            "let handle = FileHandle.standardOutput",
            "let text = \"no forbidden name here\""
        ]

        #expect(SwiftSourceScan.lineNumbers(in: lines, matching: Self.fileHandleRule.isBroken) == [2])
    }

    @Test func aLineThatNamesTheRuleIsBrokenByIt() {
        #expect(Self.fileHandleRule.isBroken(by: "case .output: FileHandle.standardOutput"))
    }

    @Test func aLineThatNamesNoRuleIsNotBrokenByIt() {
        #expect(!Self.fileHandleRule.isBroken(by: "StandardStream.output.write(line: text)"))
    }

    /// Finds each line of this package's source that breaks `rule`, the
    /// exempt files included.
    ///
    /// - Parameter rule: The rule to read each line against.
    /// - Returns: One text for each reported line, in the form
    ///   `<path>:<line number>`.
    /// - Throws: The error of the walk, when a file is unreadable or when the
    ///   directory holds no Swift file.
    private static func reportedLines(of rule: Rule) throws -> [String] {
        try SwiftSourceScan.reportedLines(inDirectory: sourcesPath, matching: rule.isBroken)
    }
}
