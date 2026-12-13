//
//  BuiltinCommonTypes.swift
//  ModelHike
//  https://www.github.com/modelhike/modelhike-lib
//

import Foundation

/// Built-in common types (`Reference`, `CodedValue`, `ExtendedReference`). A model can use them without
/// `common.modelhike`: each one is added to the common model only when the model uses it and no common definition
/// with the same name exists.
enum BuiltinCommonTypes {
    static let definitions: [(name: String, dsl: String)] = [
        ("Reference", [
            "Reference",
            "=========",
            "* ref: String",
            "- type: String",
            "* display: String",
        ].joined(separator: "\n")),
        ("CodedValue", [
            "CodedValue",
            "==========",
            "* vsRef: String",
            "* code: String",
            "* display: String",
        ].joined(separator: "\n")),
        ("ExtendedReference", [
            "ExtendedReference",
            "=================",
            "* ref: String",
            "- type: String",
            "* display: String",
            "- info: Any",
            "- infoType: String",
            "- avatar: String",
            "- linkRef: String",
            "- linkType: String",
        ].joined(separator: "\n")),
    ]

}

extension AppModel {

    /// Adds the built-in common types the model uses to the common model.
    func appendUsedBuiltinCommonTypes(with ctx: LoadContext) async throws {
        var properties: [Property] = []
        var definedNames = Set<String>()

        for container in await containers.snapshot() {
            for component in await container.components.snapshot() {
                await collectTypes(from: component, properties: &properties, names: &definedNames)
            }
        }
        for component in await commonModel.snapshot() {
            await collectTypes(from: component, properties: &properties, names: &definedNames)
        }

        var used = Set<String>()
        for property in properties {
            switch await property.type.kind {
            case .reference, .multiReference: used.insert("Reference")
            case .extendedReference, .multiExtendedReference: used.insert("ExtendedReference")
            case .codedValue: used.insert("CodedValue")
            default: break
            }
        }
        for definition in BuiltinCommonTypes.definitions where used.contains(definition.name) && !definedNames.contains(definition.name) {
            let space = try await ModelFileParser(with: ctx).parse(
                string: "=== Commons ===\n\n" + definition.dsl + "\n",
                identifier: "builtin-\(definition.name).modelhike"
            )
            await appendToCommonModel(contentsOf: space)
        }
    }

    private func collectTypes(from component: C4Component, properties: inout [Property], names: inout Set<String>) async {
        for item in await component.items {
            if let sub = item as? C4Component {
                await collectTypes(from: sub, properties: &properties, names: &names)
            } else if let type = item as? CodeObject {
                names.insert(await type.name)
                properties.append(contentsOf: await type.properties)
            }
        }
    }
}
