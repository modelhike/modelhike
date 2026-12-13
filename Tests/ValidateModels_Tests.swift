import Foundation
import Testing
@testable import ModelHike

@Suite("Validate models") struct ValidateModels_Tests {
    @Test func unresolvedCustomType_emitsW301() async throws {
        let recorder = DefaultDebugRecorder()
        let pipeline = Pipeline {
            LoadModelsPass()
            HydrateModelsPass()
            PassDownAndProcessAnnotationsPass()
            ValidateModelsPass()
        }

        var config = PipelineConfig()
        config.debugRecorder = recorder
        config.flags.printDiagnosticsToStdout = false

        let context = await pipeline.ws.context
        let loader = InlineModelLoader(with: context) {
            InlineModel {
                """
                ===
                APIs
                ====
                + Registry Management

                === Registry Management ===

                Subscription
                ============
                * _id: String
                * owner: CustomerProfile
                """
            }
        }
        config.modelSource = .inline(loader)

        _ = try await pipeline.run(using: config)

        await context.debugLog.drainRecorder()
        let session = await recorder.session(config: config)
        let events = session.events
        var codes: [DiagnosticErrorCode] = []
        for envelope in events {
            if case .diagnostic(_, let code, _, _, _) = envelope.event {
                if let code {
                    codes.append(code)
                }
            }
        }

        #expect(codes.contains(.w301))
    }

    @Test func unresolvedReferenceTarget_emitsW301() async throws {
        let recorder = DefaultDebugRecorder()
        let pipeline = Pipeline {
            LoadModelsPass()
            HydrateModelsPass()
            PassDownAndProcessAnnotationsPass()
            ValidateModelsPass()
        }

        var config = PipelineConfig()
        config.debugRecorder = recorder
        config.flags.printDiagnosticsToStdout = false

        let context = await pipeline.ws.context
        let loader = InlineModelLoader(with: context) {
            InlineModel {
                """
                ===
                APIs
                ====
                + Registry Management

                === Registry Management ===

                Sales Order
                ===========
                * _id: String
                * customer owner: Reference@Customer
                """
            }
        }
        config.modelSource = .inline(loader)

        _ = try await pipeline.run(using: config)

        await context.debugLog.drainRecorder()
        let session = await recorder.session(config: config)
        var w301Messages: [String] = []
        for envelope in session.events {
            if case .diagnostic(_, let code, let message, _, _) = envelope.event, code == .w301 {
                w301Messages.append(message)
            }
        }

        #expect(w301Messages == ["Type 'Customer' referenced by property 'customer owner' in 'Sales Order' not found."])
    }

    @Test func referenceToDeclaredMultiWordType_isResolved() async throws {
        let recorder = DefaultDebugRecorder()
        let pipeline = Pipeline {
            LoadModelsPass()
            HydrateModelsPass()
            PassDownAndProcessAnnotationsPass()
            ValidateModelsPass()
        }

        var config = PipelineConfig()
        config.debugRecorder = recorder
        config.flags.printDiagnosticsToStdout = false

        let context = await pipeline.ws.context
        let loader = InlineModelLoader(with: context) {
            InlineModel {
                """
                ===
                APIs
                ====
                + Registry Management

                === Registry Management ===

                Sales Order
                ===========
                * _id: String
                * department: Reference@"Department Lookup"

                Department Lookup
                =================
                * _id: String
                """
            }
        }
        config.modelSource = .inline(loader)

        _ = try await pipeline.run(using: config)

        await context.debugLog.drainRecorder()
        let session = await recorder.session(config: config)
        var w301Count = 0
        for envelope in session.events {
            if case .diagnostic(_, let code, _, _, _) = envelope.event, code == .w301 {
                w301Count += 1
            }
        }

        #expect(w301Count == 0)
    }

    @Test func unresolvedCustomType_showsAuthoredSpelling() async throws {
        let messages = try await validationMessages(for: """
            ===
            APIs
            ====
            + Registry Management

            === Registry Management ===

            Sales Order
            ===========
            * _id: String
            * slot pick: Slot Type
            """, code: .w301)

        #expect(messages == ["Type 'Slot Type' referenced by property 'slot pick' in 'Sales Order' not found."])
    }

    @Test func duplicateTypeName_showsAuthoredSpelling() async throws {
        let messages = try await validationMessages(for: """
            ===
            APIs
            ====
            + Registry Management

            === Registry Management ===

            Sales Order
            ===========
            * _id: String

            Sales Order
            ===========
            * _id: String
            """, code: .w304)

        #expect(messages == ["Duplicate type name 'Sales Order'. First occurrence: Sales Order."])
    }

