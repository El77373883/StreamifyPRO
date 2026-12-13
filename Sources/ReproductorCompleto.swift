

import SwiftUI
import UIKit
import AVFoundation
#if canImport(Translation)
import Translation
#endif

// MARK: - VIDEO DE FONDO OPTIMIZADO

struct VideoFondoCanvas: UIViewRepresentable {

    let url: URL

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> VideoCanvasView {
        let vista = VideoCanvasView()
        vista.backgroundColor = .black

        context.coordinator.cargarVideo(
            url: url,
            en: vista
        )

        return vista
    }

    func updateUIView(
        _ uiView: VideoCanvasView,
        context: Context
    ) {
        uiView.playerLayer.frame = uiView.bounds
    }

    static func dismantleUIView(
        _ uiView: VideoCanvasView,
        coordinator: Coordinator
    ) {
        coordinator.detener()
    }

    final class VideoCanvasView: UIView {

        override class var layerClass: AnyClass {
            AVPlayerLayer.self
        }

        var playerLayer: AVPlayerLayer {
            layer as! AVPlayerLayer
        }

        private let indicador = UIActivityIndicatorView(style: .large)
        private let mensaje = UILabel()

        override init(frame: CGRect) {
            super.init(frame: frame)

            playerLayer.videoGravity = .resizeAspectFill
            playerLayer.backgroundColor = UIColor.black.cgColor

            indicador.color = .white
            indicador.translatesAutoresizingMaskIntoConstraints = false

            mensaje.textColor = .white
            mensaje.font = .systemFont(ofSize: 13, weight: .medium)
            mensaje.textAlignment = .center
            mensaje.numberOfLines = 4
            mensaje.translatesAutoresizingMaskIntoConstraints = false

            addSubview(indicador)
            addSubview(mensaje)

            NSLayoutConstraint.activate([
                indicador.centerXAnchor.constraint(equalTo: centerXAnchor),
                indicador.centerYAnchor.constraint(equalTo: centerYAnchor),

                mensaje.topAnchor.constraint(
                    equalTo: indicador.bottomAnchor,
                    constant: 12
                ),
                mensaje.centerXAnchor.constraint(equalTo: centerXAnchor),
                mensaje.leadingAnchor.constraint(
                    greaterThanOrEqualTo: leadingAnchor,
                    constant: 20
                ),
                mensaje.trailingAnchor.constraint(
                    lessThanOrEqualTo: trailingAnchor,
                    constant: -20
                )
            ])

            indicador.startAnimating()
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) no está implementado")
        }

        func mostrarError(_ motivo: String? = nil) {
            indicador.stopAnimating()
            if let motivo, !motivo.isEmpty {
                mensaje.text = "No se pudo cargar el video\n\(motivo)"
            } else {
                mensaje.text = "No se pudo cargar el video"
            }
        }

        func ocultarCarga() {
            indicador.stopAnimating()
            mensaje.text = nil
        }
    }

    @MainActor
    final class Coordinator {

        private var player: AVPlayer?
        private var itemObservacion: NSKeyValueObservation?
        private var playerObservacion: NSKeyValueObservation?
        private var finObservador: NSObjectProtocol?
        private var timeout: DispatchWorkItem?
        private var listo = false

        private weak var vista: VideoCanvasView?

        func cargarVideo(
            url: URL,
            en vista: VideoCanvasView
        ) {
            detener()

            self.vista = vista
            listo = false

            guard url.scheme == "https" || url.scheme == "http" else {
                vista.mostrarError("Link de video inválido")
                return
            }

            // Reproductor normal (sin AVPlayerLooper): más confiable con videos de internet
            let item = AVPlayerItem(url: url)
            item.preferredForwardBufferDuration = 3.0

            let nuevoPlayer = AVPlayer(playerItem: item)
            nuevoPlayer.isMuted = true
            nuevoPlayer.automaticallyWaitsToMinimizeStalling = true
            nuevoPlayer.actionAtItemEnd = .none

            player = nuevoPlayer
            vista.playerLayer.player = nuevoPlayer

            // Repetir en bucle al terminar
            finObservador = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemDidPlayToEndTime,
                object: item,
                queue: .main
            ) { [weak nuevoPlayer] _ in
                nuevoPlayer?.seek(to: .zero)
                nuevoPlayer?.play()
            }

            // Listo o error del video (ahora sí es el item que se reproduce)
            itemObservacion = item.observe(
                \.status,
                options: [.initial, .new]
            ) { [weak self] item, _ in
                let estado = item.status
                let error = item.error?.localizedDescription
                DispatchQueue.main.async {
                    guard let self else { return }
                    switch estado {
                    case .readyToPlay:
                        self.marcarListo()
                    case .failed:
                        self.fallar(error ?? "Error desconocido")
                    default:
                        break
                    }
                }
            }

            // Si ya está reproduciendo, quitar la ruedita
            playerObservacion = nuevoPlayer.observe(
                \.timeControlStatus,
                options: [.new]
            ) { [weak self] p, _ in
                let reproduciendo = p.timeControlStatus == .playing
                DispatchQueue.main.async {
                    if reproduciendo {
                        self?.marcarListo()
                    }
                }
            }

            // Nunca girar para siempre: a los 20 s mostrar el motivo
            let espera = DispatchWorkItem { [weak self] in
                guard let self, !self.listo else { return }
                let motivo = self.player?.currentItem?.error?.localizedDescription
                    ?? self.player?.reasonForWaitingToPlay?.rawValue
                    ?? "Tardó demasiado en cargar"
                self.fallar(motivo)
            }
            timeout = espera
            DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: espera)

            nuevoPlayer.play()
        }

        private func marcarListo() {
            guard !listo else { return }
            listo = true
            timeout?.cancel()
            vista?.ocultarCarga()
            player?.play()
        }

        private func fallar(_ motivo: String) {
            timeout?.cancel()
            vista?.mostrarError(motivo)
        }

        func detener() {
            timeout?.cancel()
            timeout = nil

            itemObservacion?.invalidate()
            itemObservacion = nil
            playerObservacion?.invalidate()
            playerObservacion = nil

            if let finObservador {
                NotificationCenter.default.removeObserver(finObservador)
            }
            finObservador = nil

            player?.pause()
            player?.replaceCurrentItem(with: nil)

            vista?.playerLayer.player = nil

            player = nil
            vista = nil
        }
    }
}

// MARK: - REPRODUCTOR COMPLETO

struct ReproductorCompleto: View {

    @ObservedObject var reproductor: Reproductor
    @EnvironmentObject private var buscador: Buscador
    @Environment(\.dismiss) private var dismiss

    @AppStorage("streamify_modo_visual")
    private var modoVisual = "video"

    @AppStorage("streamify_artistas_seguidos")
    private var artistasSeguidosRaw = ""

    @State private var progresoLocal: Double = 0
    @State private var arrastrando = false
    @State private var mostrarLetras = false
    @State private var artistaDetalle: Artista?
    @State private var mostrarArtistas = false
    @State private var mostrarOpciones = false
    @State private var mostrarSelectorPlaylist = false
    @State private var mostrarCola = false
    @State private var mostrarTraduccion = false
    @State private var mostrarTarjetaCancion = false
    @State private var mostrarCompartirLetra = false
    @State private var mostrarPersonalizacion = false

