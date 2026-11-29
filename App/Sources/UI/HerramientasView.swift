import SwiftUI
import UIKit

enum RutaHerramienta: Hashable {
    case pagos
    case recordatorios
    case macropesos
    case recordatorio(TipoRecordatorio)
    case mensajes(masivos: Bool)
    case subtiposSinRenovar
    case envio(masivos: Bool, categoria: CategoriaMensaje, cuerpo: CuerpoMensaje?)
    case ajustes
    case plantillas
    case fotosPDF
}

/// The web's "Herramientas" tab: payments by day, WhatsApp reminders and messages.
struct HerramientasView: View {
    @EnvironmentObject private var store: Store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                grupo("Clientes") {
                    fila(.pagos, "Ver pagos", "Ayer, hoy y mañana con su avance", icono: "calendar", color: Tema.Seccion.azul)
                    fila(.recordatorios, "Recordatorios", "Macropesos y crédito disponible", icono: "text.bubble.fill", color: Tema.Seccion.whatsapp, separador: true)
                }
                grupo("WhatsApp") {
                    fila(.mensajes(masivos: true), "Mensajes masivos", "Copiar lista o exportar CSV", icono: "megaphone.fill", color: Tema.Seccion.ambar)
                    fila(.mensajes(masivos: false), "Mensajes personalizados", "Un WhatsApp por contacto", icono: "envelope.fill", color: Tema.Seccion.morado, separador: true)
                }
                grupo("Archivos") {
                    fila(.fotosPDF, "Fotos a PDF", "Junta fotos en un PDF ligero", icono: "doc.richtext.fill", color: Tema.Seccion.cian)
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 24)
        }
        .background(Tema.fondo)
        .conBarraSuperior()
        .navigationDestination(for: RutaHerramienta.self) { ruta in
            switch ruta {
            case .pagos: VerPagosView()
            case .recordatorios: MenuRecordatoriosView()
            case .macropesos: MenuMacropesosView()
            case .recordatorio(let tipo): ListaRecordatorioView(tipo: tipo)
            case .mensajes(let masivos): MenuMensajesView(masivos: masivos)
            case .subtiposSinRenovar: MenuSubtiposSinRenovarView()
            case .envio(let masivos, let categoria, let cuerpo): ListaEnvioView(masivos: masivos, categoria: categoria, cuerpo: cuerpo)
            case .ajustes: AjustesView()
            case .plantillas: PlantillasView()
            case .fotosPDF: FotosPDFView()
            }
        }
    }

    private func grupo<Contenido: View>(_ titulo: String, @ViewBuilder _ contenido: () -> Contenido) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(titulo.uppercased())
                .font(.system(size: 12, weight: .bold))
                .tracking(1)
                .foregroundStyle(Tema.apagado)
                .padding(.horizontal, 8)
            VStack(spacing: 0) { contenido() }
                .background(Tema.superficie, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Tema.borde, lineWidth: 1))
        }
        .padding(.top, 22)
    }

    private func fila(_ ruta: RutaHerramienta, _ titulo: String, _ detalle: String, icono: String, color: Color, separador: Bool = false) -> some View {
        NavigationLink(value: ruta) {
            HStack(spacing: 12) {
                IconoCuadro(sistema: icono, color: color, lado: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(titulo).font(.system(size: 15, weight: .semibold)).foregroundStyle(Tema.texto)
                    Text(detalle).font(Tipo.detalle).foregroundStyle(Tema.apagado).lineLimit(1)
                }
                Spacer(minLength: 6)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Tema.apagado)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .top) {
            if separador { Rectangle().fill(Tema.borde.opacity(0.6)).frame(height: 1) }
        }
    }
}

/// A row-shaped menu button, like the web's `.btn-detail` menu entries.
struct OpcionMenu: View {
    let titulo: String
    let detalle: String
    let icono: String
    var color: Color = Tema.acento

    var body: some View {
        HStack(spacing: 12) {
            IconoCuadro(sistema: icono, color: color, lado: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(titulo).font(.subheadline.weight(.semibold)).foregroundStyle(Tema.texto)
                Text(detalle).font(.caption).foregroundStyle(Tema.apagado).lineLimit(2)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Tema.apagado)
        }
        .tarjeta()
        .contentShape(Rectangle())
    }
}

// MARK: - Ver pagos

struct VerPagosView: View {
    @EnvironmentObject private var store: Store
    @State private var dia = 0

