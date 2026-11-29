import SwiftUI

/// Template editor for "PR aprobadas": numbered steps in the order the message is built,
/// a send mode (basic / with product) instead of the old advanced switch, data buttons with
/// readable names and a WhatsApp-style preview.
struct EditorPRView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var mensaje = MensajePredeterminado()
    @State private var cargado = false
    @State private var error = ""
    @State private var plegados: Set<Int> = []
    @State private var verPrevia = false

    private var conProducto: Bool { mensaje.advPR }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                modoEnvio
                paso(1, "Saludo", "Va antes del nombre del cliente", texto: $mensaje.saludo, ejemplo: "Ejemplo: «¡Hola! 👋»")
                paso(2, "Quién escribe", "Presentación de la empresa", texto: $mensaje.lugar, ejemplo: "Ejemplo: «Te escribimos de *Macropay*.»")
                paso(3, "Mensaje general", "Se envía siempre, a todos", texto: $mensaje.cuerpo, ejemplo: "Ejemplo: «Recuerda que cuentas con una *línea aprobada* por tiempo limitado.»")
                ofertaPR
                if !error.isEmpty {
                    Text(error).font(.subheadline).foregroundStyle(Tema.peligro)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Tema.fondo)
        .safeAreaInset(edge: .bottom) {
            Button { verPrevia = true } label: {
                Label("Ver cómo queda", systemImage: "eye")
                    .font(.system(size: 16, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .foregroundStyle(.white)
                    .background(Tema.acento, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 6)
            .background(.bar)
        }
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("PR aprobadas")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Guardar", action: guardar).bold()
            }
        }
        .sheet(isPresented: $verPrevia) {
            HojaVistaPreviaPR(mensaje: mensaje)
        }
        .onAppear {
            guard !cargado else { return }
            cargado = true
            mensaje = MensajePredeterminado(store.mensajesPredeterminados[CategoriaMensaje.prAprobadas.rawValue])
            if conProducto { plegarLlenos() }
        }
    }

    private func guardar() {
        var limpio = mensaje
        let rutas: [WritableKeyPath<MensajePredeterminado, String>] = [\.saludo, \.lugar, \.cuerpo, \.cuerpoPR, \.cuerpoPRAdv]
        for ruta in rutas { limpio[keyPath: ruta] = Texto.limpioConEspacios(limpio[keyPath: ruta]) }
        guard limpio.tieneContenido else {
            error = "Completa al menos un paso."
            return
        }
        Task { if await store.guardarMensaje(limpio, categoria: .prAprobadas) { dismiss() } }
    }

    private func plegarLlenos() {
        let textos = [1: mensaje.saludo, 2: mensaje.lugar, 3: mensaje.cuerpo]
        plegados = Set(textos.filter { !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.keys)
    }

    // MARK: Pieces

    private var modoEnvio: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("MODO DE ENVÍO").font(.system(size: 12, weight: .bold)).tracking(0.6).foregroundStyle(Tema.apagado)
            Picker("Modo de envío", selection: Binding(get: { mensaje.advPR }, set: { nuevo in
                withAnimation(.snappy) {
                    mensaje.advPR = nuevo
                    if nuevo { plegarLlenos() } else { plegados = [] }
                }
            })) {
                Text("Básico").tag(false)
                Text("Con producto").tag(true)
            }
            .pickerStyle(.segmented)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "info.circle")
                Text(conProducto
                     ? "Al enviar te pedirá **Línea de crédito**, **Enganche** y el **Producto** del catálogo."
                     : "Al enviar te pedirá **Línea de crédito**.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.system(size: 13))
            .foregroundStyle(Tema.acento)
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Tema.acento.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .padding(14)
        .background(Tema.superficie, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Tema.borde, lineWidth: 1))
    }

    private func encabezadoPaso(_ numero: Int, _ titulo: String, _ detalle: String, activo: Bool = true) -> some View {
        HStack(spacing: 10) {
            Text("\(numero)")
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(activo ? .white : Tema.acento)
                .frame(width: 26, height: 26)
                .background(activo ? Tema.acento : Tema.acento.opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text(titulo).font(.system(size: 15, weight: .bold)).foregroundStyle(Tema.texto)
                Text(detalle).font(Tipo.detalle).foregroundStyle(Tema.apagado).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func paso(_ numero: Int, _ titulo: String, _ detalle: String, texto: Binding<String>, ejemplo: String) -> some View {
        let plegado = plegados.contains(numero)
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.snappy) {
                    if plegado { plegados.remove(numero) } else if !texto.wrappedValue.isEmpty { plegados.insert(numero) }
                }
            } label: {
                HStack {
                    encabezadoPaso(numero, titulo, plegado ? texto.wrappedValue.replacingOccurrences(of: "\n", with: " ") : detalle, activo: !plegado)
                    if !texto.wrappedValue.isEmpty {
                        Image(systemName: plegado ? "chevron.down" : "chevron.up")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Tema.apagado)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !plegado {
                campo(texto, etiqueta: titulo)
                Text(ejemplo).font(Tipo.detalle).foregroundStyle(Tema.apagado)
            }
        }
        .padding(14)
        .background(Tema.superficie, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Tema.borde, lineWidth: 1))
    }

    private func campo(_ texto: Binding<String>, etiqueta: String) -> some View {
        TextField("Escribe aquí…", text: texto, axis: .vertical)
            .lineLimit(1...12)
            .font(.system(size: 15))
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background(Tema.superficie2.opacity(0.7), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Tema.borde, lineWidth: 1))
            .accessibilityLabel(etiqueta)
    }

    private var ofertaPR: some View {
        let texto = conProducto ? $mensaje.cuerpoPRAdv : $mensaje.cuerpoPR
        let datos: [(String, String)] = conProducto
            ? [("Línea de crédito", "[linea de crédito]"), ("Enganche", "[enganche]"), ("Producto", "[producto]")]
            : [("Línea de crédito", "[linea de crédito]")]
        return VStack(alignment: .leading, spacing: 10) {
            encabezadoPaso(4, conProducto ? "Oferta de la PR · con producto" : "Oferta de la PR",
                           conProducto ? "Se agrega al final, con los datos del cliente" : "Se agrega al final, con el monto del cliente")
            campo(texto, etiqueta: "Oferta de la PR")
            Text(conProducto
                 ? "Ejemplo: «Tienes una línea de *[linea de crédito]* para tu *[producto]*. Solo necesitas un enganche de [enganche].»"
                 : "Ejemplo: «Tu línea aprobada es de *[linea de crédito]*. ¡Te esperamos!»")
                .font(Tipo.detalle).foregroundStyle(Tema.apagado)
            Text("Toca para agregar un dato:").font(.system(size: 12, weight: .semibold)).foregroundStyle(Tema.apagado)
            FlujoBotones(datos.map { dato in
                BotonDato(titulo: dato.0) {
                    let actual = texto.wrappedValue
                    texto.wrappedValue = actual + (actual.isEmpty || actual.hasSuffix(" ") || actual.hasSuffix("\n") ? "" : " ") + dato.1
                }
            })
            if conProducto {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "lightbulb")
                    Text("**Producto** se escribe completo, por ejemplo «Celular Samsung Galaxy A15». Si al enviar no eliges producto o enganche, la línea que los usa no se manda.")
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(Tipo.detalle)
                .foregroundStyle(Tema.apagado)
                .padding(10)
                .background(Tema.superficie2.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(14)
        .background(Tema.superficie, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(conProducto ? Tema.acento : Tema.borde, lineWidth: conProducto ? 2 : 1))
    }
}

struct BotonDato: View, Identifiable {
    let titulo: String
    let accion: () -> Void
    var id: String { titulo }

    var body: some View {
        Button(action: accion) {
            Label(titulo, systemImage: "plus")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Tema.acento)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(Tema.acento.opacity(0.1), in: Capsule())
                .overlay(Capsule().stroke(Tema.acento.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// Buttons that wrap onto as many lines as needed.
struct FlujoBotones: View {
    let botones: [BotonDato]
    init(_ botones: [BotonDato]) { self.botones = botones }

    var body: some View {
        DisposicionFlujo(espacio: 8) {
            ForEach(botones) { $0 }
        }
    }
}

struct DisposicionFlujo: Layout {
    var espacio: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ancho = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, fila: CGFloat = 0, maximo: CGFloat = 0
        for vista in subviews {
            let t = vista.sizeThatFits(.unspecified)
            if x > 0, x + t.width > ancho { x = 0; y += fila + espacio; fila = 0 }
            x += t.width + espacio
            fila = max(fila, t.height)
            maximo = max(maximo, x - espacio)
        }
        return CGSize(width: proposal.width ?? maximo, height: y + fila)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, fila: CGFloat = 0
        for vista in subviews {
            let t = vista.sizeThatFits(.unspecified)
            if x > bounds.minX, x + t.width > bounds.maxX { x = bounds.minX; y += fila + espacio; fila = 0 }
            vista.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(t))
            x += t.width + espacio
            fila = max(fila, t.height)
        }
    }
}

/// The message as the client receives it, in a WhatsApp bubble, with the data the app fills in highlighted.
struct HojaVistaPreviaPR: View {
    @Environment(\.dismiss) private var dismiss
    let mensaje: MensajePredeterminado
    @State private var conProducto: Bool

    init(mensaje: MensajePredeterminado) {
        self.mensaje = mensaje
        _conProducto = State(initialValue: mensaje.advPR)
    }

    private static let cliente = Cliente(raw: ["id": "ejemplo", "nombre": "Juan Pérez"])
    private static let datos = (linea: "10000", enganche: "2000", producto: "Celular Samsung Galaxy A15")

    var body: some View {
        var plantilla = mensaje
        plantilla.advPR = conProducto
        let extras = ExtrasMensaje(lineaCredito: Self.datos.linea, enganche: conProducto ? Self.datos.enganche : nil,
                                   producto: conProducto ? Self.datos.producto : "")
        let texto = Mensajes.predeterminado(plantilla, cliente: Self.cliente, cuerpo: .pr, extras: extras)
        let resaltar = ["Juan Pérez", Dinero.texto(10000)] + (conProducto ? [Dinero.texto(2000), Self.datos.producto] : [])
        return NavigationStack {
            VStack(spacing: 12) {
                Picker("Modo", selection: $conProducto) {
                    Text("Básico").tag(false)
                    Text("Con producto").tag(true)
                }
                .pickerStyle(.segmented)
                ScrollView {
                    HStack {
                        Spacer(minLength: 40)
                        VStack(alignment: .trailing, spacing: 4) {
                            Text(BurbujaWhatsApp.atribuido(texto, resaltar: resaltar))
                                .font(.system(size: 15))
                                .foregroundStyle(Color(hex: 0x111b21))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(Date.now, style: .time).font(.system(size: 11)).foregroundStyle(Color(hex: 0x5b6b73))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Color(hex: 0xdcf8c6), in: UnevenRoundedRectangle(topLeadingRadius: 14, bottomLeadingRadius: 14, bottomTrailingRadius: 14, topTrailingRadius: 4))
                        .shadow(color: .black.opacity(0.08), radius: 1, y: 1)
                    }
                    .padding(14)
                }
                .background(Color(hex: 0xe7dfd4), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0xfff1b8)).frame(width: 14, height: 14)
                    Text("Lo resaltado lo llena la app con los datos de cada cliente.").font(Tipo.detalle).foregroundStyle(Tema.apagado)
                    Spacer(minLength: 0)
                }
            }
            .padding(16)
            .background(Tema.fondo)
            .navigationTitle("Así le llega al cliente")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Listo") { dismiss() } }
            }
        }
        .presentationDetents([.large])
    }
}

enum BurbujaWhatsApp {
    /// `*texto*` in bold and each value of `resaltar` on a yellow marker.
    static func atribuido(_ mensaje: String, resaltar: [String]) -> AttributedString {
        let conNegritas = mensaje.replacingOccurrences(of: #"\*([^*\n]+)\*"#, with: "**$1**", options: .regularExpression)
        var texto = (try? AttributedString(markdown: conNegritas, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(mensaje)
        for valor in resaltar where !valor.isEmpty {
            var desde = texto.startIndex
            while desde < texto.endIndex, let rango = texto[desde...].range(of: valor) {
                texto[rango].backgroundColor = Color(hex: 0xfff1b8)
                desde = rango.upperBound
            }
        }
        return texto
    }
}
