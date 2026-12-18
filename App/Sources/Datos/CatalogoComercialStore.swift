import FirebaseDatabase
import Foundation

/// Everything the commercial catalogue module holds: private drafts, what is published,
/// the change history and the settings.
struct EstadoCatalogoComercial: Codable, Equatable {
    var borradores: [String: ProductoComercial] = [:]
    var publicados: [String: ProductoPublico] = [:]
    var meta: MetaPublica?
    var historial: [EntradaHistorial] = []
    var ajustes = AjustesCatalogo()
}

/// Where the commercial catalogue is read from and written to. The local source is used
/// for the test version; the Firebase source is ready but not connected yet.
@MainActor
protocol FuenteCatalogoComercial: AnyObject {
    var esLocal: Bool { get }
    func cargar() async throws -> EstadoCatalogoComercial
    func guardar(_ producto: ProductoComercial, historial: EntradaHistorial) async throws
    func eliminar(_ id: String, historial: EntradaHistorial) async throws
    func guardarAjustes(_ ajustes: AjustesCatalogo, historial: EntradaHistorial) async throws
    func publicar(_ productos: [String: ProductoPublico], meta: MetaPublica, historial: EntradaHistorial) async throws
}

// MARK: - Local source (test version)

/// Keeps the catalogue on the device, in a JSON file, so the module can be tried without
/// touching Firebase. Nothing here is shared with other devices or with the web.
@MainActor
final class FuenteLocalCatalogo: FuenteCatalogoComercial {
    static let compartida = FuenteLocalCatalogo(archivo: FuenteLocalCatalogo.archivoPredeterminado)

    static var archivoPredeterminado: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("catalogo-comercial-prueba.json")
    }

    let esLocal = true
    private let archivo: URL?
    private var estado: EstadoCatalogoComercial

    /// With no file the data lives only in memory (tests).
    init(archivo: URL?, inicial: EstadoCatalogoComercial = DatosPruebaCatalogo.estado()) {
        self.archivo = archivo
        if let archivo, let datos = try? Data(contentsOf: archivo),
           let guardado = try? JSONDecoder().decode(EstadoCatalogoComercial.self, from: datos) {
            estado = guardado
        } else {
            estado = inicial
        }
    }

    func cargar() async throws -> EstadoCatalogoComercial { estado }

    func guardar(_ producto: ProductoComercial, historial: EntradaHistorial) async throws {
        estado.borradores[producto.id] = producto
        estado.historial.append(historial)
        try persistir()
    }

    func eliminar(_ id: String, historial: EntradaHistorial) async throws {
        estado.borradores[id] = nil
        estado.historial.append(historial)
        try persistir()
    }

    func guardarAjustes(_ ajustes: AjustesCatalogo, historial: EntradaHistorial) async throws {
        estado.ajustes = ajustes
        estado.historial.append(historial)
        try persistir()
    }

    func publicar(_ productos: [String: ProductoPublico], meta: MetaPublica, historial: EntradaHistorial) async throws {
        estado.publicados = productos
        estado.meta = meta
        estado.historial.append(historial)
        try persistir()
    }

    /// Back to the sample data.
    func restablecer() throws {
        estado = DatosPruebaCatalogo.estado()
        try persistir()
    }

    private func persistir() throws {
        guard let archivo else { return }
        try FileManager.default.createDirectory(at: archivo.deletingLastPathComponent(), withIntermediateDirectories: true)
        let codificador = JSONEncoder()
        codificador.outputFormatting = [.sortedKeys]
        try codificador.encode(estado).write(to: archivo, options: .atomic)
    }
}

// MARK: - Firebase source (prepared, not connected)

/// Reads and writes the two catalogue nodes (see `RutasCatalogoComercial`). It never touches
/// `ca_clientes`, `ca_catalogo_productos` or any other existing node. Not used until the
/// rules in Referencia/CatalogoComercial have been reviewed and deployed.
@MainActor
final class FuenteFirebaseCatalogo: FuenteCatalogoComercial {
    let esLocal = false
    private let raiz: DatabaseReference

    init(raiz: DatabaseReference) {
        self.raiz = raiz
    }

