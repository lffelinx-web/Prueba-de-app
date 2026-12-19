import FirebaseAuth
import SwiftUI

/// Ajustes → Administración → Catálogo comercial. Administrators only.
/// Reads and writes Firebase (`catalogo_comercial_admin` / `catalogo_comercial_publico`);
/// the local source is kept for tests.
struct CatalogoComercialView: View {
    @EnvironmentObject private var store: Store

    var body: some View {
        if store.esAdmin {
            ContenidoCatalogoComercial(catalogo: CatalogoComercialStore(
                fuente: FuenteFirebaseCatalogo(raiz: store.raiz),
                autorizado: { [weak tienda = store] in tienda?.esAdmin == true },
                autor: { [weak tienda = store] in (Auth.auth().currentUser?.uid ?? "", tienda?.usuario?.nombre ?? "Administrador") }))
        } else {
            ContentUnavailableView("Solo administradores", systemImage: "lock", description: Text("No tienes acceso al catálogo comercial."))
                .navigationTitle("Catálogo comercial")
        }
    }
}

private struct ContenidoCatalogoComercial: View {
    @EnvironmentObject private var store: Store
    @StateObject private var catalogo: CatalogoComercialStore
    @State private var categoria: CategoriaComercial?
    @State private var marca: String?
    @State private var busqueda = ""
    @State private var editando: ProductoEditable?
    @State private var viendoPublicacion = false
    @State private var importando: RecursosCatalogoReal.Lote?
    @AppStorage(ReglasPublicadas.claveTablets) private var reglasAdmitenTablets = false
    @AppStorage(ReglasPublicadas.claveFormulaEscalonada) private var reglasAdmitenFormula = false
    @State private var actualizandoFormulas = false
    @State private var soloPendientes = false
    @State private var confirmacion: Confirmacion?

    init(catalogo: @autoclosure @escaping () -> CatalogoComercialStore) {
        _catalogo = StateObject(wrappedValue: catalogo())
    }

    struct ProductoEditable: Identifiable {
        let id = UUID()
        let producto: ProductoComercial
        let nuevo: Bool
    }

