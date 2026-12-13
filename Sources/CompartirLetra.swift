import SwiftUI
import UIKit
import AVFoundation

// MARK: - COMPARTIR LETRA (imagen o video con la canción sonando, como Spotify)

/// Una línea de la letra con su tiempo (si la letra trae [mm:ss])
struct LineaLetra {
    let texto: String
    let tiempo: Double?
}

enum LectorLetra {
    /// Separa la letra en líneas y saca los tiempos [01:23.45]
    static func lineas(de letra: String) -> [LineaLetra] {
        let patron = try? NSRegularExpression(pattern: #"\[(\d+):(\d+(?:\.\d+)?)\]"#)
        var lista: [LineaLetra] = []
        for cruda in letra.components(separatedBy: .newlines) {
            let rango = NSRange(cruda.startIndex..., in: cruda)
            let marcas = patron?.matches(in: cruda, range: rango) ?? []
            let texto = (patron?.stringByReplacingMatches(in: cruda, range: rango, withTemplate: "") ?? cruda)
                .trimmingCharacters(in: .whitespaces)
            guard !texto.isEmpty else { continue }

            if marcas.isEmpty {
                lista.append(LineaLetra(texto: texto, tiempo: nil))
            } else {
                for m in marcas {
                    guard let r1 = Range(m.range(at: 1), in: cruda),
                          let r2 = Range(m.range(at: 2), in: cruda) else { continue }
                    let t = (Double(cruda[r1]) ?? 0) * 60 + (Double(cruda[r2]) ?? 0)
                    lista.append(LineaLetra(texto: texto, tiempo: t))
                }
            }
        }
        if lista.contains(where: { $0.tiempo != nil }) {
            lista.sort { ($0.tiempo ?? 0) < ($1.tiempo ?? 0) }
        }
        return lista
    }
}

// MARK: - Tarjeta (sirve para la imagen y para cada cuadro del video)

struct TarjetaLetra: View {
    let cancion: Cancion
    let portada: UIImage?
    let fondo: UIImage?
    let color: Color
    let lineas: [String]
    /// Línea que va sonando (en el video). nil = todas iluminadas
    var activa: Int? = nil
    /// Tiempo del video, para que el fondo se mueva poquito
    var t: Double = 0

    var body: some View {
        ZStack {
            Group {
                if let fondo {
                    Image(uiImage: fondo).resizable().aspectRatio(contentMode: .fill)
                        .scaleEffect(1.08 + 0.04 * sin(t * 0.6))
                        .offset(x: 10 * sin(t * 0.4))
                } else {
                    color
                }
            }
            .frame(width: 360, height: 640)
            .clipped()

            LinearGradient(colors: [color.opacity(0.55), .black.opacity(0.75)],
                           startPoint: .top, endPoint: .bottom)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "music.note")
                        .font(.system(size: 16, weight: .bold))
                    Text("Streamify")
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                }
                .foregroundColor(.white)
                .padding(.top, 34)

                Spacer()

                VStack(alignment: .leading, spacing: 14) {
                    Image(systemName: "quote.opening")
                        .font(.system(size: 34, weight: .black))
                        .foregroundColor(.white.opacity(0.85))

                    ForEach(Array(lineas.enumerated()), id: \.offset) { i, linea in
                        Text(linea)
                            .font(.system(size: lineas.count > 4 ? 23 : 27, weight: .heavy))
                            .foregroundColor(.white.opacity(activa == nil || activa == i ? 1 : 0.38))
                            .scaleEffect(activa == i ? 1.03 : 1, anchor: .leading)
                            .minimumScaleFactor(0.5)
                            .shadow(color: .black.opacity(0.35), radius: 6)
                    }
                }

                Spacer()

