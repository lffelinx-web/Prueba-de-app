import XCTest
@testable import CentroDeDatos

final class CalculoComercialTests: XCTestCase {
    /// The validated table: price → down payment, weekly payment.
    func testTablaValidada() {
        let tabla: [(Int, Int, Int)] = [
            (3399, 272, 159),
            (4999, 400, 234),
            (9499, 760, 445),
            (10499, 840, 492),
            (11299, 904, 530),
        ]
        for (precio, enganche, pago) in tabla {
            XCTAssertEqual(CalculoComercial.enganche(precioContado: precio), enganche, "enganche de \(precio)")
            XCTAssertEqual(CalculoComercial.pagoSemanal(precioContado: precio), pago, "pago semanal de \(precio)")
        }
    }

    func testCoincideConLaFormulaDecimal() {
        for precio in stride(from: 100, through: 60_000, by: 37) {
            XCTAssertEqual(CalculoComercial.enganche(precioContado: precio), Int((Double(precio) * 0.08).rounded()), "\(precio)")
            XCTAssertEqual(CalculoComercial.pagoSemanal(precioContado: precio), Int((Double(precio) * 0.046875).rounded()), "\(precio)")
        }
    }

    func testRedondeoDeMedios() {
        // 1,000 × 0.046875 = 46.875 → 47; 32 × 0.046875 = 1.5 → 2; 25 × 0.08 = 2.0 → 2; 1,250 × 0.08 = 100 → 100.
        XCTAssertEqual(CalculoComercial.pagoSemanal(precioContado: 1000), 47)
        XCTAssertEqual(CalculoComercial.pagoSemanal(precioContado: 32), 2)
        XCTAssertEqual(CalculoComercial.enganche(precioContado: 25), 2)
        XCTAssertEqual(CalculoComercial.enganche(precioContado: 1250), 100)
        XCTAssertEqual(CalculoComercial.enganche(precioContado: 0), 0)
        XCTAssertEqual(CalculoComercial.pagoSemanal(precioContado: -5), 0)
    }

    func testFinanciamientoSoloAutomaticoEnCelulares() {
        let cel = ProductoComercial(id: "a", categoria: .celulares, marca: "Apple", modelo: "iPhone 13", precioContado: 10499,
                                    semanasManual: 10, engancheManual: 1, pagoSemanalManual: 1)
        XCTAssertEqual(CalculoComercial.financiamiento(cel), Financiamiento(semanas: 52, enganche: 840, pagoSemanal: 492, calculado: true))

        var tv = ProductoComercial(id: "b", categoria: .pantallas, marca: "Hisense", modelo: "43", precioContado: 5999)
        XCTAssertNil(CalculoComercial.financiamiento(tv), "Sin captura manual no hay financiamiento")
        tv.semanasManual = 52
        tv.engancheManual = 600
        tv.pagoSemanalManual = 290
        XCTAssertEqual(CalculoComercial.financiamiento(tv), Financiamiento(semanas: 52, enganche: 600, pagoSemanal: 290, calculado: false))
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
        let a = ProductoComercial(id: "a", categoria: .celulares, marca: "Samsung", modelo: "A06", precioContado: 3399)
        let b = ProductoComercial(id: "b", categoria: .bicis, marca: "Benotto", modelo: "R26", precioContado: 3899)
        let c = ProductoComercial(id: "c", categoria: .otros, marca: "", modelo: "Bocina", precioContado: 899)
        let publicado = PublicacionComercial.catalogo([a, b], ajustes: AjustesCatalogo())
        var a2 = a
        a2.precioContado = 3199
        let propuesto = PublicacionComercial.catalogo([a2, c], ajustes: AjustesCatalogo())
        let d = DiferenciaPublicacion.calcular(publicado: publicado, propuesto: propuesto)
        XCTAssertEqual(d.altas.map(\.id), ["c"])
        XCTAssertEqual(d.bajas.map(\.id), ["b"])
        XCTAssertEqual(d.cambios.map(\.id), ["a"])
        XCTAssertTrue(d.cambios[0].campos.contains { $0.campo == "Precio de contado" && $0.antes == "$3,399" && $0.despues == "$3,199" })
        XCTAssertTrue(d.cambios[0].campos.contains { $0.campo == "Financiamiento" })
        XCTAssertTrue(DiferenciaPublicacion.calcular(publicado: propuesto, propuesto: propuesto).vacia)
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
        XCTAssertEqual(s.estado.publicados[guardado.id]?.financiamiento?.pagoSemanal, 159)
        XCTAssertTrue(s.diferencia.vacia)
        XCTAssertEqual(s.estadoWeb(guardado), .publicado)

        var editado = guardado
        editado.precioContado = 3199
        try await s.guardar(editado)
        let entrada = try XCTUnwrap(s.estado.historial.last)
        XCTAssertEqual(entrada.accion, .edicion)
        XCTAssertEqual(entrada.cambios, [CambioCampo(campo: "Precio de contado", antes: "$3,399", despues: "$3,199")])
        XCTAssertEqual(entrada.autorNombre, "Admin")
        XCTAssertEqual(s.estadoWeb(editado), .pendiente)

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

    func testBusquedaYFiltros() async throws {
        let s = store(inicial: DatosPruebaCatalogo.estado())
        await s.cargar()
        XCTAssertEqual(s.filtrar(categoria: nil, marca: nil, busqueda: "iphone").count, 2)
        XCTAssertEqual(s.filtrar(categoria: .celulares, marca: "Apple", busqueda: "").count, 2)
        XCTAssertEqual(s.filtrar(categoria: nil, marca: nil, busqueda: "montana").count, 1, "Sin acentos")
        XCTAssertEqual(s.filtrar(categoria: .pantallas, marca: nil, busqueda: "").count, 1)
        XCTAssertEqual(s.marcas(de: .celulares), ["Apple", "Motorola", "Samsung", "Xiaomi"])
    }

    func testDatosDePruebaValidos() {
        let e = DatosPruebaCatalogo.estado()
        for p in e.borradores.values { XCTAssertEqual(ValidacionComercial.errores(p), [], p.id) }
        XCTAssertFalse(DiferenciaPublicacion.calcular(publicado: e.publicados, propuesto: PublicacionComercial.catalogo(Array(e.borradores.values), ajustes: e.ajustes)).vacia)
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