    var body: some View {
        let lista = catalogo.filtrar(categoria: categoria, marca: marca, busqueda: busqueda)
            .filter { !soloPendientes || $0.plazoPendiente || $0.porConfirmar }
        let pendientes = catalogo.diferencia.total
        let plazos = catalogo.plazosPendientes.count
        let sinConfirmar = catalogo.porConfirmar.count
        List {
            if catalogo.fuente.esLocal {
                Section {
                    Label {
                        Text("Versión de prueba local. Los cambios y las publicaciones se quedan en este iPhone; nada se envía a Firebase ni al catálogo web.")
                            .font(Tipo.detalle)
                    } icon: {
                        Image(systemName: "flask").foregroundStyle(Tema.advertencia)
                    }
                }
                .listRowBackground(Tema.advertencia.opacity(0.12))
            } else {
                Section {
                    Label {
                        Text("Conectado a Firebase. Los cambios se guardan como borradores; el catálogo web solo cambia cuando publicas.")
                            .font(Tipo.detalle)
                    } icon: {
                        Image(systemName: "icloud").foregroundStyle(Tema.acento)
                    }
                }
                .listRowBackground(Tema.acento.opacity(0.10))
            }

            if catalogo.cargado && catalogo.errorCarga == nil && catalogo.estado.borradores.isEmpty {
                Section {
                    Button { importando = RecursosCatalogoReal.real } label: {
                        Label("Importar catálogo real", systemImage: "square.and.arrow.down")
                            .font(.system(size: 15, weight: .semibold))
                    }
                } footer: {
                    Text("Carga los productos del catálogo web como borradores locales. Antes de importar verás una vista previa; no se publica nada.")
                }
                .seccionTema()
            }

            if plazos > 0 || sinConfirmar > 0 {
                Section {
                    Button { soloPendientes.toggle() } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Tema.advertencia)
                            VStack(alignment: .leading, spacing: 2) {
                                if sinConfirmar > 0 {
                                    Text("\(sinConfirmar) por confirmar existencias y visibilidad").font(.system(size: 14, weight: .semibold))
                                }
                                if plazos > 0 {
                                    Text("\(plazos) plazo\(plazos == 1 ? "" : "s") pendiente\(plazos == 1 ? "" : "s") de confirmar").font(.system(size: 14, weight: .semibold))
                                }
                            }
                            .foregroundStyle(Tema.texto)
                            Spacer()
                            Text(soloPendientes ? "Ver todos" : "Ver").font(Tipo.boton).foregroundStyle(Tema.acento)
                        }
                    }
                    .buttonStyle(.plain)
                }
                .seccionTema()
            }

            Section {
                filtros
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))

            Section {
                if !catalogo.cargado {
                    ProgressView().frame(maxWidth: .infinity)
                } else if let error = catalogo.errorCarga {
                    Text(error).foregroundStyle(Tema.peligro)
                } else if lista.isEmpty {
                    Text(busqueda.isEmpty ? "Sin productos en esta vista." : "Sin coincidencias.").foregroundStyle(Tema.apagado)
                }
                ForEach(lista) { p in
                    Button { editando = ProductoEditable(producto: p, nuevo: false) } label: {
                        FilaProductoComercial(producto: p, estadoWeb: catalogo.estadoWeb(p))
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing) {
                        Button(p.oferta.activa ? "Quitar oferta" : "Oferta") { accion { try await catalogo.alternarOferta(p.id) } }
                            .tint(p.oferta.activa ? Tema.apagado : Tema.Seccion.rojo)
                    }
                    .swipeActions(edge: .leading) {
                        ForEach(Disponibilidad.allCases.filter { $0 != p.disponibilidad }) { d in
                            Button(d.nombre) { accion { try await catalogo.cambiarDisponibilidad(p.id, a: d) } }
                                .tint(FilaProductoComercial.color(d))
                        }
                    }
                }
            } header: {
                Text("\(lista.count) producto\(lista.count == 1 ? "" : "s")")
            } footer: {
                Text("Desliza a la izquierda para la oferta y a la derecha para la disponibilidad.")
            }
            .seccionTema()
        }
        .fondoTema()
        .searchable(text: $busqueda, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Buscar producto")
        .navigationTitle("Catálogo comercial")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Menu {
                        ForEach(CategoriaComercial.allCases) { c in
                            Button { editando = ProductoEditable(producto: catalogo.nuevoProducto(categoria: c), nuevo: true) } label: {
                                Label(c.nombre, systemImage: c.icono)
                            }
                        }
                    } label: { Label("Nuevo producto", systemImage: "plus") }
                    Menu {
                        ForEach(RecursosCatalogoReal.lotes) { lote in
                            Button(lote.titulo) { importando = lote }
                        }
                    } label: { Label("Importar…", systemImage: "square.and.arrow.down") }
                    Button { actualizandoFormulas = true } label: {
                        Label("Actualizar fórmulas…", systemImage: "function")
                    }
                    NavigationLink { HistorialCatalogoView(catalogo: catalogo) } label: {
                        Label("Historial de cambios", systemImage: "clock.arrow.circlepath")
                    }
                    Toggle(isOn: Binding(get: { catalogo.estado.ajustes.ocultarAgotados }, set: { valor in
                        var a = catalogo.estado.ajustes
                        a.ocultarAgotados = valor
                        accion { try await catalogo.guardarAjustes(a) }
                    })) {
                        Label("Ocultar agotados en la web", systemImage: "eye.slash")
                    }
                    Toggle(isOn: Binding(get: { reglasAdmitenTablets }, set: { valor in
                        if valor {
                            confirmacion = Confirmacion(titulo: "Publicar tablets", mensaje: "Actívalo solo si las reglas de Firebase que aceptan identificadores tab- ya están publicadas. Si no lo están, Firebase rechazará la publicación completa y no se escribirá nada.", boton: "Ya están publicadas") {
                                reglasAdmitenTablets = true
                            }
                        } else {
                            reglasAdmitenTablets = false
                        }
                    })) {
                        Label("Las reglas ya admiten tablets", systemImage: "lock.open")
                    }
                    Toggle(isOn: Binding(get: { reglasAdmitenFormula }, set: { valor in
                        if valor {
                            confirmacion = Confirmacion(titulo: "Fórmula nueva en celulares", mensaje: "Actívalo solo si las reglas de Firebase que aceptan la fórmula escalonada (0.0591 / 0.0545) en celulares ya están publicadas. Si no lo están, Firebase rechazará la publicación completa y no se escribirá nada.", boton: "Ya están publicadas") {
                                reglasAdmitenFormula = true
                            }
                        } else {
                            reglasAdmitenFormula = false
                        }
                    })) {
                        Label("Las reglas ya admiten la fórmula nueva", systemImage: "lock.open")
                    }
                    if catalogo.fuente.esLocal {
                        Divider()
                        Button(role: .destructive) {
                            confirmacion = Confirmacion(titulo: "Borrar datos locales", mensaje: "Se borran los borradores, las publicaciones simuladas y el historial de esta prueba en este iPhone. Después puedes volver a importar el catálogo.", boton: "Borrar", destructivo: true) {
                                accion { try await catalogo.restablecerPrueba() }
                            }
                        } label: { Label("Borrar datos locales de prueba", systemImage: "trash") }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Opciones del catálogo")
            }
        }
        .safeAreaInset(edge: .bottom) {
            if catalogo.cargado {
                Button { viendoPublicacion = true } label: {
                    HStack(spacing: 10) {
                        Image(systemName: pendientes == 0 ? "checkmark.seal" : "eye")
                        Text(pendientes == 0 ? "Todo publicado · Ver catálogo" : "\(pendientes) cambio\(pendientes == 1 ? "" : "s") sin publicar · Revisar")
                            .font(.system(size: 15, weight: .semibold))
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(pendientes == 0 ? Tema.texto : .white)
                    .padding(.horizontal, 16)
                    .frame(height: 50)
                    .background(pendientes == 0 ? AnyShapeStyle(Tema.superficie) : AnyShapeStyle(Tema.acento), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Tema.borde, lineWidth: pendientes == 0 ? 1 : 0))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .task { if !catalogo.cargado { await catalogo.cargar() } }
        .refreshable { await catalogo.cargar() }
        .onChange(of: categoria) { _, _ in marca = nil }
        .sheet(item: $editando) { e in
            EditorProductoComercial(catalogo: catalogo, inicial: e.producto, nuevo: e.nuevo, marcasSugeridas: catalogo.marcas(de: e.producto.categoria))
                .capaDeEstado()
        }
        .sheet(isPresented: $viendoPublicacion) {
            PublicacionCatalogoView(catalogo: catalogo).capaDeEstado()
        }
        .sheet(isPresented: $actualizandoFormulas) {
            ActualizacionFormulasView(catalogo: catalogo).capaDeEstado()
        }
        .sheet(item: $importando) { lote in
            ImportacionCatalogoView(catalogo: catalogo, lote: lote).capaDeEstado()
        }
        .confirmacion($confirmacion)
    }

    private var filtros: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    chip("Todas", icono: "square.grid.2x2", cuenta: catalogo.cuenta(nil), activo: categoria == nil) { categoria = nil }
                    ForEach(CategoriaComercial.allCases) { c in
                        chip(c.nombre, icono: c.icono, cuenta: catalogo.cuenta(c), activo: categoria == c) { categoria = c }
                    }
                }
                .padding(.horizontal, 16)
            }
            let marcas = catalogo.marcas(de: categoria)
            if categoria != nil, !marcas.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        chipMarca("Todas las marcas", activo: marca == nil) { marca = nil }
                        ForEach(marcas, id: \.self) { m in chipMarca(m, activo: marca == m) { marca = m } }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }

    private func chip(_ titulo: String, icono: String, cuenta: Int, activo: Bool, accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            HStack(spacing: 6) {
                Image(systemName: icono).font(.system(size: 13, weight: .semibold))
                Text(titulo).font(.system(size: 14, weight: activo ? .bold : .semibold))
                Text("\(cuenta)").font(.system(size: 12, weight: .semibold)).foregroundStyle(activo ? Color.white.opacity(0.85) : Tema.apagado)
            }
            .foregroundStyle(activo ? .white : Tema.texto)
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(activo ? Tema.acento : Tema.superficie, in: Capsule())
            .overlay(Capsule().stroke(activo ? .clear : Tema.borde, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(activo ? .isSelected : [])
    }

    private func chipMarca(_ titulo: String, activo: Bool, accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            Text(titulo)
                .font(.system(size: 13, weight: activo ? .bold : .medium))
                .foregroundStyle(activo ? Tema.acento : Tema.apagado)
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(activo ? Tema.acento.opacity(0.12) : Color.clear, in: Capsule())
                .overlay(Capsule().stroke(activo ? Tema.acento : Tema.borde, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(activo ? .isSelected : [])
    }

    private func accion(_ trabajo: @escaping () async throws -> Void) {
        Task {
            do { try await trabajo() } catch { store.avisar(error.localizedDescription, advertencia: true) }
        }
    }
}

// MARK: - Row

struct FilaProductoComercial: View {
    let producto: ProductoComercial
    let estadoWeb: CatalogoComercialStore.EstadoWeb

    static func color(_ d: Disponibilidad) -> Color {
        switch d {
        case .disponible: return Tema.exito
        case .pocasPiezas: return Tema.advertencia
        case .agotado: return Tema.peligro
        }
    }

    var body: some View {
        let descuento = producto.oferta.activa ? CalculoComercial.descuento(precioAnterior: producto.oferta.precioAnterior, precioActual: producto.precioContado) : nil
        HStack(alignment: .top, spacing: 12) {
            Group {
                if let portada = RecursosCatalogoReal.imagenes(producto.id)?.portada {
                    ImagenCatalogoLocal(ruta: portada, lado: 44, icono: producto.categoria.icono)
                } else {
                    IconoCuadro(sistema: producto.categoria.icono, color: Tema.Seccion.azul, lado: 34)
                }
            }
            .opacity(producto.visible ? 1 : 0.45)
            VStack(alignment: .leading, spacing: 3) {
                Text(producto.modelo).font(Tipo.nombre).foregroundStyle(Tema.texto).lineLimit(1)
                Text(producto.marca.isEmpty ? producto.categoria.nombre : "\(producto.marca) · \(producto.categoria.nombre)")
                    .font(Tipo.detalle).foregroundStyle(Tema.apagado).lineLimit(1)
                HStack(spacing: 6) {
                    pastilla(producto.disponibilidad.nombre, Self.color(producto.disponibilidad))
                    estado
                }
                if producto.porConfirmar || producto.plazoPendiente || producto.esTablet || producto.soloContado || CalculoComercial.formulaDesactualizada(producto) {
                    HStack(spacing: 6) {
                        if producto.esTablet { pastilla("Tablet · 52 semanas", Tema.info) }
                        if CalculoComercial.formulaDesactualizada(producto) { pastilla("Fórmula anterior", Tema.advertencia) }
                        if producto.soloContado { pastilla("Solo contado", Tema.apagado) }
                        if producto.porConfirmar { pastilla("Por confirmar", Tema.advertencia) }
                        if producto.plazoPendiente { pastilla("Plazo pendiente", Tema.advertencia) }
                    }
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                Text(Comparacion.pesos(producto.precioContado)).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(Tema.texto)
                if let descuento, let anterior = producto.oferta.precioAnterior {
                    Text(Comparacion.pesos(anterior)).font(.system(size: 12)).strikethrough().foregroundStyle(Tema.apagado)
                    pastilla("−\(descuento)%", Tema.peligro)
                }
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }

    @ViewBuilder private var estado: some View {
        switch estadoWeb {
        case .publicado: EmptyView()
        case .pendiente: pastilla("Sin publicar", Tema.acento)
        case .nuevo: pastilla("Nuevo", Tema.acento)
        case .oculto(let razon): pastilla(razon, Tema.apagado)
        case .retirar(let razon): pastilla("\(razon) · se retirará", Tema.advertencia)
        case .retiroBloqueado(let razon): pastilla("\(razon) · publicación bloqueada", Tema.peligro)
        }
    }

    private func pastilla(_ texto: String, _ color: Color) -> some View {
        Text(texto)
            .font(Tipo.etiqueta)
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(0.13), in: Capsule())
    }
}

// MARK: - Editor

private struct EditorProductoComercial: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var catalogo: CatalogoComercialStore
    let nuevo: Bool
    let marcasSugeridas: [String]

    @State private var p: ProductoComercial
    @State private var precio: String
    @State private var precioAnterior: String
    @State private var semanas: String
    @State private var enganche: String
    @State private var pago: String
    @State private var error = ""
    @State private var confirmacion: Confirmacion?

    init(catalogo: CatalogoComercialStore, inicial: ProductoComercial, nuevo: Bool, marcasSugeridas: [String]) {
        self.catalogo = catalogo
        self.nuevo = nuevo
        self.marcasSugeridas = marcasSugeridas
        _p = State(initialValue: inicial)
        _precio = State(initialValue: inicial.precioContado > 0 ? String(inicial.precioContado) : "")
        _precioAnterior = State(initialValue: inicial.oferta.precioAnterior.map(String.init) ?? "")
        _semanas = State(initialValue: inicial.semanasManual.map(String.init) ?? "")
        _enganche = State(initialValue: inicial.engancheManual.map(String.init) ?? "")
        _pago = State(initialValue: inicial.pagoSemanalManual.map(String.init) ?? "")
    }

    private static func entero(_ texto: String) -> Int? {
        let limpio = texto.filter { $0.isNumber }
        return limpio.isEmpty ? nil : Int(limpio)
    }

    private static func cambio(_ antes: String?, _ ahora: String) -> String {
        guard let antes, antes != ahora else { return ahora }
        return "\(antes) → \(ahora)"
    }

    /// The draft with the text fields applied.
    private var armado: ProductoComercial {
        var x = p
        x.precioContado = Self.entero(precio) ?? 0
        x.oferta.precioAnterior = Self.entero(precioAnterior)
        if x.formulaAutomatica {
            // Formula products keep their stored quote unless the price changes; the new values
            // are shown (old → new) before saving, and saving recalculates the same way.
            if CalculoComercial.debeRecalcular(x, anterior: p.id.isEmpty ? nil : p) { CalculoComercial.aplicarFormula(&x) }
        } else {
            x.semanasManual = Self.entero(semanas)
            x.engancheManual = Self.entero(enganche)
            x.pagoSemanalManual = Self.entero(pago)
        }
        return x
    }

    var body: some View {
        let actual = armado
        NavigationStack {
            Form {
                if let imagenes = RecursosCatalogoReal.imagenes(p.id) {
                    Section {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(imagenes.galeria, id: \.self) { ruta in
                                    ImagenCatalogoLocal(ruta: ruta, lado: 120, icono: p.categoria.icono)
                                }
                            }
                        }
                    } header: {
                        Text("Imágenes locales (\(imagenes.galeria.count))")
                    } footer: {
                        Text("Ficha web actual: \(imagenes.idWebActual) · \(imagenes.anclaFicha). Solo para revisar; no se publican como enlace.")
                    }
                    .seccionTema()
                    if let ficha = imagenes.caracteristicas, !ficha.isEmpty {
                        Section {
                            ForEach(Array(ficha.enumerated()), id: \.offset) { _, fila in
                                LabeledContent(fila.first ?? "", value: fila.dropFirst().joined(separator: " "))
                            }
                        } header: {
                            Text("Ficha técnica aprobada")
                        } footer: {
                            Text("La web ya tiene esta ficha; aquí solo se muestra para revisar. No se guarda ni se publica desde la app.")
                        }
                        .seccionTema()
                    }
                }

                if let bloqueo = ReglasPublicadas.bloqueo(actual) {
                    Section {
                        Label(bloqueo, systemImage: "lock.fill").font(Tipo.detalle).foregroundStyle(Tema.advertencia)
                    }
                    .seccionTema()
                }

                if p.porConfirmar || p.confirmado == true {
                    Section {
                        Toggle("Existencias y visibilidad confirmadas", isOn: Binding(get: { p.confirmado != false }, set: { p.confirmado = $0 }))
                    } footer: {
                        Text("La disponibilidad importada es provisional. Confírmala antes de la primera publicación.")
                    }
                    .seccionTema()
                }

                Section("Producto") {
                    Picker("Categoría", selection: $p.categoria) {
                        ForEach(CategoriaComercial.allCases) { Text($0.nombre).tag($0) }
                    }
                    .disabled(!nuevo)
                    TextField(p.categoria == .otros ? "Marca (opcional)" : "Marca", text: $p.marca)
                    if !marcasSugeridas.isEmpty && nuevo {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(marcasSugeridas, id: \.self) { m in
                                    Button(m) { p.marca = m }.buttonStyle(.pastilla(p.marca == m ? Tema.acento : Tema.apagado))
                                }
                            }
                        }
                    }
                    TextField("Modelo", text: $p.modelo)
                    TextField("Descripción para la web (opcional)", text: $p.descripcion, axis: .vertical).lineLimit(1...4)
                }
                .seccionTema()

                Section {
                    campoPesos("Precio de contado", $precio)
                    Toggle("Oferta activa", isOn: $p.oferta.activa)
                    campoPesos("Precio anterior", $precioAnterior)
                    if let pct = CalculoComercial.descuento(precioAnterior: actual.oferta.precioAnterior, precioActual: actual.precioContado) {
                        LabeledContent("Descuento") {
                            Text("−\(pct)%").font(.system(size: 15, weight: .bold)).foregroundStyle(Tema.peligro)
                        }
                    }
                } header: {
                    Text("Precio")
                } footer: {
                    Text("El precio anterior se guarda aunque la oferta esté apagada. El descuento se calcula solo.")
                }
                .seccionTema()

                Section {
                    if actual.formulaAutomatica {
                        if let f = CalculoComercial.financiamiento(actual) {
                            let antes = p.id.isEmpty ? nil : CalculoComercial.financiamiento(p)
                            if let antes, antes != f {
                                Label("Nuevo cálculo por cambio de precio. Revisa los valores antes de guardar.", systemImage: "arrow.triangle.2.circlepath")
                                    .font(Tipo.detalle).foregroundStyle(Tema.info)
                            }
                            LabeledContent("Plazo", value: Self.cambio(antes.map { "\($0.semanas) semanas" }, "\(f.semanas) semanas"))
                            LabeledContent("Enganche", value: Self.cambio(antes.map { Comparacion.pesos($0.enganche) }, Comparacion.pesos(f.enganche)))
                            LabeledContent("Pago semanal", value: Self.cambio(antes.map { Comparacion.pesos($0.pagoSemanal) }, Comparacion.pesos(f.pagoSemanal)))
                            if CalculoComercial.formulaDesactualizada(actual) {
                                Text("Cotización con la fórmula anterior. Se actualiza al cambiar el precio o con «Actualizar fórmulas».")
                                    .font(Tipo.detalle).foregroundStyle(Tema.advertencia)
                            }
                        } else {
                            Text("Captura el precio de contado.").foregroundStyle(Tema.apagado)
                        }
                    } else {
                        if actual.plazoPendiente {
                            Label("Plazo pendiente de confirmar. El enganche y el pago semanal se conservan; captura las semanas cuando las confirmes.", systemImage: "exclamationmark.triangle.fill")
                                .font(Tipo.detalle).foregroundStyle(Tema.advertencia)
                        }
                        campoPesos("Semanas", $semanas, prefijo: "")
                        campoPesos("Enganche", $enganche)
                        campoPesos("Pago semanal", $pago)
                    }
                } header: {
                    Text("Financiamiento")
                } footer: {
                    Text(actual.formulaAutomatica
                         ? "52 semanas sobre el precio de contado vigente: enganche = contado × 0.08; pago semanal = contado × 0.0591 hasta $8,000 o × 0.0545 arriba de $8,000, redondeados al peso. Se recalcula al cambiar el precio; publicar no recalcula."
                         : "Captura los tres datos, o déjalos vacíos para vender solo de contado. Mientras falten las semanas no se publica el financiamiento.")
                }
                .seccionTema()

                Section {
                    Picker("Disponibilidad", selection: $p.disponibilidad) {
                        ForEach(Disponibilidad.allCases) { Text($0.nombre).tag($0) }
                    }
                    Toggle("Mostrar en la web", isOn: $p.visible)
                    TextField("Imagen (enlace https://, opcional)", text: $p.imagenURL)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                    Stepper("Orden: \(p.orden)", value: $p.orden, in: 0...999)
                } header: {
                    Text("Web")
                }
                .seccionTema()

                Section {
                    TextField("Notas internas", text: $p.notasInternas, axis: .vertical).lineLimit(1...4)
                } header: {
                    Text("Privado")
                } footer: {
                    Text("Las notas internas nunca se publican.")
                }
                .seccionTema()

                if let vista = PublicacionComercial.publico(actual, ajustes: catalogo.estado.ajustes) {
                    Section("Así se verá en la web") {
                        TarjetaProductoPublico(producto: vista).listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
                    }
                    .seccionTema()
                }

                if !error.isEmpty {
                    Text(error).foregroundStyle(Tema.peligro).seccionTema()
                }

                if !nuevo {
                    Section {
                        Button("Eliminar producto", role: .destructive) {
                            confirmacion = Confirmacion(titulo: "Eliminar producto", mensaje: "¿Eliminar \(p.nombreCompleto)? Si está publicado, se retirará de la web en la próxima publicación.", boton: "Eliminar", destructivo: true) {
                                do {
                                    try await catalogo.eliminar(p.id)
                                    dismiss()
                                } catch { self.error = error.localizedDescription }
                            }
                        }
                    }
                    .seccionTema()
                }
            }
            .fondoTema()
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(nuevo ? "Nuevo producto" : "Editar producto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        Task {
                            do {
                                try await catalogo.guardar(armado)
                                dismiss()
                            } catch { self.error = error.localizedDescription }
                        }
                    }
                    .disabled(catalogo.trabajando)
                }
            }
            .confirmacion($confirmacion)
        }
    }

    private func campoPesos(_ titulo: String, _ texto: Binding<String>, prefijo: String = "$") -> some View {
        LabeledContent(titulo) {
            HStack(spacing: 2) {
                if !prefijo.isEmpty { Text(prefijo).foregroundStyle(Tema.apagado) }
                TextField("0", text: texto).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(maxWidth: 120)
            }
        }
    }
}