    func cargar() async throws -> EstadoCatalogoComercial {
        var estado = EstadoCatalogoComercial()
        estado.borradores = CodificacionCatalogo.diccionario(ProductoComercial.self, de: try await leer(RutasCatalogoComercial.borradores))
        estado.publicados = CodificacionCatalogo.diccionario(ProductoPublico.self, de: try await leer(RutasCatalogoComercial.productosPublicos))
        estado.meta = CodificacionCatalogo.valor(MetaPublica.self, de: try await leer(RutasCatalogoComercial.metaPublica))
        estado.ajustes = CodificacionCatalogo.valor(AjustesCatalogo.self, de: try await leer(RutasCatalogoComercial.ajustes)) ?? AjustesCatalogo()
        estado.historial = CodificacionCatalogo.diccionario(EntradaHistorial.self, de: try await leerUltimos(RutasCatalogoComercial.historial, cantidad: 300))
            .values.sorted { $0.ts < $1.ts }
        return estado
    }

    func guardar(_ producto: ProductoComercial, historial: EntradaHistorial) async throws {
        try await actualizar([
            "\(RutasCatalogoComercial.borradores)/\(producto.id)": try CodificacionCatalogo.firebase(producto),
            "\(RutasCatalogoComercial.historial)/\(historial.id)": try CodificacionCatalogo.firebase(historial),
        ])
    }

    func eliminar(_ id: String, historial: EntradaHistorial) async throws {
        try await actualizar([
            "\(RutasCatalogoComercial.borradores)/\(id)": NSNull(),
            "\(RutasCatalogoComercial.historial)/\(historial.id)": try CodificacionCatalogo.firebase(historial),
        ])
    }

    func guardarAjustes(_ ajustes: AjustesCatalogo, historial: EntradaHistorial) async throws {
        try await actualizar([
            RutasCatalogoComercial.ajustes: try CodificacionCatalogo.firebase(ajustes),
            "\(RutasCatalogoComercial.historial)/\(historial.id)": try CodificacionCatalogo.firebase(historial),
        ])
    }

    /// One atomic multi-path write: the whole public product list, its meta, the publication
    /// record and the history entry either all land or none does.
    func publicar(_ productos: [String: ProductoPublico], meta: MetaPublica, historial: EntradaHistorial) async throws {
        var lista: [String: Any] = [:]
        for (id, p) in productos { lista[id] = try CodificacionCatalogo.firebase(p) }
        try await actualizar([
            RutasCatalogoComercial.productosPublicos: lista.isEmpty ? NSNull() : lista,
            RutasCatalogoComercial.metaPublica: try CodificacionCatalogo.firebase(meta),
            "\(RutasCatalogoComercial.publicaciones)/\(historial.id)": [
                "ts": meta.publicado, "version": meta.version, "total": meta.totalProductos, "autorUid": historial.autorUid,
            ] as [String: Any],
            "\(RutasCatalogoComercial.historial)/\(historial.id)": try CodificacionCatalogo.firebase(historial),
        ])
    }

    /// A Firebase push id, so entries sort by time and never collide.
    func nuevoIdHistorial() -> String {
        raiz.child(RutasCatalogoComercial.historial).childByAutoId().key ?? Identificador.nuevo()
    }

    private func actualizar(_ cambios: [String: Any]) async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            raiz.updateChildValues(cambios) { error, _ in
                if let error { c.resume(throwing: error) } else { c.resume() }
            }
        }
    }

    private func leer(_ ruta: String) async throws -> Any? {
        try await withCheckedThrowingContinuation { c in
            raiz.child(ruta).observeSingleEvent(of: .value, with: { c.resume(returning: $0.value) },
                                                withCancel: { c.resume(throwing: $0) })
        }
    }

    private func leerUltimos(_ ruta: String, cantidad: UInt) async throws -> Any? {
        try await withCheckedThrowingContinuation { c in
            raiz.child(ruta).queryLimited(toLast: cantidad).observeSingleEvent(of: .value, with: { c.resume(returning: $0.value) },
                                                                              withCancel: { c.resume(throwing: $0) })
        }
    }
}

/// Codable ↔ the plain values Firebase stores.
enum CodificacionCatalogo {
    static func firebase<T: Encodable>(_ valor: T) throws -> Any {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(valor), options: [.fragmentsAllowed])
    }

    static func valor<T: Decodable>(_ tipo: T.Type, de crudo: Any?) -> T? {
        guard let crudo, !(crudo is NSNull), JSONSerialization.isValidJSONObject(crudo),
              let datos = try? JSONSerialization.data(withJSONObject: crudo) else { return nil }
        return try? JSONDecoder().decode(tipo, from: datos)
    }

    /// Entries that do not decode are skipped, so one bad record never hides the rest.
    static func diccionario<T: Decodable>(_ tipo: T.Type, de crudo: Any?) -> [String: T] {
        guard let objeto = crudo as? [String: Any] else { return [:] }
        var salida: [String: T] = [:]
        for (clave, v) in objeto {
            if let decodificado = valor(tipo, de: v) { salida[clave] = decodificado }
        }
        return salida
    }
}

