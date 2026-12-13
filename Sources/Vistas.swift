import SwiftUI

// MARK: - PORTADAS

// MARK: - TEXTO QUE SE MUEVE (títulos largos, como Spotify)

/// Si el texto cabe, se ve normal. Si es más largo que el espacio,
/// se desliza solo de derecha a izquierda en bucle para poder leerlo completo.
struct TextoMarquesina: View {
    let texto: String
    var fuente: Font = .headline
    var color: Color = .white
    var verificado: Bool = false
    var efecto: EfectoTitulo = .ninguno

    @State private var anchoContenido: CGFloat = 0
    @State private var mover = false

    private let separacion: CGFloat = 48
    private let velocidad: CGFloat = 32   // puntos por segundo

    private var contenido: some View {
        HStack(spacing: 4) {
            Text(texto)
                .font(fuente)
                .modifier(EstiloTituloModifier(efecto: efecto, color: color))
            if verificado && !texto.trimmingCharacters(in: .whitespaces).isEmpty {
                InsigniaVerificado()
                    .font(fuente)
            }
        }
        .fixedSize()
    }

    var body: some View {
        // Texto invisible solo para dar la altura correcta
        Text(texto.isEmpty ? " " : texto)
            .font(fuente)
            .lineLimit(1)
            .hidden()
            // espacio extra para que no se corte el brillo de los efectos
            .padding(.vertical, efecto == .ninguno ? 0 : 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(
                GeometryReader { geo in
                    let cabe = anchoContenido <= geo.size.width + 0.5
                    let recorrido = anchoContenido + separacion

                    HStack(spacing: separacion) {
                        contenido
                            .background(
                                GeometryReader { g in
                                    Color.clear.onAppear {
                                        anchoContenido = g.size.width
                                    }
                                }
                            )
                        if !cabe {
                            contenido
                        }
                    }
                    .offset(x: (!cabe && mover) ? -recorrido : 0)
                    .animation(
                        cabe
                            ? nil
                            : .linear(duration: Double(recorrido / velocidad))
                                .delay(1.5)
                                .repeatForever(autoreverses: false),
                        value: mover
                    )
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
                    .clipped()
                    .mask(
                        HStack(spacing: 0) {
                            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                                .frame(width: cabe ? 0 : 10)
                            Color.black
                            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                                .frame(width: cabe ? 0 : 14)
                        }
                    )
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            mover = true
                        }
                    }
                }
            )
            // si cambia la canción, se reinicia la animación
            .id(texto)
    }
}

// MARK: - ARTISTA VERIFICADO

/// Insignia azul de verificado (como en Spotify / Instagram)
struct InsigniaVerificado: View {
    var body: some View {
        Image(systemName: "checkmark.seal.fill")
            .symbolRenderingMode(.palette)
            .foregroundStyle(
                Color.white,
                Color(red: 0.11, green: 0.61, blue: 0.94)
            )
            .imageScale(.small)
            .fixedSize()
            .layoutPriority(1)
            .accessibilityLabel("Verificado")
    }
}

/// Nombre de artista con la insignia de verificado al lado.
/// Se usa igual que Text(nombre): acepta .font, .foregroundColor y .lineLimit.
struct TextoVerificado: View {
    let nombre: String

    init(_ nombre: String) {
        self.nombre = nombre
    }

    var body: some View {
        HStack(spacing: 4) {
            Text(nombre)
            if !nombre.trimmingCharacters(in: .whitespaces).isEmpty {
                InsigniaVerificado()
            }
        }
    }
}

// MARK: - PORTADA DE COLORES (canciones sin foto)

enum PortadaColor {
    static let prefijo = "color://"
    static let generica = "IMG_2782"

    /// true si la canción no tiene foto propia
    static func sinFoto(_ url: String) -> Bool {
        let u = url.trimmingCharacters(in: .whitespaces)
        return u.isEmpty || u.contains(generica)
    }

    /// Convierte la portada genérica en una de colores única para esa canción
    static func para(url: String, titulo: String, artista: String) -> String {
        sinFoto(url) ? prefijo + "\(titulo)|\(artista)" : url
    }

    static let paletas: [[Color]] = [
        [Color(red: 1.00, green: 0.18, blue: 0.47), Color(red: 1.00, green: 0.60, blue: 0.20)],
        [Color(red: 0.36, green: 0.20, blue: 0.95), Color(red: 0.10, green: 0.80, blue: 0.95)],
        [Color(red: 0.11, green: 0.84, blue: 0.38), Color(red: 0.05, green: 0.40, blue: 0.75)],
        [Color(red: 0.98, green: 0.82, blue: 0.10), Color(red: 0.95, green: 0.25, blue: 0.35)],
        [Color(red: 0.75, green: 0.20, blue: 0.95), Color(red: 1.00, green: 0.40, blue: 0.70)],
        [Color(red: 0.00, green: 0.75, blue: 0.70), Color(red: 0.55, green: 0.95, blue: 0.35)],
        [Color(red: 1.00, green: 0.45, blue: 0.10), Color(red: 0.70, green: 0.05, blue: 0.40)],
        [Color(red: 0.15, green: 0.45, blue: 1.00), Color(red: 0.85, green: 0.30, blue: 1.00)],
        [Color(red: 0.95, green: 0.10, blue: 0.20), Color(red: 0.30, green: 0.05, blue: 0.55)],
        [Color(red: 0.20, green: 0.90, blue: 0.85), Color(red: 0.25, green: 0.30, blue: 0.95)]
    ]

    /// Número fijo para cada texto (no cambia entre aperturas de la app)
    static func semilla(_ texto: String) -> Int {
        var h: UInt64 = 5381
        for b in texto.lowercased().utf8 { h = (h &* 33) &+ UInt64(b) }
        return Int(h % 100_000)
    }

    /// Imagen para la pantalla de bloqueo
    @MainActor
    static func imagen(_ url: String) -> UIImage? {
        let r = ImageRenderer(content: PortadaColores(clave: url).frame(width: 600, height: 600))
        r.scale = 1
        return r.uiImage
    }
}

struct PortadaColores: View {
    let clave: String

    var body: some View {
        let n = PortadaColor.semilla(clave)
        let colores = PortadaColor.paletas[n % PortadaColor.paletas.count]
        let tercero = PortadaColor.paletas[(n / 10) % PortadaColor.paletas.count][0]
        let angulo = Double(n % 360)

        GeometryReader { geo in
            let lado = min(geo.size.width, geo.size.height)
            ZStack {
                LinearGradient(
                    colors: colores,
                    startPoint: UnitPoint(x: 0.5 + 0.5 * cos(angulo * .pi / 180),
                                          y: 0.5 + 0.5 * sin(angulo * .pi / 180)),
                    endPoint: UnitPoint(x: 0.5 - 0.5 * cos(angulo * .pi / 180),
                                        y: 0.5 - 0.5 * sin(angulo * .pi / 180))
                )
                Circle()
                    .fill(tercero.opacity(0.55))
                    .frame(width: lado * 0.9)
                    .blur(radius: lado * 0.18)
                    .offset(x: lado * (n % 2 == 0 ? 0.3 : -0.3),
                            y: lado * ((n / 2) % 2 == 0 ? 0.3 : -0.3))
                Image(systemName: "music.note")
                    .font(.system(size: lado * 0.32, weight: .bold))
                    .foregroundColor(.white.opacity(0.9))
                    .shadow(color: .black.opacity(0.25), radius: lado * 0.04)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .clipped()
    }
}

struct PortadaCancion: View {
    let url: String

    var body: some View {
        if url.hasPrefix(PortadaColor.prefijo) {
            PortadaColores(clave: url)
        } else {
            portadaRed
        }
    }

    private var portadaRed: some View {
        // Guarda la portada en el iPhone para que se vea sin internet
        PortadaCacheada(url: url)
    }
}

// MARK: - MAIN VIEW

struct MainView: View {
    @StateObject private var reproductor = Reproductor()
    @StateObject private var buscador = Buscador()

    @AppStorage("streamify_plan") private var planActual = "Gratis"
    @AppStorage("streamify_color_tema") private var colorTema = "verde"
    @State private var mostrarCompleto = false

    @ViewBuilder
    private var miniPlayer: some View {
        if reproductor.cancionActual != nil {
            MiniReproductor(
                reproductor: reproductor,
                mostrarCompleto: $mostrarCompleto
            )
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.black)
        }
    }

    var body: some View {
        TabView {
            InicioView(
                reproductor: reproductor,
                buscador: buscador
            )
            .safeAreaInset(edge: .bottom, spacing: 0) {
                miniPlayer
            }
            .tabItem {
                Label("Inicio", systemImage: "house.fill")
            }

            BuscarView(
                buscador: buscador,
                reproductor: reproductor
            )
            .safeAreaInset(edge: .bottom, spacing: 0) {
                miniPlayer
            }
            .tabItem {
                Label("Buscar", systemImage: "magnifyingglass")
            }

            BibliotecaView(reproductor: reproductor)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    miniPlayer
                }
                .tabItem {
                    Label("Tu biblioteca", systemImage: "books.vertical.fill")
                }

            PremiumView()
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    miniPlayer
                }
                .tabItem {
                    Label("Premium", systemImage: "crown.fill")
                }

            CuentaView(reproductor: reproductor)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    miniPlayer
                }
                .tabItem {
                    Label("Mi cuenta", systemImage: "person.crop.circle.fill")
                }
        }
        .environmentObject(reproductor)
        .environmentObject(buscador)
        .tint(PlanStreamify(planActual).esDePago ? TemaApp.color(colorTema) : .green)
        .onAppear {
            let r = reproductor
            r.precargarDescargas()
            AvisosNuevas.pedirPermiso()
            buscador.alCargarCatalogo = { [weak r] catalogo in
                r?.catalogoRadio = catalogo
                r?.actualizarMetadatos(con: catalogo)
            }
            buscador.cargarCancionesRemotas { [weak r] catalogo in
                r?.catalogoRadio = catalogo
                r?.actualizarMetadatos(con: catalogo)
            }
        }
        .overlay(alignment: .top) {
            if !reproductor.avisoRadio.isEmpty {
                Text(reproductor.avisoRadio)
                    .font(.subheadline.bold())
                    .foregroundColor(.black)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.green)
                    .clipShape(Capsule())
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(), value: reproductor.avisoRadio)
        .fullScreenCover(isPresented: $mostrarCompleto) {
            ReproductorCompleto(reproductor: reproductor)
                .environmentObject(buscador)
                .environmentObject(reproductor)
        }
        .alert(
            reproductor.tituloAnuncio,
            isPresented: $reproductor.mostrarAnuncio
        ) {
            Button("Continuar", role: .cancel) { }
        } message: {
            Text(reproductor.detalleAnuncio)
        }
    }
}

