import SwiftUI
import UIKit
import AVFoundation

// MARK: - TARJETA PARA COMPARTIR UNA CANCIÓN (estilo historia)

struct TarjetaCancionCompartir: View {
    let cancion: Cancion
    let portada: UIImage?

    private let verde = Color(red: 0.11, green: 0.84, blue: 0.38)

    var body: some View {
        ZStack {
            // Fondo: la misma portada, borrosa y oscura
            fondoPortada
                .frame(width: 360, height: 640)
                .blur(radius: 40)
                .scaleEffect(1.3)
                .clipped()

            LinearGradient(
                colors: [.black.opacity(0.15), .black.opacity(0.55), .black.opacity(0.9)],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "music.note")
                        .font(.system(size: 18, weight: .bold))
                    Text("Streamify")
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                    Spacer()
                }
                .foregroundColor(.white)
                .padding(.horizontal, 28)
                .padding(.top, 34)

                Spacer()

                portadaGrande
                    .frame(width: 270, height: 270)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .shadow(color: .black.opacity(0.6), radius: 25, y: 12)

                VStack(spacing: 8) {
                    Text(cancion.titulo)
                        .font(.system(size: 28, weight: .heavy))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)

                    Text(cancion.artista)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white.opacity(0.75))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                }
                .padding(.horizontal, 28)
                .padding(.top, 26)

                // Barritas decorativas, como si estuviera sonando
                HStack(alignment: .center, spacing: 4) {
                    ForEach(0..<24) { i in
                        Capsule()
                            .fill(i < 9 ? verde : Color.white.opacity(0.35))
                            .frame(width: 4, height: CGFloat([10, 18, 26, 14, 30, 22, 12, 28, 20, 16][i % 10]))
                    }
                }
                .frame(height: 32)
                .padding(.top, 22)

                Spacer()

                HStack(spacing: 8) {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(verde)
                    Text("Escúchala en Streamify")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(Color.white.opacity(0.12))
                .clipShape(Capsule())
                .padding(.bottom, 40)
            }
        }
        .frame(width: 360, height: 640)
        .background(Color.black)
    }

    @ViewBuilder
    private var portadaGrande: some View {
        if let portada {
            Image(uiImage: portada)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else if cancion.urlPortada.hasPrefix(PortadaColor.prefijo) {
            PortadaColores(clave: cancion.urlPortada)
        } else {
            ZStack {
                Color(white: 0.2)
                Image(systemName: "music.note")
                    .font(.system(size: 80))
                    .foregroundColor(verde)
            }
        }
    }

    @ViewBuilder
    private var fondoPortada: some View {
        if let portada {
            Image(uiImage: portada)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else if cancion.urlPortada.hasPrefix(PortadaColor.prefijo) {
            PortadaColores(clave: cancion.urlPortada)
        } else {
            LinearGradient(
                colors: [verde, Color(red: 0.55, green: 0.35, blue: 0.95)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

// MARK: - TARJETA ANIMADA (un cuadro del video en el segundo "t")

struct TarjetaCancionAnimada: View {
    let cancion: Cancion
    let portada: UIImage?
    /// Fondo borroso ya preparado (para que cada cuadro salga rápido)
    let fondo: UIImage?
    let colores: [Color]
    let t: Double
    /// Si es clip con música: segundos que dura (para la barrita de tiempo)
    var duracionClip: Double? = nil
    var inicioCancion: Double = 0

    private let verde = Color(red: 0.11, green: 0.84, blue: 0.38)

    var body: some View {
        ZStack {
            // Fondo que se mueve despacito (efecto cámara)
            Group {
                if let fondo {
                    Image(uiImage: fondo)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    LinearGradient(colors: colores, startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
            .frame(width: 360, height: 640)
            .scaleEffect(1.18 + 0.08 * sin(t * 0.35))
            .offset(x: 14 * sin(t * 0.4), y: 18 * cos(t * 0.3))
            .clipped()

            // Luces de colores que flotan
            ForEach(0..<3, id: \.self) { i in
                let fi = Double(i)
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [colores[i % colores.count].opacity(0.55), .clear],
                            center: .center,
                            startRadius: 0,
                            endRadius: 170
                        )
                    )
                    .frame(width: 340, height: 340)
                    .offset(
                        x: 120 * sin(t * (0.5 + fi * 0.17) + fi * 2.1),
                        y: 220 * cos(t * (0.4 + fi * 0.13) + fi * 1.3)
                    )
                    .blendMode(.screen)
            }

            LinearGradient(
                colors: [.black.opacity(0.1), .black.opacity(0.45), .black.opacity(0.88)],
                startPoint: .top,
                endPoint: .bottom
            )

            // Notitas que suben
            ForEach(0..<7, id: \.self) { i in
                let fi = Double(i)
                let recorrido = (t * (34 + fi * 6) + fi * 113).truncatingRemainder(dividingBy: 760)
                Image(systemName: i % 2 == 0 ? "music.note" : "music.quarternote.3")
                    .font(.system(size: 14 + CGFloat(i % 3) * 6, weight: .bold))
                    .foregroundColor(.white.opacity(0.18 + 0.12 * Double(i % 3)))
                    .rotationEffect(.degrees(15 * sin(t * 1.3 + fi)))
                    .position(
                        x: 30 + CGFloat((i * 53) % 300) + 12 * sin(t + fi),
                        y: 700 - recorrido
                    )
            }

            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "music.note")
                        .font(.system(size: 18, weight: .bold))
                    Text("Streamify")
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                    Spacer()
                }
                .foregroundColor(.white)
                .padding(.horizontal, 28)
                .padding(.top, 34)

                Spacer()

                // Portada que "respira" al ritmo
                portadaGrande
                    .frame(width: 270, height: 270)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .shadow(color: colores[0].opacity(0.55), radius: 30 + 8 * sin(t * 3.2))
                    .scaleEffect(1 + 0.025 * sin(t * 3.2))
                    .rotation3DEffect(.degrees(4 * sin(t * 0.8)), axis: (x: 0, y: 1, z: 0))

                VStack(spacing: 8) {
                    Text(cancion.titulo)
                        .font(.system(size: 28, weight: .heavy))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)

                    Text(cancion.artista)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white.opacity(0.75))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                }
                .padding(.horizontal, 28)
                .padding(.top, 26)

                // Barritas que bailan
                HStack(alignment: .center, spacing: 4) {
                    ForEach(0..<24, id: \.self) { i in
                        let fi = Double(i)
                        let nivel = 0.25 + 0.75 * abs(sin(t * (4.1 + fi.truncatingRemainder(dividingBy: 5) * 0.9) + fi * 0.7))
                        Capsule()
                            .fill(avanceBarras > fi / 24 ? verde : Color.white.opacity(0.45))
                            .frame(width: 4, height: 6 + 28 * nivel)
                    }
                }
                .frame(height: 36)
                .padding(.top, 22)

                if let duracionClip {
                    VStack(spacing: 6) {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.25))
                                Capsule().fill(Color.white)
                                    .frame(width: geo.size.width * min(t / duracionClip, 1))
                            }
                        }
                        .frame(height: 4)

                        HStack {
                            Text(tiempo(inicioCancion + t))
                            Spacer()
                            Text(tiempo(inicioCancion + duracionClip))
                        }
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundColor(.white.opacity(0.7))
                    }
                    .padding(.horizontal, 44)
                    .padding(.top, 16)
                }

                Spacer()

                HStack(spacing: 8) {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(verde)
                    Text("Escúchala en Streamify")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(Color.white.opacity(0.12))
                .clipShape(Capsule())
                .scaleEffect(1 + 0.03 * sin(t * 2))
                .padding(.bottom, 40)
            }
        }
        .frame(width: 360, height: 640)
        .background(Color.black)
        .clipped()
    }

    private var avanceBarras: Double {
        if let duracionClip { return min(t / duracionClip, 1) }
        return 0.38
    }

    private func tiempo(_ s: Double) -> String {
        let total = max(Int(s), 0)
        return "\(total / 60):" + String(format: "%02d", total % 60)
    }

    @ViewBuilder
    private var portadaGrande: some View {
        if let portada {
            Image(uiImage: portada)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else if cancion.urlPortada.hasPrefix(PortadaColor.prefijo) {
            PortadaColores(clave: cancion.urlPortada)
        } else {
            ZStack {
                Color(white: 0.2)
                Image(systemName: "music.note")
                    .font(.system(size: 80))
                    .foregroundColor(verde)
            }
        }
    }
}

