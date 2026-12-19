import XCTest
@testable import CentroDeDatos

final class CalculoComercialTests: XCTestCase {
    /// The previous validated table (× 3/64), still used to reproduce what is published.
    func testTablaFormulaAnterior() {
        let tabla: [(Int, Int, Int)] = [
            (3399, 272, 159),
            (4999, 400, 234),
            (9499, 760, 445),
            (10499, 840, 492),
            (11299, 904, 530),
        ]
        for (precio, enganche, pago) in tabla {
            XCTAssertEqual(CalculoComercial.enganche(precioContado: precio), enganche, "enganche de \(precio)")
            XCTAssertEqual(CalculoComercial.pagoSemanalAnterior(precioContado: precio), pago, "pago semanal de \(precio)")
        }
    }

    func testCoincideConLaFormulaDecimal() {
        for precio in stride(from: 100, through: 60_000, by: 37) {
            XCTAssertEqual(CalculoComercial.enganche(precioContado: precio), Int((Double(precio) * 0.08).rounded()), "\(precio)")
            XCTAssertEqual(CalculoComercial.pagoSemanalAnterior(precioContado: precio), Int((Double(precio) * 0.046875).rounded()), "\(precio)")
            let factor = precio <= 8000 ? 591 : 545
            // Exact halves are checked in testRedondeoDeMedios (binary doubles cannot hold them).
            if (precio * factor) % 10_000 != 5_000 {
                XCTAssertEqual(CalculoComercial.pagoSemanal(precioContado: precio),
                               Int((Double(precio) * (precio <= 8000 ? 0.0591 : 0.0545)).rounded()), "\(precio)")
            }
        }
    }

    func testRedondeoDeMedios() {
        // 1,000 × 0.046875 = 46.875 → 47; 32 × 0.046875 = 1.5 → 2; 25 × 0.08 = 2.0 → 2; 1,250 × 0.08 = 100 → 100.
        XCTAssertEqual(CalculoComercial.pagoSemanalAnterior(precioContado: 1000), 47)
        XCTAssertEqual(CalculoComercial.pagoSemanalAnterior(precioContado: 32), 2)
        // 5,000 × 0.0591 = 295.5 → 296; 9,000 × 0.0545 = 490.5 → 491; 1,000 × 0.0591 = 59.1 → 59.
        XCTAssertEqual(CalculoComercial.pagoSemanal(precioContado: 5000), 296)
        XCTAssertEqual(CalculoComercial.pagoSemanal(precioContado: 9000), 491)
        XCTAssertEqual(CalculoComercial.pagoSemanal(precioContado: 1000), 59)
        XCTAssertEqual(CalculoComercial.pagoSemanal(precioContado: 0), 0)
        XCTAssertEqual(CalculoComercial.enganche(precioContado: 25), 2)
        XCTAssertEqual(CalculoComercial.enganche(precioContado: 1250), 100)
        XCTAssertEqual(CalculoComercial.enganche(precioContado: 0), 0)
        XCTAssertEqual(CalculoComercial.pagoSemanal(precioContado: -5), 0)
    }

    func testFinanciamientoPublicado() {
        // A cell phone saved before the update (no stored quote) keeps the previous formula.
        var cel = ProductoComercial(id: "cel-a", categoria: .celulares, marca: "Motorola", modelo: "Edge 70 Fusion", precioContado: 10499)
        XCTAssertEqual(CalculoComercial.financiamiento(cel), Financiamiento(semanas: 52, enganche: 840, pagoSemanal: 492, calculado: true))
        XCTAssertTrue(CalculoComercial.formulaDesactualizada(cel))
        CalculoComercial.aplicarFormula(&cel)
        XCTAssertEqual(CalculoComercial.financiamiento(cel), Financiamiento(semanas: 52, enganche: 840, pagoSemanal: 572, calculado: true))
        XCTAssertFalse(CalculoComercial.formulaDesactualizada(cel))

        // TVs: the stored quote is published as manual financing (calculado: false).
        var tv = ProductoComercial(id: "pan-b", categoria: .pantallas, marca: "Hisense", modelo: "43", precioContado: 4299)
        XCTAssertNil(CalculoComercial.financiamiento(tv), "Sin cotización guardada no hay financiamiento")
        tv.semanasManual = 26
        tv.engancheManual = 215
        tv.pagoSemanalManual = 319
        XCTAssertEqual(CalculoComercial.financiamiento(tv), Financiamiento(semanas: 26, enganche: 215, pagoSemanal: 319, calculado: false))
        XCTAssertTrue(CalculoComercial.formulaDesactualizada(tv))
        CalculoComercial.aplicarFormula(&tv)
        XCTAssertEqual(CalculoComercial.financiamiento(tv), Financiamiento(semanas: 52, enganche: 344, pagoSemanal: 254, calculado: false))
    }

    func testDescuento() {
        XCTAssertEqual(CalculoComercial.descuento(precioAnterior: 5699, precioActual: 4999), 12)
        XCTAssertEqual(CalculoComercial.descuento(precioAnterior: 1000, precioActual: 750), 25)
        XCTAssertEqual(CalculoComercial.descuento(precioAnterior: 1000, precioActual: 995), 1)
        XCTAssertNil(CalculoComercial.descuento(precioAnterior: 1000, precioActual: 1000))
        XCTAssertNil(CalculoComercial.descuento(precioAnterior: 900, precioActual: 1000))
        XCTAssertNil(CalculoComercial.descuento(precioAnterior: nil, precioActual: 1000))
        XCTAssertNil(CalculoComercial.descuento(precioAnterior: 1000, precioActual: 0))
    }
}

final class ValidacionComercialTests: XCTestCase {
    private func celular(_ cambios: (inout ProductoComercial) -> Void = { _ in }) -> ProductoComercial {
        var p = ProductoComercial(id: "cel-x", categoria: .celulares, marca: "Samsung", modelo: "A06", precioContado: 3399)
        cambios(&p)
        return p
    }

    func testProductoValido() {
        XCTAssertEqual(ValidacionComercial.errores(celular()), [])
    }

    func testCamposObligatorios() {
        XCTAssertFalse(ValidacionComercial.errores(celular { $0.modelo = "  " }).isEmpty)
        XCTAssertFalse(ValidacionComercial.errores(celular { $0.marca = "" }).isEmpty)
        XCTAssertFalse(ValidacionComercial.errores(celular { $0.precioContado = 0 }).isEmpty)
        XCTAssertFalse(ValidacionComercial.errores(celular { $0.id = "a/b" }).isEmpty)
        XCTAssertFalse(ValidacionComercial.errores(celular { $0.imagenURL = "http://x.com/a.jpg" }).isEmpty)
        let otro = ProductoComercial(id: "otr-x", categoria: .otros, marca: "", modelo: "Bocina", precioContado: 899)
        XCTAssertEqual(ValidacionComercial.errores(otro), [], "Otros artículos no exigen marca")
    }

    func testOferta() {
        XCTAssertFalse(ValidacionComercial.errores(celular { $0.oferta = Oferta(activa: true, precioAnterior: nil) }).isEmpty)
        XCTAssertFalse(ValidacionComercial.errores(celular { $0.oferta = Oferta(activa: true, precioAnterior: 3399) }).isEmpty)
        XCTAssertEqual(ValidacionComercial.errores(celular { $0.oferta = Oferta(activa: true, precioAnterior: 3999) }), [])
        XCTAssertEqual(ValidacionComercial.errores(celular { $0.oferta = Oferta(activa: false, precioAnterior: 100) }), [],
                       "Con la oferta apagada el precio anterior solo se guarda")
    }

    func testLimitesQueTambienRevisanLasReglas() {
        XCTAssertFalse(ValidacionComercial.errores(celular { $0.descripcion = String(repeating: "a", count: 1001) }).isEmpty)
        XCTAssertFalse(ValidacionComercial.errores(celular { $0.notasInternas = String(repeating: "a", count: 2001) }).isEmpty)
        XCTAssertFalse(ValidacionComercial.errores(celular { $0.orden = 1000 }).isEmpty)
        XCTAssertFalse(ValidacionComercial.errores(celular { $0.imagenURL = "https://" + String(repeating: "a", count: 500) }).isEmpty)
        // 3,399 against 3,400 rounds to a 0 % discount, which the public rules reject.
        XCTAssertFalse(ValidacionComercial.errores(celular { $0.oferta = Oferta(activa: true, precioAnterior: 3400) }).isEmpty)
        XCTAssertEqual(ValidacionComercial.errores(celular { $0.oferta = Oferta(activa: true, precioAnterior: 3440) }), [], "1 %")
    }

    /// Keys written to Firebase must be exactly the ones the rules allow ($otro: false).
    func testClavesPermitidasPorLasReglas() throws {
        var p = celular { $0.oferta = Oferta(activa: true, precioAnterior: 3999) }
        p.categoria = .motos
        p.id = "mot-x"
        p.semanasManual = 52
        p.engancheManual = 300
        p.pagoSemanalManual = 90
        p.confirmado = false
        p.notasInternas = "x"
        let borrador = try XCTUnwrap(CodificacionCatalogo.firebase(p) as? [String: Any])
        XCTAssertTrue(Set(borrador.keys).isSubset(of: ["id", "categoria", "marca", "modelo", "descripcion", "precioContado", "oferta", "semanasManual",
                                                       "engancheManual", "pagoSemanalManual", "disponibilidad", "visible", "confirmado", "imagenURL",
                                                       "orden", "notasInternas", "actualizado"]), "\(borrador.keys.sorted())")
        let pub = try XCTUnwrap(PublicacionComercial.publico(p, ajustes: AjustesCatalogo()))
        let publico = try XCTUnwrap(CodificacionCatalogo.firebase(pub) as? [String: Any])
        XCTAssertEqual(Set(publico.keys), ["id", "categoria", "marca", "modelo", "nombre", "descripcion", "precioContado", "oferta",
                                           "financiamiento", "disponibilidad", "imagenURL", "orden"])
        let meta = MetaPublica(esquema: 1, version: 2, publicado: 1, totalProductos: 1, publicacionId: "-Nabc")
        XCTAssertEqual(Set(try XCTUnwrap(CodificacionCatalogo.firebase(meta) as? [String: Any]).keys),
                       ["esquema", "version", "publicado", "totalProductos", "publicacionId"])
        let entrada = EntradaHistorial(id: "-Nabc", ts: 1, accion: .publicacion, productoId: nil, producto: nil, autorUid: "u", autorNombre: "A", cambios: [])
        let h = try XCTUnwrap(CodificacionCatalogo.firebase(entrada) as? [String: Any])
        XCTAssertTrue(Set(["id", "ts", "accion", "autorUid", "autorNombre"]).isSubset(of: Set(h.keys)))
    }

    func testFinanciamientoManual() {
        var p = ProductoComercial(id: "mot-x", categoria: .motos, marca: "Italika", modelo: "DS150", precioContado: 27999)
        XCTAssertEqual(ValidacionComercial.errores(p), [])
        p.semanasManual = 104
        XCTAssertFalse(ValidacionComercial.errores(p).isEmpty, "Faltan enganche y pago")
        p.engancheManual = 2800
        p.pagoSemanalManual = 420
        XCTAssertEqual(ValidacionComercial.errores(p), [])
        p.engancheManual = 27999
        XCTAssertFalse(ValidacionComercial.errores(p).isEmpty, "Enganche igual al contado")
        p.engancheManual = 2800
        p.semanasManual = 0
        XCTAssertFalse(ValidacionComercial.errores(p).isEmpty)
    }
}

