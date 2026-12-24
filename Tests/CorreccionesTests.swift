import XCTest
@testable import CentroDeDatos

/// One test (or more) per issue found in the code review, reproducing it before the fix.
final class CorreccionesTests: XCTestCase {
    private func cliente(_ id: String, _ campos: [String: JSON] = [:]) -> Cliente {
        var raw: [String: JSON] = ["id": .string(id), "nombre": .string("C" + id), "categoria": "prospectos"]
        raw.merge(campos) { $1 }
        return Cliente(raw: raw)
    }

    // MARK: 1. Active-client flow saved over a stale copy

    func testAltaActivoNoBorraNiRevierteCambiosDeOtros() {
        let inicial = [cliente("a", ["tel": "1111111111"]), cliente("b"), cliente("p", ["refDeId": "x"])]
        // While the questions were open: someone created "n" and changed a's phone.
        var actual = inicial
        actual[0].tel = "9999999999"
        actual.append(cliente("n"))
        // The flow disabled "b", removed "p" and created "nuevo".
        var final = inicial
        final[1]["inhabilitado"] = true
        final.remove(at: 2)
        final.append(cliente("nuevo", ["categoria": "activos"]))

        let resultado = Rebase.aplicar(inicial: inicial, final: final, sobre: actual)
        XCTAssertEqual(resultado.map(\.id), ["a", "b", "n", "nuevo"])
        XCTAssertEqual(resultado[0].tel, "9999999999", "the other user's edit is kept")
        XCTAssertEqual(resultado[1]["inhabilitado"], .bool(true))
    }

    func testAltaActivoSoloCambiaLosCamposQueToco() {
        let inicial = [cliente("a", ["tel": "1", "notas": "x"])]
        var actual = inicial
        actual[0]["notas"] = "editada"
        var final = inicial
        final[0].tel = "2"
        let resultado = Rebase.aplicar(inicial: inicial, final: final, sobre: actual)
        XCTAssertEqual(resultado[0].tel, "2")
        XCTAssertEqual(resultado[0]["notas"], .string("editada"))
    }

    func testAltaActivoNoResucitaRegistrosBorradosPorOtros() {
        let inicial = [cliente("a"), cliente("b")]
        let actual = [cliente("a")]
        var final = inicial
        final[1].tel = "5"
        XCTAssertEqual(Rebase.aplicar(inicial: inicial, final: final, sobre: actual).map(\.id), ["a"])
    }

    // MARK: 2 and 3. Catalogue writes replacing the whole node

    func testModeloDeMarcaNoBorraOtrasMarcas() throws {
        let servidor: JSON = .object(["Samsung": .array(["A15"]), "Motorola": .array(["G24"])])
        let nuevo = try Catalogo.aplicar(.agregar("A25"), marca: "Samsung", en: servidor)
        XCTAssertEqual(nuevo["Motorola"]?.list, ["G24"])
        XCTAssertEqual(nuevo["Samsung"]?.list, ["A15", "A25"])
    }

    func testModeloDeMarcaSobreNodoVacioOLista() throws {
        XCTAssertEqual(try Catalogo.aplicar(.agregar("A15"), marca: "Samsung", en: .null), .object(["Samsung": .array(["A15"])]))
        // A legacy flat list (before brands) becomes the brand map.
        XCTAssertEqual(try Catalogo.aplicar(.agregar("A15"), marca: "Samsung", en: .array(["viejo"])), .object(["Samsung": .array(["A15"])]))
    }

    func testEliminarUltimoModeloQuitaLaMarca() throws {
        let nuevo = try Catalogo.aplicar(.eliminar("a15"), marca: "Samsung", en: .object(["Samsung": .array(["A15"]), "LG": .array(["X"])]))
        XCTAssertEqual(nuevo, .object(["LG": .array(["X"])]))
    }