    // Personalización Premium del título
    @AppStorage("streamify_plan") private var planUsuario = "Gratis"
    @AppStorage("streamify_titulo_efecto") private var tituloEfecto = "Normal"
    @AppStorage("streamify_titulo_color") private var tituloColor = "blanco"
    @AppStorage("streamify_titulo_letra") private var tituloLetra = "Normal"

    private var estiloTitulo: EstiloTitulo {
        EstiloTitulo.actual(
            efecto: tituloEfecto,
            color: tituloColor,
            letra: tituloLetra,
            premium: PlanStreamify(planUsuario).esDePago
        )
    }

    private var cancion: Cancion? {
        reproductor.cancionActual
    }

    private var favorita: Bool {
        guard let cancion else { return false }
        return reproductor.esFavorita(cancion)
    }

    private var descargada: Bool {
        guard let cancion else { return false }
        return reproductor.estaDescargada(cancion)
    }

    private var descargando: Bool {
        guard let cancion else { return false }
        return reproductor.descargandoKeys.contains(cancion.clave)
    }

    private var avanceDescarga: Double {
        guard let cancion else { return 0 }
        return reproductor.progresoDescarga[cancion.clave] ?? 0
    }

    private var tieneVideoDisponible: Bool {
        guard let v = cancion?.urlVideo?.trimmingCharacters(in: .whitespacesAndNewlines),
              !v.isEmpty,
              URL(string: v) != nil else {
            return false
        }
        return true
    }

    private var mostrandoVideoDeFondo: Bool {
        modoVisual == "video" && tieneVideoDisponible
    }

    private var nombresArtistasCancion: [String] {
        guard let texto = cancion?.artista, !texto.isEmpty else {
            return []
        }

        let normalizado = texto
            .replacingOccurrences(of: " feat. ", with: "|", options: .caseInsensitive)
            .replacingOccurrences(of: " ft. ", with: "|", options: .caseInsensitive)
            .replacingOccurrences(of: " featuring ", with: "|", options: .caseInsensitive)
            .replacingOccurrences(of: " x ", with: "|", options: .caseInsensitive)
            .replacingOccurrences(of: " & ", with: "|")
            .replacingOccurrences(of: ",", with: "|")

        var vistos = Set<String>()
        var salida: [String] = []

        for parte in normalizado.split(separator: "|") {
            let limpio = parte.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !limpio.isEmpty else { continue }

            let clave = limpio.lowercased()

            if vistos.insert(clave).inserted {
                salida.append(limpio)
            }
        }

        return salida.isEmpty ? [texto] : salida
    }

    private var artistasDeLaCancion: [Artista] {
        nombresArtistasCancion.map { nombre in

            if let existente = buscador.artistas.first(where: {
                $0.name.localizedCaseInsensitiveCompare(nombre) == .orderedSame
            }) {
                return existente
            }

            let foto = buscador.recomendaciones.first(where: {
                $0.artista.localizedCaseInsensitiveContains(nombre)
                    && !$0.urlPortada.hasPrefix(PortadaColor.prefijo)
            })?.urlPortada ?? "https://archive.org/download/img-2782_202612/IMG_2782.jpeg"

            let idEstable = nombre.lowercased().unicodeScalars.reduce(7) {
                ($0 &* 31 &+ Int($1.value)) & 0x7FFFFFFF
            }

            return Artista(
                id: idEstable,
                name: nombre,
                picture_medium: foto,
                picture_big: foto,
                nb_fan: nil,
                nb_album: nil
            )
        }
    }

    private var cancionesSugeridas: [Cancion] {
        guard let cancion else { return [] }

        let nombresMinuscula = nombresArtistasCancion.map {
            $0.lowercased()
        }

        let relacionadas = buscador.recomendaciones.filter { item in
            guard item.clave != cancion.clave else { return false }

            let artistaItem = item.artista.lowercased()

            return nombresMinuscula.contains {
                artistaItem.contains($0)
            }
        }

        if !relacionadas.isEmpty {
            return Array(relacionadas.prefix(6))
        }

        let otras = buscador.recomendaciones.filter {
            $0.clave != cancion.clave
        }

        return Array(otras.prefix(6))
    }

    // Alto visible de la pantalla (para poner los controles abajo en modo video)
    @State private var altoVisible: CGFloat = 700

    // MARK: - ENCABEZADO

