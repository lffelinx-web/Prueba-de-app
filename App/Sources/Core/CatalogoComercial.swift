import Foundation

// Commercial catalogue: the products shown on the public web catalogue.
// It is independent from the internal catalogue (`ca_catalogo_productos`), which the
// messages still use. Nothing in this file reads or writes clients, credits or payments.

/// Firebase locations of the commercial catalogue. Two top-level nodes, so that the public
/// read grant on one never cascades to the other or to the root.
enum RutasCatalogoComercial {
    /// Read-only for everyone: only what has been published.
    static let publico = "catalogo_comercial_publico"
    /// Administrators only: drafts, history, publications and settings.
    static let admin = "catalogo_comercial_admin"

    static let productosPublicos = "\(publico)/productos"
    static let metaPublica = "\(publico)/meta"
    static let borradores = "\(admin)/borradores"
    static let historial = "\(admin)/historial"
    static let publicaciones = "\(admin)/publicaciones"
    static let ajustes = "\(admin)/ajustes"

    /// Version of the public JSON schema (see Referencia/CatalogoComercial/ESQUEMA.md).
    static let versionEsquema = 1
}

enum CategoriaComercial: String, CaseIterable, Codable, Identifiable {
    case celulares
    case pantallas
    case motos
    case bicis
    case otros

    var id: String { rawValue }

    var nombre: String {
        switch self {
        case .celulares: return "Celulares"
        case .pantallas: return "Pantallas"
        case .motos: return "Motos"
        case .bicis: return "Bicis"
        case .otros: return "Otros artículos"
        }
    }

    var icono: String {
        switch self {
        case .celulares: return "iphone.gen3"
        case .pantallas: return "tv"
        case .motos: return "scooter"
        case .bicis: return "bicycle"
        case .otros: return "shippingbox"
        }
    }

    /// Down payment and weekly payment come from the 52-week formula (cell phones, iPhone
    /// included, and TVs). Tablets use it too, but they are identified by id (see `esTablet`).
    var calculoAutomatico: Bool { self == .celulares || self == .pantallas }

    /// Short prefix for product ids.
    var prefijo: String {
        switch self {
        case .celulares: return "cel"
        case .pantallas: return "pan"
        case .motos: return "mot"
        case .bicis: return "bic"
        case .otros: return "otr"
        }
    }
}

enum Disponibilidad: String, CaseIterable, Codable, Identifiable {
    case disponible
    case pocasPiezas
    case agotado

    var id: String { rawValue }

    var nombre: String {
        switch self {
        case .disponible: return "Disponible"
        case .pocasPiezas: return "Pocas piezas"
        case .agotado: return "Agotado"
        }
    }
}

struct Oferta: Codable, Equatable {
    var activa = false
    /// Price before the offer, shown struck through. Required while the offer is active.
    var precioAnterior: Int?
}

/// A product as administrators edit it (private draft). Prices are whole pesos.
struct ProductoComercial: Codable, Equatable, Identifiable {
    var id: String
    var categoria: CategoriaComercial
    var marca: String
    var modelo: String
    var descripcion: String = ""
    var precioContado: Int
    var oferta = Oferta()
    /// Manual financing, used only when the category has no automatic calculation.
    var semanasManual: Int?
    var engancheManual: Int?
    var pagoSemanalManual: Int?
    var disponibilidad: Disponibilidad = .disponible
    /// Lets an administrator keep a product out of the web without deleting it.
    var visible = true
    var imagenURL: String = ""
    var orden: Int = 0
    /// Private: never published.
    var notasInternas: String = ""
    /// Milliseconds since 1970 of the last draft change.
    var actualizado: Double = 0
    /// Private. False for imported products whose stock and visibility still have to be
    /// confirmed before the first publication; nil (products made in the app) counts as confirmed.
    var confirmado: Bool?

    var porConfirmar: Bool { confirmado == false }