// MARK: - FONDO BORROSO Y COLORES DE LA PORTADA

enum PreparadorTarjeta {
    @MainActor
    static func fondo(cancion: Cancion, portada: UIImage?) -> UIImage? {
        let vista = Group {
            if let portada {
                Image(uiImage: portada)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else if cancion.urlPortada.hasPrefix(PortadaColor.prefijo) {
                PortadaColores(clave: cancion.urlPortada)
            } else {
                LinearGradient(
                    colors: [Color(red: 0.11, green: 0.84, blue: 0.38), Color(red: 0.55, green: 0.35, blue: 0.95)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
        .frame(width: 360, height: 640)
        .blur(radius: 40)
        .scaleEffect(1.3)
        .frame(width: 360, height: 640)
        .clipped()

        let r = ImageRenderer(content: vista)
        r.scale = 2
        return r.uiImage
    }

    /// 3 colores de la portada para las luces del fondo
    static func colores(de imagen: UIImage?) -> [Color] {
        let verde = Color(red: 0.11, green: 0.84, blue: 0.38)
        let morado = Color(red: 0.55, green: 0.35, blue: 0.95)
        guard let cg = imagen?.cgImage else { return [verde, morado, .blue] }

        // Se reduce la imagen a 3x3 y se toman 3 colores
        let ancho = 3, alto = 3
        var pixeles = [UInt8](repeating: 0, count: ancho * alto * 4)
        guard let ctx = CGContext(
            data: &pixeles, width: ancho, height: alto, bitsPerComponent: 8,
            bytesPerRow: ancho * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return [verde, morado, .blue] }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: ancho, height: alto))

        func color(_ i: Int) -> Color {
            let p = i * 4
            // Se aviva un poco el color para que brille
            let r = Double(pixeles[p]) / 255, g = Double(pixeles[p + 1]) / 255, b = Double(pixeles[p + 2]) / 255
            let maximo = max(r, g, b, 0.01)
            let k = min(1 / maximo, 1.6)
            return Color(red: min(r * k, 1), green: min(g * k, 1), blue: min(b * k, 1))
        }
        return [color(0), color(4), color(8)]
    }
}

// MARK: - GENERADOR DE VIDEO

enum GeneradorVideoTarjeta {
    enum ErrorVideo: LocalizedError {
        case noSePudo(String)
        var errorDescription: String? {
            if case .noSePudo(let m) = self { return m }
            return nil
        }
    }

    /// Crea un video vertical (720x1280) de la tarjeta animada.
    /// Si se pasa `audio`, le pone ese pedazo de la canción.
    @MainActor
    static func crear(
        cancion: Cancion,
        portada: UIImage?,
        segundos: Double,
        audio: (url: URL, inicio: Double)?,
        progreso: @escaping (Double) -> Void
    ) async throws -> URL {
        let fps: Int32 = audio == nil ? 24 : 20
        let total = Int(segundos * Double(fps))
        let fondo = PreparadorTarjeta.fondo(cancion: cancion, portada: portada)
        let colores = PreparadorTarjeta.colores(de: portada)

        let carpeta = FileManager.default.temporaryDirectory
        let soloVideo = carpeta.appendingPathComponent("streamify-video-\(UUID().uuidString).mp4")

        let writer = try AVAssetWriter(outputURL: soloVideo, fileType: .mp4)
        let entrada = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: 720,
            AVVideoHeightKey: 1280,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 5_000_000]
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

        let parteVideo = audio == nil ? 1.0 : 0.85

        for i in 0..<total {
            let t = Double(i) / Double(fps)
            let cuadro = TarjetaCancionAnimada(
                cancion: cancion,
                portada: portada,
                fondo: fondo,
                colores: colores,
                t: t,
                duracionClip: audio == nil ? nil : segundos,
                inicioCancion: audio?.inicio ?? 0
            )
            let r = ImageRenderer(content: cuadro)
            r.scale = 2
            guard let cg = r.cgImage, let buffer = pixelBuffer(de: cg, pool: adaptador.pixelBufferPool) else {
                continue
            }
            while !entrada.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 5_000_000)
            }
            adaptador.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps))