// MARK: - Store

/// State and actions of the commercial catalogue screens. Every write checks the
/// administrator role here; the Firebase rules check it again on the server.
@MainActor
final class CatalogoComercialStore: ObservableObject {
    @Published private(set) var estado = EstadoCatalogoComercial()
    @Published private(set) var cargado = false
    @Published private(set) var errorCarga: String?
    @Published private(set) var trabajando = false

    let fuente: FuenteCatalogoComercial
    private let autorizado: () -> Bool
    private let autor: () -> (uid: String, nombre: String)
    private let reloj: () -> Double

    init(fuente: FuenteCatalogoComercial,
         autorizado: @escaping () -> Bool,
         autor: @escaping () -> (uid: String, nombre: String),
         reloj: @escaping () -> Double = { Double(Fecha.milisegundos()) }) {
        self.fuente = fuente
        self.autorizado = autorizado
        self.autor = autor
        self.reloj = reloj
    }

    func cargar() async {
        do {
            estado = try await fuente.cargar()
            errorCarga = nil
        } catch {
            errorCarga = error.localizedDescription
        }
        cargado = true
    }

    // MARK: Queries

    var productos: [ProductoComercial] {
        estado.borradores.values.sorted {
            if $0.categoria != $1.categoria {
                return CategoriaComercial.allCases.firstIndex(of: $0.categoria)! < CategoriaComercial.allCases.firstIndex(of: $1.categoria)!
            }
            if $0.orden != $1.orden { return $0.orden < $1.orden }
            return $0.nombreCompleto.localizedCaseInsensitiveCompare($1.nombreCompleto) == .orderedAscending
        }
    }

    func producto(_ id: String) -> ProductoComercial? { estado.borradores[id] }