    /// Down payment and weekly payment known, number of weeks still to be confirmed.
    /// Kept as is and never published as financing until the weeks are captured.
    var plazoPendiente: Bool {
        !formulaEstricta && semanasManual == nil && engancheManual != nil && pagoSemanalManual != nil
    }

    /// Tablets travel as "Otros artículos" (public schema v1) with a `tab-` id, which the web
    /// uses to show them under Tablets. Derived from the id: the drafts keep the v1 fields.
    var esTablet: Bool { categoria == .otros && id.hasPrefix(CalculoComercial.prefijoTablet) }

    /// Financing comes from the 52-week formula: cell phones (published as `calculado: true`),
    /// tablets and TVs (published as `calculado: false`). The result is stored in the
    /// `…Manual` fields of the draft and only recalculated when the cash price changes or an
    /// administrator applies the formula update; publishing never recalculates.
    var formulaAutomatica: Bool { categoria.calculoAutomatico || esTablet }

    /// Cell phones and tablets only accept quotes that match a formula (current or previous).
    /// TVs keep the hand-captured quotes they had until the formula is applied to them.
    var formulaEstricta: Bool { categoria == .celulares || esTablet }

    /// Cash price only: no financing and no pending quote.
    var soloContado: Bool {
        !formulaEstricta && semanasManual == nil && engancheManual == nil && pagoSemanalManual == nil
    }

    var nombreCompleto: String {
        [marca, modelo].map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
    }
}

struct Financiamiento: Codable, Equatable {
    var semanas: Int
    var enganche: Int
    var pagoSemanal: Int
    /// True when it came from the formulas, false when it was captured by hand.
    var calculado: Bool
}

struct OfertaPublica: Codable, Equatable {
    var precioAnterior: Int
    var descuentoPorcentaje: Int
}

/// What the web catalogue reads from `catalogo_comercial_publico/productos/<id>`.
/// Only commercial data: no notes, no authors, no history.
struct ProductoPublico: Codable, Equatable, Identifiable {
    var id: String
    var categoria: CategoriaComercial
    var marca: String
    var modelo: String
    var nombre: String
    var descripcion: String
    var precioContado: Int
    var oferta: OfertaPublica?
    var financiamiento: Financiamiento?
    var disponibilidad: Disponibilidad
    var imagenURL: String
    var orden: Int
}

/// `catalogo_comercial_publico/meta`.
struct MetaPublica: Codable, Equatable {
    var esquema: Int
    var version: Int
    var publicado: Double
    var totalProductos: Int
    /// Id of the `publicaciones` record written in the same update. The rules only accept a
    /// change to the public catalogue that creates that record. Missing only in exchange files.
    var publicacionId: String?
}

struct AjustesCatalogo: Codable, Equatable {
    /// Sold-out products are left out of the published catalogue.
    var ocultarAgotados = true
}

enum AccionHistorial: String, Codable {
    case alta
    case edicion
    case baja
    case publicacion
    case ajustes
    case importacion
    case confirmacion

    var nombre: String {
        switch self {
        case .importacion: return "Importación"
        case .confirmacion: return "Confirmación"
        case .alta: return "Alta"
        case .edicion: return "Edición"
        case .baja: return "Baja"
        case .publicacion: return "Publicación"
        case .ajustes: return "Ajustes"
        }
    }
}

struct CambioCampo: Codable, Equatable {
    var campo: String
    var antes: String
    var despues: String
}

/// One entry of `catalogo_comercial_admin/historial`.
struct EntradaHistorial: Codable, Equatable, Identifiable {
    var id: String
    var ts: Double
    var accion: AccionHistorial
    var productoId: String?
    var producto: String?
    var autorUid: String
    var autorNombre: String
    var cambios: [CambioCampo]
}

// MARK: - Calculations

enum CalculoComercial {
    static let semanasFormula = 52
    static let semanasCelulares = semanasFormula
    static let prefijoTablet = "tab-"
    /// Cash prices up to this amount use the 5.91 % weekly factor; above it, 5.45 %.
    static let limiteFactorSemanal = 8_000