// MARK: - Public card preview

/// Approximates how the web catalogue shows a product, from the public data only.
struct TarjetaProductoPublico: View {
    let producto: ProductoPublico

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if let portada = RecursosCatalogoReal.imagenes(producto.id)?.portada {
                ImagenCatalogoLocal(ruta: portada, lado: 72, icono: producto.categoria.icono)
            }
            datos
        }
    }

    private var datos: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(producto.marca.isEmpty ? producto.categoria.nombre.uppercased() : producto.marca.uppercased())
                        .font(Tipo.etiqueta).tracking(0.8).foregroundStyle(Tema.apagado)
                    Text(producto.modelo).font(.system(size: 16, weight: .bold)).foregroundStyle(Tema.texto)
                }
                Spacer()
                if let o = producto.oferta {
                    Text("−\(o.descuentoPorcentaje)%").font(.system(size: 12, weight: .heavy)).foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 3).background(Tema.peligro, in: Capsule())
                }
            }
            if !producto.descripcion.isEmpty {
                Text(producto.descripcion).font(Tipo.detalle).foregroundStyle(Tema.apagado).lineLimit(2)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Comparacion.pesos(producto.precioContado)).font(.system(size: 20, weight: .heavy, design: .rounded)).foregroundStyle(Tema.texto)
                Text("de contado").font(Tipo.detalle).foregroundStyle(Tema.apagado)
                if let o = producto.oferta {
                    Text(Comparacion.pesos(o.precioAnterior)).font(Tipo.detalle).strikethrough().foregroundStyle(Tema.apagado)
                }
            }
            if let f = producto.financiamiento {
                // The public card does not show the term for cell phones and tablets; TVs keep it.
                Text(producto.muestraPlazo
                     ? "Enganche \(Comparacion.pesos(f.enganche)) + \(f.semanas) pagos de \(Comparacion.pesos(f.pagoSemanal))"
                     : "Enganche \(Comparacion.pesos(f.enganche)) · \(Comparacion.pesos(f.pagoSemanal)) semanales")
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Tema.acento)
            }
            if producto.disponibilidad != .disponible {
                Text(producto.disponibilidad.nombre).font(Tipo.etiqueta).foregroundStyle(FilaProductoComercial.color(producto.disponibilidad))
            }
        }
    }
}