            if i % 4 == 0 {
                progreso(Double(i) / Double(total) * parteVideo)
                try await Task.sleep(nanoseconds: 1_000_000) // deja respirar a la pantalla
            }
        }

        entrada.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw ErrorVideo.noSePudo("No se pudo guardar el video") }

        guard let audio else {
            progreso(1)
            return soloVideo
        }

        // Juntar video + pedazo de canción
        let archivoAudio = try await archivoLocal(audio.url)
        let final = carpeta.appendingPathComponent("Streamify-\(UUID().uuidString.prefix(6)).mp4")
        try await mezclar(video: soloVideo, audio: archivoAudio, inicio: audio.inicio, segundos: segundos, salida: final)
        try? FileManager.default.removeItem(at: soloVideo)
        progreso(1)
        return final
    }

    private static func pixelBuffer(de imagen: CGImage, pool: CVPixelBufferPool?) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        if let pool {
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        } else {
            CVPixelBufferCreate(nil, 720, 1280, kCVPixelFormatType_32BGRA, nil, &buffer)
        }
        guard let buffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let ctx = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: 720, height: 1280, bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }
        ctx.draw(imagen, in: CGRect(x: 0, y: 0, width: 720, height: 1280))
        return buffer
    }

    /// Si la canción está descargada usa el archivo; si no, la baja un momento.
    private static func archivoLocal(_ url: URL) async throws -> URL {
        if url.isFileURL {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let enDescargas = docs.appendingPathComponent("StreamifyMusic").appendingPathComponent(url.lastPathComponent)
            if FileManager.default.fileExists(atPath: enDescargas.path) { return enDescargas }
            if FileManager.default.fileExists(atPath: url.path) { return url }
            throw ErrorVideo.noSePudo("No encontré la canción descargada")
        }
        let (temporal, _) = try await URLSession.shared.download(from: url)
        let ext = url.pathExtension.isEmpty ? "mp3" : url.pathExtension
        let destino = FileManager.default.temporaryDirectory
            .appendingPathComponent("streamify-audio-\(UUID().uuidString).\(ext)")
        try FileManager.default.moveItem(at: temporal, to: destino)
        return destino
    }

    private static func mezclar(video: URL, audio: URL, inicio: Double, segundos: Double, salida: URL) async throws {
        let assetVideo = AVURLAsset(url: video)
        let assetAudio = AVURLAsset(url: audio)
        let comp = AVMutableComposition()

        guard let pistaV = try await assetVideo.loadTracks(withMediaType: .video).first,
              let pistaA = try await assetAudio.loadTracks(withMediaType: .audio).first,
              let compV = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let compA = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw ErrorVideo.noSePudo("No se pudo leer la canción") }

        let durVideo = try await assetVideo.load(.duration)
        let durAudio = try await assetAudio.load(.duration).seconds
        let empieza = max(0, min(inicio, max(durAudio - segundos, 0)))
        let largo = CMTime(seconds: min(segundos, max(durAudio - empieza, 1)), preferredTimescale: 600)

        try compV.insertTimeRange(CMTimeRange(start: .zero, duration: durVideo), of: pistaV, at: .zero)
        try compA.insertTimeRange(
            CMTimeRange(start: CMTime(seconds: empieza, preferredTimescale: 600), duration: CMTimeMinimum(largo, durVideo)),
            of: pistaA,
            at: .zero
        )

        // Sube y baja el volumen suavecito al inicio y al final
        let params = AVMutableAudioMixInputParameters(track: compA)
        let fin = CMTimeMinimum(largo, durVideo)
        params.setVolumeRamp(fromStartVolume: 0, toEndVolume: 1,
                             timeRange: CMTimeRange(start: .zero, duration: CMTime(seconds: 1, preferredTimescale: 600)))
        params.setVolumeRamp(fromStartVolume: 1, toEndVolume: 0,
                             timeRange: CMTimeRange(start: fin - CMTime(seconds: 1.5, preferredTimescale: 600),
                                                    duration: CMTime(seconds: 1.5, preferredTimescale: 600)))
        let mix = AVMutableAudioMix()
        mix.inputParameters = [params]

        guard let export = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetHighestQuality) else {
            throw ErrorVideo.noSePudo("No se pudo exportar el video")
        }
        export.outputURL = salida
        export.outputFileType = .mp4
        export.audioMix = mix
        export.shouldOptimizeForNetworkUse = true

        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            export.exportAsynchronously { cont.resume() }
        }
        guard export.status == .completed else {
            throw ErrorVideo.noSePudo(export.error?.localizedDescription ?? "No se pudo exportar el video")
        }
        try? FileManager.default.removeItem(at: audio)
    }
}