    /// Precio de contado × 0.08, rounded to the nearest peso (halves up).
    /// Integer arithmetic so that results never depend on floating point.
    static func enganche(precioContado: Int) -> Int {
        guard precioContado > 0 else { return 0 }
        return (precioContado * 8 + 50) / 100
    }

    /// Precio de contado × 0.0591 (up to $8,000) or × 0.0545 (above $8,000), rounded to the
    /// nearest peso (halves up). No smoothing between the two factors: the jump is intended.
    static func pagoSemanal(precioContado: Int) -> Int {
        guard precioContado > 0 else { return 0 }
        let factor = precioContado <= limiteFactorSemanal ? 591 : 545
        return (precioContado * factor + 5_000) / 10_000
    }

    /// Previous weekly formula (× 0.046875 = 3/64). Kept only to reproduce what is already
    /// published for drafts saved before the update; new values never use it.
    static func pagoSemanalAnterior(precioContado: Int) -> Int {
        guard precioContado > 0 else { return 0 }
        return (precioContado * 3 + 32) / 64
    }

    /// Whole percentage saved against the previous price, or nil when there is no real discount.
    static func descuento(precioAnterior: Int?, precioActual: Int) -> Int? {
        guard let anterior = precioAnterior, anterior > 0, precioActual > 0, anterior > precioActual else { return nil }
        return Int((Double(anterior - precioActual) * 100 / Double(anterior)).rounded())
    }

    /// Current formula for cell phones, tablets and TVs: 52 weeks on the current cash price
    /// (the promotional price when an offer is active).
    static func formula(_ p: ProductoComercial) -> Financiamiento? {
        guard p.formulaAutomatica, p.precioContado > 0 else { return nil }
        return Financiamiento(semanas: semanasFormula, enganche: enganche(precioContado: p.precioContado),
                              pagoSemanal: pagoSemanal(precioContado: p.precioContado), calculado: p.categoria == .celulares)
    }

    /// Previous formula, for cell phones and tablets.
    static func formulaAnterior(_ p: ProductoComercial) -> Financiamiento? {
        guard p.formulaEstricta, p.precioContado > 0 else { return nil }
        return Financiamiento(semanas: semanasFormula, enganche: enganche(precioContado: p.precioContado),
                              pagoSemanal: pagoSemanalAnterior(precioContado: p.precioContado), calculado: p.categoria == .celulares)
    }

    /// What is published: the stored quote. A cell phone saved before the update has no stored
    /// quote and keeps exactly what was published with the previous formula.
    static func financiamiento(_ p: ProductoComercial) -> Financiamiento? {
        if let semanas = p.semanasManual, let enganche = p.engancheManual, let pago = p.pagoSemanalManual {
            return Financiamiento(semanas: semanas, enganche: enganche, pagoSemanal: pago, calculado: p.categoria == .celulares)
        }
        if p.categoria == .celulares { return formulaAnterior(p) }
        return nil
    }

    /// The stored quote differs from the current formula (shown as "Fórmula anterior").
    static func formulaDesactualizada(_ p: ProductoComercial) -> Bool {
        guard let nueva = formula(p) else { return false }
        return financiamiento(p) != nueva
    }

    /// Whether saving `p` over `anterior` must recalculate the quote: new product, change of
    /// category or cash price, or a strict-formula product whose stored quote is incomplete.
    static func debeRecalcular(_ p: ProductoComercial, anterior: ProductoComercial?) -> Bool {
        guard p.formulaAutomatica else { return false }
        guard let anterior else { return true }
        if anterior.categoria != p.categoria || anterior.precioContado != p.precioContado { return true }
        guard p.formulaEstricta else { return false }
        // Cell phones and tablets: an incomplete quote, or one that follows neither formula
        // (edited by an older version), is recalculated. A cell phone without a stored quote
        // keeps publishing the previous formula until its price changes or it is updated.
        let capturados = [p.semanasManual, p.engancheManual, p.pagoSemanalManual].compactMap { $0 }.count
        if capturados == 0 { return p.esTablet }
        if capturados < 3 { return true }
        let f = financiamiento(p)
        return f != formula(p) && f != formulaAnterior(p)
    }

