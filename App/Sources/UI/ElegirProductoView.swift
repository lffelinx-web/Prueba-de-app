import SwiftUI

struct ClienteElegido: Identifiable {
    let id: String
}

enum CatalogoIconos {
    static let icono = ["iPhone": "iphone", "Celulares": "iphone.gen3", "Pantallas": "tv", "Bicis": "bicycle", "Motos": "scooter", "Accesorios": "headphones"]
}

/// Sheet to pick a product: category, then brand (Celulares and Pantallas), then model.
/// Tapping a model returns the choice and closes.
struct ElegirProductoView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var categoria: String
    @State private var marca: String
    @State private var modelo: String
    @State private var busqueda = ""
    let elegir: (String, String, String) -> Void

    init(categoria: String, marca: String, modelo: String, elegir: @escaping (String, String, String) -> Void) {
        _categoria = State(initialValue: categoria.isEmpty ? "Celulares" : categoria)
        _marca = State(initialValue: marca)
        _modelo = State(initialValue: modelo)
        self.elegir = elegir
    }

    private var conMarca: Bool { Catalogo.conMarca.contains(categoria) }

    private var modelosVisibles: [String] {
        guard !conMarca || !marca.isEmpty else { return [] }
        let todos = store.modelos(de: categoria, marca: marca)
        let q = busqueda.trimmingCharacters(in: .whitespaces).lowercased()
        return q.isEmpty ? todos : todos.filter { $0.lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    seccion("1 · CATEGORÍA") {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                            ForEach(Catalogo.categorias, id: \.self) { cat in
                                let activa = cat == categoria
                                Button {
                                    guard cat != categoria else { return }
                                    categoria = cat
                                    marca = ""
                                    modelo = ""
                                    busqueda = ""
                                } label: {
                                    VStack(spacing: 4) {
                                        Image(systemName: CatalogoIconos.icono[cat] ?? "shippingbox").font(.system(size: 18, weight: .semibold))
                                        Text(cat).font(.system(size: 13, weight: activa ? .bold : .semibold))
                                    }
                                    .foregroundStyle(activa ? Tema.acento : Tema.texto)
                                    .frame(maxWidth: .infinity, minHeight: 62)
                                    .background(activa ? Tema.acento.opacity(0.12) : Tema.superficie, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(activa ? Tema.acento : Tema.borde, lineWidth: activa ? 2 : 1))
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(activa ? .isSelected : [])
                            }
                        }
                    }

                    if conMarca {
                        seccion("2 · MARCA") {
                            let marcas = store.marcas(de: categoria)
                            if marcas.isEmpty {
                                Text("Sin marcas en el catálogo de \(categoria).").font(.subheadline).foregroundStyle(Tema.apagado)
                            } else {
                                DisposicionFlujo(espacio: 8) {
                                    ForEach(marcas, id: \.self) { m in
                                        let activa = m == marca
                                        Button {
                                            marca = m
                                            modelo = ""
                                        } label: {
                                            Text(m)
                                                .font(.system(size: 14, weight: activa ? .bold : .semibold))
                                                .foregroundStyle(activa ? .white : Tema.texto)
                                                .padding(.horizontal, 14)
                                                .frame(height: 36)
                                                .background(activa ? Tema.acento : Tema.superficie, in: Capsule())
                                                .overlay(Capsule().stroke(activa ? .clear : Tema.borde, lineWidth: 1))
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityAddTraits(activa ? .isSelected : [])
                                    }
                                }
                            }
                        }
                    }

                    seccion(conMarca ? "3 · MODELO" : "2 · MODELO") {
                        if conMarca && marca.isEmpty {
                            Text("Elige una marca.").font(.subheadline).foregroundStyle(Tema.apagado)
                        } else {
                            HStack(spacing: 8) {
                                Image(systemName: "magnifyingglass").foregroundStyle(Tema.apagado)
                                TextField("Buscar modelo", text: $busqueda)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                            }
                            .padding(.horizontal, 12)
                            .frame(height: 40)
                            .background(Tema.superficie2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            let lista = modelosVisibles
                            if lista.isEmpty {
                                Text(busqueda.isEmpty ? "Sin modelos en el catálogo." : "Sin coincidencias.").font(.subheadline).foregroundStyle(Tema.apagado)
                            } else {
                                VStack(spacing: 0) {
                                    ForEach(Array(lista.enumerated()), id: \.offset) { i, m in
                                        Button {
                                            elegir(categoria, conMarca ? marca : "", m)
                                            dismiss()
                                        } label: {
                                            HStack {
                                                Text(m).font(.system(size: 15, weight: m == modelo ? .bold : .regular)).foregroundStyle(Tema.texto)
                                                Spacer()
                                                if m == modelo { Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(Tema.acento) }
                                            }
                                            .padding(.horizontal, 14)
                                            .frame(minHeight: 46)
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .overlay(alignment: .top) {
                                            if i > 0 { Rectangle().fill(Tema.borde.opacity(0.6)).frame(height: 1) }
                                        }
                                    }
                                }
                                .background(Tema.superficie, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Tema.borde, lineWidth: 1))
                            }
                        }
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Tema.fondo)
            .navigationTitle("Elegir producto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                if !modelo.isEmpty {
                    ToolbarItem(placement: .destructiveAction) {
                        Button("Quitar") {
                            elegir("", "", "")
                            dismiss()
                        }
                    }
                }
            }
        }
        .presentationDetents([.large])
    }

    private func seccion<Contenido: View>(_ titulo: String, @ViewBuilder _ contenido: () -> Contenido) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(titulo).font(.system(size: 12, weight: .bold)).tracking(0.6).foregroundStyle(Tema.apagado)
            contenido()
        }
    }
}