final class PublicacionComercialTests: XCTestCase {
    func testDatosPrivadosNoSePublican() throws {
        var p = ProductoComercial(id: "cel-x", categoria: .celulares, marca: "Samsung", modelo: "A06", precioContado: 3399)
        p.notasInternas = "Proveedor: secreto"
        let pub = try XCTUnwrap(PublicacionComercial.publico(p, ajustes: AjustesCatalogo()))
        let json = String(decoding: try JSONEncoder().encode(pub), as: UTF8.self)
        XCTAssertFalse(json.contains("secreto"))
        XCTAssertFalse(json.contains("notasInternas"))
        XCTAssertFalse(json.contains("visible"))
        XCTAssertEqual(pub.financiamiento?.enganche, 272)
        XCTAssertNil(pub.oferta)
    }

    func testOcultos() {
        var p = ProductoComercial(id: "cel-x", categoria: .celulares, marca: "Samsung", modelo: "A06", precioContado: 3399, disponibilidad: .agotado)
        XCTAssertNil(PublicacionComercial.publico(p, ajustes: AjustesCatalogo(ocultarAgotados: true)))
        XCTAssertNotNil(PublicacionComercial.publico(p, ajustes: AjustesCatalogo(ocultarAgotados: false)))
        p.disponibilidad = .disponible
        p.visible = false
        XCTAssertNil(PublicacionComercial.publico(p, ajustes: AjustesCatalogo()))
        p.visible = true
        p.precioContado = 0
        XCTAssertNil(PublicacionComercial.publico(p, ajustes: AjustesCatalogo()), "Un producto inválido nunca se publica")
    }

    func testOfertaPublicaConDescuento() throws {
        var p = ProductoComercial(id: "cel-x", categoria: .celulares, marca: "Motorola", modelo: "G35", precioContado: 4999)
        p.oferta = Oferta(activa: true, precioAnterior: 5699)
        let pub = try XCTUnwrap(PublicacionComercial.publico(p, ajustes: AjustesCatalogo()))
        XCTAssertEqual(pub.oferta, OfertaPublica(precioAnterior: 5699, descuentoPorcentaje: 12))
        p.oferta.activa = false
        XCTAssertNil(PublicacionComercial.publico(p, ajustes: AjustesCatalogo())?.oferta)
    }

    func testDiferencia() {
        let a = ProductoComercial(id: "cel-a", categoria: .celulares, marca: "Samsung", modelo: "A06", precioContado: 3399)
        let b = ProductoComercial(id: "bic-b", categoria: .bicis, marca: "Benotto", modelo: "R26", precioContado: 3899)
        let c = ProductoComercial(id: "otr-c", categoria: .otros, marca: "", modelo: "Bocina", precioContado: 899)
        let publicado = PublicacionComercial.catalogo([a, b], ajustes: AjustesCatalogo())
        var a2 = a
        a2.precioContado = 3199
        let propuesto = PublicacionComercial.catalogo([a2, c], ajustes: AjustesCatalogo())
        let d = DiferenciaPublicacion.calcular(publicado: publicado, propuesto: propuesto)
        XCTAssertEqual(d.altas.map(\.id), ["otr-c"])
        XCTAssertEqual(d.bajas.map(\.id), ["bic-b"])
        XCTAssertEqual(d.cambios.map(\.id), ["cel-a"])
        guard d.cambios.count == 1 else { return }
        XCTAssertTrue(d.cambios[0].campos.contains { $0.campo == "Precio de contado" && $0.antes == "$3,399" && $0.despues == "$3,199" })
        XCTAssertTrue(d.cambios[0].campos.contains { $0.campo == "Financiamiento" })
        XCTAssertTrue(DiferenciaPublicacion.calcular(publicado: propuesto, propuesto: propuesto).vacia)
    }

    /// The published rules require the category prefix; anything else stays as a draft
    /// instead of making the whole atomic publication fail.
    func testPrefijoQueExigenLasReglasVigentes() {
        let sinPrefijo = ProductoComercial(id: "a", categoria: .celulares, marca: "Samsung", modelo: "A06", precioContado: 3399)
        XCTAssertNotNil(ReglasPublicadas.bloqueo(sinPrefijo))
        XCTAssertNil(PublicacionComercial.publico(sinPrefijo, ajustes: AjustesCatalogo()))
        let tablet = ProductoComercial(id: "tab-x", categoria: .otros, marca: "TCL", modelo: "11 FE", precioContado: 5199,
                                       semanasManual: 52, engancheManual: 416, pagoSemanalManual: 244)
        XCTAssertEqual(ValidacionComercial.errores(tablet), [])
        XCTAssertNotNil(ReglasPublicadas.bloqueo(tablet))
        XCTAssertNil(PublicacionComercial.publico(tablet, ajustes: AjustesCatalogo()))
        let tabEnPantallas = ProductoComercial(id: "tab-x", categoria: .pantallas, marca: "TCL", modelo: "11 FE", precioContado: 5199)
        XCTAssertFalse(tabEnPantallas.esTablet, "tab- solo identifica tablets dentro de Otros artículos")
        // Once the administrator says the new rules are published, tablets are published too.
        ReglasPublicadas.admiteTablets = true
        defer { ReglasPublicadas.admiteTablets = false }
        XCTAssertNil(ReglasPublicadas.bloqueo(tablet))
        XCTAssertEqual(PublicacionComercial.publico(tablet, ajustes: AjustesCatalogo())?.financiamiento,
                       Financiamiento(semanas: 52, enganche: 416, pagoSemanal: 244, calculado: false))
        XCTAssertNotNil(ReglasPublicadas.bloqueo(sinPrefijo), "Sigue sin aceptar otros prefijos")
        XCTAssertNotNil(ReglasPublicadas.bloqueo(tabEnPantallas), "tab- solo en Otros artículos")
        for c in CategoriaComercial.allCases {
            let id = IdComercial.nuevo(categoria: c, marca: "Marca", modelo: "Modelo", existentes: [])
            XCTAssertNil(ReglasPublicadas.bloqueo(ProductoComercial(id: id, categoria: c, marca: "Marca", modelo: "Modelo", precioContado: 100)), id)
        }
    }

    func testIdsUnicosYSeguros() {
        let id = IdComercial.nuevo(categoria: .celulares, marca: "Samsung", modelo: "Galaxy A15 (128 GB)", existentes: [])
        XCTAssertEqual(id, "cel-samsung-galaxy-a15-128-gb")
        XCTAssertEqual(IdComercial.nuevo(categoria: .celulares, marca: "Samsung", modelo: "Galaxy A15 (128 GB)", existentes: [id]), id + "-2")
        XCTAssertEqual(IdComercial.slug("Montaña rodada 26\""), "montana-rodada-26")
        XCTAssertNil(IdComercial.nuevo(categoria: .pantallas, marca: "LG.#$", modelo: "[55]/x", existentes: []).rangeOfCharacter(from: ValidacionComercial.caracteresProhibidos))
    }

    func testEsquemaPublicoEstable() throws {
        let p = ProductoComercial(id: "cel-x", categoria: .celulares, marca: "Samsung", modelo: "A06", precioContado: 3399)
        let pub = try XCTUnwrap(PublicacionComercial.publico(p, ajustes: AjustesCatalogo()))
        let objeto = try XCTUnwrap(CodificacionCatalogo.firebase(pub) as? [String: Any])
        XCTAssertEqual(Set(objeto.keys), ["id", "categoria", "marca", "modelo", "nombre", "descripcion", "precioContado",
                                           "financiamiento", "disponibilidad", "imagenURL", "orden"])
        XCTAssertEqual(objeto["categoria"] as? String, "celulares")
        XCTAssertEqual(CodificacionCatalogo.valor(ProductoPublico.self, de: objeto), pub)
    }
}

@MainActor
final class CatalogoComercialStoreTests: XCTestCase {
    override func setUp() { ReglasPublicadas.admiteFormulaEscalonada = true }
    override func tearDown() { ReglasPublicadas.admiteFormulaEscalonada = false }

    private func store(admin: Bool = true, inicial: EstadoCatalogoComercial = EstadoCatalogoComercial()) -> CatalogoComercialStore {
        let fuente = FuenteLocalCatalogo(archivo: nil, inicial: inicial)
        var t = 1000.0
        return CatalogoComercialStore(fuente: fuente, autorizado: { admin }, autor: { ("uid1", "Admin") }, reloj: { t += 1; return t })
    }

    func testAltaEdicionHistorialYPublicacion() async throws {
        let s = store()
        await s.cargar()
        var p = s.nuevoProducto(categoria: .celulares)
        p.marca = " Samsung "
        p.modelo = "Galaxy A06"
        p.precioContado = 3399
        let guardado = try await s.guardar(p)
        XCTAssertEqual(guardado.id, "cel-samsung-galaxy-a06")
        XCTAssertEqual(guardado.marca, "Samsung")
        XCTAssertEqual(s.estado.historial.last?.accion, .alta)
        XCTAssertEqual(s.estadoWeb(guardado), .nuevo)
        XCTAssertEqual(s.diferencia.altas.count, 1)

        try await s.publicar()
        XCTAssertEqual(s.estado.meta?.version, 1)
        XCTAssertEqual(s.estado.publicados[guardado.id]?.financiamiento, Financiamiento(semanas: 52, enganche: 272, pagoSemanal: 201, calculado: true))
        XCTAssertTrue(s.diferencia.vacia)
        XCTAssertEqual(s.estadoWeb(guardado), .publicado)

        var editado = guardado
        editado.precioContado = 3199
        try await s.guardar(editado)
        let entrada = try XCTUnwrap(s.estado.historial.last)
        XCTAssertEqual(entrada.accion, .edicion)
        XCTAssertEqual(entrada.cambios, [CambioCampo(campo: "Precio de contado", antes: "$3,399", despues: "$3,199"),
                                         CambioCampo(campo: "Enganche", antes: "$272", despues: "$256"),
                                         CambioCampo(campo: "Pago semanal", antes: "$201", despues: "$189")])
        XCTAssertEqual(entrada.autorNombre, "Admin")
        XCTAssertEqual(s.estadoWeb(try XCTUnwrap(s.producto(guardado.id))), .pendiente)

        let antes = s.estado.historial.count
        try await s.guardar(s.producto(guardado.id)!)
        XCTAssertEqual(s.estado.historial.count, antes, "Guardar sin cambios no escribe")
    }

    func testOfertaYDisponibilidad() async throws {
        let s = store()
        await s.cargar()
        var p = ProductoComercial(id: "", categoria: .celulares, marca: "Motorola", modelo: "G35", precioContado: 4999)
        p.oferta.precioAnterior = 5699
        let g = try await s.guardar(p)
        try await s.alternarOferta(g.id)
        XCTAssertEqual(s.producto(g.id)?.oferta.activa, true)
        XCTAssertEqual(s.propuesto[g.id]?.oferta?.descuentoPorcentaje, 12)

        try await s.cambiarDisponibilidad(g.id, a: .agotado)
        XCTAssertNil(s.propuesto[g.id], "Agotado y oculto")
        try await s.guardarAjustes(AjustesCatalogo(ocultarAgotados: false))
        XCTAssertEqual(s.propuesto[g.id]?.disponibilidad, .agotado)
        XCTAssertEqual(s.estado.historial.last?.accion, .ajustes)
    }