    /// Writes the current formula into the draft (price change, new product, formula update).
    static func aplicarFormula(_ p: inout ProductoComercial) {
        guard let f = formula(p) else { return }
        p.semanasManual = f.semanas
        p.engancheManual = f.enganche
        p.pagoSemanalManual = f.pagoSemanal
    }
}

extension ProductoPublico {
    /// Public cards do not show the term for cell phones and tablets (only enganche and weekly
    /// payment); TVs and the other categories keep it.
    var muestraPlazo: Bool {
        !(categoria == .celulares || (categoria == .otros && id.hasPrefix(CalculoComercial.prefijoTablet)))
    }
}

// MARK: - Validation

enum ValidacionComercial {
    static let precioMaximo = 2_000_000
    static let caracteresProhibidos = CharacterSet(charactersIn: ".#$[]/")

    static func errores(_ p: ProductoComercial) -> [String] {
        var errores: [String] = []
        let marca = p.marca.trimmingCharacters(in: .whitespaces)
        let modelo = p.modelo.trimmingCharacters(in: .whitespaces)
        if p.id.isEmpty || p.id.rangeOfCharacter(from: caracteresProhibidos) != nil { errores.append("Identificador no válido.") }
        if modelo.isEmpty { errores.append("Escribe el modelo.") }
        if modelo.count > 120 || marca.count > 60 { errores.append("Marca o modelo demasiado largos.") }
        if p.categoria != .otros && marca.isEmpty { errores.append("Escribe la marca.") }
        if p.precioContado <= 0 { errores.append("El precio de contado debe ser mayor a cero.") }
        if p.precioContado > precioMaximo { errores.append("El precio de contado es demasiado alto.") }
        if p.descripcion.count > 1000 { errores.append("La descripción es demasiado larga (máximo 1,000 caracteres).") }
        if p.notasInternas.count > 2000 { errores.append("Las notas internas son demasiado largas (máximo 2,000 caracteres).") }
        if p.imagenURL.count > 500 { errores.append("El enlace de la imagen es demasiado largo.") }
        if !(0...999).contains(p.orden) { errores.append("El orden debe estar entre 0 y 999.") }
        if p.oferta.activa {
            if let anterior = p.oferta.precioAnterior {
                if anterior <= p.precioContado { errores.append("El precio anterior debe ser mayor al precio de contado.") }
                if anterior > precioMaximo { errores.append("El precio anterior es demasiado alto.") }
                if let pct = CalculoComercial.descuento(precioAnterior: anterior, precioActual: p.precioContado), !(1...99).contains(pct) {
                    errores.append("El descuento debe quedar entre 1% y 99%.")
                }
            } else {
                errores.append("Captura el precio anterior para activar la oferta.")
            }
        }
        if p.formulaEstricta {
            let capturados = [p.semanasManual, p.engancheManual, p.pagoSemanalManual].compactMap { $0 }.count
            if capturados == 0 && p.esTablet {
                errores.append("La tablet necesita su cotización a 52 semanas.")
            } else if capturados > 0 {
                let f = CalculoComercial.financiamiento(p)
                if capturados < 3 || (f != CalculoComercial.formula(p) && f != CalculoComercial.formulaAnterior(p)) {
                    errores.append("El financiamiento debe seguir la fórmula de 52 semanas.")
                }
            }
        } else {
            let importes = [p.engancheManual, p.pagoSemanalManual].compactMap { $0 }
            if importes.count == 1 || (p.semanasManual != nil && importes.count < 2) {
                errores.append("Captura enganche y pago semanal (las semanas pueden quedar pendientes), o deja los tres vacíos.")
            } else if let enganche = p.engancheManual, let pago = p.pagoSemanalManual {
                if let semanas = p.semanasManual, !(1...260).contains(semanas) { errores.append("Las semanas deben estar entre 1 y 260.") }
                if enganche < 0 || enganche >= p.precioContado { errores.append("El enganche debe ser menor al precio de contado.") }
                if pago <= 0 { errores.append("El pago semanal debe ser mayor a cero.") }
            }
        }
        if !p.imagenURL.isEmpty, !p.imagenURL.lowercased().hasPrefix("https://") { errores.append("La imagen debe ser un enlace https://.") }
        return errores
    }
}

