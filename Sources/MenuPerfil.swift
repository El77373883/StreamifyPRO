import SwiftUI
import UIKit

// MARK: - FILTROS DE INICIO (chips de arriba, como Spotify)

enum FiltroInicio: String, CaseIterable, Identifiable {
    case todas = "Todas"
    case playlists = "Playlists"
    case top = "Tu top"
    case meGusta = "Me gusta"

    var id: String { rawValue }
}

// MARK: - BARRA SUPERIOR DE INICIO

struct BarraSuperiorInicio: View {
    @Binding var filtro: FiltroInicio
    var alTocarAvatar: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button(action: alTocarAvatar) {
                    AvatarStreamify(tamano: 36)
                }
                .buttonStyle(.plain)
                .padding(.trailing, 4)

                ForEach(FiltroInicio.allCases) { opcion in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            filtro = opcion
                        }
                    } label: {
                        Text(opcion.rawValue)
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(filtro == opcion ? .black : .white)
                            .padding(.horizontal, 16)
                            .frame(height: 34)
                            .background(filtro == opcion ? Color.green : Color(white: 0.18))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
        }
    }
}

// MARK: - MENÚ LATERAL (al tocar tu foto)

enum DestinoMenu: String, Identifiable {
    case perfil, plan, regalo, estadisticas, recientes, meGusta, configuracion, personalizacion
    var id: String { rawValue }
}

struct MenuLateralView: View {
    @ObservedObject var reproductor: Reproductor
    @Binding var abierto: Bool
    var alElegir: (DestinoMenu) -> Void
    var alCrearPlaylist: () -> Void

    @AppStorage("streamify_nombre")
    private var nombre = "Usuario Streamify"

    @AppStorage("streamify_plan")
    private var plan = "Gratis"

    private func fila(
        _ titulo: String,
        icono: String,
        etiqueta: String? = nil,
        nuevo: Bool = false,
        accion: @escaping () -> Void
    ) -> some View {
        Button(action: accion) {
            HStack(spacing: 18) {
                Image(systemName: icono)
                    .font(.title2)
                    .frame(width: 32)

                HStack(spacing: 6) {
                    Text(titulo)
                        .font(.title3)
                    if nuevo {
                        Text("• Nuevo")
                            .font(.title3.bold())
                            .foregroundColor(Color(red: 0.25, green: 0.55, blue: 1))
                    }
                }

                Spacer()

                if let etiqueta {
                    Text(etiqueta)
                        .font(.subheadline.bold())
                        .foregroundColor(.black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.green)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
            .foregroundColor(.white)
            .padding(.horizontal, 20)
            .frame(height: 58)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 4) {

                // PERFIL
                Button {
                    alElegir(.perfil)
                } label: {
                    HStack(spacing: 14) {
                        AvatarStreamify(tamano: 64)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(nombre)
                                .font(.title2.bold())
                                .foregroundColor(.white)
                                .lineLimit(1)
                            InsigniaPremium(plan: plan)
                            Text("Ver perfil")
                                .font(.subheadline)
                                .foregroundColor(.gray)
                        }

                        Spacer()
                    }
                    .padding(16)
                    .background(Color(white: 0.16))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 12)
                .padding(.bottom, 14)

                fila("Tu plan", icono: "crown.fill", etiqueta: plan) {
                    alElegir(.plan)
                }

                fila("Canjear código de regalo", icono: "gift.fill") {
                    alElegir(.regalo)
                }

                fila("Personalización", icono: "paintbrush.pointed.fill", etiqueta: PlanStreamify(plan).esDePago ? nil : "Premium") {
                    alElegir(.personalizacion)
                }

                fila("Tu top y estadísticas", icono: "chart.line.uptrend.xyaxis", nuevo: true) {
                    alElegir(.estadisticas)
                }

                fila("Recientes", icono: "clock.arrow.circlepath") {
                    alElegir(.recientes)
                }

                fila("Tus me gusta", icono: "heart") {
                    alElegir(.meGusta)
                }

                fila("Crear playlist", icono: "plus.square.on.square") {
                    alCrearPlaylist()
                }

                fila("Configuración y privacidad", icono: "gearshape") {
                    alElegir(.configuracion)
                }

                // RESUMEN
                HStack(spacing: 22) {
                    resumen("\(reproductor.totalReproducciones)", "Reproducciones")
                    resumen("\(reproductor.favoritos.count)", "Me gusta")
                    resumen("\(reproductor.playlists.count)", "Playlists")
                }
                .padding(.horizontal, 20)
                .padding(.top, 24)
            }
            .padding(.top, 60)
            .padding(.bottom, 120)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(white: 0.11).ignoresSafeArea())
    }