// MARK: - Formula update

/// Incremental formula update: lists old → new values, writes drafts only after confirmation
/// and never publishes. Also undoes formula changes that were not published yet.
private struct ActualizacionFormulasView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: Store
    @ObservedObject var catalogo: CatalogoComercialStore
    @State private var confirmacion: Confirmacion?

    var body: some View {
        let cambios = catalogo.actualizacionFormulas
        let sinPublicar = catalogo.formulasSinPublicar
        NavigationStack {
            List {
                Section {
                    Text("Celulares, tablets y pantallas a 52 semanas: enganche = contado × 0.08; pago semanal = contado × 0.0591 hasta $8,000 o × 0.0545 arriba de $8,000, redondeados al peso. Solo se guardan borradores; publicar sigue siendo un paso aparte.")
                        .font(Tipo.detalle).foregroundStyle(Tema.apagado)
                }
                if cambios.isEmpty {
                    Section { Text("Todos los borradores ya usan la fórmula vigente.").foregroundStyle(Tema.apagado) }
                } else {
                    Section {
                        ForEach(cambios) { c in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(c.producto.nombreCompleto).font(Tipo.nombre).foregroundStyle(Tema.texto)
                                Text("Contado \(Comparacion.pesos(c.producto.precioContado))").font(Tipo.detalle).foregroundStyle(Tema.apagado)
                                Text(Self.texto(c.antes) + "  →  " + Self.texto(c.despues))
                                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Tema.acento)
                            }
                        }
                    } header: {
                        Text("\(cambios.count) producto\(cambios.count == 1 ? "" : "s") por actualizar")
                    }
                }
                if !sinPublicar.isEmpty {
                    Section {
                        Button(role: .destructive) {
                            confirmacion = Confirmacion(titulo: "Deshacer cambios no publicados", mensaje: "Se vuelven a poner en \(sinPublicar.count) borrador(es) los valores que hoy están publicados en la web.", boton: "Deshacer", destructivo: true) {
                                accion { try await catalogo.deshacerFormulasSinPublicar() }
                            }
                        } label: { Label("Deshacer fórmulas no publicadas (\(sinPublicar.count))", systemImage: "arrow.uturn.backward") }
                    }
                }
            }
            .navigationTitle("Actualizar fórmulas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Actualizar") {
                        confirmacion = Confirmacion(titulo: "Actualizar \(cambios.count) borrador(es)", mensaje: "Se guardan los valores nuevos en los borradores con registro en el historial. No se publica nada hasta que revises y publiques el catálogo.", boton: "Actualizar") {
                            accion { try await catalogo.aplicarFormulas(cambios.map(\.id)) }
                        }
                    }
                    .disabled(cambios.isEmpty)
                }
            }
            .confirmacion($confirmacion)
        }
    }

    private static func texto(_ f: Financiamiento?) -> String {
        guard let f else { return "Sin financiamiento" }
        return "\(Comparacion.pesos(f.enganche)) + \(f.semanas) × \(Comparacion.pesos(f.pagoSemanal))"
    }

    private func accion(_ trabajo: @escaping () async throws -> Void) {
        Task {
            do { try await trabajo() } catch { store.avisar(CatalogoComercialStore.mensaje(error), advertencia: true) }
        }
    }
}