// MARK: - Published Firebase rules

/// What the rules currently published in Firebase accept in `catalogo_comercial_publico`.
/// A product they would reject stays as a draft instead of making the whole (atomic)
/// publication fail.
enum ReglasPublicadas {
    static let claveTablets = "catalogoComercial.reglasAdmitenTablets"

    /// Turned on by an administrator, on this device, once the rules that accept `tab-` ids in
    /// "Otros artículos" are published. Off by default. If it is turned on too early, Firebase
    /// rejects the whole publication and nothing is written.
    static var admiteTablets: Bool {
        get { UserDefaults.standard.bool(forKey: claveTablets) }
        set { UserDefaults.standard.set(newValue, forKey: claveTablets) }
    }

    static let claveFormulaEscalonada = "catalogoComercial.reglasAdmitenFormulaEscalonada"

    /// Turned on by an administrator, on this device, once the rules that accept the tiered
    /// weekly formula for cell phones (`calculado: true`) are published. Off by default: the
    /// published rules only accept the previous formula (× 3/64) for cell phones, so a cell
    /// phone with the new quote stays as a draft and publishing is blocked with a warning.
    /// Tablets and TVs are published as manual financing and are not affected.
    static var admiteFormulaEscalonada: Bool {
        get { UserDefaults.standard.bool(forKey: claveFormulaEscalonada) }
        set { UserDefaults.standard.set(newValue, forKey: claveFormulaEscalonada) }
    }

    /// A cell phone whose published quote the current rules would reject.
    static func bloqueoFormula(_ p: ProductoComercial) -> String? {
        guard p.categoria == .celulares, !admiteFormulaEscalonada,
              let f = CalculoComercial.financiamiento(p), f != CalculoComercial.formulaAnterior(p) else { return nil }
        return "Las reglas de Firebase vigentes solo aceptan la fórmula anterior en celulares. Este celular queda como borrador hasta que autorices y publiques las reglas de la fórmula nueva."
    }

    /// Id prefixes accepted for each category (`$id.beginsWith(...)` in the rules).
    static func prefijos(_ c: CategoriaComercial) -> [String] {
        c == .otros && admiteTablets ? [c.prefijo + "-", CalculoComercial.prefijoTablet] : [c.prefijo + "-"]
    }

    static func bloqueo(_ p: ProductoComercial) -> String? {
        if let formula = bloqueoFormula(p) { return formula }
        guard !prefijos(p.categoria).contains(where: { p.id.hasPrefix($0) }) else { return nil }
        if p.esTablet {
            return "Las reglas de Firebase vigentes solo publican identificadores otr- en Otros artículos. La tablet queda como borrador hasta que autorices actualizar las reglas."
        }
        return "El identificador no corresponde a la categoría según las reglas de Firebase vigentes."
    }
}

// MARK: - Publication