// MARK: - INICIO

struct InicioView: View {
    @ObservedObject var reproductor: Reproductor
    @ObservedObject var buscador: Buscador

    private let columnas = [
        GridItem(.flexible()),
        GridItem(.flexible())
    ]

    private let columnasAccesos = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    @State private var filtro: FiltroInicio = .todas
    @State private var menuAbierto = false
    @State private var destinoMenu: DestinoMenu?
    @State private var pidiendoNombrePlaylist = false
    @State private var nombrePlaylist = ""

    private var saludo: String {
        let hora = Calendar.current.component(.hour, from: Date())
        if hora < 12 { return "Buenos días" }
        if hora < 19 { return "Buenas tardes" }
        return "Buenas noches"
    }

    // Accesos rápidos: tus recientes (o recomendaciones si aún no escuchas nada)
    private var accesosRapidos: [Cancion] {
        var lista = Array(reproductor.recientes.prefix(7))
        if lista.count < 7 {
            let claves = Set(lista.map { $0.clave })
            lista += buscador.recomendaciones
                .filter { !claves.contains($0.clave) }
                .prefix(7 - lista.count)
        }
        return lista
    }

    var body: some View {
        let sugeridas = buscador.sugerencias(
            recientes: reproductor.recientes,
            favoritos: reproductor.favoritos
        )

        ZStack(alignment: .leading) {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    BarraSuperiorInicio(filtro: $filtro) {
                        withAnimation(.easeOut(duration: 0.25)) {
                            menuAbierto = true
                        }
                    }

                    switch filtro {
                    case .playlists:
                        Text("Tus playlists")
                            .font(.title.bold())
                            .padding(.horizontal)

                        PlaylistsInicioView(reproductor: reproductor) {
                            nombrePlaylist = ""
                            pidiendoNombrePlaylist = true
                        }

                    case .top:
                        TuTopView(reproductor: reproductor, mostrarTitulo: false)

                    case .meGusta:
                        Text("Tus me gusta")
                            .font(.title.bold())
                            .padding(.horizontal)

                        if reproductor.favoritos.isEmpty {
                            Text("Toca ＋ en una canción para agregarla a Tus me gusta.")
                                .foregroundColor(.gray)
                                .padding(.horizontal)
                        } else {
                            ForEach(reproductor.favoritos) { cancion in
                                Button {
                                    reproductor.tocar(cancion, de: reproductor.favoritos)
                                } label: {
                                    FilaCancion(cancion: cancion, reproductor: reproductor)
                                        .padding(.horizontal)
                                }
                                .buttonStyle(.plain)
                            }
                        }

                    case .todas:

                    Text(saludo)
                        .font(.largeTitle.bold())
                        .padding(.horizontal)

                    // ACCESOS RÁPIDOS (como Spotify)

                    LazyVGrid(columns: columnasAccesos, spacing: 8) {
                        NavigationLink {
                            FavoritosView(reproductor: reproductor)
                        } label: {
                            AccesoRapido(titulo: "Tus me gusta") {
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.27, green: 0.13, blue: 0.95),
                                        Color(red: 0.55, green: 0.75, blue: 0.85)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                .overlay(
                                    Image(systemName: "heart.fill")
                                        .font(.system(size: 20))
                                        .foregroundColor(.white)
                                )
                            }
                        }
                        .buttonStyle(.plain)

                        ForEach(accesosRapidos) { cancion in
                            Button {
                                reproductor.reproducir(
                                    cancion,
                                    de: accesosRapidos
                                )
                            } label: {
                                AccesoRapido(
                                    titulo: cancion.titulo,
                                    sonando: reproductor.cancionActual?.clave == cancion.clave
                                ) {
                                    PortadaCancion(url: cancion.urlPortada)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)

                    // CANCIONES NUEVAS (desde la última vez)
                    if !buscador.nuevas.isEmpty {
                        NavigationLink {
                            GeneroDetalleView(
                                genero: GeneroMusical(
                                    nombre: "Lo nuevo",
                                    icono: "sparkles",
                                    colores: [Color(red: 1.0, green: 0.45, blue: 0.1), Color(red: 0.9, green: 0.1, blue: 0.45)]
                                ),
                                canciones: buscador.nuevas,
                                reproductor: reproductor
                            )
                        } label: {
                            HStack(spacing: 12) {
                                Text("🔥").font(.system(size: 34))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(buscador.nuevas.count == 1
                                         ? "1 canción nueva"
                                         : "\(buscador.nuevas.count) canciones nuevas")
                                        .font(.headline.bold())
                                    Text(buscador.nuevas.prefix(3).map { $0.titulo }.joined(separator: ", "))
                                        .font(.caption)
                                        .foregroundColor(.white.opacity(0.8))
                                        .lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                            }
                            .foregroundColor(.white)
                            .padding()
                            .background(
                                LinearGradient(colors: [Color(red: 1.0, green: 0.45, blue: 0.1), Color(red: 0.9, green: 0.1, blue: 0.45)],
                                               startPoint: .leading, endPoint: .trailing)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .padding(.horizontal)
                        }
                        .buttonStyle(.plain)
                    }

                    // TOP STREAMIFY (lo más escuchado por todos)
                    TopStreamifyView(reproductor: reproductor, buscador: buscador)

                    // GÉNEROS
                    GenerosInicioView(reproductor: reproductor, buscador: buscador)

                    // SUGERENCIAS PARA TI

                    if !sugeridas.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Sugerencias para ti")
                                .font(.title2.bold())
                                .padding(.horizontal)

                            Text(
                                reproductor.recientes.isEmpty && reproductor.favoritos.isEmpty
                                    ? "Escucha y dale me gusta a canciones para mejorar tus sugerencias"
                                    : "Basado en lo que escuchas, te gusta y buscas"
                            )
                            .font(.caption)
                            .foregroundColor(.gray)
                            .padding(.horizontal)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(alignment: .top, spacing: 14) {
                                    ForEach(sugeridas) { cancion in
                                        Button {
                                            reproductor.reproducir(
                                                cancion,
                                                de: sugeridas
                                            )
                                        } label: {
                                            VStack(alignment: .leading, spacing: 6) {
                                                PortadaCancion(url: cancion.urlPortada)
                                                    .frame(width: 145, height: 145)
                                                    .clipShape(
                                                        RoundedRectangle(cornerRadius: 8)
                                                    )

                                                Text(cancion.titulo)
                                                    .font(.subheadline.bold())
                                                    .foregroundColor(.white)
                                                    .lineLimit(1)

                                                TextoVerificado(cancion.artista)
                                                    .font(.caption)
                                                    .foregroundColor(.gray)
                                                    .lineLimit(1)
                                            }
                                            .frame(width: 145, alignment: .leading)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal)
                            }
                        }
                    }

                    // RECOMENDACIONES (todo el catálogo)

                    Text("Tus recomendaciones")
                        .font(.title2.bold())
                        .padding(.horizontal)

                    if buscador.recomendaciones.isEmpty {
                        ProgressView("Cargando tu música...")
                            .tint(.green)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 35)
                    } else {
                        LazyVGrid(columns: columnas, spacing: 18) {
                            ForEach(buscador.recomendaciones) { cancion in
                                Button {
                                    reproductor.reproducir(
                                        cancion,
                                        de: buscador.recomendaciones
                                    )
                                } label: {
                                    VStack(alignment: .leading, spacing: 8) {
                                        PortadaCancion(url: cancion.urlPortada)
                                            .frame(height: 155)
                                            .clipShape(
                                                RoundedRectangle(cornerRadius: 10)
                                            )

                                        Text(cancion.titulo)
                                            .font(.headline)
                                            .foregroundColor(.white)
                                            .lineLimit(1)

                                        TextoVerificado(cancion.artista)
                                            .font(.caption)
                                            .foregroundColor(.gray)
                                            .lineLimit(1)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal)
                    }
                    }
                }
                .padding(.vertical)
            }
            .background(Color.black)
            .navigationBarHidden(true)
            .onAppear {
                if buscador.recomendaciones.isEmpty {
                    buscador.cargarInicio()
                }
            }
        }

            // MENÚ LATERAL (como Spotify)
            if menuAbierto {
                Color.black.opacity(0.55)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.easeOut(duration: 0.25)) { menuAbierto = false }
                    }
                    .transition(.opacity)

                MenuLateralView(
                    reproductor: reproductor,
                    abierto: $menuAbierto,
                    alElegir: { destino in
                        withAnimation(.easeOut(duration: 0.25)) { menuAbierto = false }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            destinoMenu = destino
                        }
                    },
                    alCrearPlaylist: {
                        withAnimation(.easeOut(duration: 0.25)) { menuAbierto = false }
                        nombrePlaylist = ""
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            pidiendoNombrePlaylist = true
                        }
                    }
                )
                .frame(width: min(UIScreen.main.bounds.width * 0.86, 380))
                .transition(.move(edge: .leading))
                .gesture(
                    DragGesture().onEnded { g in
                        if g.translation.width < -60 {
                            withAnimation(.easeOut(duration: 0.25)) { menuAbierto = false }
                        }
                    }
                )
                .zIndex(1)
            }
        }
        .sheet(item: $destinoMenu) { destino in
            if destino == .personalizacion {
                PersonalizacionPremiumView(reproductor: reproductor)
            } else {
                DestinoMenuView(destino: destino, reproductor: reproductor)
            }
        }
        .alert("Nueva playlist", isPresented: $pidiendoNombrePlaylist) {
            TextField("Nombre", text: $nombrePlaylist)
            Button("Cancelar", role: .cancel) { }
            Button("Crear") {
                reproductor.crearPlaylist(nombrePlaylist)
                filtro = .playlists
            }
        } message: {
            Text("Ponle nombre a tu playlist")
        }
    }
}