    private func resumen(_ numero: String, _ texto: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(numero)
                .font(.title2.bold())
                .foregroundColor(.white)
            Text(texto)
                .font(.caption)
                .foregroundColor(.gray)
        }
    }
}

// MARK: - PANTALLA DESTINO DEL MENÚ

struct DestinoMenuView: View {
    let destino: DestinoMenu
    @ObservedObject var reproductor: Reproductor
    @Environment(\.dismiss) private var dismiss

    @AppStorage("streamify_nombre") private var nombre = "Usuario Streamify"
    @AppStorage("streamify_correo") private var correo = ""
    @AppStorage("streamify_plan") private var plan = "Gratis"

    var body: some View {
        NavigationStack {
            Group {
                switch destino {
                case .perfil:
                    PerfilStreamify(nombre: $nombre, correo: $correo)
                case .plan:
                    PlanesStreamify(plan: $plan)
                case .regalo:
                    CanjearCodigoView(propiaNavegacion: false)
                case .estadisticas:
                    TuTopView(reproductor: reproductor)
                case .recientes:
                    RecientesView(reproductor: reproductor)
                case .meGusta:
                    FavoritosView(reproductor: reproductor)
                case .configuracion:
                    ConfiguracionStreamify()
                case .personalizacion:
                    PersonalizacionPremiumView(reproductor: reproductor)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .foregroundColor(.white)
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - RECIENTES

struct RecientesView: View {
    @ObservedObject var reproductor: Reproductor

    var body: some View {
        List {
            if reproductor.recientes.isEmpty {
                Text("Aquí aparecerán las canciones que escuches.")
                    .foregroundColor(.gray)
            } else {
                ForEach(reproductor.recientes) { cancion in
                    Button {
                        reproductor.tocar(cancion, de: reproductor.recientes)
                    } label: {
                        FilaCancion(cancion: cancion, reproductor: reproductor)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.black)
        .navigationTitle("Recientes")
        .toolbar {
            if !reproductor.recientes.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Button("Borrar") { reproductor.borrarRecientes() }
                        .foregroundColor(.green)
                }
            }
        }
    }
}

// MARK: - TU TOP (más escuchadas, favoritas y artistas)

enum PestanaTop: String, CaseIterable, Identifiable {
    case escuchadas = "Más escuchadas"
    case favoritas = "Favoritas"
    case artistas = "Artistas"
    var id: String { rawValue }
}

struct TuTopView: View {
    @ObservedObject var reproductor: Reproductor
    var mostrarTitulo: Bool = true

    @State private var pestana: PestanaTop = .escuchadas
    @State private var imagenCompartir: UIImage?
    @State private var turnoImagen = 0

    @AppStorage("streamify_nombre") private var nombre = "Usuario Streamify"

    var body: some View {
        let top = reproductor.topCanciones()
        let artistas = reproductor.topArtistas()

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {

                // ENCABEZADO
                VStack(alignment: .leading, spacing: 6) {
                    Text("Tu top")
                        .font(.largeTitle.bold())
                    Text("\(reproductor.totalReproducciones) reproducciones • \(reproductor.favoritos.count) me gusta")
                        .font(.subheadline)
                        .foregroundColor(.gray)
                }
                .padding(.horizontal)

                Picker("Top", selection: $pestana) {
                    ForEach(PestanaTop.allCases) { p in
                        Text(p.rawValue).tag(p)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                // COMPARTIR
                if let imagenCompartir {
                    ShareLink(
                        item: Image(uiImage: imagenCompartir),
                        preview: SharePreview(
                            "Mi top de Streamify",
                            image: Image(uiImage: imagenCompartir)
                        )
                    ) {
                        Label("Compartir mi top", systemImage: "square.and.arrow.up")
                            .font(.headline)
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(Color.green)
                            .clipShape(Capsule())
                    }
                    .padding(.horizontal)
                }

                // LISTA
                switch pestana {
                case .escuchadas:
                    if top.isEmpty {
                        vacio("Escucha canciones y aquí verás tu top.")
                    } else {
                        ForEach(Array(top.enumerated()), id: \.element.id) { i, item in
                            filaTop(
                                puesto: i + 1,
                                cancion: item.cancion,
                                detalle: item.veces == 1 ? "1 reproducción" : "\(item.veces) reproducciones",
                                lista: top.map { $0.cancion }
                            )
                        }
                    }

                case .favoritas:
                    if reproductor.favoritos.isEmpty {
                        vacio("Dale me gusta a canciones y aparecerán aquí.")
                    } else {
                        ForEach(Array(reproductor.favoritos.enumerated()), id: \.element.id) { i, cancion in
                            filaTop(
                                puesto: i + 1,
                                cancion: cancion,
                                detalle: cancion.artista,
                                lista: reproductor.favoritos
                            )
                        }
                    }

                case .artistas:
                    if artistas.isEmpty {
                        vacio("Escucha canciones y aquí verás tus artistas favoritos.")
                    } else {
                        ForEach(Array(artistas.enumerated()), id: \.offset) { i, a in
                            HStack(spacing: 14) {
                                Text("\(i + 1)")
                                    .font(.headline.monospacedDigit())
                                    .foregroundColor(i < 3 ? .green : .gray)
                                    .frame(width: 28)

                                PortadaCancion(url: a.foto)
                                    .frame(width: 52, height: 52)
                                    .clipShape(Circle())

                                VStack(alignment: .leading, spacing: 4) {
                                    TextoVerificado(a.nombre)
                                        .font(.headline)
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                    Text(a.veces == 1 ? "1 reproducción" : "\(a.veces) reproducciones")
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                }
                                Spacer()
                            }
                            .padding(.horizontal)
                        }
                    }
                }
            }
            .padding(.vertical)
        }
        .background(Color.black)
        .navigationTitle(mostrarTitulo ? "Tu top" : "")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { generarImagen() }
        .onChange(of: pestana) { _ in generarImagen() }
        .onChange(of: reproductor.totalReproducciones) { _ in generarImagen() }
    }

    private func vacio(_ texto: String) -> some View {
        Text(texto)
            .foregroundColor(.gray)
            .frame(maxWidth: .infinity)
            .padding(.top, 30)
    }

    private func filaTop(puesto: Int, cancion: Cancion, detalle: String, lista: [Cancion]) -> some View {
        Button {
            reproductor.reproducir(cancion, de: lista)
        } label: {
            HStack(spacing: 14) {
                Text("\(puesto)")
                    .font(.headline.monospacedDigit())
                    .foregroundColor(puesto <= 3 ? .green : .gray)
                    .frame(width: 28)

                PortadaCancion(url: cancion.urlPortada)
                    .frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 6))

                VStack(alignment: .leading, spacing: 4) {
                    Text(cancion.titulo)
                        .font(.headline)
                        .foregroundColor(
                            reproductor.cancionActual?.clave == cancion.clave ? .green : .white
                        )
                        .lineLimit(1)
                    Text(detalle)
                        .font(.caption)
                        .foregroundColor(.gray)
                        .lineLimit(1)
                }

                Spacer()
            }
            .padding(.horizontal)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // Crea la imagen de la tarjeta para compartir (historias, WhatsApp, etc.)
    @MainActor
    private func generarImagen() {
        let filas: [FilaTop]
        let subtitulo: String
        var redondas = false

        switch pestana {
        case .escuchadas:
            subtitulo = "Mis canciones más escuchadas"
            filas = reproductor.topCanciones(5).map {
                FilaTop(titulo: $0.cancion.titulo, detalle: $0.cancion.artista, foto: $0.cancion.urlPortada)
            }
        case .favoritas:
            subtitulo = "Mis canciones favoritas"
            filas = reproductor.favoritos.prefix(5).map {
                FilaTop(titulo: $0.titulo, detalle: $0.artista, foto: $0.urlPortada)
            }
        case .artistas:
            subtitulo = "Mis artistas más escuchados"
            redondas = true
            filas = reproductor.topArtistas(5).map {
                FilaTop(titulo: $0.nombre, detalle: "\($0.veces) reproducciones", foto: $0.foto)
            }
        }

        guard !filas.isEmpty else {
            imagenCompartir = nil
            return
        }

        func dibujar(_ fotos: [String: UIImage]) {
            let tarjeta = TarjetaTopCompartir(
                nombre: nombre,
                subtitulo: subtitulo,
                filas: filas,
                fotos: fotos,
                redondas: redondas
            )
            let renderer = ImageRenderer(content: tarjeta)
            renderer.scale = 3
            imagenCompartir = renderer.uiImage
        }

        // Primero sin fotos (sale al instante) y luego con las fotos descargadas
        dibujar([:])
        turnoImagen += 1
        let turno = turnoImagen

        Task {
            var fotos: [String: UIImage] = [:]
            for fila in filas where fotos[fila.foto] == nil {
                guard !fila.foto.hasPrefix(PortadaColor.prefijo),
                      let url = URL(string: fila.foto),
                      let respuesta = try? await URLSession.shared.data(from: url),
                      let img = UIImage(data: respuesta.0) else { continue }
                fotos[fila.foto] = img
            }
            await MainActor.run {
                guard turno == turnoImagen, !fotos.isEmpty else { return }
                dibujar(fotos)
            }
        }
    }
}

// MARK: - TARJETA PARA COMPARTIR TU TOP

struct FilaTop {
    let titulo: String
    let detalle: String
    let foto: String
}

struct TarjetaTopCompartir: View {
    let nombre: String
    let subtitulo: String
    let filas: [FilaTop]
    var fotos: [String: UIImage] = [:]
    var redondas = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 8) {
                Image(systemName: "music.note")
                    .font(.title3.bold())
                Text("Streamify")
                    .font(.title3.bold())
            }
            .foregroundColor(.black)

            VStack(alignment: .leading, spacing: 4) {
                Text("El top de \(nombre)")
                    .font(.system(size: 30, weight: .heavy))
                    .foregroundColor(.black)
                    .lineLimit(2)
                Text(subtitulo)
                    .font(.headline)
                    .foregroundColor(.black.opacity(0.7))
            }

            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(filas.enumerated()), id: \.offset) { i, fila in
                    HStack(alignment: .center, spacing: 12) {
                        Text("\(i + 1)")
                            .font(.system(size: 26, weight: .heavy))
                            .foregroundColor(.white)
                            .frame(width: 26, alignment: .leading)

                        foto(fila.foto)
                            .frame(width: 54, height: 54)
                            .clipShape(
                                RoundedRectangle(cornerRadius: redondas ? 27 : 8)
                            )
                            .shadow(color: .black.opacity(0.5), radius: 4, y: 2)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(fila.titulo)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text(fila.detalle)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white.opacity(0.75))
                                .lineLimit(1)
                        }
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.black.opacity(0.85))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .padding(26)
        .frame(width: 360)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.12, green: 0.84, blue: 0.38),
                    Color(red: 0.55, green: 0.35, blue: 0.95)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }

    @ViewBuilder
    private func foto(_ url: String) -> some View {
        if let img = fotos[url] {
            Image(uiImage: img)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else if url.hasPrefix(PortadaColor.prefijo) {
            PortadaColores(clave: url)
        } else {
            ZStack {
                Color(white: 0.2)
                Image(systemName: "music.note")
                    .foregroundColor(.green)
            }
        }
    }
}

// MARK: - CUADRÍCULA DE PLAYLISTS (chip "Playlists" de Inicio)

struct PlaylistsInicioView: View {
    @ObservedObject var reproductor: Reproductor
    var alCrear: () -> Void

    private let columnas = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    var body: some View {
        LazyVGrid(columns: columnas, spacing: 18) {
            Button(action: alCrear) {
                VStack(alignment: .leading, spacing: 8) {
                    ZStack {
                        Color(white: 0.16)
                        Image(systemName: "plus")
                            .font(.system(size: 40, weight: .light))
                            .foregroundColor(.green)
                    }
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                    Text("Crear playlist")
                        .font(.headline)
                        .foregroundColor(.white)
                }
            }
            .buttonStyle(.plain)

            ForEach(reproductor.playlists) { lista in
                NavigationLink {
                    PlaylistDetalleView(reproductor: reproductor, playlistID: lista.id)
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        PortadaPlaylist(playlist: lista)
                            .aspectRatio(1, contentMode: .fit)

                        Text(lista.nombre)
                            .font(.headline)
                            .foregroundColor(.white)
                            .lineLimit(1)

                        Text("\(lista.canciones.count) canciones")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal)
    }
}