    private var encabezado: some View {

        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.title2)
                    .foregroundColor(.white)
            }

            Spacer()

            Text("Reproduciendo")
                .font(.headline)
                .foregroundColor(.white)

            Spacer()

            HStack(spacing: 14) {
                if tieneVideoDisponible {
                    Button {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            modoVisual = modoVisual == "video"
                                ? "foto" : "video"
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(
                                systemName: mostrandoVideoDeFondo
                                    ? "photo.fill" : "film.fill"
                            )
                            .font(.caption.bold())

                            Text(
                                mostrandoVideoDeFondo
                                    ? "Foto" : "Video"
                            )
                            .font(.caption.bold())
                        }
                        .foregroundColor(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.green)
                        .clipShape(Capsule())
                    }
                }

                menuOpciones
            }
        }
        .padding()
    }

    // MARK: - MENÚ DE LOS 3 PUNTOS (como Spotify)

    private var textoTemporizador: String {
        if reproductor.pararAlTerminar { return "Temporizador: al terminar la canción" }
        guard let fin = reproductor.finTemporizador else { return "Temporizador para dormir" }
        let minutos = max(1, Int(ceil(fin.timeIntervalSinceNow / 60)))
        return "Temporizador: \(minutos) min"
    }

    private var menuOpciones: some View {
        Button {
            mostrarOpciones = true
        } label: {
            Image(systemName: "ellipsis")
                .font(.title2)
                .foregroundColor(.white)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
    }

    /// Letra sin las marcas de tiempo [00:12.34], para traducirla
    private var letraPlana: String {
        reproductor.letra
            .replacingOccurrences(of: #"\[[0-9:.]+\]"#, with: "", options: .regularExpression)
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    /// Cierra la hoja de opciones y luego hace la acción (para abrir otra hoja)
    private func despuesDeCerrarOpciones(_ accion: @escaping () -> Void) {
        mostrarOpciones = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: accion)
    }

    private func filaOpcion(
        _ titulo: String,
        icono: String,
        color: Color = .white,
        accion: @escaping () -> Void
    ) -> some View {
        Button(action: accion) {
            HStack(spacing: 18) {
                Image(systemName: icono)
                    .font(.title3)
                    .foregroundColor(color)
                    .frame(width: 30)
                Text(titulo)
                    .font(.body)
                    .foregroundColor(.white)
                Spacer()
            }
            .padding(.horizontal, 22)
            .frame(height: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: HOJA DE OPCIONES (los 3 puntos, como Spotify)

    private var hojaOpciones: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let cancion {
                    // Encabezado: portada, título y colaboradores
                    HStack(spacing: 14) {
                        PortadaCancion(url: cancion.urlPortada)
                            .frame(width: 58, height: 58)
                            .clipShape(RoundedRectangle(cornerRadius: 6))

                        VStack(alignment: .leading, spacing: 4) {
                            Text(cancion.titulo)
                                .font(.headline)
                                .foregroundColor(.white)
                                .lineLimit(1)

                            HStack(spacing: 4) {
                                TextoVerificado(cancion.artista)
                                    .lineLimit(1)
                                Text("• \(cancion.album)")
                                    .lineLimit(1)
                            }
                            .font(.subheadline)
                            .foregroundColor(.gray)
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 26)
                    .padding(.bottom, 16)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        despuesDeCerrarOpciones { mostrarArtistas = true }
                    }

                    Divider().overlay(Color.white.opacity(0.12))

                    // Compartir
                    if let url = URL(string: cancion.urlAudio),
                       url.scheme?.hasPrefix("http") == true {
                        ShareLink(
                            item: url,
                            subject: Text(cancion.titulo),
                            message: Text("Escucha \(cancion.titulo) de \(cancion.artista) en Streamify 🎵")
                        ) {
                            HStack(spacing: 18) {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.title3)
                                    .frame(width: 30)
                                Text("Compartir enlace")
                                Spacer()
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 22)
                            .frame(height: 54)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    // Compartir como tarjeta (imagen para historias / WhatsApp)
                    filaOpcion("Compartir como tarjeta", icono: "photo.on.rectangle.angled", color: .green) {
                        despuesDeCerrarOpciones { mostrarTarjetaCancion = true }
                    }

                    // Compartir una frase de la letra como imagen
                    if !letraPlana.isEmpty {
                        filaOpcion("Compartir letra", icono: "text.quote", color: .green) {
                            despuesDeCerrarOpciones { mostrarCompartirLetra = true }
                        }
                    }

                    // Letra: traducir (iOS 17.4 o más nuevo) y pantalla completa
                    if !letraPlana.isEmpty {
                        if #available(iOS 17.4, *) {
                            filaOpcion("Letra • Traducir a otro idioma", icono: "character.bubble", color: .green) {
                                despuesDeCerrarOpciones { mostrarTraduccion = true }
                            }
                        }
                    }

                    filaOpcion("Letra en pantalla completa", icono: "quote.bubble") {
                        despuesDeCerrarOpciones { mostrarLetras = true }
                    }

                    filaOpcion(
                        PlanStreamify(planUsuario).esDePago
                            ? "Personalizar título y reproductor ✨"
                            : "Personalizar título ✨ (Premium)",
                        icono: "paintbrush.pointed.fill",
                        color: .yellow
                    ) {
                        despuesDeCerrarOpciones { mostrarPersonalizacion = true }
                    }

                    filaOpcion("Agregar a playlist", icono: "plus.circle") {
                        despuesDeCerrarOpciones { mostrarSelectorPlaylist = true }
                    }

                    filaOpcion(
                        favorita ? "Quitar de Tus me gusta" : "Agregar a Tus me gusta",
                        icono: favorita ? "heart.fill" : "heart",
                        color: favorita ? .green : .white
                    ) {
                        reproductor.alternarFavorito(cancion)
                    }

                    filaOpcion("Agregar a la cola", icono: "text.badge.plus") {
                        reproductor.agregarACola(cancion)
                        mostrarOpciones = false
                    }

                    filaOpcion("Ir a fila", icono: "list.bullet") {
                        despuesDeCerrarOpciones { mostrarCola = true }
                    }

                    if !descargada {
                        filaOpcion(
                            descargando ? "Descargando..." : "Descargar",
                            icono: "arrow.down.circle"
                        ) {
                            reproductor.descargar(cancion)
                        }
                        .disabled(descargando)
                    }

                    filaOpcion("Ver artistas", icono: "person.2") {
                        despuesDeCerrarOpciones { mostrarArtistas = true }
                    }

                    if tieneVideoDisponible {
                        filaOpcion(
                            mostrandoVideoDeFondo ? "Ver foto" : "Ver video",
                            icono: mostrandoVideoDeFondo ? "photo" : "film"
                        ) {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                modoVisual = modoVisual == "video" ? "foto" : "video"
                            }
                            mostrarOpciones = false
                        }
                    }

                    // Temporizador para dormir
                    Menu {
                        Button("Al terminar esta canción") {
                            reproductor.pararAlTerminarCancion()
                        }
                        ForEach([5, 15, 30, 45, 60, 90], id: \.self) { m in
                            Button("\(m) minutos") {
                                reproductor.programarTemporizador(minutos: m)
                            }
                        }
                        if reproductor.finTemporizador != nil || reproductor.pararAlTerminar {
                            Button("Cancelar temporizador", role: .destructive) {
                                reproductor.programarTemporizador(minutos: nil)
                            }
                        }
                    } label: {
                        HStack(spacing: 18) {
                            Image(systemName: "moon.zzz")
                                .font(.title3)
                                .foregroundColor(reproductor.finTemporizador == nil && !reproductor.pararAlTerminar ? .white : .green)
                                .frame(width: 30)
                            Text(textoTemporizador)
                                .foregroundColor(.white)
                            Spacer()
                        }
                        .padding(.horizontal, 22)
                        .frame(height: 54)
                        .contentShape(Rectangle())
                    }
                }
            }
            .padding(.bottom, 20)
        }
        .background(Color(white: 0.13).ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    // MARK: - INFO + PROGRESO + CONTROLES

    private var bloqueReproduccion: some View {
        VStack(spacing: 0) {

            HStack(spacing: 12) {
                if mostrandoVideoDeFondo {
                    PortadaCancion(url: cancion?.urlPortada ?? "")
                        .frame(width: 52, height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                VStack(alignment: .leading, spacing: 6) {
                    // Títulos largos se mueven solos (como Spotify)
                    TextoMarquesina(
                        texto: cancion?.titulo ?? "Sin canción",
                        fuente: .system(.title2, design: estiloTitulo.diseno).bold(),
                        color: estiloTitulo.color,
                        efecto: estiloTitulo.efecto
                    )

                    TextoMarquesina(
                        texto: cancion?.artista ?? "",
                        fuente: .headline,
                        color: mostrandoVideoDeFondo ? .white.opacity(0.8) : .gray,
                        verificado: true
                    )
                }
                // Tocar el título o los artistas abre la lista de artistas (como Spotify)
                .contentShape(Rectangle())
                .onTapGesture {
                    if !artistasDeLaCancion.isEmpty {
                        mostrarArtistas = true
                    }
                }

                Spacer()

                Button {
                    if let cancion {
                        reproductor.descargar(cancion)
                    }
                } label: {
                    if descargando {
                        ProgressView()
                            .tint(.green)
                            .frame(width: 34, height: 34)
                    } else {
                        Image(
                            systemName: descargada
                                ? "checkmark.circle.fill"
                                : "arrow.down.circle"
                        )
                        .font(.system(size: 30))
                        .foregroundColor(descargada ? .green : .white)
                    }
                }
                .disabled(descargada || descargando)

                Button {
                    if let cancion {
                        reproductor.alternarFavorito(cancion)
                    }
                } label: {
                    Image(
                        systemName: favorita
                            ? "heart.fill" : "plus.circle"
                    )
                    .font(.system(size: 30))
                    .foregroundColor(favorita ? .green : .white)
                }
            }
            .padding(.horizontal, 24)

            // MENSAJE DE DESCARGA

            if !reproductor.mensajeDescarga.isEmpty {
                Text(reproductor.mensajeDescarga)
                    .font(.caption)
                    .foregroundColor(.green)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
            }

            // PROGRESO DE DESCARGA

            if descargando {
                VStack(spacing: 9) {
                    HStack {
                        ProgressView()
                            .tint(.green)

                        Text("Descargando música...")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.85))

                        Spacer()

                        Text(
                            avanceDescarga > 0
                                ? "\(Int(avanceDescarga * 100))%"
                                : "Preparando"
                        )
                        .font(.caption.bold().monospacedDigit())
                        .foregroundColor(.green)
                    }

                    ProgressView(value: avanceDescarga)
                        .tint(.green)
                }
                .padding(.horizontal, 24)
                .padding(.top, 12)
            }

            // BARRA DE PROGRESO

            VStack(spacing: 8) {
                Slider(
                    value: $progresoLocal,
                    in: 0...1,
                    onEditingChanged: { editing in
                        arrastrando = editing

                        if !editing {
                            reproductor.cambiarProgreso(
                                a: progresoLocal
                            )
                        }
                    }
                )
                .tint(.white)

                HStack {
                    Text(
                        tiempo(
                            progresoLocal * reproductor.duracion
                        )
                    )

                    Spacer()

                    Text(
                        "-" + tiempo(
                            reproductor.duracion * (1 - progresoLocal)
                        )
                    )
                }
                .font(.caption2)
                .foregroundColor(
                    mostrandoVideoDeFondo
                        ? .white.opacity(0.8) : .gray
                )
            }
            .padding(.horizontal, 24)
            .padding(.top, mostrandoVideoDeFondo ? 16 : 20)
            .onChange(of: reproductor.progreso) { nuevo in
                if !arrastrando {
                    progresoLocal = nuevo
                }
            }

            // CONTROLES

            HStack(spacing: 25) {

                Button {
                    reproductor.alternarAleatorio()
                } label: {
                    Image(systemName: "shuffle")
                        .font(.title2)
                        .foregroundColor(
                            reproductor.aleatorio ? .green : .gray
                        )
                }

                Button {
                    reproductor.anterior()
                } label: {
                    Image(systemName: "backward.end.fill")
                        .font(.system(size: 30))
                        .foregroundColor(.white)
                }

                Button {
                    reproductor.alternarPlayPausa()
                } label: {
                    ZStack {
                        Circle()
                            .fill(.white)
                            .frame(
                                width: mostrandoVideoDeFondo ? 72 : 76,
                                height: mostrandoVideoDeFondo ? 72 : 76
                            )

                        Image(
                            systemName: reproductor.reproduciendo
                                ? "pause.fill" : "play.fill"
                        )
                        .font(
                            .system(
                                size: mostrandoVideoDeFondo ? 28 : 30
                            )
                        )
                        .foregroundColor(.black)
                    }
                }

                Button {
                    reproductor.siguiente()
                } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: 30))
                        .foregroundColor(.white)
                }

                Button {
                    reproductor.cambiarRepeticion()
                } label: {
                    Image(
                        systemName: reproductor.repetirModo == 2
                            ? "repeat.1" : "repeat"
                    )
                    .font(.title2)
                    .foregroundColor(
                        reproductor.repetirModo == 0
                            ? .gray : .green
                    )
                }
            }
            .padding(.top, mostrandoVideoDeFondo ? 20 : 28)
        }
    }

    var body: some View {
        ZStack {
            // Mide el alto visible (sin barra de estado ni indicador de inicio)
            GeometryReader { geo in
                Color.clear
                    .onAppear { altoVisible = geo.size.height }
                    .onChange(of: geo.size.height) { nuevo in
                        altoVisible = nuevo
                    }
            }

            Color(red: 0.07, green: 0.07, blue: 0.07)
                .ignoresSafeArea()

            if mostrandoVideoDeFondo,
               let videoStr = cancion?.urlVideo,
               let videoURL = URL(string: videoStr) {

                VideoFondoCanvas(url: videoURL)
                    .id(videoURL.absoluteString)
                    .ignoresSafeArea()
                    .overlay(
                        LinearGradient(
                            colors: [
                                Color.black.opacity(0.35),
                                Color.black.opacity(0.55),
                                Color.black.opacity(0.88)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .ignoresSafeArea()
                    )
            }

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {

                    if mostrandoVideoDeFondo {

                        // MODO VIDEO (como Spotify): el video llena la pantalla
                        // y la info + controles quedan abajo del primer "pantallazo"
                        ZStack(alignment: .top) {
                            VStack(spacing: 0) {
                                LineaActualLetra(reproductor: reproductor)
                                    .padding(.horizontal, 24)
                                    .padding(.bottom, 18)

                                bloqueReproduccion
                            }
                            .padding(.bottom, 28)
                            .frame(
                                maxWidth: .infinity,
                                minHeight: altoVisible,
                                alignment: .bottom
                            )

                            encabezado
                        }

                    } else {

                        encabezado

                        Spacer(minLength: 12)

                        PortadaCancion(url: cancion?.urlPortada ?? "")
                            .frame(width: 320, height: 320)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(
                                        Color.white.opacity(0.12),
                                        lineWidth: 1
                                    )
                            )
                            .shadow(
                                color: .black.opacity(0.5),
                                radius: 20,
                                y: 10
                            )
                            .padding(.bottom, 30)

                        bloqueReproduccion

                        Spacer(minLength: 12)
                    }

                    // LETRAS

                    LetrasGlowView(
                        reproductor: reproductor,
                        alExpandir: {
                            mostrarLetras = true
                        }
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, mostrandoVideoDeFondo ? 8 : 0)

                    // ARTISTAS

                    if !artistasDeLaCancion.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {

                            Text(
                                artistasDeLaCancion.count > 1
                                    ? "Artistas y colaboraciones"
                                    : "Artista"
                            )
                            .font(.headline.bold())
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)

                            ForEach(
                                Array(artistasDeLaCancion.enumerated()),
                                id: \.element.id
                            ) { indice, artista in

                                tarjetaArtistaSpotify(
                                    artista: artista,
                                    esPrincipal: indice == 0
                                )
                                .padding(.horizontal, 16)
                            }
                        }
                        .padding(.top, 20)
                    }

                    // SUGERENCIAS

                    if !cancionesSugeridas.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {

                            Text("Sugerencias para ti")
                                .font(.headline.bold())
                                .foregroundColor(.white)
                                .padding(.horizontal, 16)

                            ForEach(cancionesSugeridas) { sugerida in

                                Button {
                                    reproductor.reproducir(
                                        sugerida,
                                        de: buscador.recomendaciones.isEmpty
                                            ? cancionesSugeridas
                                            : buscador.recomendaciones
                                    )
                                } label: {
                                    HStack(spacing: 12) {
                                        PortadaCancion(
                                            url: sugerida.urlPortada
                                        )
                                        .frame(width: 52, height: 52)
                                        .clipShape(
                                            RoundedRectangle(cornerRadius: 8)
                                        )

                                        VStack(
                                            alignment: .leading,
                                            spacing: 4
                                        ) {
                                            Text(sugerida.titulo)
                                                .font(.subheadline.bold())
                                                .foregroundColor(.white)
                                                .lineLimit(1)

                                            Text(sugerida.artista)
                                                .font(.caption)
                                                .foregroundColor(.gray)
                                                .lineLimit(1)
                                        }

                                        Spacer()

                                        Image(systemName: "play.circle.fill")
                                            .font(.title2)
                                            .foregroundColor(.green)
                                    }
                                    .padding(10)
                                    .background(Color.white.opacity(0.06))
                                    .clipShape(
                                        RoundedRectangle(cornerRadius: 12)
                                    )
                                }
                                .buttonStyle(.plain)
                                .padding(.horizontal, 16)
                            }
                        }
                        .padding(.top, 20)
                    }
                }
                .padding(.bottom, 28)
            }
        }
        .onAppear {
            progresoLocal = reproductor.progreso

            if buscador.recomendaciones.isEmpty {
                buscador.cargarInicio()
            }
        }
        .onChange(of: reproductor.cancionActual?.clave) { _ in
            progresoLocal = 0
        }
        .fullScreenCover(isPresented: $mostrarLetras) {
            LetrasPantallaCompleta(reproductor: reproductor)
        }
        .sheet(item: $artistaDetalle) { artista in
            PerfilArtistaView(
                artista: artista,
                buscador: buscador,
                reproductor: reproductor
            )
        }
        .sheet(isPresented: $mostrarArtistas) {
            hojaArtistas
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $mostrarOpciones) {
            hojaOpciones
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $mostrarSelectorPlaylist) {
            if let cancion {
                SelectorPlaylistView(reproductor: reproductor, cancion: cancion)
            }
        }
        .sheet(isPresented: $mostrarCola) {
            ColaView(reproductor: reproductor)
        }
        .sheet(isPresented: $mostrarPersonalizacion) {
            PersonalizacionPremiumView(reproductor: reproductor)
        }
        .modifier(TraduccionLetra(mostrar: $mostrarTraduccion, texto: letraPlana))
        .sheet(isPresented: $mostrarCompartirLetra) {
            if let cancion {
                CompartirLetraView(
                    cancion: cancion,
                    letra: reproductor.letra,
                    desfase: (cancion.desfaseLetra ?? 0) + AjusteLetras.valor(cancion.clave),
                    posicionActual: reproductor.progreso * reproductor.duracion,
                    alEscuchar: { reproductor.pausar() }
                )
            }
        }
        .sheet(isPresented: $mostrarTarjetaCancion) {
            if let cancion {
                CompartirCancionView(
                    cancion: cancion,
                    inicioSugerido: reproductor.progreso * reproductor.duracion,
                    duracionCancion: reproductor.duracion,
                    alEscuchar: {
                        if reproductor.reproduciendo { reproductor.pausar() }
                    }
                )
            }
        }
    }

    // MARK: HOJA DE ARTISTAS (al tocar el título o los nombres)

    private var hojaArtistas: some View {
        ScrollView {
            VStack(spacing: 4) {
                ForEach(artistasDeLaCancion) { artista in
                    HStack(spacing: 14) {
                        Button {
                            abrirPerfilDesdeHoja(artista)
                        } label: {
                            HStack(spacing: 14) {
                                AsyncImage(url: URL(string: artista.fotografia)) { img in
                                    img.resizable().scaledToFill()
                                } placeholder: {
                                    Circle()
                                        .fill(Color.gray.opacity(0.25))
                                        .overlay(
                                            Image(systemName: "person.fill")
                                                .foregroundColor(.gray)
                                        )
                                }
                                .frame(width: 58, height: 58)
                                .clipShape(Circle())

                                VStack(alignment: .leading, spacing: 4) {
                                    TextoVerificado(artista.name)
                                        .font(.title3)
                                        .foregroundColor(.white)
                                        .lineLimit(1)

                                    Text("Artista")
                                        .font(.subheadline)
                                        .foregroundColor(.gray)
                                }

                                Spacer(minLength: 8)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        let siguiendo = estaSiguiendo(artista.name)

                        Button {
                            alternarSeguir(artista.name)
                        } label: {
                            Text(siguiendo ? "Siguiendo" : "Seguir")
                                .font(.subheadline.bold())
                                .foregroundColor(siguiendo ? .black : .white)
                                .padding(.horizontal, 16)
                                .frame(height: 36)
                                .background(siguiendo ? Color.white : Color.clear)
                                .overlay(
                                    Capsule().stroke(Color.white.opacity(0.6), lineWidth: 1)
                                )
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                }

                // Álbum / sencillo de la canción
                if let cancion {
                    HStack(spacing: 14) {
                        PortadaCancion(url: cancion.urlPortada)
                            .frame(width: 58, height: 58)
                            .clipShape(RoundedRectangle(cornerRadius: 6))

                        VStack(alignment: .leading, spacing: 4) {
                            Text(cancion.album)
                                .font(.title3)
                                .foregroundColor(.white)
                                .lineLimit(1)

                            Text(cancion.album == "Sencillo" ? "Sencillo" : "Álbum")
                                .font(.subheadline)
                                .foregroundColor(.gray)
                        }

                        Spacer(minLength: 8)

                        Button {
                            reproductor.alternarFavorito(cancion)
                        } label: {
                            Image(systemName: favorita ? "checkmark.circle.fill" : "plus.circle")
                                .font(.system(size: 30))
                                .foregroundColor(favorita ? .green : .white)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                }
            }
            .padding(.top, 24)
            .padding(.bottom, 20)
        }
        .background(Color(white: 0.13).ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private func abrirPerfilDesdeHoja(_ artista: Artista) {
        mostrarArtistas = false
        // Espera a que se cierre la hoja para abrir el perfil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            buscador.abrirArtista(artista)
            artistaDetalle = artista
        }
    }

    // MARK: SEGUIR ARTISTA

    private func estaSiguiendo(_ nombre: String) -> Bool {
        let lista = artistasSeguidosRaw
            .split(separator: "|")
            .map { String($0).lowercased() }

        return lista.contains(nombre.lowercased())
    }

    private func alternarSeguir(_ nombre: String) {
        var lista = artistasSeguidosRaw
            .split(separator: "|")
            .map { String($0) }
            .filter { !$0.isEmpty }

        if let idx = lista.firstIndex(where: {
            $0.caseInsensitiveCompare(nombre) == .orderedSame
        }) {
            lista.remove(at: idx)
        } else {
            lista.append(nombre)
        }

        artistasSeguidosRaw = lista.joined(separator: "|")
    }

    // MARK: TARJETA DE ARTISTA

    private func tarjetaArtistaSpotify(
        artista: Artista,
        esPrincipal: Bool
    ) -> some View {

        let siguiendo = estaSiguiendo(artista.name)

        return VStack(alignment: .leading, spacing: 0) {

            ZStack(alignment: .topLeading) {
                AsyncImage(url: URL(string: artista.fotografia)) { phase in
                    switch phase {
                    case .success(let img):
                        img.resizable().scaledToFill()

                    default:
                        Color(white: 0.16)
                            .overlay(
                                Image(systemName: "person.fill")
                                    .font(.largeTitle)
                                    .foregroundColor(.green)
                            )
                    }
                }
                .frame(height: 185)
                .frame(maxWidth: .infinity)
                .clipped()

                LinearGradient(
                    colors: [
                        .black.opacity(0.55),
                        .clear,
                        .black.opacity(0.85)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                Text("Acerca del artista")
                    .font(.headline.bold())
                    .foregroundColor(.white)
                    .padding(14)
            }
            .frame(height: 185)

            VStack(alignment: .leading, spacing: 10) {

                HStack(alignment: .center, spacing: 12) {

                    AsyncImage(url: URL(string: artista.fotografia)) { phase in
                        switch phase {
                        case .success(let img):
                            img.resizable().scaledToFill()

                        default:
                            Circle()
                                .fill(Color.white.opacity(0.12))
                                .overlay(
                                    Image(systemName: "mic.fill")
                                        .foregroundColor(.green)
                                )
                        }
                    }
                    .frame(width: 48, height: 48)
                    .clipShape(Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        TextoVerificado(artista.name)
                            .font(.title3.bold())
                            .foregroundColor(.white)
                            .lineLimit(1)

                        Text(
                            esPrincipal
                                ? "Artista principal"
                                : "Colaboración"
                        )
                        .font(.caption)
                        .foregroundColor(.gray)
                    }

                    Spacer()

                    Button {
                        alternarSeguir(artista.name)
                    } label: {
                        Text(siguiendo ? "Siguiendo" : "Seguir")
                            .font(.caption.bold())
                            .foregroundColor(
                                siguiendo ? .black : .white
                            )
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(
                                siguiendo ? Color.green : Color.clear
                            )
                            .overlay(
                                Capsule().stroke(
                                    siguiendo
                                        ? Color.green
                                        : Color.white.opacity(0.5),
                                    lineWidth: 1
                                )
                            )
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Text(
                    "Explora los lanzamientos y colaboraciones de \(artista.name) dentro de Streamify."
                )
                .font(.caption)
                .foregroundColor(.white.opacity(0.75))
                .lineLimit(3)

                Button {
                    buscador.abrirArtista(artista)
                    artistaDetalle = artista
                } label: {
                    Text("Ver perfil del artista")
                        .font(.caption.bold())
                        .foregroundColor(.green)
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
            .padding(16)
            .background(Color(white: 0.12))
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    private func tiempo(_ segundos: Double) -> String {
        guard segundos.isFinite, segundos >= 0 else {
            return "0:00"
        }

        return String(
            format: "%d:%02d",
            Int(segundos) / 60,
            Int(segundos) % 60
        )
    }
}

// MARK: - LETRAS GLOW SINCRONIZADAS

struct LetrasGlowView: View {

    @ObservedObject var reproductor: Reproductor

    var expandida: Bool = false
    var alExpandir: (() -> Void)? = nil

    @AppStorage("letrasColor") var colorLetra: String = "verde"
    @AppStorage("letrasEfecto") var efectoLetra: String = "brillo"

    private var colorBase: Color {
        EstiloLetras.color(colorLetra)
    }

    private var sombras: (Double, Double, Double, Double) {
        EstiloLetras.sombras(efectoLetra)
    }

    private struct Linea: Identifiable {
        let id: Int
        let tiempo: Double?
        let texto: String
    }

    private var lineas: [Linea] {

        reproductor.letra
            .components(separatedBy: .newlines)
            .enumerated()
            .compactMap { indice, linea in

                let limpia = linea.trimmingCharacters(
                    in: .whitespacesAndNewlines
                )

                guard !limpia.isEmpty else {
                    return nil
                }

                guard limpia.hasPrefix("["),
                      let cierre = limpia.firstIndex(of: "]") else {
                    return Linea(
                        id: indice,
                        tiempo: nil,
                        texto: limpia
                    )
                }

                let marca = String(
                    limpia[
                        limpia.index(after: limpia.startIndex)..<cierre
                    ]
                )

                let contenido = String(
                    limpia[limpia.index(after: cierre)...]
                )

                let partes = marca.split(separator: ":")

                guard partes.count == 2,
                      let minutos = Double(partes[0]),
                      let segundos = Double(partes[1]) else {
                    return Linea(
                        id: indice,
                        tiempo: nil,
                        texto: limpia
                    )
                }

                return Linea(
                    id: indice,
                    tiempo: minutos * 60 + segundos,
                    texto: contenido
                )
            }
    }

    // Segundos de la canción ajustados con la sincronía:
    // desfase del JSON (ej. intro del video) + ajuste manual del usuario
    private var segundosActuales: Double {
        let actual = reproductor.progreso * reproductor.duracion
        guard let cancion = reproductor.cancionActual else { return actual }
        let desfase = (cancion.desfaseLetra ?? 0) + AjusteLetras.valor(cancion.clave)
        return actual - desfase
    }

    // Calcula la línea activa sobre una lista YA procesada (no vuelve a leer la letra)
    private static func calcularIndiceActivo(
        en sincronizadas: [Linea],
        segundos: Double
    ) -> Int {
        // -1 = todavía no empieza la primera línea (no se marca ninguna)
        guard !sincronizadas.isEmpty else {
            return -1
        }

        return sincronizadas.lastIndex {
            ($0.tiempo ?? 0) <= segundos
        } ?? -1
    }

    var body: some View {

        // La letra se procesa UNA sola vez por actualización
        // (antes se procesaba completa por cada línea, 4 veces por segundo)
        let todas = lineas
        let sincronizadas = todas.filter { $0.tiempo != nil }
        let indiceActivo = Self.calcularIndiceActivo(
            en: sincronizadas,
            segundos: segundosActuales
        )

        VStack(alignment: .leading, spacing: 18) {

            if !expandida {
                HStack {
                    Image(systemName: "quote.bubble")
                        .foregroundColor(colorBase)

                    Text("LETRA DE LA CANCIÓN")
                        .font(.caption.bold())
                        .tracking(2)
                        .foregroundColor(.white)

                    Spacer()

                    if reproductor.cargandoLetra {
                        ProgressView()
                            .tint(.green)
                    }

                    if let alExpandir {
                        Button {
                            alExpandir()
                        } label: {
                            Image(
                                systemName: "arrow.up.left.and.arrow.down.right"
                            )
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 38, height: 38)
                            .background(Color.white.opacity(0.14))
                            .clipShape(Circle())
                        }
                    }
                }

                Divider()
                    .overlay(Color.white.opacity(0.12))
            }

            if reproductor.cargandoLetra {

                ProgressView("Buscando letra...")
                    .tint(.green)
                    .foregroundColor(.gray)
                    .frame(maxWidth: .infinity)
                    .padding()

            } else if todas.isEmpty {

                Text("No encontramos la letra de esta canción.")
                    .foregroundColor(.gray)
                    .frame(maxWidth: .infinity)
                    .padding()

            } else if sincronizadas.isEmpty {

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(todas) { linea in
                            Text(linea.texto)
                                .font(
                                    .system(
                                        size: expandida ? 24 : 19,
                                        weight: .semibold
                                    )
                                )
                                .foregroundColor(.white.opacity(0.8))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 12)
                }
                .frame(
                    maxHeight: expandida ? CGFloat.infinity : 220
                )

            } else {

                ScrollViewReader { proxy in

                    ScrollView(showsIndicators: false) {

                        VStack(alignment: .leading, spacing: 24) {

                            ForEach(
                                Array(sincronizadas.enumerated()),
                                id: \.element.id
                            ) { indice, linea in

                                let activa = indice == indiceActivo

                                Text(linea.texto)
                                    .font(
                                        .system(
                                            size: activa
                                                ? (expandida ? 32 : 25)
                                                : (expandida ? 26 : 19),
                                            weight: activa ? .bold : .semibold
                                        )
                                    )
                                    .foregroundStyle(
                                        activa
                                            ? EstiloLetras.relleno(
                                                color: colorBase,
                                                efecto: efectoLetra
                                            )
                                            : AnyShapeStyle(
                                                Color.white.opacity(0.35)
                                            )
                                    )
                                    .shadow(
                                        color: activa
                                            ? colorBase.opacity(sombras.1)
                                            : .clear,
                                        radius: activa ? sombras.0 : 0
                                    )
                                    .shadow(
                                        color: activa
                                            ? colorBase.opacity(sombras.3)
                                            : .clear,
                                        radius: activa ? sombras.2 : 0
                                    )
                                    .scaleEffect(
                                        activa ? 1.04 : 1.0,
                                        anchor: .leading
                                    )
                                    .animation(
                                        .easeInOut(duration: 0.3),
                                        value: activa
                                    )
                                    .id(linea.id)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 35)
                    }
                    .frame(
                        maxHeight: expandida ? CGFloat.infinity : 230
                    )
                    .onChange(of: indiceActivo) { nuevoIndice in

                        guard sincronizadas.indices.contains(nuevoIndice) else {
                            return
                        }

                        withAnimation(.easeInOut(duration: 0.4)) {
                            proxy.scrollTo(
                                sincronizadas[nuevoIndice].id,
                                anchor: .center
                            )
                        }
                    }
                    .onAppear {

                        guard sincronizadas.indices.contains(indiceActivo) else {
                            return
                        }

                        proxy.scrollTo(
                            sincronizadas[indiceActivo].id,
                            anchor: .center
                        )
                    }
                }
            }
        }
        .padding(expandida ? 0 : 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(maxHeight: expandida ? CGFloat.infinity : nil)
        .background(
            Group {
                if expandida {
                    Color.clear
                } else {
                    LinearGradient(
                        colors: [
                            colorBase.opacity(0.16),
                            Color.black.opacity(0.95),
                            Color.black
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
        )
        .clipShape(
            RoundedRectangle(cornerRadius: expandida ? 0 : 20)
        )
        .overlay(
            RoundedRectangle(cornerRadius: expandida ? 0 : 20)
                .stroke(
                    colorBase.opacity(0.18),
                    lineWidth: expandida ? 0 : 1
                )
        )
    }
}

// MARK: - LETRAS EN PANTALLA COMPLETA

struct LetrasPantallaCompleta: View {

    @ObservedObject var reproductor: Reproductor
    @Environment(\.dismiss) private var dismiss

    @AppStorage("letrasColor") var colorLetra: String = "verde"
    @State private var mostrarPersonalizar = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    EstiloLetras.color(colorLetra).opacity(0.35),
                    Color.black
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {

                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.title2)
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                    }

                    Spacer()

                    VStack(spacing: 2) {
                        Text(reproductor.cancionActual?.titulo ?? "")
                            .font(.headline)
                            .foregroundColor(.white)
                            .lineLimit(1)

                        TextoVerificado(reproductor.cancionActual?.artista ?? "")
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.7))
                            .lineLimit(1)
                    }

                    Spacer()

                    Button {
                        mostrarPersonalizar = true
                    } label: {
                        Circle()
                            .fill(
                                AngularGradient(
                                    colors: [
                                        .red, .orange, .yellow, .green,
                                        .cyan, .blue, .purple, .pink, .red
                                    ],
                                    center: .center
                                )
                            )
                            .frame(width: 30, height: 30)
                            .overlay(
                                Circle().stroke(Color.white, lineWidth: 2)
                            )
                            .frame(width: 44, height: 44)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)

                LetrasGlowView(
                    reproductor: reproductor,
                    expandida: true
                )
                .padding(.horizontal, 24)
                .padding(.top, 10)

                ControlSincroniaLetra(reproductor: reproductor)
                    .padding(.horizontal, 24)
                    .padding(.top, 8)

                VStack(spacing: 6) {
                    ProgressView(value: reproductor.progreso)
                        .tint(.white)

                    HStack {
                        Text(
                            tiempo(
                                reproductor.progreso * reproductor.duracion
                            )
                        )

                        Spacer()

                        Text(
                            "-" + tiempo(
                                reproductor.duracion * (1 - reproductor.progreso)
                            )
                        )
                    }
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.7))
                }
                .padding(.horizontal, 24)
                .padding(.top, 8)

                Button {
                    reproductor.alternarPlayPausa()
                } label: {
                    ZStack {
                        Circle()
                            .fill(.white)
                            .frame(width: 70, height: 70)

                        Image(
                            systemName: reproductor.reproduciendo
                                ? "pause.fill" : "play.fill"
                        )
                        .font(.system(size: 28))
                        .foregroundColor(.black)
                    }
                }
                .padding(.vertical, 16)
            }
        }
        .sheet(isPresented: $mostrarPersonalizar) {
            PersonalizarLetrasView()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    private func tiempo(_ segundos: Double) -> String {
        guard segundos.isFinite, segundos >= 0 else {
            return "0:00"
        }

        return String(
            format: "%d:%02d",
            Int(segundos) / 60,
            Int(segundos) % 60
        )
    }
}

// MARK: - TRADUCIR LETRA (traductor de Apple, iOS 17.4+)

struct TraduccionLetra: ViewModifier {
    @Binding var mostrar: Bool
    let texto: String

    @ViewBuilder
    func body(content: Content) -> some View {
        #if canImport(Translation)
        if #available(iOS 17.4, *) {
            content.translationPresentation(isPresented: $mostrar, text: texto)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

// MARK: - LÍNEA ACTUAL DE LA LETRA (MODO VIDEO, COMO SPOTIFY)

struct LineaActualLetra: View {

    @ObservedObject var reproductor: Reproductor

    private var textoActual: String {
        let letra = reproductor.letra
        guard !letra.isEmpty else { return "" }

        var segundos = reproductor.progreso * reproductor.duracion
        if let c = reproductor.cancionActual {
            segundos -= (c.desfaseLetra ?? 0) + AjusteLetras.valor(c.clave)
        }

        var actual = ""
        for linea in letra.components(separatedBy: .newlines) {
            let l = linea.trimmingCharacters(in: .whitespaces)
            guard l.hasPrefix("["), let cierre = l.firstIndex(of: "]") else { continue }
            let marca = l[l.index(after: l.startIndex)..<cierre].split(separator: ":")
            guard marca.count == 2,
                  let m = Double(marca[0]),
                  let sg = Double(marca[1]) else { continue }
            if m * 60 + sg <= segundos {
                actual = String(l[l.index(after: cierre)...])
                    .trimmingCharacters(in: .whitespaces)
            } else {
                break
            }
        }
        return actual
    }

    var body: some View {
        let texto = textoActual
        Text(texto)
            .font(.system(size: 26, weight: .bold))
            .foregroundColor(.white)
            .shadow(color: .black.opacity(0.6), radius: 6, y: 2)
            .lineLimit(3)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: 70, alignment: .bottomLeading)
            .animation(.easeInOut(duration: 0.25), value: texto)
    }
}

// MARK: - SINCRONÍA DE LETRA (AJUSTE POR CANCIÓN)

enum AjusteLetras {

    private static let llave = "StreamifyAjusteLetras"

    static func valor(_ clave: String) -> Double {
        let d = UserDefaults.standard.dictionary(forKey: llave) as? [String: Double]
        return d?[clave] ?? 0
    }

    static func guardar(_ valor: Double, para clave: String) {
        var d = (UserDefaults.standard.dictionary(forKey: llave) as? [String: Double]) ?? [:]
        d[clave] = abs(valor) < 0.01 ? nil : valor
        UserDefaults.standard.set(d, forKey: llave)
    }
}

struct ControlSincroniaLetra: View {

    @ObservedObject var reproductor: Reproductor
    @State private var ajuste: Double = 0

    private var clave: String {
        reproductor.cancionActual?.clave ?? ""
    }

    var body: some View {
        HStack(spacing: 10) {

            Button {
                cambiar(-0.5)
            } label: {
                Label("Antes", systemImage: "backward.fill")
                    .font(.caption.bold())
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .background(Color.white.opacity(0.14))
                    .clipShape(Capsule())
            }

            Spacer()

            Button {
                ajuste = 0
                AjusteLetras.guardar(0, para: clave)
            } label: {
                VStack(spacing: 1) {
                    Text("Sincronía (toca para reiniciar)")
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.6))
                    Text(String(format: "%+.1f s", ajuste))
                        .font(.caption.bold().monospacedDigit())
                }
            }

            Spacer()

            Button {
                cambiar(0.5)
            } label: {
                Label("Después", systemImage: "forward.fill")
                    .font(.caption.bold())
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .background(Color.white.opacity(0.14))
                    .clipShape(Capsule())
            }
        }
        .foregroundColor(.white)
        .onAppear {
            ajuste = AjusteLetras.valor(clave)
        }
        .onChange(of: clave) { nueva in
            ajuste = AjusteLetras.valor(nueva)
        }
    }

    private func cambiar(_ delta: Double) {
        guard !clave.isEmpty else { return }
        ajuste = ((ajuste + delta) * 10).rounded() / 10
        AjusteLetras.guardar(ajuste, para: clave)
    }
}

// MARK: - ESTILOS DE LETRA

struct OpcionColorLetra: Identifiable {
    let clave: String
    let nombre: String
    let color: Color

    var id: String { clave }
}

struct OpcionEfectoLetra: Identifiable {
    let clave: String
    let nombre: String

    var id: String { clave }
}

enum EstiloLetras {

    static let colores: [OpcionColorLetra] = [
        OpcionColorLetra(clave: "verde", nombre: "Verde", color: .green),
        OpcionColorLetra(clave: "cian", nombre: "Cian", color: .cyan),
        OpcionColorLetra(
            clave: "azul",
            nombre: "Azul",
            color: Color(red: 0.25, green: 0.5, blue: 1.0)
        ),
        OpcionColorLetra(clave: "morado", nombre: "Morado", color: .purple),
        OpcionColorLetra(clave: "rosa", nombre: "Rosa", color: .pink),
        OpcionColorLetra(clave: "rojo", nombre: "Rojo", color: .red),
        OpcionColorLetra(clave: "naranja", nombre: "Naranja", color: .orange),
        OpcionColorLetra(clave: "amarillo", nombre: "Amarillo", color: .yellow),
        OpcionColorLetra(clave: "blanco", nombre: "Blanco", color: .white)
    ]

    static let efectos: [OpcionEfectoLetra] = [
        OpcionEfectoLetra(clave: "brillo", nombre: "Brillo"),
        OpcionEfectoLetra(clave: "neon", nombre: "Neón"),
        OpcionEfectoLetra(clave: "sutil", nombre: "Sutil"),
        OpcionEfectoLetra(clave: "arcoiris", nombre: "Arcoíris"),
        OpcionEfectoLetra(clave: "ninguno", nombre: "Sin efecto")
    ]

    static func color(_ clave: String) -> Color {
        colores.first { $0.clave == clave }?.color ?? .green
    }

    static func sombras(
        _ efecto: String
    ) -> (Double, Double, Double, Double) {

        switch efecto {
        case "neon":
            return (8, 1.0, 32, 1.0)

        case "sutil":
            return (4, 0.5, 0, 0)

        case "arcoiris":
            return (10, 0.5, 20, 0.35)

        case "ninguno":
            return (0, 0, 0, 0)

        default:
            return (12, 0.95, 25, 0.65)
        }
    }

    static func relleno(
        color: Color,
        efecto: String
    ) -> AnyShapeStyle {

        if efecto == "arcoiris" {
            return AnyShapeStyle(
                LinearGradient(
                    colors: [
                        .red, .orange, .yellow, .green,
                        .cyan, .blue, .purple, .pink
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        }

        return AnyShapeStyle(color)
    }
}

// MARK: - PERSONALIZAR LETRAS

struct PersonalizarLetrasView: View {

    @AppStorage("letrasColor") var colorLetra: String = "verde"
    @AppStorage("letrasEfecto") var efectoLetra: String = "brillo"

    @Environment(\.dismiss) private var dismiss

    var body: some View {

        let color = EstiloLetras.color(colorLetra)
        let sombra = EstiloLetras.sombras(efectoLetra)

        ZStack {
            Color(red: 0.08, green: 0.08, blue: 0.08)
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {

                    Text("Personalizar letras")
                        .font(.title3.bold())
                        .foregroundColor(.white)

                    // VISTA PREVIA

                    Text("Hoy traigo las ganas")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(
                            EstiloLetras.relleno(
                                color: color,
                                efecto: efectoLetra
                            )
                        )
                        .shadow(
                            color: color.opacity(sombra.1),
                            radius: sombra.0
                        )
                        .shadow(
                            color: color.opacity(sombra.3),
                            radius: sombra.2
                        )
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 26)
                        .background(Color.black)
                        .clipShape(RoundedRectangle(cornerRadius: 16))

                    // COLORES

                    Text("COLOR")
                        .font(.caption.bold())
                        .tracking(2)
                        .foregroundColor(.gray)

                    LazyVGrid(
                        columns: Array(
                            repeating: GridItem(.flexible()),
                            count: 5
                        ),
                        spacing: 16
                    ) {
                        ForEach(EstiloLetras.colores) { item in
                            Button {
                                colorLetra = item.clave
                            } label: {
                                Circle()
                                    .fill(item.color)
                                    .frame(width: 46, height: 46)
                                    .overlay(
                                        Circle().stroke(
                                            Color.white,
                                            lineWidth: colorLetra == item.clave
                                                ? 3 : 0
                                        )
                                        .padding(-4)
                                    )
                            }
                        }
                    }
                    .padding(.vertical, 4)

                    // EFECTOS

                    Text("EFECTO")
                        .font(.caption.bold())
                        .tracking(2)
                        .foregroundColor(.gray)

                    VStack(spacing: 10) {
                        ForEach(EstiloLetras.efectos) { item in
                            Button {
                                efectoLetra = item.clave
                            } label: {
                                HStack {
                                    Text(item.nombre)
                                        .foregroundColor(.white)

                                    Spacer()

                                    if efectoLetra == item.clave {
                                        Image(
                                            systemName: "checkmark.circle.fill"
                                        )
                                        .foregroundColor(color)
                                    }
                                }
                                .padding(14)
                                .background(Color.white.opacity(0.08))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }

                    Button {
                        dismiss()
                    } label: {
                        Text("Listo")
                            .font(.headline)
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .padding(14)
                            .background(Color.white)
                            .clipShape(Capsule())
                    }
                    .padding(.top, 6)
                }
                .padding(20)
            }
        }
    }
}