    func marcas(de categoria: CategoriaComercial?) -> [String] {
        let lista = estado.borradores.values.filter { categoria == nil || $0.categoria == categoria }
            .map { $0.marca.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return Array(Set(lista)).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    func cuenta(_ categoria: CategoriaComercial?) -> Int {
        categoria.map { c in estado.borradores.values.filter { $0.categoria == c }.count } ?? estado.borradores.count
    }

    func filtrar(categoria: CategoriaComercial?, marca: String?, busqueda: String) -> [ProductoComercial] {
        let q = Self.normalizar(busqueda)
        return productos.filter { p in
            if let categoria, p.categoria != categoria { return false }
            if let marca, !marca.isEmpty, p.marca.caseInsensitiveCompare(marca) != .orderedSame { return false }
            guard !q.isEmpty else { return true }
            let texto = Self.normalizar([p.marca, p.modelo, p.descripcion, p.id, p.categoria.nombre].joined(separator: " "))
            return q.split(separator: " ").allSatisfy { texto.contains($0) }
        }
    }

    static func normalizar(_ texto: String) -> String {
        texto.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_MX"))
            .lowercased().trimmingCharacters(in: .whitespaces)
    }

    /// The catalogue the web would show if published now.
    var propuesto: [String: ProductoPublico] {
        PublicacionComercial.catalogo(Array(estado.borradores.values), ajustes: estado.ajustes)
    }

    var diferencia: DiferenciaPublicacion {
        DiferenciaPublicacion.calcular(publicado: estado.publicados, propuesto: propuesto)
    }

    enum EstadoWeb: Equatable {
        case publicado
        case pendiente
        case nuevo
        case oculto(String)
        case retirar(String)
    }

    /// How a draft relates to what the web shows right now.
    func estadoWeb(_ p: ProductoComercial) -> EstadoWeb {
        let publicado = estado.publicados[p.id]
        guard let nuevo = PublicacionComercial.publico(p, ajustes: estado.ajustes) else {
            let razon: String
            if !p.visible { razon = "Oculto" }
            else if p.disponibilidad == .agotado && estado.ajustes.ocultarAgotados { razon = "Agotado, oculto" }
            else { razon = "Datos incompletos" }
            return publicado == nil ? .oculto(razon) : .retirar(razon)
        }
        guard let publicado else { return .nuevo }
        return publicado == nuevo ? .publicado : .pendiente
    }

    // MARK: Writes

    func nuevoProducto(categoria: CategoriaComercial) -> ProductoComercial {
        ProductoComercial(id: "", categoria: categoria, marca: "", modelo: "", precioContado: 0,
                          orden: (estado.borradores.values.filter { $0.categoria == categoria }.map(\.orden).max() ?? 0) + 1)
    }

    /// Validates, writes the draft and records what changed. Returns the saved product.
    @discardableResult
    func guardar(_ entrada: ProductoComercial) async throws -> ProductoComercial {
        guard autorizado() else { throw ErrorAdmin("Solo administradores.") }
        var p = entrada
        p.marca = p.marca.trimmingCharacters(in: .whitespaces)
        p.modelo = p.modelo.trimmingCharacters(in: .whitespaces)
        if !p.oferta.activa && p.oferta.precioAnterior == nil { p.oferta = Oferta() }
        if p.categoria.calculoAutomatico {
            p.semanasManual = nil
            p.engancheManual = nil
            p.pagoSemanalManual = nil
        }
        if p.id.isEmpty {
            p.id = IdComercial.nuevo(categoria: p.categoria, marca: p.marca, modelo: p.modelo, existentes: Set(estado.borradores.keys))
        }
        let errores = ValidacionComercial.errores(p)
        guard errores.isEmpty else { throw ErrorAdmin(errores.joined(separator: "\n")) }
        let anterior = estado.borradores[p.id]
        var comparable = p
        comparable.actualizado = anterior?.actualizado ?? 0
        guard comparable != anterior else { return p }
        p.actualizado = reloj()
        let cambios = Comparacion.borrador(anterior, p)
        let entradaHistorial = historial(anterior == nil ? .alta : .edicion, producto: p, cambios: cambios)
        try await ejecutar { try await fuente.guardar(p, historial: entradaHistorial) }
        estado.borradores[p.id] = p
        estado.historial.append(entradaHistorial)
        return p
    }

    func eliminar(_ id: String) async throws {
        guard autorizado() else { throw ErrorAdmin("Solo administradores.") }
        guard let p = estado.borradores[id] else { return }
        let entradaHistorial = historial(.baja, producto: p, cambios: Comparacion.borrador(p, nil))
        try await ejecutar { try await fuente.eliminar(id, historial: entradaHistorial) }
        estado.borradores[id] = nil
        estado.historial.append(entradaHistorial)
    }

    /// Turns the offer on or off. Turning it on needs a previous price above the current one.
    func alternarOferta(_ id: String) async throws {
        guard var p = estado.borradores[id] else { return }
        p.oferta.activa.toggle()
        try await guardar(p)
    }

    func cambiarDisponibilidad(_ id: String, a disponibilidad: Disponibilidad) async throws {
        guard var p = estado.borradores[id] else { return }
        p.disponibilidad = disponibilidad
        try await guardar(p)
    }

    func guardarAjustes(_ ajustes: AjustesCatalogo) async throws {
        guard autorizado() else { throw ErrorAdmin("Solo administradores.") }
        guard ajustes != estado.ajustes else { return }
        let cambios = [CambioCampo(campo: "Ocultar agotados", antes: estado.ajustes.ocultarAgotados ? "Sí" : "No",
                                   despues: ajustes.ocultarAgotados ? "Sí" : "No")]
        let entradaHistorial = historial(.ajustes, producto: nil, cambios: cambios)
        try await ejecutar { try await fuente.guardarAjustes(ajustes, historial: entradaHistorial) }
        estado.ajustes = ajustes
        estado.historial.append(entradaHistorial)
    }

    /// Replaces the public catalogue with the current drafts.
    func publicar() async throws {
        guard autorizado() else { throw ErrorAdmin("Solo administradores.") }
        let diferencia = diferencia
        guard !diferencia.vacia else { throw ErrorAdmin("No hay cambios por publicar.") }
        let productos = propuesto
        let meta = MetaPublica(esquema: RutasCatalogoComercial.versionEsquema, version: (estado.meta?.version ?? 0) + 1,
                               publicado: reloj(), totalProductos: productos.count)
        let resumen = [
            CambioCampo(campo: "Versión", antes: estado.meta.map { String($0.version) } ?? "—", despues: String(meta.version)),
            CambioCampo(campo: "Altas", antes: "", despues: String(diferencia.altas.count)),
            CambioCampo(campo: "Cambios", antes: "", despues: String(diferencia.cambios.count)),
            CambioCampo(campo: "Bajas", antes: "", despues: String(diferencia.bajas.count)),
        ]
        let entradaHistorial = historial(.publicacion, producto: nil, cambios: resumen)
        try await ejecutar { try await fuente.publicar(productos, meta: meta, historial: entradaHistorial) }
        estado.publicados = productos
        estado.meta = meta
        estado.historial.append(entradaHistorial)
    }

    func restablecerPrueba() async throws {
        guard autorizado() else { throw ErrorAdmin("Solo administradores.") }
        guard let local = fuente as? FuenteLocalCatalogo else { return }
        try local.restablecer()
        await cargar()
    }

    private func historial(_ accion: AccionHistorial, producto: ProductoComercial?, cambios: [CambioCampo]) -> EntradaHistorial {
        let quien = autor()
        let id = (fuente as? FuenteFirebaseCatalogo)?.nuevoIdHistorial() ?? "\(Fecha.milisegundos())-\(UUID().uuidString.prefix(6))"
        return EntradaHistorial(id: id, ts: reloj(), accion: accion, productoId: producto?.id, producto: producto?.nombreCompleto,
                                autorUid: quien.uid, autorNombre: quien.nombre, cambios: cambios)
    }

    private func ejecutar(_ trabajo: () async throws -> Void) async throws {
        trabajando = true
        defer { trabajando = false }
        try await trabajo()
    }
}

// MARK: - Sample data

/// Test data for the first version of the module. It will be replaced by the real catalogue.
enum DatosPruebaCatalogo {
    static func estado() -> EstadoCatalogoComercial {
        var e = EstadoCatalogoComercial()
        let lista: [ProductoComercial] = [
            ProductoComercial(id: "cel-samsung-galaxy-a06", categoria: .celulares, marca: "Samsung", modelo: "Galaxy A06 64 GB", precioContado: 3399, orden: 1),
            ProductoComercial(id: "cel-motorola-moto-g35", categoria: .celulares, marca: "Motorola", modelo: "Moto G35 5G", precioContado: 4999,
                              oferta: Oferta(activa: true, precioAnterior: 5699), orden: 2),
            ProductoComercial(id: "cel-xiaomi-redmi-note-14", categoria: .celulares, marca: "Xiaomi", modelo: "Redmi Note 14", precioContado: 9499,
                              disponibilidad: .pocasPiezas, orden: 3),
            ProductoComercial(id: "cel-apple-iphone-13", categoria: .celulares, marca: "Apple", modelo: "iPhone 13 128 GB", precioContado: 10499, orden: 4),
            ProductoComercial(id: "cel-apple-iphone-14", categoria: .celulares, marca: "Apple", modelo: "iPhone 14 128 GB", precioContado: 11299,
                              disponibilidad: .agotado, orden: 5),
            ProductoComercial(id: "pan-hisense-43-a4", categoria: .pantallas, marca: "Hisense", modelo: "43\" A4 Smart TV", precioContado: 5999,
                              semanasManual: 52, engancheManual: 600, pagoSemanalManual: 290, orden: 1),
            ProductoComercial(id: "mot-italika-ds150", categoria: .motos, marca: "Italika", modelo: "DS150", precioContado: 27999,
                              semanasManual: 104, engancheManual: 2800, pagoSemanalManual: 420, orden: 1),
            ProductoComercial(id: "bic-benotto-rodada-26", categoria: .bicis, marca: "Benotto", modelo: "Montaña rodada 26", precioContado: 3899, orden: 1),
            ProductoComercial(id: "otr-bocina-bluetooth", categoria: .otros, marca: "", modelo: "Bocina Bluetooth", precioContado: 899, visible: false, orden: 1),
        ]
        for p in lista { e.borradores[p.id] = p }
        // Start with an older publication so the preview has something to show.
        var publicados = PublicacionComercial.catalogo(lista, ajustes: e.ajustes)
        publicados["cel-samsung-galaxy-a06"]?.precioContado = 3599
        if var p = publicados["cel-samsung-galaxy-a06"] {
            let anterior = ProductoComercial(id: p.id, categoria: .celulares, marca: p.marca, modelo: p.modelo, precioContado: 3599)
            p.financiamiento = CalculoComercial.financiamiento(anterior)
            publicados[p.id] = p
        }
        publicados["bic-benotto-rodada-26"] = nil
        e.publicados = publicados
        e.meta = MetaPublica(esquema: RutasCatalogoComercial.versionEsquema, version: 1, publicado: 0, totalProductos: publicados.count)
        return e
    }
}