    func testOfertaSinPrecioAnteriorFalla() async throws {
        let s = store()
        await s.cargar()
        let g = try await s.guardar(ProductoComercial(id: "", categoria: .celulares, marca: "Samsung", modelo: "A06", precioContado: 3399))
        do {
            try await s.alternarOferta(g.id)
            XCTFail("Debe pedir el precio anterior")
        } catch {}
        XCTAssertEqual(s.producto(g.id)?.oferta.activa, false)
    }

    func testBajaRetiraDeLaWeb() async throws {
        let s = store()
        await s.cargar()
        let g = try await s.guardar(ProductoComercial(id: "", categoria: .bicis, marca: "Benotto", modelo: "R26", precioContado: 3899))
        try await s.publicar()
        try await s.eliminar(g.id)
        XCTAssertEqual(s.diferencia.bajas.map(\.id), [g.id])
        XCTAssertEqual(s.estado.historial.last?.accion, .baja)
        try await s.publicar()
        XCTAssertTrue(s.estado.publicados.isEmpty)
        XCTAssertEqual(s.estado.meta?.version, 2)
    }

    func testSoloAdministradores() async throws {
        let s = store(admin: false)
        await s.cargar()
        do {
            try await s.guardar(ProductoComercial(id: "", categoria: .bicis, marca: "Benotto", modelo: "R26", precioContado: 3899))
            XCTFail("Un asesor no puede guardar")
        } catch {}
        do {
            try await s.publicar()
            XCTFail("Un asesor no puede publicar")
        } catch {}
        XCTAssertTrue(s.estado.borradores.isEmpty)
        XCTAssertTrue(s.estado.historial.isEmpty)
    }

    func testValidacionImpideGuardar() async {
        let s = store()
        await s.cargar()
        do {
            try await s.guardar(ProductoComercial(id: "", categoria: .celulares, marca: "Samsung", modelo: "", precioContado: 0))
            XCTFail("Debe validar")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("modelo"))
        }
        XCTAssertTrue(s.estado.borradores.isEmpty)
    }

    func testPersistenciaLocal() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("cc-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let fuente = FuenteLocalCatalogo(archivo: url, inicial: EstadoCatalogoComercial())
        let s = CatalogoComercialStore(fuente: fuente, autorizado: { true }, autor: { ("u", "A") })
        await s.cargar()
        try await s.guardar(ProductoComercial(id: "", categoria: .bicis, marca: "Benotto", modelo: "R26", precioContado: 3899))
        let otra = FuenteLocalCatalogo(archivo: url, inicial: EstadoCatalogoComercial())
        let leido = try await otra.cargar()
        XCTAssertEqual(leido.borradores.count, 1)
        XCTAssertEqual(leido.historial.count, 1)
    }
}

/// The real catalogue bundled in the app (Recursos/CatalogoComercialReal).
@MainActor
final class CatalogoRealTests: XCTestCase {
    /// Contado prices of the 31 products, as on the website (revision f2e7cd4).
    static let precios: [String: Int] = [
            "bic-kiwo-sh801": 6999,
            "cel-apple-iphone-15-128-gb": 11299,
            "cel-honor-600-512-gb": 14499,
            "cel-honor-magic-8-lite-256-gb": 8499,
            "cel-honor-magic-8-lite-512-gb": 9999,
            "cel-honor-play-20c-64-gb": 3799,
            "cel-honor-x6e-128-gb": 5599,
            "cel-honor-x7d-256-gb": 6799,
            "cel-honor-x8d-256-gb": 7599,
            "cel-motorola-edge-70-fusion-256-gb": 10499,
            "cel-motorola-moto-g17-power-256-gb": 6499,
            "cel-motorola-moto-g77-256-gb": 7999,
            "cel-oppo-a6c-128-gb": 4999,
            "cel-samsung-galaxy-a07-128-gb": 3399,
            "cel-samsung-galaxy-a17-128-gb": 4999,
            "cel-samsung-galaxy-a27-128-gb": 7499,
            "cel-samsung-galaxy-a37-256-gb": 9499,
            "cel-samsung-galaxy-a57-256-gb": 11499,
            "cel-tecno-spark-go-3-128-gb": 3499,
            "cel-tecno-spark-go-3-64-gb": 2999,
            "cel-xiaomi-redmi-a7-64-gb": 2999,
            "cel-xiaomi-redmi-a7-pro-128-gb": 3399,
            "cel-xiaomi-redmi-note-15-256-gb": 6499,
            "cel-xiaomi-redmi-note-15-pro-256-gb": 7599,
            "mot-bds-castoro-180": 29999,
            "mot-bds-thunder-190": 23999,
            "mot-veloci-razzer-gtr": 31999,
            "pan-hisense-43a60sv": 4299,
            "pan-hisense-50a65nv": 5999,
            "pan-hisense-65a6nv": 8999,
            "pan-tcl-50q5k": 6999,
    ]

    /// The 18 offers: previous price, discount rounded per ESQUEMA.md.
    static let ofertas: [String: (Int, Int)] = [
            "bic-kiwo-sh801": (7999, 13),
            "cel-apple-iphone-15-128-gb": (12999, 13),
            "cel-honor-600-512-gb": (16999, 15),
            "cel-honor-magic-8-lite-256-gb": (8999, 6),
            "cel-honor-magic-8-lite-512-gb": (10999, 9),
            "cel-honor-x8d-256-gb": (7999, 5),
            "cel-motorola-edge-70-fusion-256-gb": (10999, 5),
            "cel-samsung-galaxy-a07-128-gb": (3499, 3),
            "cel-samsung-galaxy-a27-128-gb": (7599, 1),
            "cel-samsung-galaxy-a37-256-gb": (10999, 14),
            "cel-samsung-galaxy-a57-256-gb": (12999, 12),
            "cel-xiaomi-redmi-a7-pro-128-gb": (3999, 15),
            "mot-bds-castoro-180": (33999, 12),
            "mot-veloci-razzer-gtr": (36499, 12),
            "pan-hisense-43a60sv": (6599, 35),
            "pan-hisense-50a65nv": (7999, 25),
            "pan-hisense-65a6nv": (10999, 18),
            "pan-tcl-50q5k": (9999, 30),
    ]

    /// Cell phones: down payment and weekly payment shown on the website.
    static let celulares: [String: (Int, Int)] = [
            "cel-apple-iphone-15-128-gb": (904, 530),
            "cel-honor-600-512-gb": (1160, 680),
            "cel-honor-magic-8-lite-256-gb": (680, 398),
            "cel-honor-magic-8-lite-512-gb": (800, 469),
            "cel-honor-play-20c-64-gb": (304, 178),
            "cel-honor-x6e-128-gb": (448, 262),
            "cel-honor-x7d-256-gb": (544, 319),
            "cel-honor-x8d-256-gb": (608, 356),
            "cel-motorola-edge-70-fusion-256-gb": (840, 492),
            "cel-motorola-moto-g17-power-256-gb": (520, 305),
            "cel-motorola-moto-g77-256-gb": (640, 375),
            "cel-oppo-a6c-128-gb": (400, 234),
            "cel-samsung-galaxy-a07-128-gb": (272, 159),
            "cel-samsung-galaxy-a17-128-gb": (400, 234),
            "cel-samsung-galaxy-a27-128-gb": (600, 352),
            "cel-samsung-galaxy-a37-256-gb": (760, 445),
            "cel-samsung-galaxy-a57-256-gb": (920, 539),
            "cel-tecno-spark-go-3-128-gb": (280, 164),
            "cel-tecno-spark-go-3-64-gb": (240, 141),
            "cel-xiaomi-redmi-a7-64-gb": (240, 141),
            "cel-xiaomi-redmi-a7-pro-128-gb": (272, 159),
            "cel-xiaomi-redmi-note-15-256-gb": (520, 305),
            "cel-xiaomi-redmi-note-15-pro-256-gb": (608, 356),
    ]

    /// The 8 quotes whose weeks are still pending: down payment and weekly payment from the website.
    static let pendientes: [String: (Int, Int)] = [
            "bic-kiwo-sh801": (800, 409),
            "mot-bds-castoro-180": (1005, 574),
            "mot-bds-thunder-190": (810, 463),
            "mot-veloci-razzer-gtr": (1065, 609),
            "pan-hisense-43a60sv": (215, 319),
            "pan-hisense-50a65nv": (300, 445),
            "pan-hisense-65a6nv": (450, 667),
            "pan-tcl-50q5k": (350, 519),
    ]

    private func store() -> CatalogoComercialStore {
        var t = 1000.0
        return CatalogoComercialStore(fuente: FuenteLocalCatalogo(archivo: nil), autorizado: { true },
                                      autor: { ("uid1", "Admin") }, reloj: { t += 1; return t })
    }

    func testPaqueteSinErrores() {
        let paquete = RecursosCatalogoReal.paquete()
        XCTAssertEqual(paquete.errores, [])
        XCTAssertEqual(paquete.productos.count, 31)
        XCTAssertEqual(Set(paquete.productos.map(\.id)).count, 31, "Ids únicos")
        let porCategoria = Dictionary(grouping: paquete.productos, by: \.categoria).mapValues(\.count)
        XCTAssertEqual(porCategoria, [.celulares: 23, .pantallas: 4, .motos: 3, .bicis: 1])
        for p in paquete.productos {
            XCTAssertTrue(ImportadorCatalogo.idValido(p.id), p.id)
            XCTAssertEqual(ValidacionComercial.errores(p), [], p.id)
            XCTAssertEqual(p.imagenURL, "", "Sin URL de producción: \(p.id)")
            XCTAssertEqual(p.confirmado, false, "Disponibilidad provisional: \(p.id)")
            XCTAssertTrue(p.visible)
            XCTAssertEqual(p.disponibilidad, .disponible)
        }
    }