// MARK: - Preview and publication

private struct PublicacionCatalogoView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: Store
    @ObservedObject var catalogo: CatalogoComercialStore
    @State private var modo = 0
    @State private var confirmacion: Confirmacion?

    var body: some View {
        let diferencia = catalogo.diferencia
        let porConfirmar = catalogo.porConfirmarPublicables
        let bloqueados = catalogo.bloqueadosPorReglas
        let retiros = catalogo.retirosNoIntencionales
        let propuesto = catalogo.propuesto.values.sorted {
            if $0.categoria != $1.categoria {
                return CategoriaComercial.allCases.firstIndex(of: $0.categoria)! < CategoriaComercial.allCases.firstIndex(of: $1.categoria)!
            }
            return $0.orden == $1.orden ? $0.nombre < $1.nombre : $0.orden < $1.orden
        }
        NavigationStack {
            List {
                Section {
                    Picker("Vista", selection: $modo) {
                        Text("Cambios").tag(0)
                        Text("Catálogo web").tag(1)
                    }
                    .pickerStyle(.segmented)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))

                if !porConfirmar.isEmpty {
                    Section {
                        Label("\(porConfirmar.count) producto\(porConfirmar.count == 1 ? "" : "s") importado\(porConfirmar.count == 1 ? "" : "s") sin confirmar existencias y visibilidad. No se puede publicar hasta confirmarlos.", systemImage: "exclamationmark.triangle.fill")
                            .font(Tipo.detalle).foregroundStyle(Tema.advertencia)
                        Button("Marcar los \(porConfirmar.count) como confirmados…") {
                            confirmacion = Confirmacion(
                                titulo: "Confirmar productos",
                                mensaje: "¿Ya revisaste que los \(porConfirmar.count) productos tienen existencia y deben mostrarse en la web? Los que no, edítalos antes (agotado u oculto).",
                                boton: "Sí, confirmar") {
                                    do { try await catalogo.confirmar(porConfirmar.map(\.id)) } catch { store.avisar(error.localizedDescription, advertencia: true) }
                                }
                        }
                    }
                    .seccionTema()
                }

                if !retiros.isEmpty {
                    Section {
                        Label(CatalogoComercialStore.avisoRetiros(retiros), systemImage: "exclamationmark.octagon.fill")
                            .font(Tipo.detalle).foregroundStyle(Tema.peligro)
                    }
                    .seccionTema()
                }

                if !bloqueados.isEmpty {
                    Section {
                        Label("\(bloqueados.count) producto\(bloqueados.count == 1 ? "" : "s") no se publica\(bloqueados.count == 1 ? "" : "n") todavía: las reglas de Firebase vigentes no admiten su identificador. Quedan como borradores; el resto sí se publica. Cuando publiques las reglas nuevas, activa «Las reglas ya admiten tablets» en el menú ⋯.", systemImage: "lock.fill")
                            .font(Tipo.detalle).foregroundStyle(Tema.advertencia)
                        ForEach(bloqueados) { Text($0.nombreCompleto).font(Tipo.detalle).foregroundStyle(Tema.apagado) }
                    }
                    .seccionTema()
                }

                if modo == 0 {
                    Section {
                        HStack(spacing: 8) {
                            resumen("Altas", diferencia.altas.count, Tema.exito)
                            resumen("Cambios", diferencia.cambios.count, Tema.acento)
                            resumen("Bajas", diferencia.bajas.count, Tema.peligro)
                        }
                    } footer: {
                        if let meta = catalogo.estado.meta {
                            Text("Versión publicada: \(meta.version) · \(meta.totalProductos) productos")
                        }
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))

                    if diferencia.vacia {
                        Section { Text("No hay cambios por publicar.").foregroundStyle(Tema.apagado) }.seccionTema()
                    }
                    if !diferencia.altas.isEmpty {
                        Section("Se agregan") {
                            ForEach(diferencia.altas) { TarjetaProductoPublico(producto: $0) }
                        }
                        .seccionTema()
                    }
                    if !diferencia.cambios.isEmpty {
                        Section("Se modifican") {
                            ForEach(diferencia.cambios) { cambio in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(cambio.nombre).font(Tipo.nombre)
                                    ForEach(cambio.campos, id: \.campo) { FilaCambio(cambio: $0) }
                                }
                            }
                        }
                        .seccionTema()
                    }
                    if !diferencia.bajas.isEmpty {
                        Section("Se retiran de la web") {
                            ForEach(diferencia.bajas) { p in
                                Text(p.nombre).strikethrough().foregroundStyle(Tema.apagado)
                            }
                        }
                        .seccionTema()
                    }
                } else {
                    Section {
                        if propuesto.isEmpty { Text("El catálogo quedaría vacío.").foregroundStyle(Tema.apagado) }
                        ForEach(propuesto) { TarjetaProductoPublico(producto: $0) }
                    } header: {
                        Text("\(propuesto.count) productos visibles")
                    } footer: {
                        Text(catalogo.estado.ajustes.ocultarAgotados ? "Los productos agotados no aparecen." : "Los productos agotados aparecen como agotados.")
                    }
                    .seccionTema()
                }
            }
            .fondoTema()
            .navigationTitle("Vista previa")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                if !diferencia.vacia {
                    Button {
                        confirmacion = Confirmacion(
                            titulo: "Publicar catálogo",
                            mensaje: catalogo.fuente.esLocal
                                ? "Versión de prueba: la publicación se guarda solo en este iPhone."
                                : "\(diferencia.total) cambio\(diferencia.total == 1 ? "" : "s") se verán en el catálogo web.",
                            boton: "Publicar") {
                                do {
                                    try await catalogo.publicar()
                                    store.avisar(catalogo.fuente.esLocal ? "✓ Publicado (prueba local)" : "✓ Catálogo publicado")
                                    dismiss()
                                } catch {
                                    store.avisar(error.localizedDescription, advertencia: true)
                                }
                            }
                    } label: {
                        Label("Publicar \(diferencia.total) cambio\(diferencia.total == 1 ? "" : "s")", systemImage: "paperplane.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Tema.acento, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(catalogo.trabajando || !porConfirmar.isEmpty || !retiros.isEmpty)
                    .opacity(porConfirmar.isEmpty && retiros.isEmpty ? 1 : 0.45)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                }
            }
            .confirmacion($confirmacion)
        }
    }

    private func resumen(_ titulo: String, _ n: Int, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(n)").font(.system(size: 22, weight: .heavy, design: .rounded)).foregroundStyle(n == 0 ? Tema.apagado : color)
            Text(titulo).font(Tipo.etiqueta).foregroundStyle(Tema.apagado)
        }
        .frame(maxWidth: .infinity, minHeight: 64)
        .background(Tema.superficie, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Tema.borde, lineWidth: 1))
    }
}