// MARK: - PANTALLA PARA COMPARTIR (3 opciones)

struct CompartirCancionView: View {
    let cancion: Cancion
    /// Segundo donde va la canción ahorita (para sugerir el pedazo)
    var inicioSugerido: Double = 0
    var duracionCancion: Double = 0
    var alEscuchar: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss

    enum Tipo: String, CaseIterable, Identifiable {
        case imagen = "Imagen"
        case animada = "Animada"
        case musica = "Con música"
        var id: String { rawValue }
    }

    @State private var tipo: Tipo = .imagen
    @State private var portada: UIImage?
    @State private var cargoPortada = false
    @State private var imagen: UIImage?
    @State private var fondo: UIImage?
    @State private var colores: [Color] = PreparadorTarjeta.colores(de: nil)

    @State private var inicio: Double = 0
    @State private var creando = false
    @State private var avance: Double = 0
    @State private var videoListo: URL?
    @State private var error = ""
    @State private var vistaPrevia: AVPlayer?

    private let verde = Color(red: 0.11, green: 0.84, blue: 0.38)
    private let largoClip: Double = 30

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Picker("", selection: $tipo) {
                        ForEach(Tipo.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .disabled(creando)
                    .onChange(of: tipo) { _ in
                        videoListo = nil
                        error = ""
                        pararVistaPrevia()
                    }

                    vistaTarjeta
                        .frame(height: 440)

                    if tipo == .musica { selectorPedazo }

                    if !error.isEmpty {
                        Text(error).font(.caption).foregroundColor(.red).multilineTextAlignment(.center)
                    }

                    botonPrincipal

                    Text(textoAyuda)
                        .font(.caption)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 30)
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("Compartir canción")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }
                        .foregroundColor(verde)
                        .disabled(creando)
                }
            }
        }
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(creando)
        .task { await preparar() }
        .onDisappear { pararVistaPrevia() }
    }

    // MARK: Vista previa

    @ViewBuilder
    private var vistaTarjeta: some View {
        if tipo == .imagen {
            if let imagen {
                Image(uiImage: imagen)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .shadow(color: .black.opacity(0.5), radius: 18)
            } else {
                cargandoTarjeta
            }
        } else if cargoPortada {
            TimelineView(.animation) { contexto in
                let t = contexto.date.timeIntervalSinceReferenceDate
                TarjetaCancionAnimada(
                    cancion: cancion,
                    portada: portada,
                    fondo: fondo,
                    colores: colores,
                    t: tipo == .musica ? t.truncatingRemainder(dividingBy: largoClip) : t,
                    duracionClip: tipo == .musica ? largoClip : nil,
                    inicioCancion: inicio
                )
                .scaleEffect(440 / 640)
                .frame(width: 360 * 440 / 640, height: 440)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .shadow(color: .black.opacity(0.5), radius: 18)
            }
        } else {
            cargandoTarjeta
        }
    }

    private var cargandoTarjeta: some View {
        RoundedRectangle(cornerRadius: 18)
            .fill(Color(white: 0.12))
            .aspectRatio(9 / 16, contentMode: .fit)
            .overlay { ProgressView().tint(verde) }
    }

    // MARK: Escoger la mejor parte

    private var maximoInicio: Double {
        max(duracionCancion - largoClip, 0)
    }

    private var selectorPedazo: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Escoge la mejor parte")
                    .font(.headline)
                Spacer()
                Text("\(tiempo(inicio)) – \(tiempo(min(inicio + largoClip, max(duracionCancion, largoClip))))")
                    .font(.subheadline.monospacedDigit())
                    .foregroundColor(verde)
            }

            if maximoInicio > 0 {
                Slider(value: $inicio, in: 0...maximoInicio, step: 1, onEditingChanged: { editando in
                    if !editando && vistaPrevia != nil { escucharPedazo() }
                })
                .tint(verde)
                .disabled(creando)
            }

            Button {
                if vistaPrevia == nil { escucharPedazo() } else { pararVistaPrevia() }
            } label: {
                Label(vistaPrevia == nil ? "Escuchar este pedazo" : "Parar",
                      systemImage: vistaPrevia == nil ? "play.fill" : "stop.fill")
                    .font(.subheadline.bold())
                    .foregroundColor(verde)
            }
            .disabled(creando)
        }
        .padding()
        .background(Color(white: 0.1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    // MARK: Botón

    @ViewBuilder
    private var botonPrincipal: some View {
        if creando {
            VStack(spacing: 8) {
                ProgressView(value: avance).tint(verde)
                Text("Creando tu video… \(Int(avance * 100))%")
                    .font(.subheadline)
                    .foregroundColor(.gray)
            }
            .padding(.vertical, 8)
        } else if tipo == .imagen {
            if let imagen {
                ShareLink(
                    item: Image(uiImage: imagen),
                    message: Text("🎵 \(cancion.titulo) — \(cancion.artista). Escúchala en Streamify"),
                    preview: SharePreview(cancion.titulo, image: Image(uiImage: imagen))
                ) {
                    etiquetaBoton("Compartir imagen", icono: "square.and.arrow.up")
                }
            }
        } else if let videoListo {
            ShareLink(
                item: videoListo,
                message: Text("🎵 \(cancion.titulo) — \(cancion.artista). Escúchala en Streamify")
            ) {
                etiquetaBoton("Compartir video", icono: "square.and.arrow.up")
            }
        } else {
            Button(action: crearVideo) {
                etiquetaBoton(tipo == .musica ? "Crear video con música" : "Crear video animado",
                              icono: "sparkles")
            }
            .disabled(!cargoPortada)
        }
    }

    private func etiquetaBoton(_ texto: String, icono: String) -> some View {
        Label(texto, systemImage: icono)
            .font(.headline)
            .foregroundColor(.black)
            .frame(maxWidth: .infinity)
            .padding()
            .background(verde)
            .clipShape(Capsule())
    }

    private var textoAyuda: String {
        switch tipo {
        case .imagen: return "Mándala por WhatsApp o súbela a tus historias."
        case .animada: return "Video de 10 segundos con el fondo en movimiento, sin sonido."
        case .musica: return "Video de 30 segundos con la canción sonando. Perfecto para estados de WhatsApp, Facebook e Instagram."
        }
    }

    // MARK: Acciones

    private func preparar() async {
        inicio = min(max(inicioSugerido - 5, 0), maximoInicio)

        if !cancion.urlPortada.hasPrefix(PortadaColor.prefijo),
           let url = URL(string: cancion.urlPortada),
           let respuesta = try? await URLSession.shared.data(from: url) {
            portada = UIImage(data: respuesta.0)
        }
        await MainActor.run {
            let renderer = ImageRenderer(
                content: TarjetaCancionCompartir(cancion: cancion, portada: portada)
            )
            renderer.scale = 3
            imagen = renderer.uiImage
            fondo = PreparadorTarjeta.fondo(cancion: cancion, portada: portada)
            colores = PreparadorTarjeta.colores(de: portada)
            cargoPortada = true
        }
    }

    private func crearVideo() {
        pararVistaPrevia()
        error = ""
        avance = 0
        creando = true
        let conMusica = tipo == .musica
        let audioURL = URL(string: cancion.urlAudio)

        Task { @MainActor in
            do {
                let url = try await GeneradorVideoTarjeta.crear(
                    cancion: cancion,
                    portada: portada,
                    segundos: conMusica ? largoClip : 10,
                    audio: conMusica ? audioURL.map { (url: $0, inicio: inicio) } : nil,
                    progreso: { avance = $0 }
                )
                videoListo = url
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription ?? "No se pudo crear el video. Intenta otra vez."
            }
            creando = false
        }
    }

    private func escucharPedazo() {
        pararVistaPrevia()
        alEscuchar?()
        guard let url = URL(string: cancion.urlAudio) else { return }
        let jugador = AVPlayer(url: url)
        jugador.seek(to: CMTime(seconds: inicio, preferredTimescale: 600))
        jugador.play()
        vistaPrevia = jugador
    }

    private func pararVistaPrevia() {
        vistaPrevia?.pause()
        vistaPrevia = nil
    }

    private func tiempo(_ s: Double) -> String {
        let total = max(Int(s), 0)
        return "\(total / 60):" + String(format: "%02d", total % 60)
    }
}