enum PublicacionComercial {
    /// The public form of a draft, or nil when it must not appear on the web.
    static func publico(_ p: ProductoComercial, ajustes: AjustesCatalogo) -> ProductoPublico? {
        guard p.visible, ValidacionComercial.errores(p).isEmpty, ReglasPublicadas.bloqueo(p) == nil else { return nil }
        if ajustes.ocultarAgotados && p.disponibilidad == .agotado { return nil }
        var oferta: OfertaPublica?
        if p.oferta.activa, let anterior = p.oferta.precioAnterior,
           let pct = CalculoComercial.descuento(precioAnterior: anterior, precioActual: p.precioContado) {
            oferta = OfertaPublica(precioAnterior: anterior, descuentoPorcentaje: pct)
        }
        return ProductoPublico(
            id: p.id, categoria: p.categoria,
            marca: p.marca.trimmingCharacters(in: .whitespaces),
            modelo: p.modelo.trimmingCharacters(in: .whitespaces),
            nombre: p.nombreCompleto,
            descripcion: p.descripcion.trimmingCharacters(in: .whitespacesAndNewlines),
            precioContado: p.precioContado, oferta: oferta,
            financiamiento: CalculoComercial.financiamiento(p),
            disponibilidad: p.disponibilidad, imagenURL: p.imagenURL, orden: p.orden)
    }

    static func catalogo(_ borradores: [ProductoComercial], ajustes: AjustesCatalogo) -> [String: ProductoPublico] {
        var resultado: [String: ProductoPublico] = [:]
        for p in borradores { if let pub = publico(p, ajustes: ajustes) { resultado[p.id] = pub } }
        return resultado
    }
}

/// What publishing would change on the web, for the preview.
struct DiferenciaPublicacion: Equatable {
    struct Cambio: Equatable, Identifiable {
        var id: String
        var nombre: String
        var campos: [CambioCampo]
    }

    var altas: [ProductoPublico] = []
    var bajas: [ProductoPublico] = []
    var cambios: [Cambio] = []

    var vacia: Bool { altas.isEmpty && bajas.isEmpty && cambios.isEmpty }
    var total: Int { altas.count + bajas.count + cambios.count }

    static func calcular(publicado: [String: ProductoPublico], propuesto: [String: ProductoPublico]) -> DiferenciaPublicacion {
        var d = DiferenciaPublicacion()
        let orden: (ProductoPublico, ProductoPublico) -> Bool = { $0.nombre.localizedCaseInsensitiveCompare($1.nombre) == .orderedAscending }
        d.altas = propuesto.filter { publicado[$0.key] == nil }.map(\.value).sorted(by: orden)
        d.bajas = publicado.filter { propuesto[$0.key] == nil }.map(\.value).sorted(by: orden)
        d.cambios = propuesto.compactMap { id, nuevo -> Cambio? in
            guard let viejo = publicado[id], viejo != nuevo else { return nil }
            return Cambio(id: id, nombre: nuevo.nombre, campos: Comparacion.publico(viejo, nuevo))
        }
        .sorted { $0.nombre.localizedCaseInsensitiveCompare($1.nombre) == .orderedAscending }
        return d
    }
}

/// Field-by-field differences, in Spanish, for the history and the preview.
enum Comparacion {
    static func pesos(_ v: Int?) -> String {
        guard let v else { return "—" }
        let f = NumberFormatter()
        f.locale = Locale(identifier: "es_MX")
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        return "$" + (f.string(from: NSNumber(value: v)) ?? String(v))
    }

    private static func si(_ b: Bool) -> String { b ? "Sí" : "No" }

    private static func agregar(_ lista: inout [CambioCampo], _ campo: String, _ antes: String, _ despues: String) {
        if antes != despues { lista.append(CambioCampo(campo: campo, antes: antes, despues: despues)) }
    }