    @Test func identityNamedWithoutPrimaryKeyMarker_emitsW308() async throws {
        let messages = try await validationMessages(for: """
            ===
            APIs
            ====
            + Registry Management

            === Registry Management ===

            Station
            =======
            * _id: String
            * code: String
            """, code: .w308)

        #expect(messages == ["Type 'Station' has an '_id' property but no primary-key marker (**) or ID type, so it is treated as an embedded type. Mark the identity field with ** to make it an entity."])
    }

    @Test func customTypeKeepsNormalizedKindForCodegen() {
        let typeInfo = TypeInfo.parse("Slot Type")

        #expect(typeInfo.kind == .customType("SlotType"))
        #expect(typeInfo.givenName == "Slot Type")
    }

    private func validationMessages(for modelText: String, code: DiagnosticErrorCode) async throws -> [String] {
        let recorder = DefaultDebugRecorder()
        let pipeline = Pipeline {
            LoadModelsPass()
            HydrateModelsPass()
            PassDownAndProcessAnnotationsPass()
            ValidateModelsPass()
        }

        var config = PipelineConfig()
        config.debugRecorder = recorder
        config.flags.printDiagnosticsToStdout = false

        let context = await pipeline.ws.context
        let loader = InlineModelLoader(with: context) {
            InlineModel { modelText }
        }
        config.modelSource = .inline(loader)

        _ = try await pipeline.run(using: config)

        await context.debugLog.drainRecorder()
        let session = await recorder.session(config: config)
        var messages: [String] = []
        for envelope in session.events {
            if case .diagnostic(_, let diagnosticCode, let message, _, _) = envelope.event, diagnosticCode == code {
                messages.append(message)
            }
        }
        return messages
    }

    @Test func validationWarnings_preserveParsedSourceLocations() async throws {
        let recorder = DefaultDebugRecorder()
        let pipeline = Pipeline {
            LoadModelsPass()
            HydrateModelsPass()
            PassDownAndProcessAnnotationsPass()
            ValidateModelsPass()
        }

        var config = PipelineConfig()
        config.debugRecorder = recorder
        config.flags.printDiagnosticsToStdout = false

        let context = await pipeline.ws.context
        let loader = InlineModelLoader(with: context) {
            InlineModel(identifier: "warnings.modelhike") {
                """
                ===
                APIs
                ====
                + Missing Module
                + Registry Management

                === Registry Management ===

                Subscription
                ============
                * _id: String
                * owner: CustomerProfile
                * ref: String = @missingExpr
                * name: String
                * name: String
                ~ ping
                ~ ping

                Subscription
                ============
                * _id: String
                """
            }
        }
        config.modelSource = .inline(loader)

        _ = try await pipeline.run(using: config)

        await context.debugLog.drainRecorder()
        let session = await recorder.session(config: config)
        var locations: [DiagnosticErrorCode: ModelHike.SourceLocation] = [:]
        for envelope in session.events {
            if case .diagnostic(_, let code, _, let source, _) = envelope.event, let code {
                locations[code] = source
            }
        }

        #expect(locations[.w301]?.fileIdentifier == "warnings.modelhike")
        #expect(locations[.w301]?.lineNo == 12)
        #expect(locations[.w302]?.fileIdentifier == "warnings.modelhike")
        #expect(locations[.w302]?.lineNo == 13)
        #expect(locations[.w303]?.fileIdentifier == "warnings.modelhike")
        #expect(locations[.w303]?.lineNo == 4)
        #expect(locations[.w304]?.fileIdentifier == "warnings.modelhike")
        #expect(locations[.w304]?.lineNo == 19)
        #expect(locations[.w305]?.fileIdentifier == "warnings.modelhike")
        #expect(locations[.w305]?.lineNo == 15)
        #expect(locations[.w306]?.fileIdentifier == "warnings.modelhike")
        #expect(locations[.w306]?.lineNo == 17)
    }

    @Test func inlineModelIdentifier_isPreservedInParseErrors() async throws {
        let recorder = DefaultDebugRecorder()
        let pipeline = Pipeline {
            LoadModelsPass()
        }

        var config = PipelineConfig()
        config.debugRecorder = recorder
        config.flags.printDiagnosticsToStdout = false

        let context = await pipeline.ws.context
        let loader = InlineModelLoader(with: context) {
            InlineModel(identifier: "broken.modelhike") {
                """
                ===
                APIs
                ====
                + Registry Management

                === Registry Management ===

                Subscription
                ============
                * _id: String
                * owner CustomerProfile
                """
            }
        }
        config.modelSource = .inline(loader)

        let succeeded = try await pipeline.run(using: config)

        #expect(succeeded == false)

        await context.debugLog.drainRecorder()
        let session = await recorder.session(config: config)
        var errorSources: [ModelHike.SourceLocation] = []
        for envelope in session.events {
            if case .error(_, _, _, let source, _) = envelope.event {
                errorSources.append(source)
            }
        }

        #expect(errorSources.contains(where: { $0.fileIdentifier == "broken.modelhike" && $0.lineNo > 0 }))
    }
}