// MARK: - ACCESO RÁPIDO (tarjeta chica estilo Spotify)

struct AccesoRapido<Imagen: View>: View {
    let titulo: String
    var sonando: Bool = false
    @ViewBuilder let imagen: () -> Imagen

    var body: some View {
        HStack(spacing: 10) {
            imagen()
                .frame(width: 56, height: 56)
                .clipped()

            Text(titulo)
                .font(.subheadline.bold())
                .foregroundColor(sonando ? .green : .white)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            Spacer(minLength: 4)
        }
        .frame(height: 56)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(white: 0.16))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
    }
}

// MARK: - TUS ME GUSTA

struct FavoritosView: View {
    @ObservedObject var reproductor: Reproductor

    var body: some View {
        List {
            if reproductor.favoritos.isEmpty {
                Text("Todavía no tienes canciones que te gusten. Toca ＋ en una canción para agregarla.")
                    .foregroundColor(.gray)
            } else {
                Section {
                    Button {
                        if let primera = reproductor.favoritos.first {
                            reproductor.reproducir(primera, de: reproductor.favoritos)
                        }
                    } label: {
                        Label("Reproducir todo", systemImage: "play.fill")
                            .font(.headline)
                            .foregroundColor(.green)
                    }
                }

                Section("\(reproductor.favoritos.count) canciones") {
                    ForEach(reproductor.favoritos) { cancion in
                        Button {
                            reproductor.tocar(cancion, de: reproductor.favoritos)
                        } label: {
                            FilaCancion(cancion: cancion, reproductor: reproductor)
                        }
                    }
                    .onDelete { indices in
                        let quitar = indices.map { reproductor.favoritos[$0] }
                        quitar.forEach { reproductor.alternarFavorito($0) }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.black)
        .navigationTitle("Tus me gusta")
    }
}

// MARK: - BUSCAR

struct BuscarView: View {
    @ObservedObject var buscador: Buscador
    @ObservedObject var reproductor: Reproductor

    @State private var termino = ""
    @State private var mostrarArtista: Artista?
    @FocusState private var tecladoActivo: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 25) {
                    Text("Buscar")
                        .font(.largeTitle.bold())
                        .padding(.horizontal)

                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.gray)

                        TextField(
                            "¿Qué quieres escuchar?",
                            text: $termino
                        )
                        .foregroundColor(.white)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .focused($tecladoActivo)
                        .submitLabel(.search)
                        .onSubmit {
                            // Botón "Buscar" del teclado: busca y cierra el teclado
                            buscador.buscar(termino)
                            tecladoActivo = false
                        }

                        if tecladoActivo {
                            Button("Listo") {
                                tecladoActivo = false
                            }
                            .font(.subheadline.bold())
                            .foregroundColor(.green)
                        }

                        if !termino.isEmpty {
                            Button {
                                termino = ""
                                buscador.buscar("")
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.gray)
                            }
                        }
                    }
                    .padding()
                    .background(Color(white: 0.15))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .padding(.horizontal)

                    if buscador.buscando {
                        ProgressView()
                            .tint(.green)
                            .frame(maxWidth: .infinity)
                    }

                    if !buscador.errorBusqueda.isEmpty {
                        Text(buscador.errorBusqueda)
                            .foregroundColor(.gray)
                            .padding(.horizontal)
                    }

                    // ARTISTAS

