import Foundation

/// Turns an edited copy of a collection into the multi-location update the database rules accept,
/// exactly like the web app's `_secureDiff` + `save`: changed fields only, plus a bumped `_rev`
/// on every touched record so a concurrent edit by someone else is rejected as a whole.
struct Diferencias {
    enum Accion: String { case create, update, delete }

    struct Cambio {
        let id: String
        let accion: Accion
        let campos: [String]
    }

    /// Fields whose children are written one by one so two people can stamp different keys.
    private static let porSubclave: Set<String> = ["ultimoEnvioRec", "ultimoEnvioSinRenovar"]

    let tabla: String
    let base: [String: [String: JSON]]   // id → record as last read
    let claves: [String: String]         // id → key under the table
    let revisiones: [String: Int]        // id → `_rev` as last read

    func calcular(_ filas: [[String: JSON]]) -> (cambios: [Cambio], updates: [String: Any]) {
        var despues: [String: [String: JSON]] = [:]
        for fila in filas {
            guard let id = fila["id"]?.text, !id.isEmpty else { continue }
            despues[id] = fila
        }

        var cambios: [Cambio] = []
        var updates: [String: Any] = [:]
        let ids = Set(base.keys).union(despues.keys).sorted()
        for id in ids {
            let ruta = tabla + "/" + (claves[id] ?? id)
            switch (base[id], despues[id]) {
            case (nil, let nuevo?):
                var valor = nuevo
                valor["_rev"] = 1
                updates[ruta] = JSON.object(valor).firebaseValue
                cambios.append(Cambio(id: id, accion: .create, campos: []))
            case (_?, nil):
                // Only a record that really left the list is deleted (never one without an id).
                guard !id.isEmpty else { continue }
                updates[ruta] = NSNull()
                cambios.append(Cambio(id: id, accion: .delete, campos: []))
            case (let antes?, let ahora?):
                var campos: [String] = []
                for campo in Set(antes.keys).union(ahora.keys).sorted() where campo != "_rev" {
                    let viejo = antes[campo] ?? .null, nuevo = ahora[campo] ?? .null
                    guard viejo != nuevo else { continue }
                    campos.append(campo)
                    if Diferencias.porSubclave.contains(campo) {
                        let subViejo = viejo.object ?? [:], subNuevo = nuevo.object ?? [:]
                        for sub in Set(subViejo.keys).union(subNuevo.keys) where subViejo[sub] != subNuevo[sub] {
                            updates[ruta + "/" + campo + "/" + sub] = (subNuevo[sub] ?? .null).firebaseValue
                        }
                    } else {
                        updates[ruta + "/" + campo] = nuevo.firebaseValue
                    }
                }
                guard !campos.isEmpty else { continue }
                updates[ruta + "/_rev"] = (revisiones[id] ?? 0) + 1
                cambios.append(Cambio(id: id, accion: .update, campos: campos))
            case (nil, nil):
                break
            }
        }
        return (cambios, updates)
    }
}

/// Applies what a long flow changed in its own copy of the clients (`inicial` → `final`) onto the
/// clients as they are now (`actual`), field by field. Records the flow did not touch keep their
/// current values, so a prospect created or a client edited by someone else in the meantime is
/// neither deleted nor reverted.
enum Rebase {
    static func aplicar(inicial: [Cliente], final: [Cliente], sobre actual: [Cliente]) -> [Cliente] {
        func mapa(_ lista: [Cliente]) -> [String: Cliente] {
            var m: [String: Cliente] = [:]
            for c in lista where !c.id.isEmpty { m[c.id] = c }
            return m
        }
        let antes = mapa(inicial), despues = mapa(final)
        var resultado = actual
        var indice: [String: Int] = [:]
        for (i, c) in resultado.enumerated() where !c.id.isEmpty { indice[c.id] = i }

        for c in final where !c.id.isEmpty {
            guard let original = antes[c.id] else {
                // Created by the flow.
                if let i = indice[c.id] { resultado[i] = c } else { indice[c.id] = resultado.count; resultado.append(c) }
                continue
            }
            guard original.raw != c.raw, let i = indice[c.id] else { continue }   // untouched, or deleted meanwhile
            for campo in Set(original.raw.keys).union(c.raw.keys) where original.raw[campo] != c.raw[campo] {
                resultado[i].raw[campo] = c.raw[campo]
            }
        }
        let retirados = Set(antes.keys).subtracting(despues.keys)
        if !retirados.isEmpty { resultado.removeAll { retirados.contains($0.id) } }
        return resultado
    }
}