                HStack(spacing: 12) {
                    Group {
                        if let portada {
                            Image(uiImage: portada).resizable().aspectRatio(contentMode: .fill)
                        } else if cancion.urlPortada.hasPrefix(PortadaColor.prefijo) {
                            PortadaColores(clave: cancion.urlPortada)
                        } else {
                            Color.white.opacity(0.2)
                        }
                    }
                    .frame(width: 54, height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(cancion.titulo)
                            .font(.system(size: 17, weight: .bold))
                            .lineLimit(1)
                        Text(cancion.artista)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white.opacity(0.75))
                            .lineLimit(1)
                    }
                    .foregroundColor(.white)
                }
                .padding(.bottom, 40)
            }
            .padding(.horizontal, 28)
        }
        .frame(width: 360, height: 640)
        .background(Color.black)
        .clipped()
    }
}

// MARK: - Video de la letra con la canción

enum GeneradorVideoLetra {
    typealias ErrorVideo = GeneradorVideoTarjeta.ErrorVideo

    /// `tiempos`: cuándo empieza cada línea, contado desde el inicio del clip
    @MainActor
    static func crear(
        cancion: Cancion,
        portada: UIImage?,
        fondo: UIImage?,
        color: Color,
        lineas: [String],
        tiempos: [Double],
        audio: URL,
        inicio: Double,
        segundos: Double,
        progreso: @escaping (Double) -> Void
    ) async throws -> URL {
        let fps: Int32 = 15
        let total = Int(segundos * Double(fps))
        let carpeta = FileManager.default.temporaryDirectory
        let soloVideo = carpeta.appendingPathComponent("streamify-letra-\(UUID().uuidString).mp4")

        let writer = try AVAssetWriter(outputURL: soloVideo, fileType: .mp4)
        let entrada = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: 720,
            AVVideoHeightKey: 1280,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 4_000_000]
        ])
        entrada.expectsMediaDataInRealTime = false
        let adaptador = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: entrada,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: 720,
                kCVPixelBufferHeightKey as String: 1280
            ]
        )
        writer.add(entrada)
        guard writer.startWriting() else { throw ErrorVideo.noSePudo("No se pudo empezar el video") }
        writer.startSession(atSourceTime: .zero)

        // Bajar la canción mientras se dibujan los cuadros
        let tareaAudio = Task { try await GeneradorVideoTarjeta.archivoLocal(audio) }

        for i in 0..<total {
            let t = Double(i) / Double(fps)
            // La línea que va sonando: la última que ya empezó
            var activa: Int? = nil
            if !tiempos.isEmpty {
                activa = tiempos.lastIndex(where: { $0 <= t + 0.15 }) ?? 0
            }
            let cuadro = TarjetaLetra(
                cancion: cancion, portada: portada, fondo: fondo, color: color,
                lineas: lineas, activa: activa, t: t
            )
            let r = ImageRenderer(content: cuadro)
            r.scale = 2
            guard let cg = r.cgImage,
                  let buffer = GeneradorVideoTarjeta.pixelBuffer(de: cg, pool: adaptador.pixelBufferPool) else {
                continue
            }
            while !entrada.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 5_000_000)
            }
            adaptador.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps))

            if i % 4 == 0 {
                progreso(Double(i) / Double(total) * 0.85)
                try await Task.sleep(nanoseconds: 1_000_000)
            }
        }

        entrada.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw ErrorVideo.noSePudo("No se pudo guardar el video") }

        let archivoAudio = try await tareaAudio.value
        let final = carpeta.appendingPathComponent("Streamify-letra-\(UUID().uuidString.prefix(6)).mp4")
        try await GeneradorVideoTarjeta.mezclar(
            video: soloVideo, audio: archivoAudio, inicio: inicio, segundos: segundos, salida: final
        )
        try? FileManager.default.removeItem(at: soloVideo)
        progreso(1)
        return final
    }
}

// MARK: - Pantalla