                    if !buscador.artistas.isEmpty {
                        VStack(alignment: .leading, spacing: 15) {
                            Text("Artistas")
                                .font(.title2.bold())
                                .foregroundColor(.green)
                                .padding(.horizontal)

                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(spacing: 18) {
                                    ForEach(artistasMostrar) { artista in
                                        Button {
                                            buscador.abrirArtista(artista)
                                            mostrarArtista = artista
                                        } label: {
                                            VStack(spacing: 8) {
                                                AsyncImage(
                                                    url: URL(string: artista.fotografia)
                                                ) { image in
                                                    image
                                                        .resizable()
                                                        .scaledToFill()
                                                } placeholder: {
                                                    Circle()
                                                        .fill(Color.gray.opacity(0.2))
                                                        .overlay {
                                                            Image(systemName: "person.fill")
                                                                .foregroundColor(.green)
                                                        }
                                                }
                                                .frame(width: 105, height: 105)
                                                .clipShape(Circle())
                                                .overlay {
                                                    Circle()
                                                        .stroke(Color.green, lineWidth: 2)
                                                }

                                                TextoVerificado(artista.name)
                                                    .font(.subheadline.bold())
                                                    .foregroundColor(.white)
                                                    .lineLimit(1)
                                                    .frame(width: 110)
                                            }
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal)
                            }
                        }
                    }

                    // CANCIONES

                    if !cancionesMostrar.isEmpty {
                        LazyVStack(alignment: .leading, spacing: 15) {
                            Text(
                                termino.isEmpty
                                ? "Canciones recomendadas"
                                : "Canciones"
                            )
                            .font(.title2.bold())
                            .foregroundColor(.green)
                            .padding(.horizontal)

                            ForEach(cancionesMostrar) { cancion in
                                Button {
                                    reproductor.tocar(
                                        cancion,
                                        de: cancionesMostrar
                                    )
                                } label: {
                                    HStack(spacing: 12) {
                                        PortadaCancion(url: cancion.urlPortada)
                                            .frame(width: 65, height: 65)
                                            .clipShape(
                                                RoundedRectangle(cornerRadius: 9)
                                            )

                                        VStack(alignment: .leading, spacing: 5) {
                                            Text(cancion.titulo)
                                                .font(.headline)
                                                .foregroundColor(
                                                    reproductor.cancionActual?.clave == cancion.clave ? .green : .white
                                                )
                                                .lineLimit(1)

                                            TextoVerificado(cancion.artista)
                                                .font(.subheadline)
                                                .foregroundColor(.gray)
                                                .lineLimit(1)
                                        }

                                        Spacer()

                                        EstadoFila(cancion: cancion, reproductor: reproductor)
                                            .font(.title)
                                    }
                                    .padding(.horizontal)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // RELACIONADAS (otras canciones de los mismos artistas)

                    if !termino.isEmpty && !buscador.relacionadas.isEmpty {
                        VStack(alignment: .leading, spacing: 15) {
                            Text("Relacionadas")
                                .font(.title2.bold())
                                .foregroundColor(.green)
                                .padding(.horizontal)

                            ForEach(buscador.relacionadas) { cancion in
                                Button {
                                    reproductor.tocar(
                                        cancion,
                                        de: buscador.relacionadas
                                    )
                                } label: {
                                    HStack(spacing: 12) {
                                        PortadaCancion(url: cancion.urlPortada)
                                            .frame(width: 65, height: 65)
                                            .clipShape(
                                                RoundedRectangle(cornerRadius: 9)
                                            )

                                        VStack(alignment: .leading, spacing: 5) {
                                            Text(cancion.titulo)
                                                .font(.headline)
                                                .foregroundColor(
                                                    reproductor.cancionActual?.clave == cancion.clave ? .green : .white
                                                )
                                                .lineLimit(1)

                                            TextoVerificado(cancion.artista)
                                                .font(.subheadline)
                                                .foregroundColor(.gray)
                                                .lineLimit(1)
                                        }

                                        Spacer()

                                        EstadoFila(cancion: cancion, reproductor: reproductor)
                                            .font(.title)
                                    }
                                    .padding(.horizontal)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if cancionesMostrar.isEmpty &&
                        buscador.artistas.isEmpty &&
                        !buscador.buscando {
                        Text("Busca tus artistas y canciones favoritas.")
                            .foregroundColor(.gray)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 30)
                    }
                }
                .padding(.vertical, 15)
            }
            .background(Color.black)
            .scrollDismissesKeyboard(.immediately)
            .onChange(of: termino) { nuevoValor in
                buscador.buscar(nuevoValor)
            }
            .onAppear {
                if buscador.artistas.isEmpty {
                    buscador.cargarInicio()
                }
            }
            .navigationBarHidden(true)
            .sheet(item: $mostrarArtista) { artista in
                PerfilArtistaView(
                    artista: artista,
                    buscador: buscador,
                    reproductor: reproductor
                )
            }
        }
        .preferredColorScheme(.dark)
    }

    // Sin escribir nada: solo algunas recomendaciones (no todo el catálogo)
    private var cancionesMostrar: [Cancion] {
        termino.isEmpty
        ? Array(buscador.recomendaciones.prefix(40))
        : Array(buscador.resultados.prefix(150))
    }

    private var artistasMostrar: [Artista] {
        Array(buscador.artistas.prefix(termino.isEmpty ? 30 : 60))
    }
}

// MARK: - PERFIL DEL ARTISTA

struct PerfilArtistaView: View {
    let artista: Artista

    @ObservedObject var buscador: Buscador
    @ObservedObject var reproductor: Reproductor

    @Environment(\.dismiss) private var dismiss
    @State private var pestaña = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ZStack(alignment: .bottomLeading) {
                        AsyncImage(
                            url: URL(string: artista.fotografia)
                        ) { image in
                            image
                                .resizable()
                                .scaledToFill()
                        } placeholder: {
                            Color.gray.opacity(0.2)
                        }
                        .frame(height: 300)
                        .frame(maxWidth: .infinity)
                        .clipped()

                        LinearGradient(
                            colors: [.clear, .black],
                            startPoint: .center,
                            endPoint: .bottom
                        )

                        VStack(alignment: .leading, spacing: 8) {
                            TextoVerificado(artista.name)
                                .font(.system(size: 35, weight: .bold))

                            Text(artista.fansTexto)
                                .font(.subheadline)
                                .foregroundColor(.white.opacity(0.8))

                            Text("\(artista.nb_album ?? 0) álbumes registrados")
                                .font(.caption)
                                .foregroundColor(.white.opacity(0.8))
                        }
                        .padding()
                    }
                    .frame(height: 300)

                    HStack(spacing: 15) {
                        Button {
                            if let primera = buscador.cancionesArtista.first {
                                reproductor.reproducir(
                                    primera,
                                    de: buscador.cancionesArtista
                                )
                            }
                        } label: {
                            Label("Reproducir", systemImage: "play.fill")
                                .font(.headline)
                                .foregroundColor(.black)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 12)
                                .background(Color.green)
                                .clipShape(Capsule())
                        }

                        Button {
                            // Seguimiento pendiente de implementar.
                        } label: {
                            Text("Seguir")
                                .font(.headline)
                                .foregroundColor(.white)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 12)
                                .overlay {
                                    Capsule()
                                        .stroke(Color.white.opacity(0.5))
                                }
                        }
                    }
                    .padding(.horizontal)

                    HStack(spacing: 0) {
                        pestañaBoton("Canciones", numero: 0)
                        pestañaBoton("Álbumes", numero: 1)
                        pestañaBoton("Producciones", numero: 2)
                    }
                    .padding(.horizontal)

                    if buscador.cargandoArtista {
                        ProgressView("Cargando perfil...")
                            .tint(.green)
                            .frame(maxWidth: .infinity)
                            .padding()
                    } else {
                        contenidoPestana
                    }
                }
                .padding(.bottom, 25)
            }
            .background(Color.black)
            .foregroundColor(.white)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.left")
                            .foregroundColor(.green)
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func pestañaBoton(
        _ titulo: String,
        numero: Int
    ) -> some View {
        Button {
            pestaña = numero
        } label: {
            VStack(spacing: 8) {
                Text(titulo)
                    .font(.subheadline.bold())
                    .foregroundColor(
                        pestaña == numero ? .green : .gray
                    )

                Rectangle()
                    .fill(pestaña == numero ? Color.green : Color.clear)
                    .frame(height: 3)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var contenidoPestana: some View {
        switch pestaña {
        case 0:
            VStack(alignment: .leading, spacing: 15) {
                Text("Canciones populares")
                    .font(.title2.bold())
                    .padding(.horizontal)

                ForEach(
                    Array(buscador.cancionesArtista.enumerated()),
                    id: \.element.id
                ) { indice, cancion in
                    Button {
                        reproductor.tocar(
                            cancion,
                            de: buscador.cancionesArtista
                        )
                    } label: {
                        HStack(spacing: 12) {
                            Text("\(indice + 1)")
                                .foregroundColor(.gray)
                                .frame(width: 20)

                            PortadaCancion(url: cancion.urlPortada)
                                .frame(width: 55, height: 55)
                                .clipShape(
                                    RoundedRectangle(cornerRadius: 8)
                                )

                            VStack(alignment: .leading, spacing: 5) {
                                Text(cancion.titulo)
                                    .foregroundColor(.white)
                                    .font(.headline)
                                    .lineLimit(1)

                                Text(cancion.album)
                                    .foregroundColor(.gray)
                                    .font(.caption)
                            }

                            Spacer()

                            EstadoFila(cancion: cancion, reproductor: reproductor)
                                .font(.title2)
                        }
                        .padding(.horizontal)
                    }
                    .buttonStyle(.plain)
                }
            }

        case 1, 2:
            VStack(alignment: .leading, spacing: 15) {
                Text(pestaña == 1 ? "Álbumes" : "Producciones")
                    .font(.title2.bold())
                    .padding(.horizontal)

                LazyVGrid(
                    columns: [
                        GridItem(.flexible()),
                        GridItem(.flexible())
                    ],
                    spacing: 18
                ) {
                    ForEach(buscador.albumesArtista) { album in
                        VStack(alignment: .leading, spacing: 7) {
                            PortadaCancion(url: album.portada)
                                .aspectRatio(1, contentMode: .fill)
                                .clipShape(
                                    RoundedRectangle(cornerRadius: 10)
                                )

                            Text(album.title)
                                .font(.headline)
                                .foregroundColor(.white)
                                .lineLimit(2)

                            Text(album.release_date ?? "Fecha no disponible")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                    }
                }
                .padding(.horizontal)
            }

        default:
            EmptyView()
        }
    }
}

// MARK: - BIBLIOTECA

struct BibliotecaView: View {
    @ObservedObject var reproductor: Reproductor

    @State private var textoBusqueda = ""
    @State private var pidiendoNombre = false
    @State private var nombreNueva = ""

    // Busca sin importar acentos ni mayúsculas (funciona sin internet)
    private func coincide(_ cancion: Cancion) -> Bool {
        let t = textoBusqueda.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return true }
        let opciones: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        return cancion.titulo.range(of: t, options: opciones) != nil
            || cancion.artista.range(of: t, options: opciones) != nil
            || cancion.album.range(of: t, options: opciones) != nil
    }

    private var descargasFiltradas: [Cancion] {
        reproductor.descargas.filter(coincide)
    }

    private var recientesFiltradas: [Cancion] {
        reproductor.recientes.filter(coincide)
    }

    private var buscando: Bool {
        !textoBusqueda.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            List {
                if !buscando, let cancion = reproductor.cancionActual {
                    Section("Escuchando") {
                        Button {
                            reproductor.tocar(cancion)
                        } label: {
                            FilaCancion(cancion: cancion, reproductor: reproductor)
                        }
                    }
                }

                if !buscando {
                    Section {
                        Button {
                            nombreNueva = ""
                            pidiendoNombre = true
                        } label: {
                            Label("Nueva playlist", systemImage: "plus")
                                .foregroundColor(.green)
                        }

                        ForEach(reproductor.playlists) { lista in
                            NavigationLink {
                                PlaylistDetalleView(
                                    reproductor: reproductor,
                                    playlistID: lista.id
                                )
                            } label: {
                                HStack(spacing: 12) {
                                    PortadaPlaylist(playlist: lista)
                                        .frame(width: 52, height: 52)

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(lista.nombre)
                                            .font(.headline)
                                            .foregroundColor(.white)
                                            .lineLimit(1)
                                        Text("Playlist • \(lista.canciones.count) canciones")
                                            .font(.caption)
                                            .foregroundColor(.gray)
                                    }
                                }
                            }
                        }
                    } header: {
                        Text("Tus playlists")
                    }
                }

                Section("Música descargada") {
                    if reproductor.descargas.isEmpty {
                        Text("Todavía no tienes descargas.")
                            .foregroundColor(.gray)
                    } else if descargasFiltradas.isEmpty {
                        Text("No hay descargas que coincidan con \"\(textoBusqueda)\".")
                            .foregroundColor(.gray)
                    } else {
                        ForEach(descargasFiltradas) { cancion in
                            Button {
                                reproductor.tocar(
                                    cancion,
                                    de: descargasFiltradas
                                )
                            } label: {
                                FilaCancion(cancion: cancion, reproductor: reproductor)
                            }
                        }
                    }
                }

                Section {
                    if reproductor.recientes.isEmpty {
                        Text("Aquí aparecerán las canciones que escuches.")
                            .foregroundColor(.gray)
                    } else if recientesFiltradas.isEmpty {
                        Text("No hay recientes que coincidan.")
                            .foregroundColor(.gray)
                    } else {
                        ForEach(recientesFiltradas) { cancion in
                            Button {
                                reproductor.tocar(
                                    cancion,
                                    de: recientesFiltradas
                                )
                            } label: {
                                FilaCancion(cancion: cancion, reproductor: reproductor)
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("Recientes")
                        Spacer()
                        if !reproductor.recientes.isEmpty && !buscando {
                            Button("Borrar") {
                                reproductor.borrarRecientes()
                            }
                            .font(.caption)
                            .foregroundColor(.green)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.black)
            .navigationTitle("Tu biblioteca")
            .searchable(
                text: $textoBusqueda,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Buscar en tu biblioteca"
            )
            .alert("Nueva playlist", isPresented: $pidiendoNombre) {
                TextField("Nombre", text: $nombreNueva)
                Button("Cancelar", role: .cancel) { }
                Button("Crear") {
                    reproductor.crearPlaylist(nombreNueva)
                }
            } message: {
                Text("Ponle nombre a tu playlist")
            }
        }
    }
}

// MARK: - AGREGAR A PLAYLIST

struct SelectorPlaylistView: View {
    @ObservedObject var reproductor: Reproductor
    let cancion: Cancion
    @Environment(\.dismiss) private var dismiss

    @State private var pidiendoNombre = false
    @State private var nombreNueva = ""

    var body: some View {
        NavigationStack {
            List {
                Button {
                    nombreNueva = ""
                    pidiendoNombre = true
                } label: {
                    Label("Nueva playlist", systemImage: "plus")
                        .font(.headline)
                        .foregroundColor(.green)
                }

                if !reproductor.playlists.isEmpty {
                    Section("Tus playlists") {
                        ForEach(reproductor.playlists) { lista in
                            Button {
                                reproductor.alternarEnPlaylist(cancion, lista.id)
                            } label: {
                                HStack(spacing: 12) {
                                    PortadaPlaylist(playlist: lista)
                                        .frame(width: 48, height: 48)

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(lista.nombre)
                                            .foregroundColor(.white)
                                            .lineLimit(1)
                                        Text("\(lista.canciones.count) canciones")
                                            .font(.caption)
                                            .foregroundColor(.gray)
                                    }

                                    Spacer()

                                    Image(
                                        systemName: reproductor.estaEnPlaylist(cancion, lista.id)
                                            ? "checkmark.circle.fill" : "circle"
                                    )
                                    .font(.title2)
                                    .foregroundColor(
                                        reproductor.estaEnPlaylist(cancion, lista.id) ? .green : .gray
                                    )
                                }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.black)
            .navigationTitle("Agregar a playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                        .foregroundColor(.green)
                }
            }
            .alert("Nueva playlist", isPresented: $pidiendoNombre) {
                TextField("Nombre", text: $nombreNueva)
                Button("Cancelar", role: .cancel) { }
                Button("Crear") {
                    let nueva = reproductor.crearPlaylist(nombreNueva)
                    reproductor.alternarEnPlaylist(cancion, nueva.id)
                }
            } message: {
                Text("Ponle nombre a tu playlist")
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - PORTADA DE PLAYLIST (mosaico con las primeras 4 portadas)

struct PortadaPlaylist: View {
    let playlist: Playlist

    var body: some View {
        let portadas = Array(playlist.canciones.prefix(4).map { $0.urlPortada })
        Group {
            if portadas.count >= 4 {
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        PortadaCancion(url: portadas[0])
                        PortadaCancion(url: portadas[1])
                    }
                    HStack(spacing: 0) {
                        PortadaCancion(url: portadas[2])
                        PortadaCancion(url: portadas[3])
                    }
                }
            } else if let primera = portadas.first {
                PortadaCancion(url: primera)
            } else {
                ZStack {
                    Color(white: 0.2)
                    Image(systemName: "music.note.list")
                        .foregroundColor(.gray)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

// MARK: - DETALLE DE PLAYLIST

struct PlaylistDetalleView: View {
    @ObservedObject var reproductor: Reproductor
    let playlistID: UUID
    @Environment(\.dismiss) private var dismiss

    @State private var renombrando = false
    @State private var nuevoNombre = ""
    @State private var confirmandoBorrar = false

    private var playlist: Playlist? {
        reproductor.playlists.first { $0.id == playlistID }
    }

    var body: some View {
        List {
            if let playlist {
                Section {
                    VStack(spacing: 12) {
                        PortadaPlaylist(playlist: playlist)
                            .frame(width: 190, height: 190)
                            .shadow(color: .black.opacity(0.5), radius: 14, y: 8)

                        Text(playlist.nombre)
                            .font(.title2.bold())
                            .foregroundColor(.white)

                        Text("\(playlist.canciones.count) canciones")
                            .font(.caption)
                            .foregroundColor(.gray)

                        if let primera = playlist.canciones.first {
                            Button {
                                reproductor.reproducir(primera, de: playlist.canciones)
                            } label: {
                                Label("Reproducir", systemImage: "play.fill")
                                    .font(.headline)
                                    .foregroundColor(.black)
                                    .padding(.horizontal, 28)
                                    .frame(height: 44)
                                    .background(Color.green)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .listRowBackground(Color.clear)
                }

                Section {
                    if playlist.canciones.isEmpty {
                        Text("Agrega canciones desde los 3 puntos ⋯ del reproductor.")
                            .foregroundColor(.gray)
                    } else {
                        ForEach(playlist.canciones) { cancion in
                            Button {
                                reproductor.tocar(cancion, de: playlist.canciones)
                            } label: {
                                FilaCancion(cancion: cancion, reproductor: reproductor)
                            }
                        }
                        .onDelete { indices in
                            reproductor.quitarDePlaylist(playlistID, en: indices)
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.black)
        .navigationTitle(playlist?.nombre ?? "Playlist")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button {
                        nuevoNombre = playlist?.nombre ?? ""
                        renombrando = true
                    } label: {
                        Label("Cambiar nombre", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        confirmandoBorrar = true
                    } label: {
                        Label("Eliminar playlist", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundColor(.white)
                }
            }
        }
        .alert("Cambiar nombre", isPresented: $renombrando) {
            TextField("Nombre", text: $nuevoNombre)
            Button("Cancelar", role: .cancel) { }
            Button("Guardar") {
                reproductor.renombrarPlaylist(playlistID, a: nuevoNombre)
            }
        }
        .confirmationDialog(
            "¿Eliminar esta playlist?",
            isPresented: $confirmandoBorrar,
            titleVisibility: .visible
        ) {
            Button("Eliminar", role: .destructive) {
                reproductor.borrarPlaylist(playlistID)
                dismiss()
            }
        }
    }
}

// MARK: - FILA (COLA DE REPRODUCCIÓN)

struct ColaView: View {
    @ObservedObject var reproductor: Reproductor
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let actual = reproductor.cancionActual {
                    Section("Sonando ahora") {
                        FilaCancion(cancion: actual, reproductor: reproductor)
                    }
                }

                Section("Siguientes") {
                    let siguientes = reproductor.siguientesEnCola
                    if siguientes.isEmpty {
                        Text("No hay más canciones en la fila. Usa \"Agregar a la cola\" en los 3 puntos ⋯.")
                            .foregroundColor(.gray)
                    } else {
                        ForEach(Array(siguientes.enumerated()), id: \.offset) { _, cancion in
                            Button {
                                reproductor.tocar(cancion)
                            } label: {
                                FilaCancion(cancion: cancion, reproductor: reproductor)
                            }
                        }
                        .onDelete { indices in
                            reproductor.quitarDeSiguientes(en: indices)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.black)
            .navigationTitle("Fila")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                        .foregroundColor(.green)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - BOTÓN DE DESCARGA

struct BotonDescarga: View {
    @ObservedObject var reproductor: Reproductor
    let cancion: Cancion

    private var descargada: Bool {
        reproductor.estaDescargada(cancion)
    }

    private var descargando: Bool {
        reproductor.descargandoKeys.contains(cancion.clave)
    }

    private var progreso: Double {
        reproductor.progresoDescarga[cancion.clave] ?? 0
    }

    var body: some View {
        Button {
            reproductor.descargar(cancion)
        } label: {
            VStack(spacing: 4) {
                if descargando {
                    ZStack {
                        Circle()
                            .stroke(Color.gray.opacity(0.3), lineWidth: 3)

                        Circle()
                            .trim(from: 0, to: progreso)
                            .stroke(
                                Color.green,
                                style: StrokeStyle(
                                    lineWidth: 3,
                                    lineCap: .round
                                )
                            )
                            .rotationEffect(.degrees(-90))

                        Text(progreso > 0
                             ? "\(Int(progreso * 100))"
                             : "…")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.green)
                    }
                    .frame(width: 30, height: 30)
                } else {
                    Image(systemName: descargada
                          ? "checkmark.circle.fill"
                          : "arrow.down.circle")
                        .font(.system(size: 27))
                        .foregroundColor(descargada ? .green : .white)
                }
            }
            .frame(width: 38, height: 38)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(descargada || descargando)
    }
}

// MARK: - FILA DE CANCIÓN

struct FilaCancion: View {
    let cancion: Cancion
    var reproductor: Reproductor? = nil

    private var esActual: Bool {
        reproductor?.cancionActual?.clave == cancion.clave
    }

    var body: some View {
        HStack(spacing: 12) {
            PortadaCancion(url: cancion.urlPortada)
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 5) {
                Text(cancion.titulo)
                    .font(.headline)
                    .foregroundColor(esActual ? .green : .white)
                    .lineLimit(1)

                TextoVerificado(cancion.artista)
                    .font(.caption)
                    .foregroundColor(.gray)
                    .lineLimit(1)
            }

            Spacer()

            if let reproductor {
                EstadoFila(cancion: cancion, reproductor: reproductor)
                    .font(.title2)
            } else {
                Image(systemName: "play.circle.fill")
                    .foregroundColor(.green)
                    .font(.title2)
            }
        }
    }
}

// MARK: - ESTADO DE LA FILA (play / pausa + barritas que se mueven)

struct EstadoFila: View {
    let cancion: Cancion
    @ObservedObject var reproductor: Reproductor

    var body: some View {
        let esActual = reproductor.cancionActual?.clave == cancion.clave
        let sonando = esActual && reproductor.reproduciendo

        HStack(spacing: 10) {
            if esActual {
                BarrasSonando(activo: sonando)
                    .frame(width: 20, height: 18)
                    .transition(.scale.combined(with: .opacity))
            }

            Image(systemName: sonando ? "pause.circle.fill" : "play.circle.fill")
                .foregroundColor(.green)
        }
        .animation(.easeInOut(duration: 0.2), value: esActual)
        .animation(.easeInOut(duration: 0.2), value: sonando)
    }
}

/// Barritas de ecualizador que se mueven mientras suena la canción
struct BarrasSonando: View {
    var activo: Bool
    var color: Color = .green

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !activo)) { contexto in
            let t = contexto.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                HStack(alignment: .bottom, spacing: geo.size.width * 0.12) {
                    ForEach(0..<4) { i in
                        let velocidad = [5.1, 7.3, 6.2, 8.4][i]
                        let fase = [0.0, 1.3, 2.6, 0.7][i]
                        let nivel = activo
                            ? 0.25 + 0.75 * abs(sin(t * velocidad / 2 + fase))
                            : 0.2
                        Capsule()
                            .fill(color)
                            .frame(height: geo.size.height * nivel)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
            }
        }
    }
}

// MARK: - MI CUENTA

struct CuentaView: View {
    @ObservedObject var reproductor: Reproductor

    @AppStorage("streamify_nombre")
    private var nombre = "Usuario Streamify"

    @AppStorage("streamify_correo")
    private var correo = ""

    @AppStorage("streamify_plan")
    private var plan = "Gratis"

    @State private var destino: DestinoCuenta?
    @State private var mostrarAviso = false

    enum DestinoCuenta: String, Identifiable {
        case perfil, configuracion, privacidad, planes, ayuda, acerca
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    AvatarStreamify(tamano: 110)
                        .padding(.top, 25)

                    Text("Mi cuenta")
                        .font(.largeTitle.bold())

                    Text(nombre)
                        .font(.title3.bold())

                    Text(correo.isEmpty ? "Tu música, a tu manera" : correo)
                        .foregroundColor(.gray)

                    Button {
                        destino = .perfil
                    } label: {
                        Label("Editar perfil", systemImage: "pencil")
                            .font(.headline)
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.green)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    HStack(spacing: 12) {
                        estadistica(
                            icono: "heart.fill",
                            numero: reproductor.favoritos.count,
                            nombre: "Favoritos"
                        )

                        estadistica(
                            icono: "arrow.down.circle.fill",
                            numero: reproductor.descargas.count,
                            nombre: "Descargas"
                        )
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("👑 Mi plan")
                            .font(.title2.bold())

                        HStack {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Streamify \(plan)")
                                    .font(.title3.bold())

                                Text(plan == "Gratis"
                                     ? "30 descargas • 16 next hoy • Con anuncios"
                                     : "Descargas ilimitadas • Mejor calidad • Sin anuncios")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                            }

                            Spacer()

                            Image(systemName: "crown.fill")
                                .font(.largeTitle)
                                .foregroundColor(.green)
                        }
                        .padding()
                        .background(Color(white: 0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 15))

                        Button {
                            destino = .planes
                        } label: {
                            Text("Ver todos los planes")
                                .font(.headline)
                                .foregroundColor(.green)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color(white: 0.14))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .leading, spacing: 15) {
                        Text("❤️ Mis favoritos")
                            .font(.title2.bold())

                        if reproductor.favoritos.isEmpty {
                            Text("Aquí aparecerán tus canciones favoritas.")
                                .foregroundColor(.gray)
                        } else {
                            ForEach(reproductor.favoritos) { cancion in
                                Button {
                                    reproductor.tocar(
                                        cancion,
                                        de: reproductor.favoritos
                                    )
                                } label: {
                                    FilaCancion(cancion: cancion, reproductor: reproductor)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Divider()

                    VStack(alignment: .leading, spacing: 15) {
                        Text("⬇️ Música descargada")
                            .font(.title2.bold())

                        if reproductor.descargas.isEmpty {
                            Text("Aquí aparecerán tus descargas.")
                                .foregroundColor(.gray)
                        } else {
                            ForEach(reproductor.descargas) { cancion in
                                Button {
                                    reproductor.tocar(
                                        cancion,
                                        de: reproductor.descargas
                                    )
                                } label: {
                                    FilaCancion(cancion: cancion, reproductor: reproductor)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Divider()

                    VStack(alignment: .leading, spacing: 5) {
                        Text("⚙️ Tu cuenta")
                            .font(.title2.bold())
                            .padding(.bottom, 8)

                        opcion("Configuración", icono: "gearshape.fill", destino: .configuracion)
                        opcion("Privacidad y seguridad", icono: "lock.shield.fill", destino: .privacidad)
                        opcion("Planes y suscripciones", icono: "crown.fill", destino: .planes)
                        opcion("Ayuda y soporte", icono: "questionmark.circle.fill", destino: .ayuda)
                        opcion("Acerca de Streamify", icono: "info.circle.fill", destino: .acerca)

                        Button {
                            mostrarAviso = true
                        } label: {
                            Label(
                                "Cerrar sesión",
                                systemImage: "rectangle.portrait.and.arrow.right"
                            )
                            .foregroundColor(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding()
            }
            .background(Color.black)
            .foregroundColor(.white)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $destino) { seleccion in
                NavigationStack {
                    pantalla(seleccion)
                        .toolbar {
                            ToolbarItem(placement: .navigationBarTrailing) {
                                Button("Listo") {
                                    destino = nil
                                }
                                .foregroundColor(.green)
                            }
                        }
                }
                .preferredColorScheme(.dark)
            }
            .confirmationDialog(
                "¿Cerrar sesión?",
                isPresented: $mostrarAviso,
                titleVisibility: .visible
            ) {
                Button("Cerrar sesión", role: .destructive) {
                    CuentaStreamify.cerrarSesion()
                }
                Button("Cancelar", role: .cancel) { }
            } message: {
                Text("Tu plan se queda guardado en tu cuenta. Vuelve a entrar con tu correo o con Google cuando quieras.")
            }
        }
    }

    private func opcion(
        _ titulo: String,
        icono: String,
        destino seleccion: DestinoCuenta
    ) -> some View {
        Button {
            destino = seleccion
        } label: {
            HStack(spacing: 15) {
                Image(systemName: icono)
                    .font(.title3)
                    .foregroundColor(.green)
                    .frame(width: 28)

                Text(titulo)
                    .foregroundColor(.white)

                Spacer()

                Image(systemName: "chevron.right")
                    .foregroundColor(.gray)
            }
            .padding(.vertical, 13)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func pantalla(_ seleccion: DestinoCuenta) -> some View {
        switch seleccion {
        case .perfil:
            PerfilStreamify(nombre: $nombre, correo: $correo)
        case .configuracion:
            ConfiguracionStreamify()
        case .privacidad:
            PrivacidadStreamify()
        case .planes:
            PlanesStreamify(plan: $plan)
        case .ayuda:
            InformacionStreamify(
                titulo: "Ayuda y soporte",
                mensaje: "Gracias por utilizar Streamify. Próximamente tendrás más opciones de soporte."
            )
        case .acerca:
            InformacionStreamify(
                titulo: "Acerca de Streamify",
                mensaje: "Streamify es tu espacio para descubrir, reproducir y guardar tu música favorita."
            )
        }
    }

    private func estadistica(
        icono: String,
        numero: Int,
        nombre: String
    ) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icono)
                .font(.title2)
                .foregroundColor(.green)

            Text("\(numero)")
                .font(.title.bold())

            Text(nombre)
                .font(.caption)
                .foregroundColor(.gray)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color(white: 0.13))
        .clipShape(RoundedRectangle(cornerRadius: 15))
    }
}

// MARK: - EDITAR PERFIL

struct PerfilStreamify: View {
    @Binding var nombre: String
    @Binding var correo: String

    @State private var confirmarSalir = false
    @State private var confirmarCancelar = false
    @State private var confirmarBorrar = false
    @State private var contrasenaBorrar = ""
    @State private var trabajando = false
    @State private var mensajeError = ""

    @AppStorage("streamify_plan") private var plan = "Gratis"
    @AppStorage(SuscripcionRegalo.claveVence) private var venceRegalo: Double = 0
    @AppStorage("streamify_con_contrasena") private var conContrasena = true

    @AppStorage("streamify_avatar_url")
    private var avatarURL = ""

    @AppStorage("streamify_avatar_data")
    private var avatarData = ""

    var body: some View {
        Form {
            Section("Información personal") {
                HStack(spacing: 15) {
                    AvatarStreamify(tamano: 65)

                    VStack(alignment: .leading) {
                        Text(nombre)
                            .font(.headline)

                        Text("Perfil de Streamify")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.vertical, 10)

                TextField("Nombre de usuario", text: $nombre)
                    .onSubmit {
                        let n = nombre
                        Task { await CuentaStreamify.cambiarNombre(n) }
                    }

                HStack {
                    Text("Correo")
                        .foregroundColor(.secondary)
                    Spacer()
                    Text(correo.isEmpty ? "—" : correo)
                        .foregroundColor(.secondary)
                }
            }

            Section("Tu fotografía") {
                Text("Para cambiar tu fotografía, puedes volver a seleccionarla desde la pantalla de registro.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section {
                Text("Tu nombre, correo y plan se guardan en tu cuenta de Streamify.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section("Tu plan") {
                HStack {
                    Text("Plan actual")
                    Spacer()
                    Text(plan).foregroundColor(.green).bold()
                }

                if plan != "Gratis" {
                    if venceRegalo > 0 {
                        HStack {
                            Text("Vence")
                            Spacer()
                            Text(SuscripcionRegalo.textoFecha(Date(timeIntervalSince1970: venceRegalo)))
                                .foregroundColor(.secondary)
                        }
                    }

                    Button(role: .destructive) {
                        confirmarCancelar = true
                    } label: {
                        if trabajando {
                            ProgressView()
                        } else {
                            Label("Cancelar plan", systemImage: "xmark.circle")
                        }
                    }
                    .disabled(trabajando)
                }
            }

            Section {
                Button(role: .destructive) {
                    confirmarSalir = true
                } label: {
                    Label("Cerrar sesión", systemImage: "rectangle.portrait.and.arrow.right")
                }

                Button(role: .destructive) {
                    contrasenaBorrar = ""
                    confirmarBorrar = true
                } label: {
                    Label("Borrar mi cuenta", systemImage: "trash")
                }
                .disabled(trabajando)
            } footer: {
                if !mensajeError.isEmpty {
                    Text(mensajeError).foregroundColor(.red)
                }
            }
        }
        .navigationTitle("Editar perfil")
        .confirmationDialog(
            "¿Cancelar tu plan \(plan)?",
            isPresented: $confirmarCancelar,
            titleVisibility: .visible
        ) {
            Button("Sí, cancelar mi plan", role: .destructive) {
                trabajando = true
                mensajeError = ""
                Task { @MainActor in
                    mensajeError = await CuentaStreamify.cancelarPlan() ?? ""
                    trabajando = false
                }
            }
            Button("No, conservarlo", role: .cancel) { }
        } message: {
            Text("Regresarás al plan Gratis ahora mismo y perderás los días que te quedan. No se puede deshacer.")
        }
        .alert("¿Borrar tu cuenta?", isPresented: $confirmarBorrar) {
            if conContrasena {
                SecureField("Tu contraseña", text: $contrasenaBorrar)
            }
            Button("Borrar para siempre", role: .destructive) {
                trabajando = true
                mensajeError = ""
                let pass = contrasenaBorrar
                Task { @MainActor in
                    mensajeError = await CuentaStreamify.borrarCuenta(contrasena: pass) ?? ""
                    trabajando = false
                }
            }
            Button("Cancelar", role: .cancel) { }
        } message: {
            Text(conContrasena
                 ? "Se borran tu cuenta, tu plan y tus datos. No se puede deshacer. Escribe tu contraseña para confirmar."
                 : "Se borran tu cuenta, tu plan y tus datos. No se puede deshacer.")
        }
        .onDisappear {
            let n = nombre.trimmingCharacters(in: .whitespaces)
            if !n.isEmpty { Task { await CuentaStreamify.cambiarNombre(n) } }
        }
        .confirmationDialog(
            "¿Cerrar sesión?",
            isPresented: $confirmarSalir,
            titleVisibility: .visible
        ) {
            Button("Cerrar sesión", role: .destructive) {
                CuentaStreamify.cerrarSesion()
            }
        } message: {
            Text("Tu plan se queda guardado en tu cuenta. Vuelve a entrar con tu correo cuando quieras.")
        }
    }
}

// MARK: - CONFIGURACIÓN

struct ConfiguracionStreamify: View {
    @AppStorage("streamify_plan")
    private var plan = "Gratis"

    @AppStorage("streamify_calidad_alta")
    private var calidadAlta = false

    @AppStorage("streamify_reproduccion")
    private var reproduccion = true

    @AppStorage("streamify_notificaciones")
    private var notificaciones = true

    @AppStorage("streamify_radio")
    private var radio = true

    @AppStorage("streamify_crossfade")
    private var crossfade: Double = 0

    private var esDePago: Bool {
        plan == "Premium" || plan == "Familiar"
    }

    var body: some View {
        Form {
            Section("Calidad de audio") {
                Toggle("Calidad de audio alta (320 kbps)", isOn: Binding(
                    get: { esDePago ? calidadAlta : false },
                    set: { nuevoValor in
                        if esDePago {
                            calidadAlta = nuevoValor
                        }
                    }
                ))
                .disabled(!esDePago)

                if !esDePago {
                    Text("Disponible en Streamify Premium y Familiar.")
                        .font(.caption)
                        .foregroundColor(.green)
                }
            }

            Section {
                Toggle("📻 Radio automática", isOn: $radio)

                Picker("🎚️ Crossfade", selection: $crossfade) {
                    Text("Apagado").tag(0.0)
                    Text("3 segundos").tag(3.0)
                    Text("6 segundos").tag(6.0)
                    Text("10 segundos").tag(10.0)
                }
            } header: {
                Text("Mezcla y radio")
            } footer: {
                Text("Radio: cuando se acaba tu lista, sigue con canciones parecidas. Crossfade: una canción se desvanece mientras entra la siguiente.")
            }

            Section("Reproducción y opciones") {
                Toggle("Reproducción automática", isOn: $reproduccion)
                Toggle("Avisarme de canciones nuevas", isOn: $notificaciones)
                    .onChange(of: notificaciones) { activo in
                        if activo {
                            AvisosNuevas.pedirPermiso()
                            AvisosNuevas.programar()
                        }
                    }

                Button("🔔 Probar notificación") {
                    AvisosNuevas.probar()
                }
                .disabled(!notificaciones)

                Button("Abrir permisos de notificaciones") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            }

            Section {
                Text(esDePago
                     ? "Tienes desbloqueada la calidad alta y todas las opciones de tu plan \(plan)."
                     : "En el plan Gratis la calidad es estándar. Actualiza a Premium o Familiar para activar mejor calidad y más opciones.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .navigationTitle("Configuración")
    }
}

// MARK: - PRIVACIDAD

struct PrivacidadStreamify: View {
    @AppStorage("streamify_actividad")
    private var actividad = true

    @AppStorage("streamify_perfil_visible")
    private var perfilVisible = false

    var body: some View {
        Form {
            Section("Privacidad") {
                Toggle("Compartir actividad musical", isOn: $actividad)
                Toggle("Mostrar perfil públicamente", isOn: $perfilVisible)
            }

            Section("Seguridad") {
                Label(
                    "Tu información permanece en este dispositivo",
                    systemImage: "lock.fill"
                )

                Text("Tu cuenta se guarda en el servidor de Streamify con contraseña cifrada. Puedes cancelar tu plan o borrar tu cuenta en Editar perfil.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .navigationTitle("Privacidad")
    }
}

// MARK: - PLANES

struct PlanesStreamify: View {
    @Binding var plan: String

    @AppStorage("streamify_calidad_alta")
    private var calidadAlta = false

    @AppStorage(SuscripcionRegalo.claveVence)
    private var venceRegalo: Double = 0

    @State private var mostrarCanjear = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 65))
                    .foregroundColor(.green)
                    .padding(.top, 20)

                Text("Elige tu experiencia")
                    .font(.title.bold())

                Text("Tu plan actual: \(plan)")
                    .foregroundColor(.gray)

                if plan != "Gratis", venceRegalo > 0 {
                    Text("Activo hasta el \(SuscripcionRegalo.textoFecha(Date(timeIntervalSince1970: venceRegalo)))")
                        .font(.subheadline.bold())
                        .foregroundColor(.green)
                }

                Link(destination: URL(string: "https://hypenmedia.duckdns.org/tienda")!) {
                    HStack(spacing: 14) {
                        Image(systemName: "cart.fill")
                            .font(.title2)
                            .foregroundColor(.black)
                            .frame(width: 48, height: 48)
                            .background(Color.white)
                            .clipShape(Circle())

                        VStack(alignment: .leading, spacing: 3) {
                            Text("Comprar tarjeta de regalo")
                                .font(.headline)
                                .foregroundColor(.white)
                            Text("Paga con Mercado Pago y recibe tu código")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }

                        Spacer()

                        Image(systemName: "arrow.up.right")
                            .foregroundColor(.gray)
                    }
                    .padding()
                    .background(Color(white: 0.13))
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                }

                Button {
                    mostrarCanjear = true
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "gift.fill")
                            .font(.title2)
                            .foregroundColor(.black)
                            .frame(width: 48, height: 48)
                            .background(Color.green)
                            .clipShape(Circle())

                        VStack(alignment: .leading, spacing: 3) {
                            Text("Canjear código de regalo")
                                .font(.headline)
                                .foregroundColor(.white)
                            Text("Activa Premium o Familiar con tu tarjeta")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }

                        Spacer()

                        Image(systemName: "chevron.right")
                            .foregroundColor(.gray)
                    }
                    .padding()
                    .background(Color(white: 0.13))
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .overlay {
                        RoundedRectangle(cornerRadius: 18)
                            .stroke(Color.green.opacity(0.6), lineWidth: 1.5)
                    }
                }
                .buttonStyle(.plain)

                tarjetaPlan(
                    nombre: "Gratis",
                    precio: "$0 / mes",
                    subtitulo: "Plan básico con límites diarios y anuncios",
                    icono: "music.note",
                    beneficios: [
                        "Hasta 30 canciones descargables",
                        "16 next por día (se reinician hasta mañana)",
                        "Calidad de audio estándar",
                        "Incluye anuncios"
                    ]
                )

                tarjetaPlan(
                    nombre: "Premium",
                    precio: "$80 MXN / mes",
                    subtitulo: "Plan individual de pago sin límites ni anuncios",
                    icono: "crown.fill",
                    beneficios: [
                        "Descargas ilimitadas",
                        "Next ilimitados todo el día",
                        "Mejor calidad de audio (Alta definición)",
                        "Sin anuncios",
                        "Más opciones: letras sincronizadas, colores y efectos neón",
                        "Modo sin conexión completo"
                    ]
                )

                tarjetaPlan(
                    nombre: "Familiar",
                    precio: "$180 MXN / mes",
                    subtitulo: "Plan de pago para compartir en familia",
                    icono: "person.2.fill",
                    beneficios: [
                        "Todo lo incluido en Streamify Premium",
                        "Hasta 6 cuentas o perfiles en familia",
                        "Descargas y next ilimitados",
                        "Mejor calidad de audio (Alta definición)",
                        "Sin anuncios y con todas las opciones desbloqueadas"
                    ]
                )
            }
            .padding()
        }
        .background(Color.black)
        .navigationTitle("Planes")
        .onAppear { SuscripcionRegalo.revisarVencimiento() }
        .sheet(isPresented: $mostrarCanjear) {
            CanjearCodigoView()
        }
    }

    private func tarjetaPlan(
        nombre: String,
        precio: String,
        subtitulo: String,
        icono: String,
        beneficios: [String]
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 6) {
                Image(systemName: icono)
                    .font(.largeTitle)
                    .foregroundColor(.green)

                Text("Streamify \(nombre)")
                    .font(.title2.bold())
                    .foregroundColor(.white)

                Text(precio)
                    .font(.headline)
                    .foregroundColor(.green)

                Text(subtitulo)
                    .font(.subheadline)
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 8) {
                ForEach(beneficios, id: \.self) { beneficio in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: nombre == "Gratis" ? "checkmark.circle" : "checkmark.circle.fill")
                            .foregroundColor(.green)

                        Text(beneficio)
                            .font(.subheadline)
                            .foregroundColor(.white)
                    }
                }
            }
            .padding(.vertical, 4)

            if plan == nombre {
                Text("PLAN ACTUAL")
                    .font(.caption.bold())
                    .foregroundColor(.green)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
            } else {
                if nombre == "Gratis" {
                    // El plan de pago se acaba solo cuando vence
                    Text("Tu plan regresa a Gratis cuando se vence")
                        .font(.caption)
                        .foregroundColor(.gray)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 4)
                } else {
                Button {
                    // Los planes de pago se activan con una tarjeta de regalo
                    mostrarCanjear = true
                } label: {
                    Text("Suscribirme a \(nombre)")
                        .font(.headline)
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.green)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(Color(white: 0.13))
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(
                    plan == nombre ? Color.green : Color.white.opacity(0.08),
                    lineWidth: plan == nombre ? 2 : 1
                )
        }
    }
}

// MARK: - INFORMACIÓN

struct InformacionStreamify: View {
    let titulo: String
    let mensaje: String

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "music.note")
                .font(.system(size: 65))
                .foregroundColor(.green)

            Text(titulo)
                .font(.title.bold())

            Text(mensaje)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        .navigationTitle(titulo)
    }
}

// MARK: - MINI REPRODUCTOR

struct MiniReproductor: View {
    @ObservedObject var reproductor: Reproductor
    @Binding var mostrarCompleto: Bool

    var body: some View {
        if let cancion = reproductor.cancionActual {
            HStack(spacing: 12) {
                Button {
                    mostrarCompleto = true
                } label: {
                    HStack(spacing: 12) {
                        PortadaCancion(url: cancion.urlPortada)
                            .frame(width: 55, height: 55)
                            .clipShape(RoundedRectangle(cornerRadius: 8))

                        VStack(alignment: .leading, spacing: 4) {
                            TextoMarquesina(
                                texto: cancion.titulo,
                                fuente: .headline,
                                color: .white
                            )

                            TextoVerificado(cancion.artista)
                                .font(.caption)
                                .foregroundColor(.gray)
                                .lineLimit(1)
                        }
                    }
                }
                .buttonStyle(.plain)

                Spacer(minLength: 5)

                Button {
                    reproductor.alternarPlayPausa()
                } label: {
                    Image(
                        systemName: reproductor.reproduciendo
                        ? "pause.fill"
                        : "play.fill"
                    )
                    .font(.title2)
                    .foregroundColor(.white)
                }

                Button {
                    mostrarCompleto = true
                } label: {
                    Image(systemName: "list.bullet")
                        .font(.title2)
                        .foregroundColor(.white)
                        .padding(.leading, 8)
                }
            }
            .padding(12)
            .background(Color(white: 0.16))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .contentShape(Rectangle())
        }
    }
}