    func testCambiosDeProductoSobreLaListaDelServidor() throws {
        // Someone else added "Casco" after this device loaded the list.
        let servidor: [JSON] = [.object(["nombre": "Funda", "precio": 100]), .object(["nombre": "Casco", "precio": 300])]
        let sinFunda = try Catalogo.aplicar(.eliminar("Funda"), a: servidor)
        XCTAssertEqual(sinFunda.map(Catalogo.nombre), ["Casco"])
        let precio = try Catalogo.aplicar(.reemplazar("Funda", por: .object(["nombre": "Funda", "precio": 120])), a: servidor)
        XCTAssertEqual(precio.map(Catalogo.nombre), ["Funda", "Casco"])
        XCTAssertEqual(precio[0]["precio"]?.number, 120)
        XCTAssertThrowsError(try Catalogo.aplicar(.agregar("casco"), a: servidor))
        XCTAssertThrowsError(try Catalogo.aplicar(.reemplazar("Mica", por: "Mica"), a: servidor))
        XCTAssertThrowsError(try Catalogo.aplicar(.reemplazar("Funda", por: .object(["nombre": "Casco"])), a: servidor))
    }

    // MARK: 4. References paired with prospects by position

    private let titular = "t"
    private func referencia(_ id: String, _ nombre: String, _ tel: String, origen: String? = nil) -> Cliente {
        var c = cliente(id, ["nombre": .string(nombre), "tel": .string(tel), "refDeId": .string(titular)])
        if let origen { c.origen = origen }
        return c
    }

    @MainActor func testReferenciasSinCambioNoTocanProspectoVinculadoAMano() {
        let refs = [Referencia(nombre: "Ana", tel: "1111111111"), Referencia(nombre: "Beto", tel: "2222222222")]
        let original = [
            cliente(titular, ["categoria": "activos"]),
            referencia("manual", "Carla", "3333333333", origen: "Manual"),
            referencia("ra", "Ana", "1111111111"),
            referencia("rb", "Beto", "2222222222"),
        ]
        var lista = original
        AltaActivo.sincronizarReferencias(de: titular, anteriores: refs, refs: refs, titular: "T", asesor: "", en: &lista)
        XCTAssertEqual(lista.map(\.raw), original.map(\.raw))
    }

    @MainActor func testReferenciaEditadaActualizaSuPropioProspecto() {
        var lista = [
            cliente(titular, ["categoria": "activos"]),
            referencia("manual", "Carla", "3333333333", origen: "Manual"),
            referencia("ra", "Ana", "1111111111"),
            referencia("rb", "Beto", "2222222222"),
        ]
        AltaActivo.sincronizarReferencias(
            de: titular,
            anteriores: [Referencia(nombre: "Ana", tel: "1111111111"), Referencia(nombre: "Beto", tel: "2222222222")],
            refs: [Referencia(nombre: "Ana", tel: "1111111111"), Referencia(nombre: "Beatriz", tel: "4444444444")],
            titular: "T", asesor: "", en: &lista)
        XCTAssertEqual(lista.map(\.id), [titular, "manual", "ra", "rb"])
        XCTAssertEqual(lista[1].nombre, "Carla")
        XCTAssertEqual(lista[3].nombre, "Beatriz")
        XCTAssertEqual(lista[3].tel, "4444444444")
    }

    @MainActor func testReferenciaQuitadaSoloBorraSuProspecto() {
        var lista = [
            cliente(titular, ["categoria": "activos"]),
            referencia("manual", "Carla", "3333333333", origen: "Manual"),
            referencia("ra", "Ana", "1111111111"),
            referencia("rb", "Beto", "2222222222"),
        ]
        AltaActivo.sincronizarReferencias(
            de: titular,
            anteriores: [Referencia(nombre: "Ana", tel: "1111111111"), Referencia(nombre: "Beto", tel: "2222222222")],
            refs: [Referencia(nombre: "Beto", tel: "2222222222")],
            titular: "T", asesor: "", en: &lista)
        XCTAssertEqual(lista.map(\.id), [titular, "manual", "rb"])
    }

