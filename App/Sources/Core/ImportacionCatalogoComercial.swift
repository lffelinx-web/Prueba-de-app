import Foundation

// Import of the real catalogue into local drafts. The exchange file uses the public schema
// (ESQUEMA.md v1); it is converted to `ProductoComercial` and never written to Firebase as is.

/// `catalogo_real.json`: same shape as `catalogo_comercial_publico`.
struct ArchivoCatalogoPublico: Decodable {
    var meta: MetaPublica
    var productos: [String: ProductoPublico]
}

/// `cotizaciones_manuales_pendientes.json`: amounts shown on the website whose number of
/// weeks is not confirmed yet. Auxiliary data: never published.
struct CotizacionPendiente: Decodable, Equatable {
    var id: String
    var enganche: Int
    var pagoSemanal: Int
    var semanas: Int?
    var calculado: Bool
}

struct ArchivoCotizaciones: Decodable {
    var productos: [String: CotizacionPendiente]
}

/// `mapa_imagenes_web.json`: images and web card of each product. Paths are relative to the
/// package and are not public URLs.
struct ImagenesProducto: Decodable, Equatable {
    var idWebActual: String
    var anclaFicha: String
    var nombreModeloVisual: String
    var portada: String
    var galeria: [String]
    /// Approved technical sheet (label, value). Shown only in the app; never published.
    var caracteristicas: [[String]]? = nil

    /// Same entry with paths relative to the app resources instead of its package.
    func enCarpeta(_ carpeta: String) -> ImagenesProducto {
        var x = self
        x.portada = carpeta + "/" + portada
        x.galeria = galeria.map { carpeta + "/" + $0 }
        return x
    }
}

/// `fichas_y_galerias.json` (incremental additions): web gallery and technical sheet by id.
struct FichaProducto: Decodable, Equatable {
    var title: String
    var display: String
    var model: String
    var brand: String
    var photos: [String]
    var views: [String]?
    var features: [[String]]

    func imagenes(id: String) -> ImagenesProducto? {
        guard let portada = photos.first else { return nil }
        return ImagenesProducto(idWebActual: id, anclaFicha: display, nombreModeloVisual: title,
                                portada: portada, galeria: photos, caracteristicas: features)
    }
}

struct MapaImagenes: Decodable {
    var origen: String?
    var productos: [String: ImagenesProducto]
}

/// Drafts ready to import, with what was rejected and why.
struct PaqueteImportacion {
    var productos: [ProductoComercial] = []
    var errores: [String] = []
    var advertencias: [String] = []
}

/// What importing would do to the current drafts.
struct PlanImportacion {
    struct Conflicto: Identifiable {
        var id: String { importado.id }
        var existente: ProductoComercial
        var importado: ProductoComercial
        var cambios: [CambioCampo]
    }

    var nuevos: [ProductoComercial] = []
    var sinCambios: [String] = []
    /// Ids that exist with different commercial data (for example, edited in the app).
    /// They are left untouched unless the administrator explicitly replaces them.
    var conflictos: [Conflicto] = []
    var errores: [String] = []
    var advertencias: [String] = []
}

enum ImportadorCatalogo {
    static let patronId = "^[a-z0-9-]{1,80}$"

    static func idValido(_ id: String) -> Bool {
        id.range(of: patronId, options: .regularExpression) != nil
    }

    /// The category prefix, or `tab-` for tablets filed under "Otros artículos".
    static func prefijoValido(_ id: String, categoria: CategoriaComercial) -> Bool {
        id.hasPrefix(categoria.prefijo + "-") || (categoria == .otros && id.hasPrefix(CalculoComercial.prefijoTablet))
    }

    static func convertir(catalogo: Data, cotizaciones: Data?, origen: String) -> PaqueteImportacion {
        var paquete = PaqueteImportacion()
        let archivo: ArchivoCatalogoPublico
        do {
            archivo = try JSONDecoder().decode(ArchivoCatalogoPublico.self, from: catalogo)
        } catch {
            paquete.errores.append("No se pudo leer el catálogo: \(error.localizedDescription)")
            return paquete
        }
        var pendientes: [String: CotizacionPendiente] = [:]
        if let cotizaciones {
            do {
                pendientes = try JSONDecoder().decode(ArchivoCotizaciones.self, from: cotizaciones).productos
            } catch {
                paquete.errores.append("No se pudieron leer las cotizaciones pendientes: \(error.localizedDescription)")
                return paquete
            }
        }
        if archivo.meta.esquema != RutasCatalogoComercial.versionEsquema {
            paquete.errores.append("El catálogo usa el esquema \(archivo.meta.esquema); se esperaba \(RutasCatalogoComercial.versionEsquema).")
            return paquete
        }
        if archivo.meta.totalProductos != archivo.productos.count {
            paquete.advertencias.append("meta.totalProductos dice \(archivo.meta.totalProductos), el archivo trae \(archivo.productos.count).")
        }
        for (clave, cot) in pendientes where archivo.productos[clave] == nil || cot.id != clave {
            paquete.advertencias.append("Cotización pendiente sin producto correspondiente: \(clave).")
        }

        for clave in archivo.productos.keys.sorted() {
            let pub = archivo.productos[clave]!
            if let p = convertir(pub, clave: clave, cotizacion: pendientes[clave], origen: origen, paquete: &paquete) {
                paquete.productos.append(p)
            }
        }
        return paquete
    }

