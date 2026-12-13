//
//  ValidateModelsPass.swift
//  ModelHike
//  https://www.github.com/modelhike/modelhike-lib
//

import Foundation

/// Runs semantic validation after Load + Hydrate, surfacing all issues as structured diagnostics
/// before the Render phase begins. Errors are emitted as warnings (not thrown) so the pipeline
/// can report all problems in one run rather than stopping at the first.
public struct ValidateModelsPass: LoadingPass {

    public func runIn(_ ws: Workspace, phase: LoadPhase) async throws -> Bool {
        let model = await ws.model
        let ctx = ws.context

        guard await model.isModelsLoaded else { return true }
        var totalWarnings = 0

        // Run each check and accumulate results
        totalWarnings += await validateUnresolvedModules(model: model, ctx: ctx)
        totalWarnings += await validateDuplicateTypeNames(model: model, ctx: ctx)
        totalWarnings += await validateDuplicateMemberNames(model: model, ctx: ctx)
        totalWarnings += await validateUnresolvedTypeReferences(model: model, ctx: ctx)
        totalWarnings += await validateUnresolvedAtReferences(model: model, ctx: ctx)
        totalWarnings += await validateIdentityMarking(model: model, ctx: ctx)

        if totalWarnings > 0 {
            ctx.debugLog.pipelineProgress("⚠️  Validation complete: \(totalWarnings) warning(s). Generation will continue.")
        } else {
            ctx.debugLog.pipelineProgress("✅ Validation complete: no issues found.")
        }

        return true
    }

    // MARK: - Unresolved container module references

    private func validateUnresolvedModules(model: AppModel, ctx: LoadContext) async -> Int {
        var count = 0
        let containers = await model.containers.snapshot()
        let candidateNames: [String] = await {
            var names: [String] = []
            for c in await model.containers.snapshot() {
                for comp in await c.components.snapshot() {
                    names.append(await comp.givenname)
                }
            }
            return names
        }()
        for container in containers {
            let unresolved = await container.unresolvedMembers
            let containerName = await container.name
            for member in unresolved {
                let source = await sourceLocation(for: member, fallbackLineContent: member.name)
                count += 1
                ctx.debugLog.recordLookupDiagnostic(
                    .warning,
                    code: .w303,
                    "Container '\(containerName)': module reference '+ \(member.givenname)' could not be resolved.",
                    lookup: member.givenname,
                    in: candidateNames,
                    availableOptionsLabel: "known modules",
                    source: source
                )
            }
        }
        return count
    }

    // MARK: - Identity marking

    /// A type with an `_id` or `id` property but no primary-key marker (`**`) or ID type is treated as an
    /// embedded type, so it gets no entity CRUD. Warn so the author can add `**` to the identity field.
    private func validateIdentityMarking(model: AppModel, ctx: LoadContext) async -> Int {
        var count = 0
        for type_ in await allLoadedTypes(model: model) {
            guard await type_.dataType == .embeddedType else { continue }
            for prop in await type_.properties {
                let propName = await prop.name
                guard propName == "_id" || propName == "id" else { continue }
                let typeName = await type_.givenname
                let source = SourceLocation(from: prop.pInfo)
                count += 1
                ctx.debugLog.recordDiagnostic(
                    .warning,
                    code: .w308,
                    "Type '\(typeName)' has an '\(await prop.givenname)' property but no primary-key marker (**) or ID type, so it is treated as an embedded type. Mark the identity field with ** to make it an entity.",
                    source: source
                )
                break
            }
        }
        return count
    }

    // MARK: - Duplicate type names

    private func validateDuplicateTypeNames(model: AppModel, ctx: LoadContext) async -> Int {
        var count = 0
        var seen: [String: String] = [:]  // normalised name → first occurrence description

        let allTypes = await allLoadedTypes(model: model)
        for type_ in allTypes {
            let name = await type_.name
            let displayName = await type_.givenname
            if let existing = seen[name] {
                let source = await sourceLocation(for: type_, fallbackLineContent: name)
                count += 1
                ctx.debugLog.recordDiagnostic(
                    .warning,
                    code: .w304,
                    "Duplicate type name '\(displayName)'. First occurrence: \(existing).",
                    source: source
                )
            } else {
                seen[name] = displayName
            }
        }
        return count
    }

    // MARK: - Duplicate member names within an entity