    @MainActor func testReferenciaNuevaCreaProspecto() {
        var lista = [cliente(titular, ["categoria": "activos"]), referencia("ra", "Ana", "1111111111")]
        AltaActivo.sincronizarReferencias(
            de: titular,
            anteriores: [Referencia(nombre: "Ana", tel: "1111111111")],
            refs: [Referencia(nombre: "Ana", tel: "1111111111"), Referencia(nombre: "Beto", tel: "2222222222")],
            titular: "T", asesor: "Luis", en: &lista)
        XCTAssertEqual(lista.count, 3)
        XCTAssertEqual(lista[2].nombre, "Beto")
        XCTAssertEqual(lista[2].refDeId, titular)
    }

    // MARK: 5. Records without an id deleted on save

    func testRegistroSinIdNoSeBorra() {
        let diff = Diferencias(tabla: "ca_clientes", base: ["a": ["id": "a", "nombre": "A"]], claves: ["a": "0"], revisiones: ["a": 1])
        let filas: [[String: JSON]] = [["id": "a", "nombre": "A"], ["nombre": "Sin id"], ["id": "", "nombre": "Vacío"]]
        let (cambios, updates) = diff.calcular(filas)
        XCTAssertTrue(cambios.isEmpty)
        XCTAssertTrue(updates.isEmpty)
    }

    func testRegistroSinIdEnLaBaseNoSeBorra() {
        // Even if an empty id reached the base, it is never turned into a delete.
        let diff = Diferencias(tabla: "ca_clientes", base: ["": ["nombre": "Sin id"]], claves: ["": "7"], revisiones: [:])
        let (cambios, updates) = diff.calcular([])
        XCTAssertTrue(cambios.isEmpty)
        XCTAssertNil(updates["ca_clientes/7"])
    }

    // MARK: 6. Face ID credentials used by another user's session

    private func almacen() -> UserDefaults {
        let nombre = "pruebas.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: nombre)!
        d.removePersistentDomain(forName: nombre)
        return d
    }

    func testFaceIDSoloParaSuUsuario() {
        let d = almacen()
        DuenoBiometria.guardar("Ana", d)
        XCTAssertTrue(DuenoBiometria.puedeUsar("ana", d))
        XCTAssertFalse(DuenoBiometria.puedeUsar("beto", d))
        XCTAssertFalse(DuenoBiometria.puedeUsar(nil, d))
        DuenoBiometria.guardar(nil, d)
        // Saved before this check existed: confirmed against the Keychain on use.
        XCTAssertTrue(DuenoBiometria.puedeUsar("beto", d))
    }

    func testOtroUsuarioNoReemplazaLasCredencialesSinPreguntar() {
        let d = almacen()
        DuenoBiometria.guardar("ana", d)
        XCTAssertEqual(DuenoBiometria.accionTrasIniciarSesion(usuario: "ana", faceIDActivo: true, preguntado: true, disponible: true, d), .actualizar)
        XCTAssertEqual(DuenoBiometria.accionTrasIniciarSesion(usuario: "beto", faceIDActivo: true, preguntado: true, disponible: true, d), .ofrecer)
        XCTAssertEqual(DuenoBiometria.accionTrasIniciarSesion(usuario: "beto", faceIDActivo: false, preguntado: true, disponible: true, d), .nada)
        XCTAssertEqual(DuenoBiometria.accionTrasIniciarSesion(usuario: "beto", faceIDActivo: false, preguntado: false, disponible: true, d), .ofrecer)
        XCTAssertEqual(DuenoBiometria.accionTrasIniciarSesion(usuario: "ana", faceIDActivo: true, preguntado: true, disponible: false, d), .nada)
    }

    // MARK: 7. PIN attempts reset by reopening the app