    private static let formatoDia: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_MX")
        f.dateFormat = "d MMM"
        return f
    }()

    private func etiquetaDia(_ desplazamiento: Int) -> String {
        Self.formatoDia.string(from: Fecha.sumar(dias: desplazamiento, a: Fecha.hoy)).replacingOccurrences(of: ".", with: "")
    }

    var body: some View {
        let pagos = Envios.pagos(enDia: dia, de: store.clientes)
        let ultimos = pagos.filter { $0.numero >= $0.total }
        let enCurso = pagos.filter { $0.numero < $0.total }
        let conteos = [-1, 0, 1].map { Envios.pagos(enDia: $0, de: store.clientes).count }
        let nombreDia = dia == -1 ? "ayer" : dia == 0 ? "hoy" : "mañana"
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 4) {
                    ForEach([-1, 0, 1], id: \.self) { d in
                        let activo = d == dia
                        Button { withAnimation(.snappy) { dia = d } } label: {
                            VStack(spacing: 1) {
                                Text(d == -1 ? "Ayer" : d == 0 ? "Hoy" : "Mañana")
                                    .font(.system(size: 14, weight: activo ? .bold : .semibold))
                                Text("\(etiquetaDia(d)) · \(conteos[d + 1])")
                                    .font(.system(size: 11, weight: activo ? .semibold : .regular))
                                    .foregroundStyle(activo ? Tema.acento : Tema.apagado)
                            }
                            .foregroundStyle(activo ? Tema.texto : Tema.apagado)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(activo ? Tema.superficie : .clear, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .shadow(color: activo ? .black.opacity(0.08) : .clear, radius: 2, y: 1)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(4)
                .background(Tema.superficie2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                HStack(spacing: 8) {
                    Text("\(pagos.count)").font(.system(size: 20, weight: .heavy))
                    Text("pago\(pagos.count == 1 ? "" : "s") \(nombreDia)").font(.system(size: 13, weight: .semibold)).opacity(0.9)
                    Spacer(minLength: 4)
                    resumen("\(ultimos.count) último pago")
                    resumen("\(enCurso.count) en curso")
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .frame(height: 48)
                .background(Tema.degradadoPortada, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                if pagos.isEmpty {
                    Text("Sin pagos para \(nombreDia)")
                        .foregroundStyle(Tema.apagado)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 30)
                }
                if !ultimos.isEmpty {
                    titulo("ÚLTIMO PAGO")
                    VStack(spacing: 8) {
                        ForEach(ultimos) { item in
                            fila(item)
                                .background(Tema.superficie, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Tema.exito.opacity(0.55), lineWidth: 1))
                        }
                    }
                }
                if !enCurso.isEmpty {
                    titulo("EN CURSO")
                    VStack(spacing: 0) {
                        ForEach(Array(enCurso.enumerated()), id: \.element.id) { i, item in
                            fila(item)
                                .overlay(alignment: .top) {
                                    if i > 0 { Rectangle().fill(Tema.borde.opacity(0.6)).frame(height: 1).padding(.leading, 68) }
                                }
                        }
                    }
                    .background(Tema.superficie, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Tema.borde, lineWidth: 1))
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 6)
            .padding(.bottom, 24)
        }
        .background(Tema.fondo)
        .navigationTitle("Ver pagos")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func resumen(_ texto: String) -> some View {
        Text(texto)
            .font(.system(size: 12, weight: .bold))
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func titulo(_ texto: String) -> some View {
        Text(texto)
            .font(.system(size: 12, weight: .bold))
            .tracking(0.8)
            .foregroundStyle(Tema.apagado)
            .padding(.horizontal, 6)
            .padding(.top, 6)
    }

    private func fila(_ item: Envios.PagoDelDia) -> some View {
        let c = item.cliente
        let ultimo = item.numero >= item.total
        return HStack(spacing: 12) {
            NavigationLink(value: Ruta.cliente(c.id)) {
                HStack(spacing: 12) {
                    if ultimo {
                        Text(String(c.nombre.split(separator: " ").compactMap(\.first).prefix(2)).uppercased())
                            .font(.system(size: 15, weight: .heavy))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Tema.Seccion.verde, in: Circle())
                    } else {
                        AnilloAvance(porcentaje: item.porcentaje)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(c.nombre)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Tema.texto)
                            .lineLimit(1)
                        if ultimo {
                            Text("Último pago · \(item.numero) de \(item.total)")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Tema.Seccion.verde)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Tema.exito.opacity(0.15), in: RoundedRectangle(cornerRadius: 6))
                        } else {
                            (Text("Pago \(item.numero) de \(item.total)").fontWeight(.semibold).foregroundColor(Tema.texto)
                             + Text(" · \(c.sl ?? "—")"))
                                .font(.system(size: 12))
                                .foregroundStyle(Tema.apagado)
                                .lineLimit(1)
                        }
                        Group {
                            if let macro = c.macropesos, macro > 0 {
                                (Text(ultimo ? "\(c.sl ?? "—") · Macropesos " : "Macropesos ") + Text(Dinero.texto(macro)).bold().foregroundColor(Tema.acento))
                            } else {
                                Text(ultimo ? "\(c.sl ?? "—") · Sin macropesos" : "Sin macropesos")
                            }
                        }
                        .font(.system(size: 12))
                        .foregroundStyle(Tema.apagado)
                        .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if c.tieneTelefonoWA, let url = WhatsApp.url(c.tel) {
                Link(destination: url) {
                    Image(systemName: "message.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(Tema.Seccion.whatsapp)
                        .frame(width: 44, height: 44)
                        .background(Tema.whatsapp.opacity(0.14), in: Circle())
                        .overlay(Circle().stroke(Tema.whatsapp.opacity(0.4), lineWidth: 1))
                }
                .accessibilityLabel("WhatsApp de \(c.nombre)")
            }
        }
        .padding(12)
    }
}

/// Circular progress with the percentage inside.
struct AnilloAvance: View {
    let porcentaje: Int

    var body: some View {
        ZStack {
            Circle().stroke(Tema.superficie2, lineWidth: 5)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(porcentaje, 0), 100)) / 100)
                .stroke(Tema.acento, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(porcentaje)%")
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(Tema.acento)
                .minimumScaleFactor(0.7)
        }
        .frame(width: 44, height: 44)
        .accessibilityLabel("\(porcentaje)% del crédito")
    }
}

// MARK: - Reminders

struct MenuRecordatoriosView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                NavigationLink(value: RutaHerramienta.macropesos) {
                    OpcionMenu(titulo: "Macropesos", detalle: "Disponibles e invitación a ganar más", icono: "banknote.fill", color: Tema.Seccion.azul)
                }
                NavigationLink(value: RutaHerramienta.recordatorio(.creditoDisponible)) {
                    OpcionMenu(titulo: "Crédito disponible", detalle: "Clientes con crédito disponible para renovar", icono: "chart.bar.fill", color: Tema.Seccion.verde)
                }
            }
            .buttonStyle(.plain)
            .padding()
        }
        .background(Tema.fondo)
        .navigationTitle("Envío de recordatorio")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { PlantillasView(mensajes: false) } label: { Text("Plantillas") }
            }
        }
    }
}