    private func validateDuplicateMemberNames(model: AppModel, ctx: LoadContext) async -> Int {
        var count = 0
        let allTypes = await allLoadedTypes(model: model)
        for type_ in allTypes {
            let typeName = await type_.givenname
            var seenProps: [String: Bool] = [:]
            for prop in await type_.properties {
                let pName = await prop.name
                if seenProps[pName] != nil {
                    let source = SourceLocation(from: prop.pInfo)
                    count += 1
                    ctx.debugLog.recordDiagnostic(
                        .warning,
                        code: .w305,
                        "Duplicate property '\(await prop.givenname)' in type '\(typeName)'.",
                        source: source
                    )
                } else {
                    seenProps[pName] = true
                }
            }
            var seenMethods: [String: Bool] = [:]
            for method in await type_.methods {
                let mName = await method.name
                if seenMethods[mName] != nil {
                    let source = SourceLocation(from: method.pInfo)
                    count += 1
                    ctx.debugLog.recordDiagnostic(
                        .warning,
                        code: .w306,
                        "Duplicate method '\(await method.givenname)' in type '\(typeName)'.",
                        source: source
                    )
                } else {
                    seenMethods[mName] = true
                }
            }
        }
        return count
    }

    // MARK: - Unresolved custom type references

    private func validateUnresolvedTypeReferences(model: AppModel, ctx: LoadContext) async -> Int {
        var count = 0
        let typeItems = await allLoadedTypes(model: model)
        let knownTypeNamesSet = Set(await typeItems.asyncThrowingMap { await $0.name })
        let knownTypeGivenNames = Set(await typeItems.asyncThrowingMap { await $0.givenname }).sorted()

        for type_ in typeItems {
            let ownerName = await type_.givenname
            for prop in await type_.properties {
                let propName = await prop.givenname
                let typeInfo = await prop.type
                // (normalized name for matching, authored name for display)
                let referencedTypes: [(name: String, givenName: String)]
                switch typeInfo.kind {
                case let .customType(typeName):
                    referencedTypes = [(typeName, typeInfo.givenName ?? typeName)]
                case let .reference(target), let .extendedReference(target):
                    referencedTypes = [(target.targetName, target.givenName ?? target.targetName)]
                case let .multiReference(targets), let .multiExtendedReference(targets):
                    referencedTypes = targets.map { ($0.targetName, $0.givenName ?? $0.targetName) }
                default:
                    referencedTypes = []
                }

                for (typeName, givenName) in referencedTypes where !typeName.isEmpty {
                    guard !knownTypeNamesSet.contains(typeName.normalizeForVariableName()) else { continue }
                    let source = SourceLocation(from: prop.pInfo)
                    count += 1
                    ctx.debugLog.recordLookupDiagnostic(
                        .warning,
                        code: .w301,
                        "Type '\(givenName)' referenced by property '\(propName)' in '\(ownerName)' not found.",
                        lookup: givenName,
                        in: knownTypeGivenNames,
                        availableOptionsLabel: "known types",
                        source: source
                    )
                }
            }
        }
        return count
    }

    // MARK: - Unresolved `@name` constraint / expression references

    /// Validates all parsed `@Name` references used as property defaults or applied constraints.
    /// Builds a shared module/common lookup set first, then augments it with per-class named constraints.
    private func validateUnresolvedAtReferences(model: AppModel, ctx: LoadContext) async -> Int {
        var count = 0
        var names = Set<String>()
        var authoredNames = Set<String>()
        // Build a global lookup set of all module/common expressions + named constraints first.
        // We validate references against this shared pool, then widen per-type scope with class-level
        // named constraints before checking that type's properties.
        for comp in await model.commonModel.snapshot() {
            await collectExpressionAndConstraintNames(from: comp, into: &names, authoredNames: &authoredNames)
        }
        for c in await model.containers.snapshot() {
            for comp in await c.components.snapshot() {
                await collectExpressionAndConstraintNames(from: comp, into: &names, authoredNames: &authoredNames)
            }
        }

        let candidateNames = Array(authoredNames).sorted()
        let knownLower = Set(names.map { $0.lowercased() })

        // Module-level expressions are represented as `Property` values in `component.expressions`,
        // so they can themselves contain `@...` references that need W302 validation.
        for c in await model.containers.snapshot() {
            for comp in await c.components.snapshot() {
                count += await validateAtRefsForComponent(comp, knownLower: knownLower, candidateNames: candidateNames, ctx: ctx)
            }
        }

        let allTypes = await allLoadedTypes(model: model)
        for type_ in allTypes {
            let ownerName = await type_.givenname
            var scopeNames = knownLower
            // DomainObject adds a local scope layer: class-level named constraints are valid only
            // for properties declared on that class, so merge them here before property validation.
            if let dom = type_ as? DomainObject {
                for c in await dom.namedConstraints.snapshot() {
                    if let n = c.name {
                        scopeNames.insert(n.lowercased())
                    }
                }
            }
            for prop in await type_.properties {
                count += await validatePropertyAtRefs(prop, ownerName: ownerName, knownLower: scopeNames, candidateNames: candidateNames, ctx: ctx)
            }
        }

        return count
    }