    private static func convertir(_ pub: ProductoPublico, clave: String, cotizacion: CotizacionPendiente?, origen: String,
                                  paquete: inout PaqueteImportacion) -> ProductoComercial? {
        guard pub.id == clave, idValido(clave) else {
            paquete.errores.append("\(clave): identificador no válido o distinto de su clave.")
            return nil
        }
        guard prefijoValido(clave, categoria: pub.categoria) else {
            paquete.errores.append("\(clave): el prefijo no corresponde a la categoría \(pub.categoria.nombre).")
            return nil
        }
        var p = ProductoComercial(id: clave, categoria: pub.categoria, marca: pub.marca, modelo: pub.modelo,
                                  descripcion: pub.descripcion, precioContado: pub.precioContado,
                                  disponibilidad: pub.disponibilidad, visible: true, imagenURL: "", orden: pub.orden)
        if pub.nombre != p.nombreCompleto {
            paquete.advertencias.append("\(clave): el archivo lo llama «\(pub.nombre)»; se publica como «\(p.nombreCompleto)» (las reglas exigen marca + modelo).")
        }
        if !pub.imagenURL.isEmpty {
            paquete.advertencias.append("\(clave): se ignoró imagenURL; queda vacío hasta tener un alojamiento HTTPS aprobado.")
        }
        if let oferta = pub.oferta {
            p.oferta = Oferta(activa: true, precioAnterior: oferta.precioAnterior)
            if let pct = CalculoComercial.descuento(precioAnterior: oferta.precioAnterior, precioActual: pub.precioContado),
               pct != oferta.descuentoPorcentaje {
                paquete.advertencias.append("\(clave): el descuento del archivo (\(oferta.descuentoPorcentaje)%) se recalcula a \(pct)%.")
            }
        }

        if p.formulaEstricta {
            // Cell phones and tablets: the file must follow the current formula or the previous
            // one (packages prepared before the update). The quote is kept exactly as received.
            let nueva = CalculoComercial.formula(p)
            let previa = CalculoComercial.formulaAnterior(p)
            guard cotizacion == nil, let f = pub.financiamiento, f == nueva || f == previa else {
                paquete.errores.append("\(clave): el financiamiento no coincide con la fórmula de 52 semanas.")
                return nil
            }
            if f == nueva || p.esTablet {
                p.semanasManual = f.semanas
                p.engancheManual = f.enganche
                p.pagoSemanalManual = f.pagoSemanal
            }
        } else if let f = pub.financiamiento {
            guard !f.calculado, cotizacion == nil else {
                paquete.errores.append("\(clave): financiamiento contradictorio.")
                return nil
            }
            p.semanasManual = f.semanas
            p.engancheManual = f.enganche
            p.pagoSemanalManual = f.pagoSemanal
        } else if let cot = cotizacion {
            guard !cot.calculado else {
                paquete.errores.append("\(clave): la cotización pendiente no puede venir calculada.")
                return nil
            }
            p.semanasManual = cot.semanas
            p.engancheManual = cot.enganche
            p.pagoSemanalManual = cot.pagoSemanal
        }

        p.confirmado = false
        var nota = "Importado de \(origen). Disponibilidad provisional: confirmar existencias y visibilidad antes de publicar."
        if p.plazoPendiente { nota += " Plazo pendiente de confirmar (enganche y pago semanal tomados del sitio)." }
        if p.esTablet { nota += " Tablet: cotización a 52 semanas con la fórmula de celulares; revisarla antes de publicar." }
        if p.soloContado { nota += " Solo de contado: sin enganche, pago semanal ni cotización pendiente." }
        p.notasInternas = nota

        let errores = ValidacionComercial.errores(p)
        guard errores.isEmpty else {
            paquete.errores.append("\(clave): \(errores.joined(separator: " "))")
            return nil
        }
        return p
    }

    /// Commercial data only: private fields (notes, confirmation, visibility) and the
    /// edit time are what the administrator decides locally and never count as a conflict.
    static func mismosDatosComerciales(_ a: ProductoComercial, _ b: ProductoComercial) -> Bool {
        func comercial(_ p: ProductoComercial) -> ProductoComercial {
            var z = p
            z.notasInternas = ""
            z.confirmado = nil
            z.visible = true
            z.actualizado = 0
            // Compare the quote that would be published, not how it is stored (a cell phone
            // saved before the formula update has no stored quote but publishes the same values).
            let f = CalculoComercial.financiamiento(p)
            z.semanasManual = f?.semanas
            z.engancheManual = f?.enganche
            z.pagoSemanalManual = f?.pagoSemanal
            return z
        }
        return comercial(a) == comercial(b)
    }

    static func plan(_ paquete: PaqueteImportacion, existentes: [String: ProductoComercial]) -> PlanImportacion {
        var plan = PlanImportacion(errores: paquete.errores, advertencias: paquete.advertencias)
        var vistos: Set<String> = []
        for p in paquete.productos {
            guard vistos.insert(p.id).inserted else {
                plan.errores.append("\(p.id): duplicado en el archivo.")
                continue
            }
            if let actual = existentes[p.id] {
                if mismosDatosComerciales(actual, p) {
                    plan.sinCambios.append(p.id)
                } else {
                    let ignorar: Set<String> = ["Notas internas", "Confirmado", "Visible"]
                    plan.conflictos.append(.init(existente: actual, importado: p,
                                                 cambios: Comparacion.borrador(actual, p).filter { !ignorar.contains($0.campo) }))
                }
            } else {
                plan.nuevos.append(p)
            }
        }
        return plan
    }
}