struct MenuMacropesosView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                NavigationLink(value: RutaHerramienta.recordatorio(.macropesosDisponibles)) {
                    OpcionMenu(titulo: TipoRecordatorio.macropesosDisponibles.titulo, detalle: TipoRecordatorio.macropesosDisponibles.descripcion, icono: "banknote.fill", color: Tema.Seccion.azul)
                }
                NavigationLink(value: RutaHerramienta.recordatorio(.macropesosInvitacion)) {
                    OpcionMenu(titulo: TipoRecordatorio.macropesosInvitacion.titulo, detalle: TipoRecordatorio.macropesosInvitacion.descripcion, icono: "gift.fill", color: Tema.Seccion.morado)
                }
            }
            .buttonStyle(.plain)
            .padding()
        }
        .background(Tema.fondo)
        .navigationTitle("Macropesos")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Clients for one reminder type, each with WhatsApp, "marcar enviado" and its extra field.
struct ListaRecordatorioView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.openURL) private var openURL
    let tipo: TipoRecordatorio

    @State private var macroMinimo = ""
    @State private var lineas: [String: String] = [:]
    @State private var accesorios: [String: String] = [:]
    @State private var confirmacion: Confirmacion?
    @State private var verBloqueados = false
    @State private var qr: Cliente?

    var body: some View {
        let candidatos = Envios.candidatosRecordatorio(tipo, en: store.clientes, macroMinimo: Double(macroMinimo) ?? 0)
        let bloqueados = candidatos.filter { Envios.recordatorioBloqueado($0, dias: store.diasBloqueo) }
        let lista = candidatos.filter { !Envios.recordatorioBloqueado($0, dias: store.diasBloqueo) }
        let plantilla = store.plantillaRecordatorio(tipo)
        let conAccesorio = tipo == .macropesosDisponibles && plantilla?.avanzadasActivas == true

        List {
            Section {
                HStack {
                    Text(lista.isEmpty ? "Sin clientes disponibles" : "\(lista.count) cliente\(lista.count == 1 ? "" : "s") disponible\(lista.count == 1 ? "" : "s")")
                        .font(.subheadline)
                        .foregroundStyle(Tema.apagado)
                    Spacer()
                    if !bloqueados.isEmpty {
                        Button("🔒 \(bloqueados.count) bloqueado\(bloqueados.count == 1 ? "" : "s")") { verBloqueados = true }
                            .buttonStyle(.pastilla())
                    }
                }
                if plantilla == nil {
                    Label("Configura primero la plantilla en Envío de recordatorio → Plantillas.", systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(Tema.advertencia)
                }
                if tipo == .macropesosDisponibles {
                    HStack {
                        Text("Mín. macropesos").font(.subheadline).foregroundStyle(Tema.apagado)
                        TextField("$0", text: $macroMinimo)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    if conAccesorio, store.accesoriosConPrecio.isEmpty {
                        Text("⚠️ No hay accesorios con precio en el catálogo.").font(.caption).foregroundStyle(Tema.advertencia)
                    }
                }
            }
            .seccionTema()

            ForEach(lista) { c in
                fila(c, plantilla: plantilla, conAccesorio: conAccesorio)
                    .tarjeta()
                    .filaTarjeta()
            }
        }
        .listStyle(.plain)
        .fondoTema()
        .navigationTitle(tipo.titulo)
        .navigationBarTitleDisplayMode(.inline)
        .confirmacion($confirmacion)
        .sheet(isPresented: $verBloqueados) {
            BloqueadosRecordatorioView(clientes: bloqueados)
        }
        .sheet(item: $qr) { c in
            NavigationStack {
                VStack(spacing: 14) {
                    if let curp = c.curp {
                        CodigoQR(texto: curp)
                        Text(curp).font(.callout.monospaced())
                    } else {
                        ContentUnavailableView("Sin CURP registrada", systemImage: "qrcode")
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Tema.fondo)
                .navigationTitle(c.nombre)
                .navigationBarTitleDisplayMode(.inline)
            }
            .presentationDetents([.medium])
        }
    }

    @ViewBuilder
    private func fila(_ c: Cliente, plantilla: PlantillaRecordatorio?, conAccesorio: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    NombreCliente(nombre: c.nombre)
                    switch tipo {
                    case .macropesosDisponibles:
                        Text("💰 \(Dinero.texto(c.macropesos ?? 0)) · \(c.sl ?? "—")").font(Tipo.detalle.monospaced()).foregroundStyle(Tema.acento)
                    case .creditoDisponible:
                        Text("\(c.sl ?? "—") · \(c.semanasRestantes ?? 0) sem.").font(Tipo.detalle.monospaced()).foregroundStyle(Tema.acento)
                    default:
                        Text(c.sl ?? "—").font(Tipo.detalle.monospaced()).foregroundStyle(Tema.apagado)
                    }
                }
                Spacer()
                Button {
                    enviar(c, plantilla: plantilla, conAccesorio: conAccesorio)
                } label: {
                    Image(systemName: "message.fill")
                }
                .buttonStyle(.pastilla(Tema.whatsapp, relleno: true))
                if tipo == .macropesosDisponibles {
                    Button { qr = c } label: { Image(systemName: "qrcode") }
                        .buttonStyle(.pastilla())
                }
                Button {
                    confirmacion = Confirmacion(
                        titulo: "Marcar como enviado",
                        mensaje: "¿Marcar a \(c.nombre) como enviado? Quedará bloqueado \(store.diasBloqueo.dias("activos")) días para esta categoría.",
                        boton: "Marcar"
                    ) {
                        if await store.marcarRecordatorioEnviado([c.id]) { store.avisar("✓ Marcado como enviado") }
                    }
                } label: {
                    Image(systemName: "checkmark")
                }
                .buttonStyle(.pastilla())
            }
            if tipo == .creditoDisponible {
                TextField("Línea de crédito $", text: Binding(get: { lineas[c.id] ?? "" }, set: { lineas[c.id] = $0 }))
                    .keyboardType(.decimalPad)
                    .campoTema()
            }
            if conAccesorio, !store.accesoriosConPrecio.isEmpty {
                Picker("Accesorio", selection: Binding(get: { accesorios[c.id] ?? "" }, set: { accesorios[c.id] = $0 })) {
                    Text("— Seleccionar accesorio —").tag("")
                    ForEach(store.accesoriosConPrecio, id: \.nombre) { a in
                        Text("\(a.nombre) — \(Dinero.texto(a.precio))").tag(a.nombre)
                    }
                }
                .font(.caption)
                if let elegido = store.accesoriosConPrecio.first(where: { $0.nombre == accesorios[c.id] }) {
                    let resto = max(0, elegido.precio - (c.macropesos ?? 0))
                    Text(resto > 0 ? "Diferencia: \(Dinero.texto(resto))" : "✓ Cubierto totalmente por sus macropesos")
                        .font(Tipo.detalle.monospaced())
                        .foregroundStyle(resto > 0 ? Tema.advertencia : Tema.acento)
                }
            }
        }
    }

    private func enviar(_ c: Cliente, plantilla: PlantillaRecordatorio?, conAccesorio: Bool) {
        guard !c.tel.isEmpty else { return store.avisar("Cliente sin teléfono", advertencia: true) }
        guard c.tieneWA else { return store.avisar("Cliente sin WhatsApp", advertencia: true) }
        guard let plantilla else { return store.avisar("Configura primero la plantilla en Configuración", advertencia: true) }
        var extras = ExtrasMensaje()
        if tipo == .creditoDisponible {
            let linea = (lineas[c.id] ?? "").trimmingCharacters(in: .whitespaces)
            guard let monto = Double(linea), monto > 0 else { return store.avisar("Captura la línea de crédito", advertencia: true) }
            extras.lineaCredito = String(monto)
        }
        if conAccesorio {
            guard let elegido = store.accesoriosConPrecio.first(where: { $0.nombre == accesorios[c.id] }) else {
                return store.avisar("Selecciona un accesorio", advertencia: true)
            }
            extras.accesorioNombre = elegido.nombre
            extras.accesorioPrecio = elegido.precio
        }
        let mensaje = Mensajes.recordatorio(plantilla, tipo: tipo, cliente: c, extras: extras)
        if let url = WhatsApp.url(c.tel, mensaje: mensaje) { openURL(url) }
    }
}