private struct FilaCambio: View {
    let cambio: CambioCampo

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(cambio.campo).font(Tipo.etiqueta).foregroundStyle(Tema.apagado)
            if cambio.antes.isEmpty {
                Text(cambio.despues).font(Tipo.dato)
            } else {
                HStack(spacing: 4) {
                    Text(cambio.antes.isEmpty ? "—" : cambio.antes).font(Tipo.dato).foregroundStyle(Tema.apagado).strikethrough()
                    Image(systemName: "arrow.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Tema.apagado)
                    Text(cambio.despues.isEmpty ? "—" : cambio.despues).font(Tipo.dato.weight(.semibold))
                }
            }
        }
    }
}

// MARK: - History

private struct HistorialCatalogoView: View {
    @ObservedObject var catalogo: CatalogoComercialStore

    var body: some View {
        let entradas = catalogo.estado.historial.sorted { $0.ts > $1.ts }
        List {
            if entradas.isEmpty {
                Text("Sin cambios registrados.").foregroundStyle(Tema.apagado).seccionTema()
            }
            ForEach(entradas) { e in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(e.accion.nombre).font(Tipo.etiqueta).foregroundStyle(color(e.accion))
                            .padding(.horizontal, 7).padding(.vertical, 2).background(color(e.accion).opacity(0.13), in: Capsule())
                        Text(e.producto ?? "Catálogo").font(Tipo.nombre).lineLimit(1)
                        Spacer()
                    }
                    Text("\(e.autorNombre) · \(Date(timeIntervalSince1970: e.ts / 1000).formatted(date: .abbreviated, time: .shortened))")
                        .font(Tipo.detalle).foregroundStyle(Tema.apagado)
                    ForEach(Array(e.cambios.prefix(8).enumerated()), id: \.offset) { _, c in FilaCambio(cambio: c) }
                    if e.cambios.count > 8 {
                        Text("y \(e.cambios.count - 8) cambios más").font(Tipo.detalle).foregroundStyle(Tema.apagado)
                    }
                }
                .padding(.vertical, 2)
                .seccionTema()
            }
        }
        .fondoTema()
        .navigationTitle("Historial")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func color(_ a: AccionHistorial) -> Color {
        switch a {
        case .alta: return Tema.exito
        case .edicion: return Tema.acento
        case .baja: return Tema.peligro
        case .publicacion: return Tema.morado
        case .ajustes: return Tema.apagado
        case .importacion: return Tema.info
        case .confirmacion: return Tema.exito
        }
    }
}

