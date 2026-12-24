import Foundation

/// Failed PIN attempts, kept on the device per user so closing and reopening the app does not
/// reset them. Five failures lock the keypad for five minutes; ten in a row close the session,
/// so the password is needed again.
struct IntentosPin {
    static let porBloqueo = 5
    static let paraCerrarSesion = 10
    static let espera: TimeInterval = 5 * 60

    enum Resultado: Equatable {
        case correcto
        case incorrecto(restantes: Int)
        case bloqueado(hasta: Date)
        case cerrarSesion
    }

    let usuarioId: String
    var almacen: UserDefaults = .standard

    private var claveFallos: String { "pin.fallos." + usuarioId }
    private var claveBloqueo: String { "pin.bloqueadoHasta." + usuarioId }

    var fallos: Int { almacen.integer(forKey: claveFallos) }

    func bloqueadoHasta(_ ahora: Date = Date()) -> Date? {
        let hasta = almacen.double(forKey: claveBloqueo)
        return hasta > ahora.timeIntervalSince1970 ? Date(timeIntervalSince1970: hasta) : nil
    }

    func registrar(correcto: Bool, ahora: Date = Date()) -> Resultado {
        if correcto {
            reiniciar()
            return .correcto
        }
        let total = fallos + 1
        almacen.set(total, forKey: claveFallos)
        if total >= IntentosPin.paraCerrarSesion {
            reiniciar()
            return .cerrarSesion
        }
        if total % IntentosPin.porBloqueo == 0 {
            let hasta = ahora.addingTimeInterval(IntentosPin.espera)
            almacen.set(hasta.timeIntervalSince1970, forKey: claveBloqueo)
            return .bloqueado(hasta: hasta)
        }
        return .incorrecto(restantes: IntentosPin.porBloqueo - total % IntentosPin.porBloqueo)
    }

    func reiniciar() {
        almacen.removeObject(forKey: claveFallos)
        almacen.removeObject(forKey: claveBloqueo)
    }
}

/// Which user the Face ID credentials on this device belong to. Face ID only signs in or unlocks
/// for that user; another user's typed password never replaces them silently.
enum DuenoBiometria {
    static let clave = "faceIDUsuario"

    static func usuario(_ almacen: UserDefaults = .standard) -> String? { almacen.string(forKey: clave) }

    static func guardar(_ usuario: String?, _ almacen: UserDefaults = .standard) {
        if let usuario { almacen.set(usuario.lowercased(), forKey: clave) } else { almacen.removeObject(forKey: clave) }
    }

    /// nil (credentials saved before this check existed) is confirmed against the Keychain itself.
    static func puedeUsar(_ usuario: String?, _ almacen: UserDefaults = .standard) -> Bool {
        guard let usuario else { return false }
        guard let dueno = self.usuario(almacen) else { return true }
        return dueno == usuario.lowercased()
    }

    /// After a sign-in with a typed password: whether the stored password is refreshed (same user)
    /// or the new user is asked whether Face ID should be theirs instead.
    enum Accion: Equatable { case actualizar, ofrecer, nada }

    static func accionTrasIniciarSesion(usuario: String, faceIDActivo: Bool, preguntado: Bool, disponible: Bool,
                                        _ almacen: UserDefaults = .standard) -> Accion {
        guard disponible else { return .nada }
        if faceIDActivo {
            return puedeUsar(usuario, almacen) && self.usuario(almacen) != nil ? .actualizar : .ofrecer
        }
        return preguntado ? .nada : .ofrecer
    }
}

/// Waits for a write without blocking the app forever: offline, Firebase keeps the write queued
/// and only confirms it once the connection is back.
enum Espera {
    /// True when `tarea` finished (well or with an error) within `limite`. Answers as soon as the
    /// first of the two happens, without waiting for the write (a task group would wait for it).
    static func termina<T: Sendable>(_ tarea: Task<T, Error>, antesDe limite: Duration) async -> Bool {
        let carrera = Carrera()
        return await withCheckedContinuation { continuacion in
            carrera.empezar(continuacion)
            Task { _ = await tarea.result; carrera.resolver(true) }
            Task { try? await Task.sleep(for: limite); carrera.resolver(false) }
        }
    }

    /// Resumes the continuation once, with whichever side answers first.
    private final class Carrera: @unchecked Sendable {
        private let candado = NSLock()
        private var continuacion: CheckedContinuation<Bool, Never>?

        func empezar(_ c: CheckedContinuation<Bool, Never>) {
            candado.lock(); continuacion = c; candado.unlock()
        }

        func resolver(_ valor: Bool) {
            candado.lock()
            let c = continuacion
            continuacion = nil
            candado.unlock()
            c?.resume(returning: valor)
        }
    }
}

enum Formato {
    /// "150" for whole amounts, "150.5" otherwise; never crashes on huge or invalid values.
    static func macropesos(_ valor: Double) -> String {
        if valor.rounded() == valor, let entero = Int(exactly: valor) { return String(entero) }
        return String(valor)
    }

    /// A CSV cell. Text starting with = + - @ (or tab / carriage return) is prefixed with an
    /// apostrophe so Excel or Sheets show it as text instead of running it as a formula.
    static func celdaCSV(_ texto: String) -> String {
        var valor = texto
        if let primero = valor.unicodeScalars.first, "=+-@\t\r".unicodeScalars.contains(primero) { valor = "'" + valor }
        return "\"" + valor.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