    private func allLoadedTypes(model: AppModel) async -> [CodeObject] {
        var result: [CodeObject] = []

        for component in await model.commonModel.snapshot() {
            await collectTypes(from: component, into: &result)
        }

        for container in await model.containers.snapshot() {
            for component in await container.components.snapshot() {
                await collectTypes(from: component, into: &result)
            }
        }

        return result
    }

    private func collectTypes(from component: C4Component, into result: inout [CodeObject]) async {
        for item in await component.items {
            if let submodule = item as? C4Component {
                await collectTypes(from: submodule, into: &result)
            } else if let type = item as? CodeObject {
                result.append(type)
            }
        }
    }

    /// Adds a component's module-level expression names and named constraint names into one lookup pool.
    private func collectExpressionAndConstraintNames(from component: C4Component, into names: inout Set<String>, authoredNames: inout Set<String>) async {
        // Expressions and named constraints share the same `@Name` surface syntax, so the validator
        // keeps one combined candidate list for lookup suggestions and case-insensitive resolution.
        // `names` is normalized for matching; `authoredNames` is what diagnostics show.
        for ex in await component.expressions {
            names.insert(await ex.name)
            authoredNames.insert(await ex.givenname)
        }
        for c in await component.namedConstraints.snapshot() {
            if let n = c.name {
                names.insert(n)
                authoredNames.insert(n)
            }
        }
    }

    /// Reuses property-level `@Name` validation for module-level expressions, which are modelled as `Property`.
    private func validateAtRefsForComponent(_ component: C4Component, knownLower: Set<String>, candidateNames: [String], ctx: LoadContext) async -> Int {
        var count = 0
        // A module-level expression is parsed as a `Property`, so reuse the property validator.
        for ex in await component.expressions {
            count += await validatePropertyAtRefs(ex, ownerName: await component.givenname, knownLower: knownLower, candidateNames: candidateNames, ctx: ctx)
        }
        return count
    }

    /// Emits W302 diagnostics for unresolved `@Name` references on one property:
    /// both `= @ExpressionName` defaults and `{ @constraintName }` applied constraints.
    private func validatePropertyAtRefs(_ prop: Property, ownerName: String, knownLower: Set<String>, candidateNames: [String], ctx: LoadContext) async -> Int {
        var count = 0
        // `= @ExpressionName` is stored separately from constraint refs, because it is semantically
        // a default-value expression reference rather than a predicate applied from `{ ... }`.
        if let ref = await prop.appliedDefaultExpression {
            if !knownLower.contains(ref.lowercased()) {
                let source = SourceLocation(from: prop.pInfo)
                count += 1
                ctx.debugLog.recordLookupDiagnostic(
                    .warning,
                    code: .w302,
                    "Unresolved `@\(ref)` default expression reference on property '\(await prop.givenname)' in '\(ownerName)'.",
                    lookup: ref,
                    in: candidateNames,
                    availableOptionsLabel: "known expressions/constraints",
                    source: source
                )
            }
        }
        // Constraint refs come from `@Name` entries inside the property's `{ ... }` block.
        for ac in await prop.appliedConstraints {
            if !knownLower.contains(ac.lowercased()) {
                let source = SourceLocation(from: prop.pInfo)
                count += 1
                ctx.debugLog.recordLookupDiagnostic(
                    .warning,
                    code: .w302,
                    "Unresolved `@\(ac)` constraint reference on property '\(await prop.givenname)' in '\(ownerName)'.",
                    lookup: ac,
                    in: candidateNames,
                    availableOptionsLabel: "known expressions/constraints",
                    source: source
                )
            }
        }
        return count
    }

    private func sourceLocation(for type_: CodeObject, fallbackLineContent: String) async -> SourceLocation {
        if let domain = type_ as? DomainObject {
            return domain.sourceLocation
        }
        if let dto = type_ as? DtoObject {
            return dto.sourceLocation
        }
        return SourceLocation(fileIdentifier: "", lineNo: 0, lineContent: fallbackLineContent, level: 0)
    }

    private func sourceLocation(for member: ContainerModuleMember, fallbackLineContent: String) async -> SourceLocation {
        let source = member.sourceLocation
        if source.fileIdentifier.isNotEmpty || source.lineNo > 0 {
            return source
        }
        return SourceLocation(fileIdentifier: "", lineNo: 0, lineContent: fallbackLineContent, level: 0)
    }

    public init() {}
}