struct BloqueadosRecordatorioView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let clientes: [Cliente]
    @State private var confirmacion: Confirmacion?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(clientes) { c in
                        let ultimo = Envios.ultimoRecordatorio(c)
                        let dias = Int((Envios.ahora() - ultimo) / Envios.dia)
                        let restantes = max(0, store.diasBloqueo.dias("activos") - dias)
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.nombre).font(.subheadline.weight(.medium))
                                Text("⏱ Hace \(dias) día\(dias == 1 ? "" : "s") · \(restantes) día\(restantes == 1 ? "" : "s") restante\(restantes == 1 ? "" : "s")")
                                    .font(Tipo.detalle.monospaced()).foregroundStyle(Tema.apagado)
                            }
                            Spacer()
                            if store.esAdmin {
                                Button {
                                    Task { if await store.desbloquearRecordatorio([c.id]) { store.avisar("✓ Cliente desbloqueado") } }
                                } label: {
                                    Image(systemName: "lock.open")
                                }
                                .buttonStyle(.pastilla(Tema.acento))
                            }
                        }
                    }
                } header: {
                    Text("Estos clientes recibieron mensaje en los últimos \(store.diasBloqueo.dias("activos")) días.").textCase(nil)
                }
                .seccionTema()
                if store.esAdmin, clientes.count > 1 {
                    Button("Desbloquear todos (\(clientes.count))", role: .destructive) {
                        confirmacion = Confirmacion(titulo: "Desbloquear todos", mensaje: "¿Desbloquear a todos los clientes bloqueados en esta categoría?", boton: "Desbloquear todos") {
                            if await store.desbloquearRecordatorio(clientes.map(\.id)) { dismiss() }
                        }
                    }
                    .seccionTema()
                }
            }
            .fondoTema()
            .navigationTitle("Bloqueados")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") { dismiss() } } }
            .confirmacion($confirmacion)
        }
        .capaDeEstado()
    }
}

extension View {
    /// Text field on the web's darker surface, for inputs inside cards.
    func campoTema() -> some View {
        font(.subheadline)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Tema.superficie2, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Tema.borde, lineWidth: 1))
    }
}

/// System share sheet for an exported file.
struct HojaCompartir: UIViewControllerRepresentable {
    let elementos: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: elementos, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
