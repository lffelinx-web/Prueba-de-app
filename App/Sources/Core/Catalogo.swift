import Foundation

/// The single product catalogue under `ca_catalogo_productos`, shared with the web app.
/// Celulares and Pantallas are grouped by brand (`{marca: [modelos]}`); the other categories
/// are plain lists, and accessories carry a price (`{nombre, precio}`).
enum Catalogo {
    static let categorias = ["iPhone", "Celulares", "Pantallas", "Bicis", "Motos", "Accesorios"]
    static let conMarca: Set<String> = ["Celulares", "Pantallas"]

    /// Word put before brand and model in the "[producto]" text.
    static let etiquetas = ["iPhone": "iPhone", "Celulares": "Celular", "Pantallas": "Pantalla", "Bicis": "Bici", "Motos": "Moto", "Accesorios": ""]

    struct Datos: Equatable {
        var planos: [String: [JSON]] = [:]
        var marcas: [String: [String: [String]]] = [:]
    }

    static func leer(_ valor: JSON?) -> Datos {
        var datos = Datos()
        let objeto = valor?.object ?? [:]
        for categoria in categorias {
            if conMarca.contains(categoria) {
                var porMarca: [String: [String]] = [:]
                // Older flat lists (before brands) are ignored: the catalogue is captured again.
                for (marca, modelos) in objeto[categoria]?.object ?? [:] {
                    guard let lista = modelos.list else { continue }
                    porMarca[marca] = lista.compactMap { $0["nombre"]?.text ?? $0.text }
                }
                datos.marcas[categoria] = porMarca
            } else {
                datos.planos[categoria] = objeto[categoria]?.list ?? []
            }
        }
        return datos
    }

    /// "Celular Samsung Galaxy A15", "iPhone 15 Pro", "Moto Italika FT150".
    static func descripcion(categoria: String, marca: String = "", modelo: String) -> String {
        var partes: [String] = []
        let etiqueta = etiquetas[categoria] ?? categoria
        let resto = [marca, modelo].filter { !$0.isEmpty }.joined(separator: " ")
        if !etiqueta.isEmpty, !resto.lowercased().hasPrefix(etiqueta.lowercased()) { partes.append(etiqueta) }
        if !resto.isEmpty { partes.append(resto) }
        return partes.joined(separator: " ")
    }

    // MARK: - Changes applied to the catalogue as it is in Firebase

    /// One change to a list of models. It is applied inside a transaction to the value currently
    /// stored, so a model added by someone else (or a list that had not loaded yet) is never lost.
    enum Cambio: Equatable {
        case agregar(JSON)
        case eliminar(String)
        case reemplazar(String, por: JSON)
    }

    static func nombre(_ modelo: JSON) -> String { modelo["nombre"]?.text ?? modelo.text ?? "" }

    private static func mismo(_ a: String, _ b: String) -> Bool { a.lowercased() == b.lowercased() }

    static func aplicar(_ cambio: Cambio, a lista: [JSON]) throws -> [JSON] {
        var lista = lista
        switch cambio {
        case .agregar(let modelo):
            guard !lista.contains(where: { mismo(nombre($0), nombre(modelo)) }) else { throw ErrorAdmin("Ese modelo ya existe.") }
            lista.append(modelo)
        case .eliminar(let modelo):
            lista.removeAll { mismo(nombre($0), modelo) }
        case .reemplazar(let anterior, let modelo):
            guard let i = lista.firstIndex(where: { mismo(nombre($0), anterior) }) else { throw ErrorAdmin("Ese modelo ya no existe; vuelve a abrir la lista.") }
            guard !lista.indices.contains(where: { $0 != i && mismo(nombre(lista[$0]), nombre(modelo)) }) else { throw ErrorAdmin("Ese modelo ya existe.") }
            lista[i] = modelo
        }
        return lista
    }

    /// Celulares and Pantallas: the change goes into one brand. A legacy flat list (before brands)
    /// or an empty node becomes the brand map; other brands are always kept.
    static func aplicar(_ cambio: Cambio, marca: String, en categoria: JSON) throws -> JSON {
        var marcas = categoria.object ?? [:]
        let modelos = try aplicar(cambio, a: marcas[marca]?.list ?? [])
        marcas[marca] = modelos.isEmpty ? nil : .array(modelos)
        return .object(marcas)
    }
}