struct CompartirLetraView: View {
    let cancion: Cancion
    /// Letra tal cual (con [mm:ss] si los trae)
    let letra: String
    /// Segundos que hay que sumar al tiempo de la letra para llegar al audio
    let desfase: Double
    /// Dónde va la canción ahorita (por si la letra no trae tiempos)
    let posicionActual: Double
    var alEscuchar: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var elegidas: [Int] = []
    @State private var portada: UIImage?
    @State private var fondo: UIImage?
    @State private var color: Color = .green
    @State private var imagen: UIImage?

    @State private var conMusica = true
    @State private var creando = false
    @State private var avance: Double = 0
    @State private var videoListo: URL?
    @State private var error = ""
    @State private var vistaPrevia: AVPlayer?

    private let verde = Color(red: 0.11, green: 0.84, blue: 0.38)
    private let maximo = 6

    private var lineas: [LineaLetra] { LectorLetra.lineas(de: letra) }
    private var tieneTiempos: Bool { lineas.contains { $0.tiempo != nil } }
    private var ordenadas: [Int] { elegidas.sorted() }
    private var textoElegido: [String] { ordenadas.map { lineas[$0].texto } }

    /// Desde dónde y cuánto dura el pedazo de canción
    private var clip: (inicio: Double, segundos: Double, tiempos: [Double]) {
        let ls = lineas
        guard tieneTiempos, let primera = ordenadas.first, let ultima = ordenadas.last,
              let t0 = ls[primera].tiempo else {
            return (max(posicionActual - 1, 0), 15, [])
        }
        // Termina cuando empieza la línea que sigue a la última elegida
        let finUltima = (ultima + 1 < ls.count ? ls[ultima + 1].tiempo : nil)
            ?? ((ls[ultima].tiempo ?? t0) + 4)
        let inicioLetra = max(t0 - 1, 0)
        let largo = min(max(finUltima + 1.2 - inicioLetra, 6), 30)
        let tiempos = ordenadas.map { max(($0 < ls.count ? ls[$0].tiempo : nil) ?? t0, 0) - inicioLetra }
        return (inicioLetra + desfase, largo, tiempos)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !elegidas.isEmpty {
                    encabezado
                } else {
                    Text("Toca las frases que quieras compartir (hasta \(maximo))")
                        .font(.subheadline)
                        .foregroundColor(.gray)
                        .padding()
                }

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(lineas.enumerated()), id: \.offset) { i, linea in
                            Button {
                                alternar(i)
                            } label: {
                                Text(linea.texto)
                                    .font(.system(size: 19, weight: .bold))
                                    .foregroundColor(elegidas.contains(i) ? .black : .white)
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background(elegidas.contains(i) ? Color.white : Color.white.opacity(0.06))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                            .disabled(creando)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 30)
                }
            }
            .background(
                LinearGradient(colors: [color.opacity(0.6), .black], startPoint: .top, endPoint: .center)
                    .ignoresSafeArea()
            )
            .navigationTitle("Compartir letra")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { pararVistaPrevia(); dismiss() }.foregroundColor(.white)
                }
            }
        }
        .preferredColorScheme(.dark)
        .task { await preparar() }
        .onDisappear { pararVistaPrevia() }
    }

    // MARK: Parte de arriba: vista previa + botones

    private var encabezado: some View {
        VStack(spacing: 10) {
            if let imagen {
                Image(uiImage: imagen)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 230)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .padding(.top, 10)
            }

            Picker("", selection: $conMusica) {
                Text("🎵 Video con música").tag(true)
                Text("🖼️ Imagen").tag(false)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 24)
            .disabled(creando)
            .onChange(of: conMusica) { _ in videoListo = nil }

            if conMusica {
                botonesVideo
            } else if let imagen {
                ShareLink(
                    item: Image(uiImage: imagen),
                    preview: SharePreview(cancion.titulo, image: Image(uiImage: imagen))
                ) {
                    botonVerde("Compartir imagen", icono: "square.and.arrow.up")
                }
                .padding(.horizontal, 24)
            }

            if !error.isEmpty {
                Text(error).font(.caption).foregroundColor(.red)
            }
        }
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var botonesVideo: some View {
        let c = clip
        if creando {
            VStack(spacing: 6) {
                ProgressView(value: avance)
                    .tint(verde)
                Text("Creando video… \(Int(avance * 100))%")
                    .font(.caption)
                    .foregroundColor(.gray)
            }
            .padding(.horizontal, 24)
        } else if let videoListo {
            ShareLink(item: videoListo) {
                botonVerde("Compartir video", icono: "square.and.arrow.up")
            }
            .padding(.horizontal, 24)
        } else {
            HStack(spacing: 10) {
                Button {
                    vistaPrevia == nil ? escuchar() : pararVistaPrevia()
                } label: {
                    Label(vistaPrevia == nil ? "Escuchar" : "Parar",
                          systemImage: vistaPrevia == nil ? "play.fill" : "stop.fill")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.white.opacity(0.15))
                        .clipShape(Capsule())
                }
                Button { crearVideo() } label: {
                    botonVerde("Crear video", icono: "film")
                }
            }
            .padding(.horizontal, 24)

            Text(tieneTiempos
                 ? "Suena justo en la parte que elegiste (\(Int(c.segundos)) seg)"
                 : "Esta letra no trae tiempos: usa la parte donde va la canción ahorita")
                .font(.caption)
                .foregroundColor(.gray)
        }
    }

    private func botonVerde(_ texto: String, icono: String) -> some View {
        Label(texto, systemImage: icono)
            .font(.headline)
            .foregroundColor(.black)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(verde)
            .clipShape(Capsule())
    }

    // MARK: Acciones

    private func alternar(_ i: Int) {
        if let pos = elegidas.firstIndex(of: i) {
            elegidas.remove(at: pos)
        } else if elegidas.count < maximo {
            elegidas.append(i)
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        videoListo = nil
        error = ""
        pararVistaPrevia()
        dibujar()
    }

    @MainActor
    private func dibujar() {
        guard !elegidas.isEmpty else { imagen = nil; return }
        let r = ImageRenderer(content: TarjetaLetra(
            cancion: cancion, portada: portada, fondo: fondo, color: color, lineas: textoElegido
        ))
        r.scale = 3
        imagen = r.uiImage
    }

    private func escuchar() {
        guard let url = URL(string: cancion.urlAudio) else { return }
        alEscuchar?()
        let c = clip
        let jugador = AVPlayer(url: url)
        jugador.seek(to: CMTime(seconds: c.inicio, preferredTimescale: 600))
        jugador.play()
        vistaPrevia = jugador
        DispatchQueue.main.asyncAfter(deadline: .now() + c.segundos + 1) { [jugador] in
            if vistaPrevia === jugador { pararVistaPrevia() }
        }
    }

    private func pararVistaPrevia() {
        vistaPrevia?.pause()
        vistaPrevia = nil
    }

    private func crearVideo() {
        guard let url = URL(string: cancion.urlAudio) else { return }
        pararVistaPrevia()
        error = ""
        avance = 0
        creando = true
        let c = clip
        let textos = textoElegido

        Task { @MainActor in
            do {
                videoListo = try await GeneradorVideoLetra.crear(
                    cancion: cancion, portada: portada, fondo: fondo, color: color,
                    lineas: textos, tiempos: c.tiempos,
                    audio: url, inicio: c.inicio, segundos: c.segundos,
                    progreso: { avance = $0 }
                )
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription ?? "No se pudo crear el video. Intenta otra vez."
            }
            creando = false
        }
    }

    private func preparar() async {
        if !cancion.urlPortada.hasPrefix(PortadaColor.prefijo) {
            portada = await ImagenesCache.compartido.imagen(cancion.urlPortada)
        }
        await MainActor.run {
            fondo = PreparadorTarjeta.fondo(cancion: cancion, portada: portada)
            color = PreparadorTarjeta.colores(de: portada).first ?? verde
            dibujar()
        }
    }
}