// MARK: - Local images

/// A product image from the bundled package, downscaled off the main thread.
struct ImagenCatalogoLocal: View {
    let ruta: String
    let lado: CGFloat
    let icono: String
    @State private var imagen: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: lado * 0.18, style: .continuous).fill(Color.white)
            if let imagen {
                Image(uiImage: imagen).resizable().scaledToFit().padding(lado * 0.04)
            } else {
                Image(systemName: icono).font(.system(size: lado * 0.35)).foregroundStyle(Tema.apagado)
            }
        }
        .frame(width: lado, height: lado * 1.2)
        .clipShape(RoundedRectangle(cornerRadius: lado * 0.18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: lado * 0.18, style: .continuous).stroke(Tema.borde, lineWidth: 1))
        .task(id: ruta) {
            let ruta = ruta
            let pixeles = lado * 1.2 * 3
            imagen = await Task.detached(priority: .userInitiated) { RecursosCatalogoReal.miniatura(ruta, lado: pixeles) }.value
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Import

private struct ImportacionCatalogoView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: Store
    @ObservedObject var catalogo: CatalogoComercialStore
    let lote: RecursosCatalogoReal.Lote
    @State private var plan: PlanImportacion?
    @State private var reemplazar = false
    @State private var confirmacion: Confirmacion?

    var body: some View {
        NavigationStack {
            List {
                if let plan {
                    Section {
                        HStack(spacing: 8) {
                            resumen("Nuevos", plan.nuevos.count, Tema.exito)
                            resumen("Sin cambios", plan.sinCambios.count, Tema.apagado)
                            resumen("Editados", plan.conflictos.count, Tema.advertencia)
                            resumen("Errores", plan.errores.count, Tema.peligro)
                        }
                    } footer: {
                        Text("Origen: \(lote.origen). Se importan como borradores \(catalogo.fuente.esLocal ? "locales" : "en Firebase"), por confirmar y sin publicar. Los productos existentes no se tocan.")
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))

                    if !plan.errores.isEmpty {
                        Section("No se importan") {
                            ForEach(plan.errores, id: \.self) { Text($0).font(Tipo.detalle).foregroundStyle(Tema.peligro) }
                        }
                        .seccionTema()
                    }
                    if !plan.conflictos.isEmpty {
                        Section {
                            ForEach(plan.conflictos) { c in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(c.importado.nombreCompleto).font(Tipo.nombre)
                                    ForEach(c.cambios, id: \.campo) { FilaCambio(cambio: $0) }
                                }
                            }
                            Toggle("Reemplazar mis ediciones con el archivo", isOn: $reemplazar)
                        } header: {
                            Text("Ya existen con otros datos")
                        } footer: {
                            Text("Por omisión se conservan tus ediciones. Se muestra lo que cambiaría: valor actual → valor del archivo.")
                        }
                        .seccionTema()
                    }
                    if !plan.nuevos.isEmpty {
                        Section("Se agregan (\(plan.nuevos.count))") {
                            ForEach(plan.nuevos) { p in
                                FilaProductoComercial(producto: p, estadoWeb: .nuevo)
                            }
                        }
                        .seccionTema()
                    }
                    if !plan.advertencias.isEmpty {
                        Section("Observaciones") {
                            ForEach(plan.advertencias, id: \.self) { Text($0).font(Tipo.detalle).foregroundStyle(Tema.apagado) }
                        }
                        .seccionTema()
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear)
                }
            }
            .fondoTema()
            .navigationTitle(lote.titulo)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                if let plan {
                    let total = plan.nuevos.count + (reemplazar ? plan.conflictos.count : 0)
                    Button {
                        confirmacion = Confirmacion(
                            titulo: "Importar \(total) producto\(total == 1 ? "" : "s")",
                            mensaje: reemplazar && !plan.conflictos.isEmpty
                                ? "Se reemplazarán \(plan.conflictos.count) productos editados. Nada se publica."
                                : "Se guardan como borradores. Nada se publica.",
                            boton: "Importar", destructivo: reemplazar && !plan.conflictos.isEmpty) {
                                do {
                                    let n = try await catalogo.importar(plan, reemplazarConflictos: reemplazar)
                                    store.avisar("✓ \(n) producto\(n == 1 ? "" : "s") importado\(n == 1 ? "" : "s")")
                                    dismiss()
                                } catch {
                                    store.avisar(error.localizedDescription, advertencia: true)
                                }
                            }
                    } label: {
                        Label(total == 0 ? "Nada que importar" : "Importar \(total) producto\(total == 1 ? "" : "s")", systemImage: "square.and.arrow.down")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Tema.acento, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(total == 0 || catalogo.trabajando)
                    .opacity(total == 0 ? 0.45 : 1)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                }
            }
            .task {
                guard plan == nil else { return }
                plan = catalogo.planImportacion(RecursosCatalogoReal.paquete(lote))
            }
            .confirmacion($confirmacion)
        }
    }

    private func resumen(_ titulo: String, _ n: Int, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(n)").font(.system(size: 20, weight: .heavy, design: .rounded)).foregroundStyle(n == 0 ? Tema.apagado : color)
            Text(titulo).font(Tipo.etiqueta).foregroundStyle(Tema.apagado).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 60)
        .background(Tema.superficie, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Tema.borde, lineWidth: 1))
    }
}