    static func borrador(_ a: ProductoComercial?, _ b: ProductoComercial?) -> [CambioCampo] {
        var c: [CambioCampo] = []
        let vacio = "—"
        agregar(&c, "Categoría", a?.categoria.nombre ?? vacio, b?.categoria.nombre ?? vacio)
        agregar(&c, "Marca", a?.marca ?? vacio, b?.marca ?? vacio)
        agregar(&c, "Modelo", a?.modelo ?? vacio, b?.modelo ?? vacio)
        agregar(&c, "Descripción", a?.descripcion ?? vacio, b?.descripcion ?? vacio)
        agregar(&c, "Precio de contado", pesos(a?.precioContado), pesos(b?.precioContado))
        agregar(&c, "Oferta", a.map { si($0.oferta.activa) } ?? vacio, b.map { si($0.oferta.activa) } ?? vacio)
        agregar(&c, "Precio anterior", pesos(a?.oferta.precioAnterior), pesos(b?.oferta.precioAnterior))
        agregar(&c, "Semanas", a?.semanasManual.map(String.init) ?? vacio, b?.semanasManual.map(String.init) ?? vacio)
        agregar(&c, "Enganche", pesos(a?.engancheManual), pesos(b?.engancheManual))
        agregar(&c, "Pago semanal", pesos(a?.pagoSemanalManual), pesos(b?.pagoSemanalManual))
        agregar(&c, "Disponibilidad", a?.disponibilidad.nombre ?? vacio, b?.disponibilidad.nombre ?? vacio)
        agregar(&c, "Visible", a.map { si($0.visible) } ?? vacio, b.map { si($0.visible) } ?? vacio)
        agregar(&c, "Imagen", a?.imagenURL ?? vacio, b?.imagenURL ?? vacio)
        agregar(&c, "Orden", a.map { String($0.orden) } ?? vacio, b.map { String($0.orden) } ?? vacio)
        agregar(&c, "Notas internas", a?.notasInternas ?? vacio, b?.notasInternas ?? vacio)
        agregar(&c, "Confirmado", a.map { si(!$0.porConfirmar) } ?? vacio, b.map { si(!$0.porConfirmar) } ?? vacio)
        return c
    }

    static func publico(_ a: ProductoPublico, _ b: ProductoPublico) -> [CambioCampo] {
        var c: [CambioCampo] = []
        agregar(&c, "Nombre", a.nombre, b.nombre)
        agregar(&c, "Categoría", a.categoria.nombre, b.categoria.nombre)
        agregar(&c, "Descripción", a.descripcion, b.descripcion)
        agregar(&c, "Precio de contado", pesos(a.precioContado), pesos(b.precioContado))
        agregar(&c, "Oferta", a.oferta.map { "\(pesos($0.precioAnterior)) (−\($0.descuentoPorcentaje)%)" } ?? "Sin oferta",
                b.oferta.map { "\(pesos($0.precioAnterior)) (−\($0.descuentoPorcentaje)%)" } ?? "Sin oferta")
        let fin: (Financiamiento?) -> String = { f in
            f.map { "\(pesos($0.enganche)) + \($0.semanas) × \(pesos($0.pagoSemanal))" } ?? "Sin financiamiento"
        }
        agregar(&c, "Financiamiento", fin(a.financiamiento), fin(b.financiamiento))
        agregar(&c, "Disponibilidad", a.disponibilidad.nombre, b.disponibilidad.nombre)
        agregar(&c, "Imagen", a.imagenURL, b.imagenURL)
        agregar(&c, "Orden", String(a.orden), String(b.orden))
        return c
    }
}

// MARK: - Ids

enum IdComercial {
    /// Readable, Firebase-safe id ("cel-samsung-galaxy-a15"), unique among `existentes`.
    static func nuevo(categoria: CategoriaComercial, marca: String, modelo: String, existentes: Set<String>) -> String {
        let base = ([categoria.prefijo] + [marca, modelo].map(slug).filter { !$0.isEmpty }).joined(separator: "-")
        let corto = String(base.prefix(60))
        var id = corto
        var n = 2
        while existentes.contains(id) {
            id = "\(corto)-\(n)"
            n += 1
        }
        return id
    }

    static func slug(_ texto: String) -> String {
        let simple = texto.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_MX")).lowercased()
        var salida = ""
        var guion = false
        for ch in simple.unicodeScalars {
            if CharacterSet.alphanumerics.contains(ch) && ch.isASCII {
                salida.unicodeScalars.append(ch)
                guion = false
            } else if !guion && !salida.isEmpty {
                salida.append("-")
                guion = true
            }
        }
        while salida.hasSuffix("-") { salida.removeLast() }
        return salida
    }
}