    func testIntentosDePinPersistenYCierranSesion() {
        let d = almacen()
        let ahora = Date(timeIntervalSince1970: 1_000_000)
        var intentos = IntentosPin(usuarioId: "u1", almacen: d)
        for n in 1...4 { XCTAssertEqual(intentos.registrar(correcto: false, ahora: ahora), .incorrecto(restantes: 5 - n)) }
        // "Reopening the app": a new value reads the same counter.
        intentos = IntentosPin(usuarioId: "u1", almacen: d)
        XCTAssertEqual(intentos.fallos, 4)
        XCTAssertEqual(intentos.registrar(correcto: false, ahora: ahora), .bloqueado(hasta: ahora.addingTimeInterval(IntentosPin.espera)))
        XCTAssertNotNil(IntentosPin(usuarioId: "u1", almacen: d).bloqueadoHasta(ahora))
        XCTAssertNil(IntentosPin(usuarioId: "u1", almacen: d).bloqueadoHasta(ahora.addingTimeInterval(IntentosPin.espera + 1)))
        XCTAssertNil(IntentosPin(usuarioId: "otro", almacen: d).bloqueadoHasta(ahora))
        let despues = ahora.addingTimeInterval(IntentosPin.espera + 1)
        for _ in 6...9 { _ = intentos.registrar(correcto: false, ahora: despues) }
        XCTAssertEqual(intentos.registrar(correcto: false, ahora: despues), .cerrarSesion)
        XCTAssertEqual(intentos.fallos, 0)
    }

    func testPinCorrectoReiniciaLosIntentos() {
        let d = almacen()
        let intentos = IntentosPin(usuarioId: "u1", almacen: d)
        _ = intentos.registrar(correcto: false)
        _ = intentos.registrar(correcto: false)
        XCTAssertEqual(intentos.registrar(correcto: true), .correcto)
        XCTAssertEqual(intentos.fallos, 0)
    }

    // MARK: 8. Saving offline blocked the app forever

    func testEsperaNoSeQuedaBloqueada() async {
        let lenta = Task<Void, Error> { try await Task.sleep(for: .seconds(30)) }
        let inicio = Date()
        let terminoLenta = await Espera.termina(lenta, antesDe: .milliseconds(200))
        XCTAssertFalse(terminoLenta)
        XCTAssertLessThan(Date().timeIntervalSince(inicio), 5)
        lenta.cancel()

        let rapida = Task<Void, Error> {}
        let terminoRapida = await Espera.termina(rapida, antesDe: .seconds(5))
        XCTAssertTrue(terminoRapida)

        struct Fallo: Error {}
        let fallida = Task<Void, Error> { throw Fallo() }
        let terminoFallida = await Espera.termina(fallida, antesDe: .seconds(5))
        XCTAssertTrue(terminoFallida, "an error is an answer too")
    }

    // MARK: 13. Crash on huge numbers

    func testNumerosEnormesNoTruenan() {
        XCTAssertNil(JSON.number(1e300).int)
        XCTAssertNil(JSON.number(.nan).int)
        XCTAssertNil(JSON.number(.infinity).int)
        XCTAssertNil(JSON.string("99999999999999999999999").int)
        XCTAssertEqual(JSON.number(3.9).int, 3)
        XCTAssertEqual(JSON.string("12").int, 12)
        XCTAssertEqual(Formato.macropesos(150), "150")
        XCTAssertEqual(Formato.macropesos(150.5), "150.5")
        XCTAssertEqual(Formato.macropesos(1e20), "1e+20")
        let c = Cliente(raw: ["id": "a", "fechaCompra": "2026-01-01", "semanas": "999999999999999999"])
        XCTAssertNil(c.fechaFin)
        XCTAssertNotNil(Cliente(raw: ["id": "a", "fechaCompra": "2026-01-01", "semanas": "52"]).fechaFin)
    }

    // MARK: 14. Formulas in the exported contacts

    func testCSVNoEjecutaFormulas() {
        XCTAssertEqual(Formato.celdaCSV("=HYPERLINK(\"x\")"), "\"'=HYPERLINK(\"\"x\"\")\"")
        XCTAssertEqual(Formato.celdaCSV("+52"), "\"'+52\"")
        XCTAssertEqual(Formato.celdaCSV("-1"), "\"'-1\"")
        XCTAssertEqual(Formato.celdaCSV("@SUM"), "\"'@SUM\"")
        XCTAssertEqual(Formato.celdaCSV("Ana"), "\"Ana\"")
        XCTAssertEqual(Formato.celdaCSV("5512345678"), "\"5512345678\"")
        let csv = Envios.csv([Cliente(raw: ["id": "a", "nombre": "=cmd", "tel": "5512345678"])])
        XCTAssertTrue(csv.contains("\"'=cmd\""))
    }
}