    func testPrecios() {
        let paquete = RecursosCatalogoReal.paquete()
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: paquete.productos.map { ($0.id, $0.precioContado) }), Self.precios)
    }

    /// The five price corrections confirmed by the owner, with their 52-week financing.
    func testCincoCorreccionesDePrecio() throws {
        let correcciones: [(String, Int, Int, Int)] = [
            ("cel-samsung-galaxy-a07-128-gb", 3399, 272, 159),
            ("cel-samsung-galaxy-a37-256-gb", 9499, 760, 445),
            ("cel-honor-x6e-128-gb", 5599, 448, 262),
            ("cel-motorola-moto-g17-power-256-gb", 6499, 520, 305),
            ("cel-apple-iphone-15-128-gb", 11299, 904, 530),
        ]
        let productos = Dictionary(uniqueKeysWithValues: RecursosCatalogoReal.paquete().productos.map { ($0.id, $0) })
        for (id, precio, enganche, pago) in correcciones {
            let p = try XCTUnwrap(productos[id], id)
            XCTAssertEqual(p.precioContado, precio, id)
            XCTAssertEqual(CalculoComercial.financiamiento(p), Financiamiento(semanas: 52, enganche: enganche, pagoSemanal: pago, calculado: true), id)
        }
        XCTAssertEqual(productos["cel-apple-iphone-15-128-gb"]?.marca, "Apple")
    }

    func testFormulaDeTodosLosCelulares() {
        let celulares = RecursosCatalogoReal.paquete().productos.filter { $0.categoria == .celulares }
        XCTAssertEqual(celulares.count, 23)
        for p in celulares {
            let f = CalculoComercial.financiamiento(p)
            let esperado = Self.celulares[p.id]
            XCTAssertNotNil(esperado, p.id)
            XCTAssertEqual(f?.semanas, 52, p.id)
            XCTAssertEqual(f?.enganche, esperado?.0, p.id)
            XCTAssertEqual(f?.pagoSemanal, esperado?.1, p.id)
            XCTAssertTrue(f?.calculado == true, p.id)
            XCTAssertNil(p.semanasManual)
        }
    }

    func testOfertas() {
        let conOferta = RecursosCatalogoReal.paquete().productos.filter { $0.oferta.activa }
        XCTAssertEqual(conOferta.count, 18)
        for p in conOferta {
            let esperado = Self.ofertas[p.id]
            XCTAssertEqual(p.oferta.precioAnterior, esperado?.0, p.id)
            XCTAssertEqual(CalculoComercial.descuento(precioAnterior: p.oferta.precioAnterior, precioActual: p.precioContado), esperado?.1, p.id)
        }
        // The bike shows 12.5 % on the website; the schema rounds to whole numbers.
        XCTAssertEqual(Self.ofertas["bic-kiwo-sh801"]?.1, 13)
    }

    func testCotizacionesPendientesSeConservan() throws {
        let productos = Dictionary(uniqueKeysWithValues: RecursosCatalogoReal.paquete().productos.map { ($0.id, $0) })
        let pendientes = productos.values.filter(\.plazoPendiente)
        XCTAssertEqual(Set(pendientes.map(\.id)), Set(Self.pendientes.keys))
        for (id, importes) in Self.pendientes {
            let (enganche, pago) = importes
            let p = try XCTUnwrap(productos[id])
            XCTAssertNil(p.semanasManual, "No se inventa el plazo: \(id)")
            XCTAssertEqual(p.engancheManual, enganche, id)
            XCTAssertEqual(p.pagoSemanalManual, pago, id)
            XCTAssertNil(CalculoComercial.financiamiento(p), "Sin plazo no hay financiamiento publicable: \(id)")
            XCTAssertNotEqual(p.engancheManual, CalculoComercial.enganche(precioContado: p.precioContado), "No se usa la fórmula de celulares: \(id)")
            let pub = try XCTUnwrap(PublicacionComercial.publico(p, ajustes: AjustesCatalogo()))
            XCTAssertNil(pub.financiamiento)
        }
    }

    func testPlazoPendienteSeCompleta() throws {
        var p = try XCTUnwrap(RecursosCatalogoReal.paquete().productos.first { $0.id == "mot-bds-thunder-190" })
        p.semanasManual = 52
        XCTAssertFalse(p.plazoPendiente)
        XCTAssertEqual(CalculoComercial.financiamiento(p), Financiamiento(semanas: 52, enganche: 810, pagoSemanal: 463, calculado: false))
        p.engancheManual = nil
        XCTAssertFalse(ValidacionComercial.errores(p).isEmpty, "No se pierde un importe sin avisar")
    }

    func testImagenes() throws {
        let carpeta = RecursosCatalogoReal.real.carpeta
        let mapa = RecursosCatalogoReal.mapa.filter { Self.precios[$0.key] != nil }
        XCTAssertEqual(Set(mapa.keys), Set(Self.precios.keys))
        var todas: Set<String> = []
        for (id, img) in mapa {
            XCTAssertTrue(img.galeria.contains(img.portada), id)
            XCTAssertFalse(img.idWebActual.isEmpty, id)
            XCTAssertEqual(img.anclaFicha, "ficha-" + img.idWebActual, id)
            for ruta in img.galeria {
                XCTAssertTrue(ruta.hasPrefix(carpeta + "/assets/"), ruta)
                XCTAssertNotNil(RecursosCatalogoReal.url(ruta), "Falta \(ruta) de \(id)")
                todas.insert(ruta)
            }
            XCTAssertEqual(img.galeria.count, id.hasPrefix("cel-") ? 3 : 1, id)
        }
        XCTAssertEqual(todas.count, 77)
        let assets = try XCTUnwrap(Bundle(for: FuenteLocalCatalogo.self).resourceURL).appendingPathComponent(carpeta + "/assets")
        let archivos = try FileManager.default.contentsOfDirectory(atPath: assets.path)
        XCTAssertEqual(Set(archivos.map { carpeta + "/assets/" + $0 }), todas, "Cada archivo pertenece a un producto")
        for ruta in todas { XCTAssertNotNil(RecursosCatalogoReal.miniatura(ruta, lado: 64), "No se puede abrir \(ruta)") }
        XCTAssertNil(RecursosCatalogoReal.url(carpeta + "/../" + carpeta + "/catalogo_real.json"))
        XCTAssertNil(RecursosCatalogoReal.url("/etc/hosts"))
    }

    func testImportacionYReimportacionSinDuplicados() async throws {
        let s = store()
        await s.cargar()
        let plan = s.planImportacion(RecursosCatalogoReal.paquete())
        XCTAssertEqual(plan.nuevos.count, 31)
        XCTAssertTrue(s.estado.borradores.isEmpty, "La vista previa no escribe")
        let importados = try await s.importar(plan, reemplazarConflictos: false)
        XCTAssertEqual(importados, 31)
        XCTAssertEqual(s.estado.borradores.count, 31)
        XCTAssertEqual(s.estado.historial.filter { $0.accion == .importacion }.count, 31)
        XCTAssertTrue(s.estado.publicados.isEmpty, "Importar no publica")
        XCTAssertNil(s.estado.meta)

        let otra = s.planImportacion(RecursosCatalogoReal.paquete())
        XCTAssertEqual(otra.nuevos.count, 0)
        XCTAssertEqual(otra.sinCambios.count, 31)
        let reimportados = try await s.importar(otra, reemplazarConflictos: false)
        XCTAssertEqual(reimportados, 0)
        XCTAssertEqual(s.estado.borradores.count, 31)

        // An edit made in the app is never overwritten silently.
        var editado = try XCTUnwrap(s.producto("cel-samsung-galaxy-a17-128-gb"))
        editado.precioContado = 4799
        try await s.guardar(editado)
        try await s.confirmar(["cel-oppo-a6c-128-gb"])
        let tercera = s.planImportacion(RecursosCatalogoReal.paquete())
        XCTAssertEqual(tercera.conflictos.map(\.id), ["cel-samsung-galaxy-a17-128-gb"])
        XCTAssertEqual(tercera.sinCambios.count, 30, "Confirmar no cuenta como conflicto")
        try await s.importar(tercera, reemplazarConflictos: false)
        XCTAssertEqual(s.producto("cel-samsung-galaxy-a17-128-gb")?.precioContado, 4799)
        try await s.importar(tercera, reemplazarConflictos: true)
        XCTAssertEqual(s.producto("cel-samsung-galaxy-a17-128-gb")?.precioContado, 4999)
        XCTAssertEqual(s.estado.borradores.count, 31)
    }

    func testPublicacionSimuladaLocal() async throws {
        let s = store()
        await s.cargar()
        try await s.importar(s.planImportacion(RecursosCatalogoReal.paquete()), reemplazarConflictos: false)
        do {
            try await s.publicar()
            XCTFail("No se publica sin confirmar existencias y visibilidad")
        } catch {}
        XCTAssertTrue(s.estado.publicados.isEmpty)

        try await s.confirmar(s.porConfirmar.map(\.id))
        XCTAssertTrue(s.porConfirmar.isEmpty)
        XCTAssertEqual(s.diferencia.altas.count, 31)
        try await s.publicar()
        XCTAssertEqual(s.estado.meta?.version, 1)
        XCTAssertEqual(s.estado.meta?.totalProductos, 31)
        XCTAssertEqual(s.estado.meta?.publicacionId, s.estado.historial.last?.id, "meta apunta a su registro de publicación")
        XCTAssertEqual(s.estado.historial.last?.accion, .publicacion)
        // What the app publishes is exactly the web catalogue (ejemplo-publico.json comes from the same file).
        let archivo = try JSONDecoder().decode(ArchivoCatalogoPublico.self, from: XCTUnwrap(RecursosCatalogoReal.datos("catalogo_real.json")))
        XCTAssertEqual(s.estado.publicados, archivo.productos)
        XCTAssertEqual(s.estado.publicados["cel-apple-iphone-15-128-gb"]?.financiamiento,
                       Financiamiento(semanas: 52, enganche: 904, pagoSemanal: 530, calculado: true))
        XCTAssertEqual(s.estado.publicados["bic-kiwo-sh801"]?.oferta, OfertaPublica(precioAnterior: 7999, descuentoPorcentaje: 13))
        XCTAssertNil(s.estado.publicados["pan-tcl-50q5k"]?.financiamiento, "Plazo pendiente: sin financiamiento publicado")
        XCTAssertEqual(s.plazosPendientes.count, 8, "Los pendientes siguen guardados después de publicar")

        let json = String(decoding: try JSONEncoder().encode(s.estado.publicados), as: UTF8.self)
        for privado in ["notasInternas", "confirmado", "visible", "Importado", "assets/", "semanasManual", "engancheManual", "idWebActual"] {
            XCTAssertFalse(json.contains(privado), "Dato privado en el nodo público: \(privado)")
        }
        // A cell phone price change recalculates with the current formula (shown before saving).
        var p = try XCTUnwrap(s.producto("cel-oppo-a6c-128-gb"))
        p.precioContado = 4599
        try await s.guardar(p)
        XCTAssertEqual(CalculoComercial.financiamiento(try XCTUnwrap(s.producto(p.id))),
                       Financiamiento(semanas: 52, enganche: 368, pagoSemanal: 272, calculado: true))
        // The published rules only accept the previous formula for cell phones: it stays out
        // and the publication is blocked instead of withdrawing it or failing in Firebase.
        XCTAssertNil(s.propuesto[p.id])
        XCTAssertEqual(s.retirosNoIntencionales.map(\.id), [p.id])
        ReglasPublicadas.admiteFormulaEscalonada = true
        defer { ReglasPublicadas.admiteFormulaEscalonada = false }
        XCTAssertEqual(s.propuesto[p.id]?.financiamiento, Financiamiento(semanas: 52, enganche: 368, pagoSemanal: 272, calculado: true))
    }

    func testBusquedaYFiltros() async throws {
        let s = store()
        await s.cargar()
        try await s.importar(s.planImportacion(RecursosCatalogoReal.paquete()), reemplazarConflictos: false)
        XCTAssertEqual(s.filtrar(categoria: nil, marca: nil, busqueda: "iphone").count, 1)
        XCTAssertEqual(s.filtrar(categoria: .celulares, marca: "HONOR", busqueda: "").count, 7)
        XCTAssertEqual(s.filtrar(categoria: nil, marca: nil, busqueda: "electrica").count, 1, "Sin acentos")
        XCTAssertEqual(s.filtrar(categoria: .pantallas, marca: nil, busqueda: "").count, 4)
        XCTAssertEqual(s.marcas(de: .celulares), ["Apple", "HONOR", "Motorola", "OPPO", "Samsung", "TECNO", "Xiaomi"])
    }

    func testErroresDelImportador() {
        let malo = Data(#"""
        {"meta":{"esquema":1,"version":1,"publicado":0,"totalProductos":3},"productos":{
          "cel-x":{"id":"cel-x","categoria":"celulares","marca":"A","modelo":"B","nombre":"A B","descripcion":"","precioContado":3399,
                   "financiamiento":{"semanas":52,"enganche":270,"pagoSemanal":159,"calculado":true},"disponibilidad":"disponible","imagenURL":"","orden":1},
          "pan-y":{"id":"otro","categoria":"pantallas","marca":"A","modelo":"B","nombre":"A B","descripcion":"","precioContado":5000,"disponibilidad":"disponible","imagenURL":"","orden":1},
          "mot-z":{"id":"mot-z","categoria":"motos","marca":"A","modelo":"B","nombre":"A B","descripcion":"","precioContado":5000,"disponibilidad":"disponible","imagenURL":"assets/x.jpg","orden":1}
        }}
        """#.utf8)
        let paquete = ImportadorCatalogo.convertir(catalogo: malo, cotizaciones: nil, origen: "prueba")
        XCTAssertEqual(paquete.productos.map(\.id), ["mot-z"])
        XCTAssertEqual(paquete.productos.first?.imagenURL, "", "Una ruta relativa nunca se guarda como URL")
        XCTAssertEqual(paquete.errores.count, 2)
        XCTAssertTrue(paquete.errores.contains { $0.hasPrefix("cel-x") }, "Financiamiento distinto a la fórmula")
        XCTAssertFalse(paquete.advertencias.isEmpty)
        XCTAssertFalse(ImportadorCatalogo.convertir(catalogo: Data("{}".utf8), cotizaciones: nil, origen: "").errores.isEmpty)
    }
}

// MARK: - Incremental addition: 14 products (11 cash-only, 3 tablets)

@MainActor
final class AltaCatorceArticulosTests: XCTestCase {
    override func setUp() { ReglasPublicadas.admiteFormulaEscalonada = true }
    override func tearDown() { ReglasPublicadas.admiteFormulaEscalonada = false }

    static let contado: [String: Int] = [
        "otr-oster-bvstdcs51b-013": 699, "otr-taurus-belgica-up": 799, "otr-rca-rc-1025": 599,
        "otr-oster-blst4108-013": 1099, "otr-oster-gcstbs3802": 599, "otr-xiaomi-redmi-watch-6": 1999,
        "otr-kaiser-kxb-6020": 3799, "otr-amazon-echo-show-5-3-gen": 1899, "otr-amazon-echo-pop": 899,
        "otr-kaiser-ksb-4108": 1699, "otr-kaiser-msa-7515mx": 2699,
    ]
    /// Price, down payment, weekly payment (52 weeks), as given by the owner (previous formula).
    static let tablets: [String: (Int, Int, Int)] = [
        "tab-xiaomi-redmi-pad-2": (4999, 400, 234),
        "tab-tcl-10-gen4": (4199, 336, 197),
        "tab-tcl-11-fe": (5199, 416, 244),
    ]
    /// Previous price and whole discount.
    static let ofertas: [String: (Int, Int)] = [
        "otr-oster-bvstdcs51b-013": (799, 13), "otr-taurus-belgica-up": (999, 20), "otr-oster-blst4108-013": (1199, 8),
        "otr-oster-gcstbs3802": (799, 25), "otr-amazon-echo-show-5-3-gen": (2049, 7), "otr-amazon-echo-pop": (999, 10),
        "tab-tcl-10-gen4": (4499, 7), "tab-tcl-11-fe": (5799, 10),
    ]

    private func store() -> CatalogoComercialStore {
        var t = 1000.0
        return CatalogoComercialStore(fuente: FuenteLocalCatalogo(archivo: nil), autorizado: { true },
                                      autor: { ("uid1", "Admin") }, reloj: { t += 1; return t })
    }

    private var paquete: PaqueteImportacion { RecursosCatalogoReal.paquete(RecursosCatalogoReal.alta14) }

    /// The 31 originals imported, confirmed and published (version 1), like production today.
    private func storeConCatalogoPublicado() async throws -> CatalogoComercialStore {
        let s = store()
        await s.cargar()
        try await s.importar(s.planImportacion(RecursosCatalogoReal.paquete()), reemplazarConflictos: false)
        try await s.confirmar(s.porConfirmar.map(\.id))
        try await s.publicar()
        XCTAssertEqual(s.estado.publicados.count, 31)
        return s
    }

    func testPaquete() {
        let paquete = paquete
        XCTAssertEqual(paquete.errores, [])
        XCTAssertEqual(paquete.productos.count, 14)
        XCTAssertEqual(Set(paquete.productos.map(\.id)), Set(Self.contado.keys).union(Self.tablets.keys), "Ids originales")
        for p in paquete.productos {
            XCTAssertEqual(p.categoria, .otros, p.id)
            XCTAssertEqual(p.imagenURL, "", "Sin rutas en imagenURL: \(p.id)")
            XCTAssertEqual(p.confirmado, false, p.id)
            XCTAssertEqual(ValidacionComercial.errores(p), [], p.id)
            XCTAssertFalse(p.plazoPendiente, p.id)
            XCTAssertEqual(p.precioContado, Self.contado[p.id] ?? Self.tablets[p.id]?.0, p.id)
        }
        XCTAssertFalse(paquete.advertencias.contains { $0.contains("se recalcula") }, "Los descuentos del archivo ya son correctos")
        // The file's display names that are not "marca modelo" are reported, not published.
        let renombrados = Set(paquete.advertencias.filter { $0.contains("se publica como") }.map { String($0.prefix { $0 != ":" }) })
        XCTAssertEqual(renombrados, Set(Self.contado.keys).union(["tab-xiaomi-redmi-pad-2"]).subtracting(["otr-amazon-echo-show-5-3-gen"]))
    }

    func testOnceDeContadoSinFinanciamiento() throws {
        let productos = Dictionary(uniqueKeysWithValues: paquete.productos.map { ($0.id, $0) })
        for id in Self.contado.keys {
            let p = try XCTUnwrap(productos[id], id)
            XCTAssertTrue(p.soloContado, id)
            XCTAssertFalse(p.esTablet, id)
            XCTAssertNil(p.semanasManual ?? p.engancheManual ?? p.pagoSemanalManual, id)
            XCTAssertNil(CalculoComercial.financiamiento(p), id)
            XCTAssertNil(PublicacionComercial.publico(p, ajustes: AjustesCatalogo())?.financiamiento, id)
            XCTAssertTrue(p.notasInternas.contains("Solo de contado"), id)
        }
    }

    func testTabletsConFormulaDeCelulares() throws {
        let productos = Dictionary(uniqueKeysWithValues: paquete.productos.map { ($0.id, $0) })
        for (id, valores) in Self.tablets {
            let (precio, enganche, pago) = valores
            let p = try XCTUnwrap(productos[id], id)
            XCTAssertTrue(p.esTablet && p.formulaAutomatica && !p.soloContado, id)
            XCTAssertEqual(CalculoComercial.enganche(precioContado: precio), enganche, id)
            XCTAssertEqual(CalculoComercial.pagoSemanalAnterior(precioContado: precio), pago, id)
            XCTAssertTrue(CalculoComercial.formulaDesactualizada(p), "El paquete trae la fórmula anterior: \(id)")
            XCTAssertEqual([p.semanasManual, p.engancheManual, p.pagoSemanalManual], [52, enganche, pago], "Serialización v1 de borrador: \(id)")
            XCTAssertEqual(CalculoComercial.financiamiento(p), Financiamiento(semanas: 52, enganche: enganche, pagoSemanal: pago, calculado: false), id)
            XCTAssertTrue(p.notasInternas.contains("revisarla antes de publicar"), id)
        }
    }

    func testDescuentos() {
        for p in paquete.productos {
            if let oferta = Self.ofertas[p.id] {
                let (anterior, pct) = oferta
                XCTAssertTrue(p.oferta.activa, p.id)
                XCTAssertEqual(p.oferta.precioAnterior, anterior, p.id)
                XCTAssertEqual(CalculoComercial.descuento(precioAnterior: anterior, precioActual: p.precioContado), pct, p.id)
            } else {
                XCTAssertFalse(p.oferta.activa, p.id)
            }
        }
    }

    func testImagenesYFichas() {
        var archivos: Set<String> = []
        for p in paquete.productos {
            guard let img = RecursosCatalogoReal.imagenes(p.id) else { XCTFail("Sin galería: \(p.id)"); continue }
            XCTAssertEqual(img.galeria.count, p.esTablet ? 3 : 2, p.id)
            XCTAssertEqual(img.portada, img.galeria.first, p.id)
            XCTAssertGreaterThanOrEqual(img.caracteristicas?.count ?? 0, 6, p.id)
            XCTAssertTrue(img.caracteristicas?.allSatisfy { $0.count == 2 } == true, p.id)
            for ruta in img.galeria {
                XCTAssertTrue(ruta.hasPrefix("CatalogoComercialAlta14/assets/"), ruta)
                XCTAssertNotNil(RecursosCatalogoReal.miniatura(ruta, lado: 64), "No se puede abrir \(ruta)")
                archivos.insert(ruta)
            }
        }
        XCTAssertEqual(archivos.count, 31)
        XCTAssertNotNil(RecursosCatalogoReal.imagenes("cel-apple-iphone-15-128-gb"), "El mapa del catálogo real sigue disponible")
    }

    /// Incremental, idempotent, never overwrites earlier edits; tablets wait for the rules.
    func testAltaIncrementalSobreElCatalogoPublicado() async throws {
        let s = try await storeConCatalogoPublicado()
        var editado = try XCTUnwrap(s.producto("cel-samsung-galaxy-a17-128-gb"))
        editado.precioContado = 4799
        editado.notasInternas = "Precio negociado en tienda"
        try await s.guardar(editado)
        let originales = s.estado.borradores
        let historialPrevio = s.estado.historial

        let plan = s.planImportacion(paquete)
        XCTAssertEqual(plan.nuevos.count, 14)
        XCTAssertEqual(plan.conflictos.count, 0)
        XCTAssertEqual(plan.sinCambios.count, 0)
        XCTAssertEqual(s.estado.borradores.count, 31, "La vista previa no escribe")
        let importados = try await s.importar(plan, reemplazarConflictos: false)
        XCTAssertEqual(importados, 14)
        XCTAssertEqual(s.estado.borradores.count, 45)
        for (id, p) in originales { XCTAssertEqual(s.producto(id), p, "Se conserva \(id)") }
        XCTAssertEqual(Array(s.estado.historial.prefix(historialPrevio.count)), historialPrevio, "El historial anterior se conserva")
        XCTAssertEqual(s.estado.historial.count - historialPrevio.count, 14)
        XCTAssertTrue(s.estado.historial.suffix(14).allSatisfy { $0.accion == .importacion })
        XCTAssertEqual(s.estado.publicados.count, 31, "Importar no publica")
        XCTAssertEqual(s.estado.meta?.version, 1)

        // Repeating both imports changes nothing and creates no duplicates.
        let otra = s.planImportacion(paquete)
        XCTAssertEqual(otra.nuevos.count, 0)
        XCTAssertEqual(otra.sinCambios.count, 14)
        let reimportados = try await s.importar(otra, reemplazarConflictos: false)
        XCTAssertEqual(reimportados, 0)
        let real = s.planImportacion(RecursosCatalogoReal.paquete())
        XCTAssertEqual(real.nuevos.count, 0)
        XCTAssertEqual(real.conflictos.map(\.id), ["cel-samsung-galaxy-a17-128-gb"])
        try await s.importar(real, reemplazarConflictos: false)
        XCTAssertEqual(s.producto("cel-samsung-galaxy-a17-128-gb")?.precioContado, 4799, "La edición no se pisa")
        XCTAssertEqual(s.estado.borradores.count, 45)

        // Preview: the 11 cash-only items need confirmation; the tablets are held back by the rules.
        XCTAssertEqual(Set(s.porConfirmarPublicables.map(\.id)), Set(Self.contado.keys))
        XCTAssertEqual(Set(s.bloqueadosPorReglas.map(\.id)), Set(Self.tablets.keys))
        for id in Self.tablets.keys {
            XCTAssertEqual(s.estadoWeb(try XCTUnwrap(s.producto(id))), .oculto("Requiere reglas"), id)
            XCTAssertNotNil(ReglasPublicadas.bloqueo(try XCTUnwrap(s.producto(id))))
        }
        do {
            try await s.publicar()
            XCTFail("No se publica sin confirmar")
        } catch {}
        try await s.confirmar(Array(Self.contado.keys) + Array(Self.tablets.keys))
        XCTAssertTrue(s.porConfirmar.isEmpty)
        let d = s.diferencia
        XCTAssertEqual(Set(d.altas.map(\.id)), Set(Self.contado.keys))
        XCTAssertEqual(d.cambios.map(\.id), ["cel-samsung-galaxy-a17-128-gb"])
        XCTAssertEqual(d.bajas.count, 0)
        try await s.publicar()
        XCTAssertEqual(s.estado.publicados.count, 42, "31 + 11; las tablets esperan la actualización de reglas")
        XCTAssertEqual(s.estado.meta?.version, 2)
        XCTAssertEqual(s.estado.meta?.totalProductos, 42)
        XCTAssertEqual(s.estado.meta?.publicacionId, s.estado.historial.last?.id)
        XCTAssertTrue(Self.tablets.keys.allSatisfy { s.estado.publicados[$0] == nil && s.producto($0) != nil })

        let pub = try XCTUnwrap(s.estado.publicados["otr-oster-bvstdcs51b-013"])
        XCTAssertEqual(pub.nombre, "Oster BVSTDCS51B-013")
        XCTAssertEqual(pub.imagenURL, "")
        XCTAssertNil(pub.financiamiento)
        XCTAssertEqual(pub.oferta, OfertaPublica(precioAnterior: 799, descuentoPorcentaje: 13))
        let json = String(decoding: try JSONEncoder().encode(s.estado.publicados), as: UTF8.self)
        for privado in ["notasInternas", "confirmado", "visible", "Importado", "assets/", "caracteristicas", "Tablet:", "negociado", "semanasManual"] {
            XCTAssertFalse(json.contains(privado), "Dato privado en el nodo público: \(privado)")
        }
    }

    func testEdicionDePrecioDisponibilidadYVisibilidad() async throws {
        let s = store()
        await s.cargar()
        try await s.importar(s.planImportacion(paquete), reemplazarConflictos: false)

        // A tablet follows its cash price.
        var tablet = try XCTUnwrap(s.producto("tab-xiaomi-redmi-pad-2"))
        tablet.precioContado = 5299
        try await s.guardar(tablet)
        let guardada = try XCTUnwrap(s.producto("tab-xiaomi-redmi-pad-2"))
        XCTAssertEqual([guardada.semanasManual, guardada.engancheManual, guardada.pagoSemanalManual], [52, 424, 313])
        XCTAssertEqual(s.estado.historial.last?.cambios.map(\.campo), ["Precio de contado", "Enganche", "Pago semanal"])
        // A hand-typed amount cannot drift from the formula.
        var alterada = guardada
        alterada.engancheManual = 1
        XCTAssertFalse(ValidacionComercial.errores(alterada).isEmpty)
        try await s.guardar(alterada)
        XCTAssertEqual(s.producto("tab-xiaomi-redmi-pad-2")?.engancheManual, 424)

        try await s.confirmar(s.porConfirmar.map(\.id))
        XCTAssertNotNil(s.propuesto["otr-rca-rc-1025"])
        try await s.cambiarDisponibilidad("otr-rca-rc-1025", a: .agotado)
        XCTAssertNil(s.propuesto["otr-rca-rc-1025"], "Agotado se oculta")
        try await s.cambiarDisponibilidad("otr-rca-rc-1025", a: .pocasPiezas)
        XCTAssertEqual(s.propuesto["otr-rca-rc-1025"]?.disponibilidad, .pocasPiezas)
        var oculto = try XCTUnwrap(s.producto("otr-kaiser-kxb-6020"))
        oculto.visible = false
        try await s.guardar(oculto)
        XCTAssertNil(s.propuesto["otr-kaiser-kxb-6020"])
        XCTAssertEqual(s.estadoWeb(oculto), .oculto("Oculto"))
        try await s.alternarOferta("otr-amazon-echo-pop")
        XCTAssertNil(s.propuesto["otr-amazon-echo-pop"]?.oferta)
        var precio = try XCTUnwrap(s.producto("otr-oster-gcstbs3802"))
        precio.precioContado = 649
        try await s.guardar(precio)
        XCTAssertEqual(s.propuesto["otr-oster-gcstbs3802"]?.oferta, OfertaPublica(precioAnterior: 799, descuentoPorcentaje: 19))
        XCTAssertNil(s.propuesto["otr-oster-gcstbs3802"]?.financiamiento, "Sigue de contado")
    }

    func testBuscadorYFiltros() async throws {
        let s = try await storeConCatalogoPublicado()
        try await s.importar(s.planImportacion(paquete), reemplazarConflictos: false)
        XCTAssertEqual(s.cuenta(nil), 45)
        XCTAssertEqual(s.cuenta(.otros), 14)
        XCTAssertEqual(s.cuenta(.celulares), 23)
        XCTAssertEqual(Set(s.filtrar(categoria: nil, marca: nil, busqueda: "tablet").map(\.id)), Set(Self.tablets.keys))
        XCTAssertEqual(s.filtrar(categoria: .otros, marca: "Kaiser", busqueda: "").count, 3)
        XCTAssertEqual(s.filtrar(categoria: nil, marca: nil, busqueda: "belgica").count, 1, "Sin acentos")
        XCTAssertEqual(s.filtrar(categoria: nil, marca: nil, busqueda: "cafetera").count, 1)
        XCTAssertEqual(s.filtrar(categoria: nil, marca: "Xiaomi", busqueda: "").count, 6, "4 celulares + reloj + tablet")
        XCTAssertEqual(s.marcas(de: .otros), ["Amazon", "Kaiser", "Oster", "RCA", "Taurus", "TCL", "Xiaomi"])
        XCTAssertEqual(s.filtrar(categoria: .otros, marca: nil, busqueda: "solo contado").count, 11)
    }

    /// With the 45 on the web, a device with the tablets switch off (or data edited by an older
    /// version) must not withdraw the tablets by accident: the publication is blocked.
    func testNoSeRetiranTabletsPorAccidente() async throws {
        defer { ReglasPublicadas.admiteTablets = false }
        let fuente = FuenteLocalCatalogo(archivo: nil)
        var t = 5000.0
        let s = CatalogoComercialStore(fuente: fuente, autorizado: { true }, autor: { ("uid1", "Admin") }, reloj: { t += 1; return t })
        await s.cargar()
        try await s.importar(s.planImportacion(RecursosCatalogoReal.paquete()), reemplazarConflictos: false)
        try await s.importar(s.planImportacion(paquete), reemplazarConflictos: false)
        try await s.confirmar(s.porConfirmar.map(\.id))
        ReglasPublicadas.admiteTablets = true
        try await s.publicar()
        XCTAssertEqual(s.estado.publicados.count, 45)
        XCTAssertEqual(s.estado.publicados["tab-tcl-11-fe"]?.financiamiento, Financiamiento(semanas: 52, enganche: 416, pagoSemanal: 244, calculado: false))
        let version = try XCTUnwrap(s.estado.meta?.version)

        // Another device, switch off, publishes a normal price change.
        ReglasPublicadas.admiteTablets = false
        var rca = try XCTUnwrap(s.producto("otr-rca-rc-1025"))
        rca.precioContado = 579
        try await s.guardar(rca)
        XCTAssertEqual(Set(s.retirosNoIntencionales.map(\.id)), Set(Self.tablets.keys))
        XCTAssertTrue(s.bloqueadosPorReglas.isEmpty, "Ya publicadas: no se tratan como altas retenidas")
        XCTAssertEqual(s.estadoWeb(try XCTUnwrap(s.producto("tab-tcl-11-fe"))), .retiroBloqueado("Requiere reglas"))
        let historial = s.estado.historial.count
        do {
            try await s.publicar()
            XCTFail("La publicación incompleta debe bloquearse")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("Publicación bloqueada"), error.localizedDescription)
            XCTAssertTrue(error.localizedDescription.contains("Las reglas ya admiten tablets"), error.localizedDescription)
        }
        XCTAssertEqual(s.estado.publicados.count, 45, "Nada cambió en la web")
        XCTAssertEqual(s.estado.meta?.version, version)
        XCTAssertEqual(s.estado.historial.count, historial, "Sin registro de publicación")

        // Withdrawing a tablet on purpose still works (with the switch on).
        var oculta = try XCTUnwrap(s.producto("tab-tcl-10-gen4"))
        oculta.visible = false
        try await s.guardar(oculta)
        XCTAssertEqual(s.retirosNoIntencionales.count, 2, "La oculta ya no cuenta; las otras dos siguen bloqueando")
        ReglasPublicadas.admiteTablets = true
        XCTAssertTrue(s.retirosNoIntencionales.isEmpty)
        XCTAssertEqual(s.diferencia.bajas.map(\.id), ["tab-tcl-10-gen4"])
        try await s.publicar()
        XCTAssertEqual(s.estado.publicados.count, 44)
        XCTAssertEqual(s.estado.publicados["otr-rca-rc-1025"]?.precioContado, 579)

        // A tablet whose quote was edited by an older version (no recalculation) is not withdrawn either.
        var vieja = try XCTUnwrap(s.producto("tab-tcl-11-fe"))
        vieja.precioContado = 4999
        let entrada = EntradaHistorial(id: "old-1", ts: t, accion: .edicion, productoId: vieja.id, producto: vieja.nombreCompleto,
                                       autorUid: "uid2", autorNombre: "Versión anterior", cambios: [])
        try await fuente.guardar(vieja, historial: entrada)
        await s.cargar()
        XCTAssertEqual(s.retirosNoIntencionales.map(\.id), ["tab-tcl-11-fe"])
        XCTAssertEqual(s.estadoWeb(try XCTUnwrap(s.producto("tab-tcl-11-fe"))), .retiroBloqueado("Datos incompletos"))
        do {
            try await s.publicar()
            XCTFail("Bloqueada por datos de una versión anterior")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("incompletos"), error.localizedDescription)
        }
        try await s.guardar(try XCTUnwrap(s.producto("tab-tcl-11-fe")))
        XCTAssertEqual(s.producto("tab-tcl-11-fe")?.engancheManual, 400, "Guardar en esta versión recalcula")
        XCTAssertEqual(s.producto("tab-tcl-11-fe")?.pagoSemanalManual, 295)
        XCTAssertTrue(s.retirosNoIntencionales.isEmpty)
    }

    func testSoloAdministradores() async throws {
        let s = CatalogoComercialStore(fuente: FuenteLocalCatalogo(archivo: nil), autorizado: { false },
                                       autor: { ("asesor", "Asesor") }, reloj: { 1 })
        await s.cargar()
        do {
            try await s.importar(s.planImportacion(paquete), reemplazarConflictos: false)
            XCTFail("Un asesor no importa")
        } catch {}
        XCTAssertTrue(s.estado.borradores.isEmpty)
    }
}

// MARK: - Tiered weekly formula (cell phones, tablets and TVs)

@MainActor
final class FormulaEscalonadaTests: XCTestCase {
    override func tearDown() {
        ReglasPublicadas.admiteFormulaEscalonada = false
        ReglasPublicadas.admiteTablets = false
    }

    /// The owner's mandatory examples: contado → enganche, pago semanal.
    static let ejemplos: [(String, Int, Int, Int)] = [
        ("A07", 3399, 272, 201), ("A17", 4999, 400, 295), ("A37", 9499, 760, 518), ("A57", 11499, 920, 627),
        ("Magic 8 Lite 256", 8499, 680, 463), ("HONOR 600", 14499, 1160, 790), ("G77", 7999, 640, 473),
        ("Edge 70 Fusion", 10499, 840, 572), ("iPhone 15", 11299, 904, 616), ("Redmi Pad 2", 4999, 400, 295),
        ("TCL 10 Gen 4", 4199, 336, 248), ("TCL 11 FE", 5199, 416, 307), ("Hisense 43", 4299, 344, 254),
        ("Hisense 50", 5999, 480, 355), ("TCL 50", 6999, 560, 414), ("Hisense 65", 8999, 720, 490),
    ]

    /// The 30 affected products: published today (v8) → new values.
    static let afectados: [String: (anterior: Financiamiento, enganche: Int, pago: Int)] = {
        func c(_ e: Int, _ w: Int) -> Financiamiento { Financiamiento(semanas: 52, enganche: e, pagoSemanal: w, calculado: true) }
        func m(_ s: Int, _ e: Int, _ w: Int) -> Financiamiento { Financiamiento(semanas: s, enganche: e, pagoSemanal: w, calculado: false) }
        return [
            "cel-apple-iphone-15-128-gb": (c(904, 530), 904, 616),
            "cel-honor-600-512-gb": (c(1160, 680), 1160, 790),
            "cel-honor-magic-8-lite-256-gb": (c(680, 398), 680, 463),
            "cel-honor-magic-8-lite-512-gb": (c(800, 469), 800, 545),
            "cel-honor-play-20c-64-gb": (c(304, 178), 304, 225),
            "cel-honor-x6e-128-gb": (c(448, 262), 448, 331),
            "cel-honor-x7d-256-gb": (c(544, 319), 544, 402),
            "cel-honor-x8d-256-gb": (c(608, 356), 608, 449),
            "cel-motorola-edge-70-fusion-256-gb": (c(840, 492), 840, 572),
            "cel-motorola-moto-g17-power-256-gb": (c(520, 305), 520, 384),
            "cel-motorola-moto-g77-256-gb": (c(640, 375), 640, 473),
            "cel-oppo-a6c-128-gb": (c(400, 234), 400, 295),
            "cel-samsung-galaxy-a07-128-gb": (c(272, 159), 272, 201),
            "cel-samsung-galaxy-a17-128-gb": (c(400, 234), 400, 295),
            "cel-samsung-galaxy-a27-128-gb": (c(600, 352), 600, 443),
            "cel-samsung-galaxy-a37-256-gb": (c(760, 445), 760, 518),
            "cel-samsung-galaxy-a57-256-gb": (c(920, 539), 920, 627),
            "cel-tecno-spark-go-3-128-gb": (c(280, 164), 280, 207),
            "cel-tecno-spark-go-3-64-gb": (c(240, 141), 240, 177),
            "cel-xiaomi-redmi-a7-64-gb": (c(240, 141), 240, 177),
            "cel-xiaomi-redmi-a7-pro-128-gb": (c(272, 159), 272, 201),
            "cel-xiaomi-redmi-note-15-256-gb": (c(520, 305), 520, 384),
            "cel-xiaomi-redmi-note-15-pro-256-gb": (c(608, 356), 608, 449),
            "tab-tcl-10-gen4": (m(52, 336, 197), 336, 248),
            "tab-tcl-11-fe": (m(52, 416, 244), 416, 307),
            "tab-xiaomi-redmi-pad-2": (m(52, 400, 234), 400, 295),
            "pan-hisense-43a60sv": (m(26, 215, 319), 344, 254),
            "pan-hisense-50a65nv": (m(26, 300, 445), 480, 355),
            "pan-hisense-65a6nv": (m(26, 450, 667), 720, 490),
            "pan-tcl-50q5k": (m(26, 350, 519), 560, 414),
        ]
    }()

    func testEjemplosObligatorios() {
        for (nombre, contado, enganche, pago) in Self.ejemplos {
            XCTAssertEqual(CalculoComercial.enganche(precioContado: contado), enganche, nombre)
            XCTAssertEqual(CalculoComercial.pagoSemanal(precioContado: contado), pago, nombre)
        }
    }

    func testLimiteDeOchoMil() {
        XCTAssertEqual(CalculoComercial.pagoSemanal(precioContado: 7999), 473)
        XCTAssertEqual(CalculoComercial.pagoSemanal(precioContado: 8000), 473, "$8,000 usa 0.0591")
        XCTAssertEqual(CalculoComercial.pagoSemanal(precioContado: 8001), 436, "Arriba de $8,000 usa 0.0545, sin interpolar")
        XCTAssertEqual(CalculoComercial.enganche(precioContado: 8000), 640)
        XCTAssertEqual(CalculoComercial.enganche(precioContado: 8001), 640)
    }

    /// One centralized formula for the three categories; tablets only by id in "Otros".
    func testCategoriasConFormula() {
        let cel = ProductoComercial(id: "cel-x", categoria: .celulares, marca: "Samsung", modelo: "A07", precioContado: 3399)
        let tab = ProductoComercial(id: "tab-x", categoria: .otros, marca: "TCL", modelo: "10", precioContado: 4199)
        let pan = ProductoComercial(id: "pan-x", categoria: .pantallas, marca: "Hisense", modelo: "43", precioContado: 4299)
        XCTAssertEqual(CalculoComercial.formula(cel), Financiamiento(semanas: 52, enganche: 272, pagoSemanal: 201, calculado: true))
        XCTAssertEqual(CalculoComercial.formula(tab), Financiamiento(semanas: 52, enganche: 336, pagoSemanal: 248, calculado: false))
        XCTAssertEqual(CalculoComercial.formula(pan), Financiamiento(semanas: 52, enganche: 344, pagoSemanal: 254, calculado: false))
        // Motos (125 weeks), bikes (52 weeks) and the other "Otros" items keep their own quotes.
        let moto = ProductoComercial(id: "mot-x", categoria: .motos, marca: "BDS", modelo: "Thunder", precioContado: 23999,
                                     semanasManual: 125, engancheManual: 810, pagoSemanalManual: 463)
        let bici = ProductoComercial(id: "bic-x", categoria: .bicis, marca: "Kiwo", modelo: "SH801", precioContado: 6999,
                                     semanasManual: 52, engancheManual: 800, pagoSemanalManual: 409)
        let contado = ProductoComercial(id: "otr-x", categoria: .otros, marca: "Oster", modelo: "Licuadora", precioContado: 699)
        for p in [moto, bici, contado] {
            XCTAssertFalse(p.formulaAutomatica, p.id)
            XCTAssertNil(CalculoComercial.formula(p), p.id)
            XCTAssertFalse(CalculoComercial.formulaDesactualizada(p), p.id)
            var cambiado = p
            cambiado.precioContado += 500
            XCTAssertFalse(CalculoComercial.debeRecalcular(cambiado, anterior: p), p.id)
        }
        XCTAssertEqual(CalculoComercial.financiamiento(moto)?.semanas, 125)
        XCTAssertEqual(CalculoComercial.financiamiento(bici)?.semanas, 52)
        XCTAssertNil(CalculoComercial.financiamiento(contado), "Los de contado no ganan financiamiento")
        XCTAssertTrue(contado.soloContado)
    }

    func testValidacion() {
        var cel = ProductoComercial(id: "cel-x", categoria: .celulares, marca: "Samsung", modelo: "A07", precioContado: 3399)
        XCTAssertEqual(ValidacionComercial.errores(cel), [], "Sin cotización guardada: fórmula anterior")
        CalculoComercial.aplicarFormula(&cel)
        XCTAssertEqual(ValidacionComercial.errores(cel), [])
        cel.pagoSemanalManual = 159
        XCTAssertEqual(ValidacionComercial.errores(cel), [], "La fórmula anterior sigue siendo válida (lo que ya está publicado)")
        cel.pagoSemanalManual = 200
        XCTAssertFalse(ValidacionComercial.errores(cel).isEmpty)
        cel.pagoSemanalManual = nil
        XCTAssertFalse(ValidacionComercial.errores(cel).isEmpty, "Cotización incompleta")
        var tv = ProductoComercial(id: "pan-x", categoria: .pantallas, marca: "Hisense", modelo: "43", precioContado: 4299,
                                   semanasManual: 26, engancheManual: 215, pagoSemanalManual: 319)
        XCTAssertEqual(ValidacionComercial.errores(tv), [], "Las pantallas conservan su cotización hasta actualizarla")
        tv.engancheManual = 4299
        XCTAssertFalse(ValidacionComercial.errores(tv).isEmpty)
    }

    func testTarjetaPublicaSinPlazoEnCelularesYTablets() throws {
        ReglasPublicadas.admiteTablets = true
        let ajustes = AjustesCatalogo()
        let casos: [(ProductoComercial, Bool)] = [
            (ProductoComercial(id: "cel-x", categoria: .celulares, marca: "Samsung", modelo: "A07", precioContado: 3399), false),
            (ProductoComercial(id: "tab-x", categoria: .otros, marca: "TCL", modelo: "10", precioContado: 4199,
                               semanasManual: 52, engancheManual: 336, pagoSemanalManual: 248), false),
            (ProductoComercial(id: "pan-x", categoria: .pantallas, marca: "Hisense", modelo: "43", precioContado: 4299,
                               semanasManual: 52, engancheManual: 344, pagoSemanalManual: 254), true),
            (ProductoComercial(id: "mot-x", categoria: .motos, marca: "BDS", modelo: "Thunder", precioContado: 23999,
                               semanasManual: 125, engancheManual: 810, pagoSemanalManual: 463), true),
        ]
        for (p, plazo) in casos {
            XCTAssertEqual(try XCTUnwrap(PublicacionComercial.publico(p, ajustes: ajustes), p.id).muestraPlazo, plazo, p.id)
        }
    }

    // MARK: Store

    private func store() -> CatalogoComercialStore {
        var t = 1000.0
        return CatalogoComercialStore(fuente: FuenteLocalCatalogo(archivo: nil), autorizado: { true }, autor: { ("uid1", "Admin") }, reloj: { t += 1; return t })
    }

    /// The 45 products as published today (v8): pantallas at 26 weeks, motos at 125, bike at 52.
    private func storeComoProduccion() async throws -> CatalogoComercialStore {
        let s = store()
        await s.cargar()
        try await s.importar(s.planImportacion(RecursosCatalogoReal.paquete()), reemplazarConflictos: false)
        try await s.importar(s.planImportacion(RecursosCatalogoReal.paquete(RecursosCatalogoReal.alta14)), reemplazarConflictos: false)
        for p in s.productos where p.plazoPendiente {
            var x = p
            x.semanasManual = p.categoria == .pantallas ? 26 : p.categoria == .motos ? 125 : 52
            try await s.guardar(x)
        }
        try await s.confirmar(s.porConfirmar.map(\.id))
        ReglasPublicadas.admiteTablets = true
        try await s.publicar()
        XCTAssertEqual(s.estado.publicados.count, 45)
        for (id, valores) in Self.afectados {
            XCTAssertEqual(s.estado.publicados[id]?.financiamiento, valores.anterior, "Como en producción: \(id)")
        }
        return s
    }

    /// No migration on load; the update lists old → new, writes drafts only, and publishing is
    /// a separate step that the current rules block for cell phones until they are updated.
    func testActualizacionIncrementalDeLos30() async throws {
        let s = try await storeComoProduccion()
        let antes = s.estado.publicados
        let version = try XCTUnwrap(s.estado.meta?.version)
        let historial = s.estado.historial.count
        XCTAssertTrue(s.diferencia.vacia, "Cargar no migra nada")

        let lista = s.actualizacionFormulas
        XCTAssertEqual(Set(lista.map(\.id)), Set(Self.afectados.keys))
        for c in lista {
            let esperado = try XCTUnwrap(Self.afectados[c.id])
            XCTAssertEqual(c.antes, esperado.anterior, c.id)
            XCTAssertEqual(c.despues, Financiamiento(semanas: 52, enganche: esperado.enganche, pagoSemanal: esperado.pago,
                                                     calculado: c.producto.categoria == .celulares), c.id)
        }
        XCTAssertEqual(s.estado.historial.count, historial, "La vista previa no escribe")

        let n = try await s.aplicarFormulas(lista.map(\.id))
        XCTAssertEqual(n, 30)
        XCTAssertEqual(s.estado.borradores.count, 45, "Sin duplicados ni bajas")
        XCTAssertEqual(s.estado.historial.count, historial + 30)
        XCTAssertTrue(s.estado.historial.suffix(30).allSatisfy { $0.accion == .edicion })
        XCTAssertEqual(s.estado.publicados, antes, "Actualizar no publica")
        XCTAssertEqual(s.estado.meta?.version, version)
        // Switch off: tablets and TVs are ready; the 23 cell phones are held back (blocked withdrawal).
        XCTAssertEqual(Set(s.diferencia.cambios.map(\.id)), Set(Self.afectados.keys.filter { !$0.hasPrefix("cel-") }))
        XCTAssertEqual(s.diferencia.bajas.count, 23)
        XCTAssertTrue(s.actualizacionFormulas.isEmpty)
        let repetidos = try await s.aplicarFormulas(lista.map(\.id))
        XCTAssertEqual(repetidos, 0, "Idempotente")

        // Current rules: cell phones only with the previous formula → blocked, nothing written.
        XCTAssertEqual(Set(s.retirosNoIntencionales.map(\.id)), Set(Self.afectados.keys.filter { $0.hasPrefix("cel-") }))
        do {
            try await s.publicar()
            XCTFail("Las reglas vigentes rechazarían los celulares")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("fórmula nueva"), error.localizedDescription)
        }
        XCTAssertEqual(s.estado.publicados, antes)
        XCTAssertEqual(s.estado.meta?.version, version)

        // Once the authorized rules are published and the switch is on, the atomic publication goes out.
        ReglasPublicadas.admiteFormulaEscalonada = true
        XCTAssertEqual(s.diferencia.cambios.count, 30)
        XCTAssertTrue(s.diferencia.bajas.isEmpty)
        try await s.publicar()
        XCTAssertEqual(s.estado.publicados.count, 45)
        XCTAssertEqual(s.estado.meta?.version, version + 1)
        XCTAssertEqual(s.estado.meta?.publicacionId, s.estado.historial.last?.id)
        for (id, publicado) in s.estado.publicados {
            if let esperado = Self.afectados[id] {
                XCTAssertEqual(publicado.financiamiento, Financiamiento(semanas: 52, enganche: esperado.enganche, pagoSemanal: esperado.pago,
                                                                        calculado: publicado.categoria == .celulares), id)
                var sinFinanciamiento = publicado
                var anterior = try XCTUnwrap(antes[id])
                sinFinanciamiento.financiamiento = nil
                anterior.financiamiento = nil
                XCTAssertEqual(sinFinanciamiento, anterior, "Solo cambia el financiamiento: \(id)")
            } else {
                XCTAssertEqual(publicado, antes[id], "Motos, bicis y artículos de contado intactos: \(id)")
            }
        }
        // Published values are never recalculated afterwards (old formula included).
        XCTAssertTrue(s.diferencia.vacia)
        let registros = s.estado.historial.count
        for p in s.productos { try await s.guardar(p) }
        XCTAssertEqual(s.estado.historial.count, registros, "Guardar sin cambios no escribe ni recalcula")
        await s.cargar()
        XCTAssertTrue(s.diferencia.vacia)
    }

    func testDeshacerCambiosNoPublicados() async throws {
        let s = try await storeComoProduccion()
        let antes = s.estado.publicados
        try await s.aplicarFormulas(s.actualizacionFormulas.map(\.id))
        XCTAssertEqual(s.formulasSinPublicar.count, 30)
        let deshechos = try await s.deshacerFormulasSinPublicar()
        XCTAssertEqual(deshechos, 30)
        XCTAssertTrue(s.diferencia.vacia, "Los borradores vuelven a lo publicado")
        XCTAssertTrue(s.formulasSinPublicar.isEmpty)
        XCTAssertTrue(s.retirosNoIntencionales.isEmpty)
        XCTAssertEqual(s.estado.publicados, antes)
        XCTAssertEqual(s.actualizacionFormulas.count, 30, "Se puede volver a preparar la actualización")
    }

    /// Changing the cash price (offers included) recalculates; anything else keeps the quote.
    func testRecalculoAlCambiarPrecioUOferta() async throws {
        let s = try await storeComoProduccion()
        ReglasPublicadas.admiteFormulaEscalonada = true

        var a07 = try XCTUnwrap(s.producto("cel-samsung-galaxy-a07-128-gb"))
        XCTAssertTrue(CalculoComercial.debeRecalcular({ var x = a07; x.precioContado = 3199; return x }(), anterior: a07))
        a07.precioContado = 3199
        a07.oferta = Oferta(activa: true, precioAnterior: 3499)
        try await s.guardar(a07)
        XCTAssertEqual(CalculoComercial.financiamiento(try XCTUnwrap(s.producto(a07.id))),
                       Financiamiento(semanas: 52, enganche: 256, pagoSemanal: 189, calculado: true))
        XCTAssertEqual(s.estado.historial.last?.cambios.map(\.campo), ["Precio de contado", "Semanas", "Enganche", "Pago semanal"])

        // Availability or visibility changes do not migrate a cell phone silently.
        try await s.cambiarDisponibilidad("cel-honor-x6e-128-gb", a: .pocasPiezas)
        XCTAssertEqual(CalculoComercial.financiamiento(try XCTUnwrap(s.producto("cel-honor-x6e-128-gb")))?.pagoSemanal, 262)
        try await s.alternarOferta("cel-apple-iphone-15-128-gb")
        XCTAssertEqual(CalculoComercial.financiamiento(try XCTUnwrap(s.producto("cel-apple-iphone-15-128-gb")))?.pagoSemanal, 530,
                       "Apagar la oferta sin cambiar el contado no recalcula")

        var tablet = try XCTUnwrap(s.producto("tab-tcl-11-fe"))
        tablet.oferta = Oferta()
        tablet.precioContado = 8001
        try await s.guardar(tablet)
        XCTAssertEqual(CalculoComercial.financiamiento(try XCTUnwrap(s.producto(tablet.id))),
                       Financiamiento(semanas: 52, enganche: 640, pagoSemanal: 436, calculado: false))

        var tv = try XCTUnwrap(s.producto("pan-hisense-65a6nv"))
        tv.precioContado = 8000
        try await s.guardar(tv)
        XCTAssertEqual(CalculoComercial.financiamiento(try XCTUnwrap(s.producto(tv.id))),
                       Financiamiento(semanas: 52, enganche: 640, pagoSemanal: 473, calculado: false), "Pantallas pasan a 52 semanas")

        var moto = try XCTUnwrap(s.producto("mot-bds-thunder-190"))
        let cotizacionMoto = CalculoComercial.financiamiento(moto)
        moto.precioContado = 22999
        try await s.guardar(moto)
        XCTAssertEqual(CalculoComercial.financiamiento(try XCTUnwrap(s.producto(moto.id))), cotizacionMoto, "Motos sin cambio de fórmula")
        XCTAssertEqual(cotizacionMoto?.semanas, 125)

        try await s.publicar()
        XCTAssertEqual(s.estado.publicados.count, 45)
        XCTAssertEqual(s.estado.publicados[tv.id]?.financiamiento?.semanas, 52)
    }

    /// Packages with the previous or the current formula are accepted; any other value is not.
    func testImportadorAceptaAmbasFormulas() {
        func archivo(_ pago: Int) -> Data {
            Data(#"""
            {"meta":{"esquema":1,"version":1,"publicado":0,"totalProductos":1},"productos":{
              "cel-x":{"id":"cel-x","categoria":"celulares","marca":"Samsung","modelo":"A07","nombre":"Samsung A07","descripcion":"","precioContado":3399,
                       "financiamiento":{"semanas":52,"enganche":272,"pagoSemanal":\#(pago),"calculado":true},"disponibilidad":"disponible","imagenURL":"","orden":1}
            }}
            """#.utf8)
        }
        let nueva = ImportadorCatalogo.convertir(catalogo: archivo(201), cotizaciones: nil, origen: "prueba")
        XCTAssertEqual(nueva.errores, [])
        XCTAssertEqual(nueva.productos.first?.pagoSemanalManual, 201)
        let previa = ImportadorCatalogo.convertir(catalogo: archivo(159), cotizaciones: nil, origen: "prueba")
        XCTAssertEqual(previa.errores, [])
        XCTAssertNil(previa.productos.first?.pagoSemanalManual, "Se conserva como antes de la actualización")
        XCTAssertEqual(previa.productos.first.flatMap(CalculoComercial.financiamiento)?.pagoSemanal, 159)
        XCTAssertFalse(ImportadorCatalogo.convertir(catalogo: archivo(200), cotizaciones: nil, origen: "prueba").errores.isEmpty)
    }
}
