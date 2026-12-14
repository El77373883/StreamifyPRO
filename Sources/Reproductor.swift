import Foundation
import SwiftUI
import AVFoundation
import MediaPlayer
import Combine
import UIKit

// MARK: - DESCARGADOR

/// Descarga la canción en varias partes a la vez (misma calidad, más rápido).
/// Si el servidor no deja partir el archivo, la baja normal de una sola vez.
private final class DescargaAudio: NSObject, URLSessionDownloadDelegate {

    private let url: URL
    private let progresoHandler: (Double) -> Void
    private let completion: (Result<URL, Error>) -> Void
    private var session: URLSession?

    /// Cuántas partes se bajan al mismo tiempo
    private let partes = 4

    private var total: Int64 = 0
    private var escritoPorTarea: [Int: Int64] = [:]
    private var parteDeTarea: [Int: Int] = [:]
    private var archivosParte: [Int: URL] = [:]
    private var extensionArchivo = "mp3"
    private var terminado = false

    init(
        url: URL,
        progreso: @escaping (Double) -> Void,
        completion: @escaping (Result<URL, Error>) -> Void
    ) {
        self.url = url
        self.progresoHandler = progreso
        self.completion = completion
        super.init()
        let ext = url.pathExtension.lowercased()
        if !ext.isEmpty { extensionArchivo = ext }
    }

    func iniciar() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 900
        config.httpMaximumConnectionsPerHost = partes
        config.requestCachePolicy = .reloadIgnoringLocalCacheData

        let nuevaSesion = URLSession(configuration: config, delegate: self, delegateQueue: OperationQueue.main)
        session = nuevaSesion

        // Pregunta el tamaño sin bajar nada (HEAD)
        var prueba = URLRequest(url: url)
        prueba.httpMethod = "HEAD"
        prueba.timeoutInterval = 15

        nuevaSesion.dataTask(with: prueba) { [weak self] _, respuesta, _ in
            DispatchQueue.main.async {
                guard let self, !self.terminado else { return }
                if let http = respuesta as? HTTPURLResponse,
                   http.statusCode == 200,
                   (http.value(forHTTPHeaderField: "Accept-Ranges") ?? "").lowercased().contains("bytes"),
                   http.expectedContentLength > 1_500_000 {
                    let tamano = http.expectedContentLength
                    self.total = tamano
                    self.bajarEnPartes()
                } else {
                    self.bajarNormal()
                }
            }
        }.resume()
    }

    private func bajarNormal() {
        guard let session else { return }
        let tarea = session.downloadTask(with: url)
        parteDeTarea[tarea.taskIdentifier] = 0
        tarea.resume()
    }

    private func bajarEnPartes() {
        guard let session else { return }
        let tamanoParte = (total + Int64(partes) - 1) / Int64(partes)
        for i in 0..<partes {
            let desde = Int64(i) * tamanoParte
            let hasta = min(desde + tamanoParte - 1, total - 1)
            guard desde <= hasta else { continue }
            var req = URLRequest(url: url)
            req.setValue("bytes=\(desde)-\(hasta)", forHTTPHeaderField: "Range")
            let tarea = session.downloadTask(with: req)
            parteDeTarea[tarea.taskIdentifier] = i
            tarea.resume()
        }
    }

    private var partesEsperadas: Int {
        total > 0 ? Set(parteDeTarea.values).count : 1
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        escritoPorTarea[downloadTask.taskIdentifier] = totalBytesWritten
        let escrito = escritoPorTarea.values.reduce(0, +)
        let esperado = total > 0 ? total : totalBytesExpectedToWrite
        guard esperado > 0 else { return }
        progresoHandler(min(max(Double(escrito) / Double(esperado), 0), 0.99))
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        guard !terminado else { return }
        do {
            if let respuesta = downloadTask.response as? HTTPURLResponse,
               !(200...299).contains(respuesta.statusCode) {
                throw URLError(.badServerResponse)
            }
            // En partes, el servidor tiene que mandar solo el pedazo (206)
            if total > 0, (downloadTask.response as? HTTPURLResponse)?.statusCode != 206 {
                throw URLError(.badServerResponse)
            }
            if total == 0, let ext = downloadTask.response?.suggestedFilename?
                .split(separator: ".").last.map({ $0.lowercased() }) {
                extensionArchivo = ext
            }

            // Hay que mover el archivo aquí mismo, iOS lo borra al salir
            let parte = parteDeTarea[downloadTask.taskIdentifier] ?? 0
            let temporal = FileManager.default.temporaryDirectory
                .appendingPathComponent("streamify-parte-\(UUID().uuidString)")
            try FileManager.default.moveItem(at: location, to: temporal)
            archivosParte[parte] = temporal

            if archivosParte.count == partesEsperadas {
                let destino = try unirPartes()
                terminar(.success(destino))
            }
        } catch {
            terminar(.failure(error))
        }
    }

    /// Junta las partes en orden en un solo archivo dentro de StreamifyMusic
    private func unirPartes() throws -> URL {
        let documentos = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let carpeta = documentos.appendingPathComponent("StreamifyMusic", isDirectory: true)
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        let destino = carpeta.appendingPathComponent(UUID().uuidString + "." + extensionArchivo)

        let orden = archivosParte.keys.sorted()
        if orden.count == 1, let unico = archivosParte[orden[0]] {
            try FileManager.default.moveItem(at: unico, to: destino)
            return destino
        }

        FileManager.default.createFile(atPath: destino.path, contents: nil)
        let salida = try FileHandle(forWritingTo: destino)
        defer { try? salida.close() }
        for i in orden {
            guard let parte = archivosParte[i] else { continue }
            let entrada = try FileHandle(forReadingFrom: parte)
            while true {
                let bloque = entrada.readData(ofLength: 1_048_576)
                if bloque.isEmpty { break }
                salida.write(bloque)
            }
            try? entrada.close()
            try? FileManager.default.removeItem(at: parte)
        }

        // Revisa que quedó completo
        let tamano = (try? FileManager.default.attributesOfItem(atPath: destino.path)[.size] as? Int64) ?? 0
        if total > 0 && tamano != total {
            try? FileManager.default.removeItem(at: destino)
            throw URLError(.cannotDecodeContentData)
        }
        return destino
    }

    private func terminar(_ resultado: Result<URL, Error>) {
        guard !terminado else { return }
        terminado = true
        if case .success = resultado { progresoHandler(1) }
        for parte in archivosParte.values { try? FileManager.default.removeItem(at: parte) }
        if case .success = resultado { archivosParte.removeAll() }
        completion(resultado)
        session?.invalidateAndCancel()
        session = nil
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        // Solo cuentan los errores de las descargas (no la prueba de tamaño)
        guard let error, task is URLSessionDownloadTask else { return }
        if (error as? URLError)?.code == .cancelled && terminado { return }
        terminar(.failure(error))
    }
}

// MARK: - LETRAS

private struct RespuestaLetra: Decodable {
    let plainLyrics: String?
    let syncedLyrics: String?
}

// MARK: - REPRODUCTOR

class Reproductor: ObservableObject {

    @Published var cancionActual: Cancion?
    @Published var reproduciendo = false
    @Published var progreso: Double = 0
    @Published var duracion: Double = 1

    @Published var favoritos: [Cancion] = []
    @Published var descargas: [Cancion] = []
    @Published var recientes: [Cancion] = []
    @Published var playlists: [Playlist] = []
    @Published var estadisticas: [ConteoCancion] = []

    @Published var descargandoKeys: Set<String> = []
    @Published var progresoDescarga: [String: Double] = [:]
    @Published var mensajeDescarga = ""

    // Planes y límites diarios
    @Published var nextRestantesHoy: Int = 16
    @Published var mensajePlan = ""
    @Published var mostrarAnuncio = false
    @Published var tituloAnuncio = "Anuncio de Streamify"
    @Published var detalleAnuncio = "Pásate a Streamify Premium o Familiar para escuchar sin anuncios y sin límites."

    // Cola y controles
    @Published var cola: [Cancion] = []
    @Published var aleatorio = false

    // 0 = apagado, 1 = repetir todo, 2 = repetir canción
    @Published var repetirModo = 0

    // Letras
    @Published var letra = ""
    @Published var cargandoLetra = false
    @Published var letraNoEncontrada = false

    private var indiceActual = 0
    private var descargasActivas: [String: DescargaAudio] = [:]
    private var contadorSiguienteAnuncio = 0

    private var player: AVPlayer?
    private var timer: AnyCancellable?

    // Velocidad de reproducción (Premium y Familiar)
    @Published var velocidad: Float = {
        let guardada = UserDefaults.standard.float(forKey: "StreamifyVelocidad")
        return guardada > 0 ? guardada : 1
    }()

    // Temporizador para dormir
    @Published var finTemporizador: Date?
    /// Pausar cuando termine la canción actual
    @Published var pararAlTerminar = false

    // Radio automática: canciones del catálogo para seguir cuando se acaba la cola
    var catalogoRadio: [Cancion] = []
    @Published var avisoRadio = ""

    private var radioActiva: Bool {
        UserDefaults.standard.object(forKey: "streamify_radio") as? Bool ?? true
    }

    /// Segundos de crossfade (0 = apagado)
    private var segundosCrossfade: Double {
        UserDefaults.standard.double(forKey: "streamify_crossfade")
    }
    private var temporizadorApagado: Timer?
    private var observadorFinal: NSObjectProtocol?

    private let favoritosKey = "StreamifyFavoritos"
    private let descargasKey = "StreamifyDescargas"
    private let recientesKey = "StreamifyRecientes"
    private let playlistsKey = "StreamifyPlaylists"
    private let estadisticasKey = "StreamifyEstadisticas"
    private let limiteRecientes = 30
    private let nextUsadosKey = "StreamifyNextUsadosHoy"
    private let fechaNextKey = "StreamifyFechaNext"

    private let limiteDescargasGratis = 30
    private let limiteNextDiariosGratis = 16

    private var planActual: String {
        UserDefaults.standard.string(forKey: "streamify_plan") ?? "Gratis"
    }

    private var esPlanGratis: Bool {
        planActual == "Gratis"
    }

    init() {
        cargarDatos()
        sincronizarContadorNextDiario()
        configurarControlesRemotos()
    }

    deinit {
        timer?.cancel()

        if let observadorFinal {
            NotificationCenter.default.removeObserver(observadorFinal)
        }
    }

    // MARK: - PLANES Y LÍMITES

    private func claveDiaActual() -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }

    func sincronizarContadorNextDiario() {
        let hoy = claveDiaActual()
        let fechaGuardada = UserDefaults.standard.string(forKey: fechaNextKey)

        if fechaGuardada != hoy {
            UserDefaults.standard.set(hoy, forKey: fechaNextKey)
            UserDefaults.standard.set(0, forKey: nextUsadosKey)
        }

        let usados = UserDefaults.standard.integer(forKey: nextUsadosKey)
        nextRestantesHoy = max(0, limiteNextDiariosGratis - usados)
    }

    private func consumirNextGratis() -> Bool {
        sincronizarContadorNextDiario()

        guard esPlanGratis else {
            mensajePlan = ""
            return true
        }

        let usados = UserDefaults.standard.integer(forKey: nextUsadosKey)
        guard usados < limiteNextDiariosGratis else {
            nextRestantesHoy = 0
            mensajePlan = "Llegaste al límite de 16 next de hoy. Se reinician mañana."
            return false
        }

        let nuevoUsados = usados + 1
        UserDefaults.standard.set(nuevoUsados, forKey: nextUsadosKey)
        nextRestantesHoy = max(0, limiteNextDiariosGratis - nuevoUsados)
        mensajePlan = "Te quedan \(nextRestantesHoy) next hasta mañana."
        return true
    }

    private func registrarAnuncioSiAplica() {
        guard esPlanGratis else { return }

        contadorSiguienteAnuncio += 1
        if contadorSiguienteAnuncio >= 4 {
            contadorSiguienteAnuncio = 0
            tituloAnuncio = "Patrocinador de Streamify"
            detalleAnuncio = "En el plan Gratis se muestran anuncios. Cambia a Premium o Familiar para quitarlos."
            mostrarAnuncio = true
        }
    }

    // MARK: - RUTAS DE DESCARGA

    private func carpetaDescargas() -> URL {
        let documentos = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        )[0]

        return documentos.appendingPathComponent(
            "StreamifyMusic",
            isDirectory: true
        )
    }

    private func resolverURLReproduccion(para cancion: Cancion) -> URL? {
        if cancion.urlAudio.hasPrefix("file://"),
           let urlGuardada = URL(string: cancion.urlAudio) {
            let nombre = urlGuardada.lastPathComponent
            let reconstruida = carpetaDescargas().appendingPathComponent(nombre)
            if FileManager.default.fileExists(atPath: reconstruida.path) {
                return reconstruida
            }
            if FileManager.default.fileExists(atPath: urlGuardada.path) {
                return urlGuardada
            }
        }

        let reconstruida = carpetaDescargas().appendingPathComponent(cancion.urlAudio)
        if FileManager.default.fileExists(atPath: reconstruida.path) {
            return reconstruida
        }

        return URL(string: cancion.urlAudio)
    }

    // MARK: - DATOS

    private func cargarDatos() {
        if let data = UserDefaults.standard.data(forKey: estadisticasKey) {
            estadisticas = (try? JSONDecoder().decode(
                [ConteoCancion].self,
                from: data
            )) ?? []
        }

        if let data = UserDefaults.standard.data(forKey: playlistsKey) {
            playlists = (try? JSONDecoder().decode(
                [Playlist].self,
                from: data
            )) ?? []
        }

        if let data = UserDefaults.standard.data(forKey: recientesKey) {
            recientes = (try? JSONDecoder().decode(
                [Cancion].self,
                from: data
            )) ?? []
        }

        if let data = UserDefaults.standard.data(forKey: favoritosKey) {
            favoritos = (try? JSONDecoder().decode(
                [Cancion].self,
                from: data
            )) ?? []
        }

        if let data = UserDefaults.standard.data(forKey: descargasKey) {
            let guardadas = (try? JSONDecoder().decode(
                [Cancion].self,
                from: data
            )) ?? []

            descargas = guardadas.filter { cancion in
                guard let url = resolverURLReproduccion(para: cancion),
                      url.isFileURL else { return false }

                return FileManager.default.fileExists(atPath: url.path)
            }

            guardarDescargas()
        }
    }

    private func guardarFavoritos() {
        if let data = try? JSONEncoder().encode(favoritos) {
            UserDefaults.standard.set(data, forKey: favoritosKey)
        }
    }

    private func guardarRecientes() {
        if let data = try? JSONEncoder().encode(recientes) {
            UserDefaults.standard.set(data, forKey: recientesKey)
        }
    }

    // MARK: - RECIENTES

    private func registrarReciente(_ cancion: Cancion) {
        recientes.removeAll { $0.clave == cancion.clave }
        recientes.insert(cancion, at: 0)
        if recientes.count > limiteRecientes {
            recientes = Array(recientes.prefix(limiteRecientes))
        }
        guardarRecientes()
    }

    func borrarRecientes() {
        recientes.removeAll()
        guardarRecientes()
    }

    // MARK: - ACTUALIZAR DATOS DESDE EL CATÁLOGO

    /// Cuando cambias portada, video o sincronía en canciones.json,
    /// actualiza también las canciones descargadas, favoritas y recientes
    /// (antes se quedaban con los datos viejos del momento en que se guardaron).
    func actualizarMetadatos(con catalogo: [Cancion]) {
        guard !catalogo.isEmpty else { return }

        var porClave: [String: Cancion] = [:]
        for c in catalogo { porClave[c.clave] = c }

        func refrescar(_ vieja: Cancion, conservarAudio: Bool) -> Cancion {
            guard let nueva = porClave[vieja.clave] else { return vieja }
            var c = vieja
            c.album = nueva.album
            c.urlPortada = nueva.urlPortada
            c.urlVideo = nueva.urlVideo
            c.desfaseLetra = nueva.desfaseLetra
            c.genero = nueva.genero
            if !conservarAudio {
                c.urlAudio = nueva.urlAudio
            }
            return c
        }

        // Las descargadas conservan su archivo local de audio
        descargas = descargas.map { refrescar($0, conservarAudio: true) }
        favoritos = favoritos.map { refrescar($0, conservarAudio: false) }
        recientes = recientes.map { refrescar($0, conservarAudio: false) }
        playlists = playlists.map { lista in
            var l = lista
            l.canciones = l.canciones.map { refrescar($0, conservarAudio: false) }
            return l
        }
        guardarPlaylists()

        if let actual = cancionActual {
            let esLocal = !actual.urlAudio.hasPrefix("http")
            cancionActual = refrescar(actual, conservarAudio: esLocal)
        }

        guardarDescargas()
        guardarFavoritos()
        guardarRecientes()
    }

    private func guardarDescargas() {
        if let data = try? JSONEncoder().encode(descargas) {
            UserDefaults.standard.set(data, forKey: descargasKey)
        }
    }

    // MARK: - FAVORITOS

    func esFavorita(_ cancion: Cancion) -> Bool {
        favoritos.contains { $0.clave == cancion.clave }
    }

    func alternarFavorito(_ cancion: Cancion) {
        if esFavorita(cancion) {
            favoritos.removeAll { $0.clave == cancion.clave }
        } else {
            favoritos.append(cancion)
        }

        guardarFavoritos()
    }

    // MARK: - DESCARGAS

    func estaDescargada(_ cancion: Cancion) -> Bool {
        descargas.contains { $0.clave == cancion.clave }
    }

    func descargar(_ cancion: Cancion) {
        if estaDescargada(cancion) {
            mensajeDescarga = "Esta canción ya está descargada."
            return
        }

        if esPlanGratis && descargas.count >= limiteDescargasGratis {
            mensajeDescarga = "Alcanzaste el límite de \(limiteDescargasGratis) canciones del plan Gratis."
            mensajePlan = "Pásate a Premium o Familiar para descargar sin límite."
            return
        }

        guard let url = URL(string: cancion.urlAudio),
              let esquema = url.scheme,
              esquema == "https" || esquema == "http" else {
            mensajeDescarga = "URL de audio no válida."
            return
        }

        let clave = cancion.clave

        guard !descargandoKeys.contains(clave) else { return }

        descargandoKeys.insert(clave)
        progresoDescarga[clave] = 0
        mensajeDescarga = "Preparando descarga..."

        let descarga = DescargaAudio(
            url: url,
            progreso: { [weak self] valor in
                guard let self else { return }
                self.progresoDescarga[clave] = valor
                self.mensajeDescarga = "Descargando música..."
            },
            completion: { [weak self] resultado in
                guard let self else { return }

                self.descargandoKeys.remove(clave)
                self.descargasActivas.removeValue(forKey: clave)

                switch resultado {
                case .success(let archivo):
                    var local = cancion
                    local.urlAudio = archivo.lastPathComponent

                    // Guarda también la portada y la letra para escucharla sin internet
                    let urlPortada = cancion.urlPortada
                    Task { _ = await ImagenesCache.compartido.imagen(urlPortada) }
                    self.precargarLetra(cancion)

                    self.descargas.removeAll { $0.clave == clave }
                    self.descargas.append(local)
                    self.guardarDescargas()

                    self.progresoDescarga[clave] = 1
                    self.mensajeDescarga = "¡Descarga completada!"

                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        self.progresoDescarga.removeValue(forKey: clave)
                    }

                case .failure:
                    self.progresoDescarga.removeValue(forKey: clave)
                    self.mensajeDescarga =
                        "No se pudo descargar. Inténtalo otra vez."
                }
            }
        )

        descargasActivas[clave] = descarga
        descarga.iniciar()
    }

    // MARK: - ESTADÍSTICAS / TU TOP

    private func guardarEstadisticas() {
        if let data = try? JSONEncoder().encode(estadisticas) {
            UserDefaults.standard.set(data, forKey: estadisticasKey)
        }
    }

    /// Avisa al servidor que se escuchó (para el Top Streamify)
    private func contarEnTop(_ cancion: Cancion) {
        guard let url = URL(string: "https://hypenmedia.duckdns.org/api/top/reproduccion") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: [
            "titulo": cancion.titulo,
            "artista": cancion.artista,
            "dispositivo": UIDevice.current.identifierForVendor?.uuidString ?? ""
        ])
        URLSession.shared.dataTask(with: req).resume()
    }

    private func contarReproduccion(_ cancion: Cancion) {
        contarEnTop(cancion)
        if let i = estadisticas.firstIndex(where: { $0.cancion.clave == cancion.clave }) {
            estadisticas[i].veces += 1
            estadisticas[i].ultimaVez = Date()
            estadisticas[i].cancion = cancion
        } else {
            estadisticas.append(ConteoCancion(cancion: cancion, veces: 1, ultimaVez: Date()))
        }
        guardarEstadisticas()
    }

    /// Tus canciones más escuchadas
    func topCanciones(_ limite: Int = 50) -> [ConteoCancion] {
        Array(
            estadisticas
                .sorted { $0.veces != $1.veces ? $0.veces > $1.veces : $0.ultimaVez > $1.ultimaVez }
                .prefix(limite)
        )
    }

    /// Tus artistas más escuchados (suma las reproducciones de sus canciones)
    func topArtistas(_ limite: Int = 20) -> [(nombre: String, veces: Int, foto: String)] {
        var conteo: [String: (nombre: String, veces: Int, foto: String)] = [:]
        for e in estadisticas {
            let nombres = e.cancion.artista
                .components(separatedBy: " X ")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            for n in nombres {
                let k = n.lowercased()
                let previo = conteo[k] ?? (nombre: n, veces: 0, foto: e.cancion.urlPortada)
                conteo[k] = (nombre: previo.nombre, veces: previo.veces + e.veces, foto: previo.foto)
            }
        }
        return Array(conteo.values.sorted { $0.veces > $1.veces }.prefix(limite))
    }

    var totalReproducciones: Int {
        estadisticas.reduce(0) { $0 + $1.veces }
    }

    func borrarEstadisticas() {
        estadisticas.removeAll()
        guardarEstadisticas()
    }

    // MARK: - PLAYLISTS

    private func guardarPlaylists() {
        if let data = try? JSONEncoder().encode(playlists) {
            UserDefaults.standard.set(data, forKey: playlistsKey)
        }
    }

    @discardableResult
    func crearPlaylist(_ nombre: String) -> Playlist {
        let limpio = nombre.trimmingCharacters(in: .whitespacesAndNewlines)
        let nueva = Playlist(nombre: limpio.isEmpty ? "Mi playlist #\(playlists.count + 1)" : limpio)
        playlists.insert(nueva, at: 0)
        guardarPlaylists()
        return nueva
    }

    func borrarPlaylist(_ id: UUID) {
        playlists.removeAll { $0.id == id }
        guardarPlaylists()
    }

    func renombrarPlaylist(_ id: UUID, a nombre: String) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        let limpio = nombre.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !limpio.isEmpty else { return }
        playlists[i].nombre = limpio
        guardarPlaylists()
    }

    func estaEnPlaylist(_ cancion: Cancion, _ id: UUID) -> Bool {
        playlists.first { $0.id == id }?.canciones.contains { $0.clave == cancion.clave } ?? false
    }

    /// Agrega o quita la canción de la playlist
    func alternarEnPlaylist(_ cancion: Cancion, _ id: UUID) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        if let j = playlists[i].canciones.firstIndex(where: { $0.clave == cancion.clave }) {
            playlists[i].canciones.remove(at: j)
        } else {
            playlists[i].canciones.append(cancion)
        }
        guardarPlaylists()
    }

    func quitarDePlaylist(_ id: UUID, en indices: IndexSet) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[i].canciones.remove(atOffsets: indices)
        guardarPlaylists()
    }

    // MARK: - COLA DE REPRODUCCIÓN

    func establecerCola(_ canciones: [Cancion]) {
        cola = canciones
    }

    /// Posición de la canción que suena dentro de la cola
    var indiceEnCola: Int { indiceActual }

    /// Canciones que siguen después de la actual
    var siguientesEnCola: [Cancion] {
        guard indiceActual + 1 < cola.count else { return [] }
        return Array(cola[(indiceActual + 1)...])
    }

    /// Pone la canción justo después de la que suena (como "Agregar a la cola" de Spotify)
    func agregarACola(_ cancion: Cancion) {
        if cola.isEmpty || cancionActual == nil {
            cola = [cancion]
            indiceActual = 0
            return
        }
        // si ya estaba más adelante, se mueve
        if let j = cola.firstIndex(where: { $0.clave == cancion.clave }), j > indiceActual {
            cola.remove(at: j)
        }
        let destino = min(indiceActual + 1, cola.count)
        cola.insert(cancion, at: destino)
    }

    /// Quita canciones de "Siguientes" (los índices son relativos a siguientesEnCola)
    func quitarDeSiguientes(en indices: IndexSet) {
        let absolutos = IndexSet(indices.map { $0 + indiceActual + 1 })
        cola.remove(atOffsets: absolutos)
    }

    /// Tocar una canción en una lista: si ya es la que suena, pausa/reanuda.
    func tocar(_ cancion: Cancion, de canciones: [Cancion]) {
        if cancionActual?.clave == cancion.clave {
            alternarPlayPausa()
        } else {
            reproducir(cancion, de: canciones)
        }
    }

    func tocar(_ cancion: Cancion) {
        if cancionActual?.clave == cancion.clave {
            alternarPlayPausa()
        } else {
            reproducir(cancion)
        }
    }

    func reproducir(_ cancion: Cancion, de canciones: [Cancion]) {
        cola = canciones

        if let indice = canciones.firstIndex(where: {
            $0.clave == cancion.clave
        }) {
            indiceActual = indice
        }

        reproducir(cancion)
    }

    // MARK: - REPRODUCIR

    func reproducir(_ cancion: Cancion) {
        if cola.isEmpty {
            cola = [cancion]
            indiceActual = 0
        } else if let indice = cola.firstIndex(where: {
            $0.clave == cancion.clave
        }) {
            indiceActual = indice
        } else {
            cola = [cancion]
            indiceActual = 0
        }

        cancionActual = cancion
        registrarReciente(cancion)
        contarReproduccion(cancion)
        cargarLetra(cancion)

        let local = descargas.first {
            $0.clave == cancion.clave
        }

        let cancionParaReproducir = local ?? cancion

        guard let url = resolverURLReproduccion(para: cancionParaReproducir) else {
            return
        }

        do {
            try AVAudioSession.sharedInstance().setCategory(
                .playback,
                mode: .default
            )
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("Error de audio: \(error)")
        }

        player?.pause()

        player = AVPlayer(url: url)
        if segundosCrossfade > 0 { player?.volume = 0.05 }
        progreso = 0
        duracion = 1

        configurarFinDeCancion()
        player?.play()
        if velocidadEfectiva != 1 {
            player?.rate = velocidadEfectiva
        }
        if #available(iOS 16.0, *) {
            player?.defaultRate = velocidadEfectiva
        }

        reproduciendo = true
        actualizarInfoPantallaBloqueo(cancion)
        iniciarTimer()
    }

    // MARK: - SIGUIENTE Y ANTERIOR

    func siguiente(automatico: Bool = false) {
        guard !cola.isEmpty else { return }
        // Cuando la canción termina sola no se gasta un "next"
        guard automatico || consumirNextGratis() else { return }

        if aleatorio && cola.count > 1 {
            var nuevoIndice = indiceActual

            while nuevoIndice == indiceActual {
                nuevoIndice = Int.random(in: 0..<cola.count)
            }

            indiceActual = nuevoIndice
        } else if indiceActual + 1 < cola.count {
            indiceActual += 1
        } else if repetirModo == 1 {
            indiceActual = 0
        } else if let mas = cancionesRadio(), !mas.isEmpty {
            // Radio automática: sigue con canciones parecidas
            cola.append(contentsOf: mas)
            indiceActual += 1
            avisoRadio = "📻 Radio: siguiendo con canciones parecidas"
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                self?.avisoRadio = ""
            }
        } else {
            pausar()
            return
        }

        registrarAnuncioSiAplica()
        reproducir(cola[indiceActual])
    }

    // MARK: - RADIO AUTOMÁTICA

    /// 10 canciones del mismo género o de los mismos artistas que no hayan sonado
    private func cancionesRadio() -> [Cancion]? {
        guard radioActiva, let actual = cancionActual, !catalogoRadio.isEmpty else { return nil }
        let yaSonaron = Set(cola.map { $0.clave })
        let artistas = Set(actual.artista.lowercased().components(separatedBy: " x ").map {
            $0.trimmingCharacters(in: .whitespaces)
        })

        let candidatas = catalogoRadio.filter { !yaSonaron.contains($0.clave) }
        let mismoArtista = candidatas.filter { c in
            c.artista.lowercased().components(separatedBy: " x ")
                .contains { artistas.contains($0.trimmingCharacters(in: .whitespaces)) }
        }
        let mismoGenero = candidatas.filter {
            actual.genero != nil && $0.genero == actual.genero
        }

        var lista = Array(mismoArtista.shuffled().prefix(3))
        let claves = Set(lista.map { $0.clave })
        lista += mismoGenero.filter { !claves.contains($0.clave) }.shuffled().prefix(10 - lista.count)
        if lista.isEmpty { lista = Array(candidatas.shuffled().prefix(10)) }
        return lista.shuffled()
    }

    func anterior() {
        guard !cola.isEmpty else { return }

        if progreso > 0.05 {
            cambiarProgreso(a: 0)
            return
        }

        if indiceActual > 0 {
            indiceActual -= 1
        } else if repetirModo == 1 {
            indiceActual = cola.count - 1
        } else {
            cambiarProgreso(a: 0)
            return
        }

        reproducir(cola[indiceActual])
    }

    func alternarAleatorio() {
        aleatorio.toggle()
    }

    func cambiarRepeticion() {
        repetirModo = (repetirModo + 1) % 3
    }

    // MARK: - FIN DE CANCIÓN

    private func configurarFinDeCancion() {
        if let observadorFinal {
            NotificationCenter.default.removeObserver(observadorFinal)
        }

        guard let item = player?.currentItem else { return }

        observadorFinal = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }

            if self.pararAlTerminar {
                self.pararAlTerminar = false
                self.player?.volume = 1
                self.pausar()
                return
            }

            if self.repetirModo == 2 {
                self.cambiarProgreso(a: 0)
                self.reanudar()
            } else {
                self.siguiente(automatico: true)
            }
        }
    }

    // MARK: - LETRAS AUTOMÁTICAS

    /// Para las canciones que ya estaban descargadas: guarda su portada y letra
    func precargarDescargas() {
        for c in descargas {
            let urlPortada = c.urlPortada
            Task.detached(priority: .background) {
                _ = await ImagenesCache.compartido.imagen(urlPortada)
            }
            precargarLetra(c)
        }
    }

    /// Descarga la letra en segundo plano y la guarda (para usarla sin internet)
    func precargarLetra(_ cancion: Cancion) {
        guard LetrasCache.leer(cancion.clave) == nil else { return }
        let titulo = cancion.titulo
            .replacingOccurrences(of: #"[\(\[].*?[\)\]]"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let artista = cancion.artista.components(separatedBy: " X ").first ?? cancion.artista
        var comp = URLComponents(string: "https://lrclib.net/api/search")
        comp?.queryItems = [URLQueryItem(name: "q", value: "\(titulo.isEmpty ? cancion.titulo : titulo) \(artista)")]
        guard let url = comp?.url else { return }
        var req = URLRequest(url: url)
        req.setValue("StreamifyPRO", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard let data,
                  let lista = try? JSONDecoder().decode([RespuestaLetra].self, from: data),
                  let txt = lista.compactMap({ $0.syncedLyrics ?? $0.plainLyrics })
                    .first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
            else { return }
            LetrasCache.guardar(txt, clave: cancion.clave)
        }.resume()
    }

    func cargarLetra(_ cancion: Cancion) {
        // Si ya se guardó antes, sale al instante (también sin internet)
        if let guardada = LetrasCache.leer(cancion.clave) {
            letra = guardada
            cargandoLetra = false
            letraNoEncontrada = false
            return
        }

        letra = ""
        cargandoLetra = true
        letraNoEncontrada = false

        let tituloLimpio = cancion.titulo
            .replacingOccurrences(of: #"[\(\[].*?[\)\]]"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let artistaLimpio: String = {
            if let rango = cancion.artista.range(of: #"\s+[xX]\s+"#, options: .regularExpression) {
                return String(cancion.artista[..<rango.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return cancion.artista.trimmingCharacters(in: .whitespacesAndNewlines)
        }()

        let tituloFinal = tituloLimpio.isEmpty ? cancion.titulo : tituloLimpio
        let artistaFinal = artistaLimpio.isEmpty ? cancion.artista : artistaLimpio

        var comp = URLComponents(string: "https://lrclib.net/api/get")
        comp?.queryItems = [
            URLQueryItem(name: "track_name", value: tituloFinal),
            URLQueryItem(name: "artist_name", value: artistaFinal)
        ]

        guard let url = comp?.url else {
            cargandoLetra = false
            letraNoEncontrada = true
            return
        }

        var req = URLRequest(url: url)
        req.setValue("StreamifyPRO", forHTTPHeaderField: "User-Agent")

        URLSession.shared.dataTask(with: req) { [weak self] data, resp, err in
            guard let self else { return }

            if err == nil,
               let data,
               let http = resp as? HTTPURLResponse,
               http.statusCode == 200,
               let res = try? JSONDecoder().decode(RespuestaLetra.self, from: data),
               let txt = (res.syncedLyrics ?? res.plainLyrics),
               !txt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                LetrasCache.guardar(txt, clave: cancion.clave)
                DispatchQueue.main.async {
                    guard self.cancionActual?.clave == cancion.clave else { return }
                    self.letra = txt
                    self.cargandoLetra = false
                    self.letraNoEncontrada = false
                }
                return
            }

            var searchComp = URLComponents(string: "https://lrclib.net/api/search")
            searchComp?.queryItems = [URLQueryItem(name: "q", value: "\(tituloFinal) \(artistaFinal)")]

            guard let searchUrl = searchComp?.url else {
                DispatchQueue.main.async {
                    guard self.cancionActual?.clave == cancion.clave else { return }
                    self.cargandoLetra = false
                    self.letraNoEncontrada = true
                }
                return
            }

            var searchReq = URLRequest(url: searchUrl)
            searchReq.setValue("StreamifyPRO", forHTTPHeaderField: "User-Agent")

            URLSession.shared.dataTask(with: searchReq) { [weak self] sData, sResp, sErr in
                guard let self else { return }

                let encontrada: String = {
                    guard sErr == nil,
                          let sData,
                          let sHttp = sResp as? HTTPURLResponse,
                          sHttp.statusCode == 200,
                          let lista = try? JSONDecoder().decode([RespuestaLetra].self, from: sData) else {
                        return ""
                    }
                    return lista
                        .compactMap { $0.syncedLyrics ?? $0.plainLyrics }
                        .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? ""
                }()

                LetrasCache.guardar(encontrada, clave: cancion.clave)
                DispatchQueue.main.async {
                    guard self.cancionActual?.clave == cancion.clave else { return }
                    self.letra = encontrada
                    self.cargandoLetra = false
                    self.letraNoEncontrada = encontrada.isEmpty
                }
            }.resume()
        }.resume()
    }

    // MARK: - PLAY / PAUSA

    // MARK: - VELOCIDAD (Premium y Familiar)

    /// Solo los planes de pago pueden cambiar la velocidad
    private var velocidadEfectiva: Float {
        AccesoPremium.activo ? velocidad : 1
    }

    func cambiarVelocidad(_ nueva: Float) {
        velocidad = nueva
        UserDefaults.standard.set(nueva, forKey: "StreamifyVelocidad")
        aplicarVelocidad()
    }

    private func aplicarVelocidad() {
        guard let player else { return }
        if #available(iOS 16.0, *) {
            player.defaultRate = velocidadEfectiva
        }
        if reproduciendo {
            player.rate = velocidadEfectiva
        }
        refrescarInfoBloqueo()
    }

    // MARK: - TEMPORIZADOR PARA DORMIR

    /// Pausa la música después de `minutos`. nil = cancelar.
    func programarTemporizador(minutos: Int?) {
        temporizadorApagado?.invalidate()
        temporizadorApagado = nil
        finTemporizador = nil
        pararAlTerminar = false

        guard let minutos, minutos > 0 else { return }

        let fin = Date().addingTimeInterval(Double(minutos) * 60)
        finTemporizador = fin

        temporizadorApagado = Timer.scheduledTimer(
            withTimeInterval: Double(minutos) * 60,
            repeats: false
        ) { [weak self] _ in
            DispatchQueue.main.async {
                self?.pausar()
                self?.finTemporizador = nil
                self?.temporizadorApagado = nil
            }
        }
    }

    /// Pausa cuando se acabe la canción que está sonando
    func pararAlTerminarCancion() {
        programarTemporizador(minutos: nil)
        pararAlTerminar = true
    }

    func pausar() {
        player?.pause()
        reproduciendo = false
        actualizarEstadoBloqueo()
    }

    func reanudar() {
        guard player != nil else { return }
        player?.play()
        if velocidadEfectiva != 1 {
            player?.rate = velocidadEfectiva
        }
        reproduciendo = true
        actualizarEstadoBloqueo()
    }

    func alternarPlayPausa() {
        if reproduciendo {
            pausar()
        } else {
            reanudar()
        }
    }

    func cambiarProgreso(a valor: Double) {
        guard let player else { return }

        let seguro = min(max(valor, 0), 1)
        let segundos = duracion * seguro

        player.seek(to: CMTime(
            seconds: segundos,
            preferredTimescale: 600
        )) { [weak self] _ in
            DispatchQueue.main.async {
                self?.refrescarInfoBloqueo()
            }
        }

        progreso = seguro
    }

    // MARK: - TEMPORIZADOR

    private func iniciarTimer() {
        timer?.cancel()

        timer = Timer.publish(
            every: 0.25,
            on: .main,
            in: .common
        )
        .autoconnect()
        .sink { [weak self] _ in
            guard let self,
                  let player = self.player else { return }

            let actual = CMTimeGetSeconds(player.currentTime())

            if let dur = player.currentItem?.duration.seconds,
               dur.isFinite, dur > 0 {
                self.duracion = dur
                self.progreso = min(max(actual / dur, 0), 1)

                // Crossfade: baja el volumen al final y lo sube al empezar
                let fundido = self.segundosCrossfade
                if fundido > 0 && dur > fundido * 3 {
                    let alFinal = (dur - actual) / fundido
                    let alInicio = actual / fundido
                    let terminaSola = self.repetirModo != 2 && !self.pararAlTerminar
                    player.volume = Float(max(0.05, min(1, min(alInicio, terminaSola ? alFinal : 1))))
                } else if player.volume != 1 {
                    player.volume = 1
                }

                // En cuanto se conoce la duración, se manda a la pantalla de bloqueo
                if abs(dur - self.duracionInformada) > 0.5 {
                    self.duracionInformada = dur
                    self.refrescarInfoBloqueo()
                }
            }

            let sonando = player.timeControlStatus == .playing
            self.reproduciendo = sonando

            // Si se pausa o reanuda (audífonos, llamada, etc.), se actualiza
            if self.ultimoEstadoInformado != sonando {
                self.ultimoEstadoInformado = sonando
                self.refrescarInfoBloqueo()
            }
        }
    }

    // MARK: - PANTALLA BLOQUEADA

    // Portada y duración que ya se mandaron a la pantalla de bloqueo
    private var portadaBloqueo: MPMediaItemArtwork?
    private var portadaBloqueoClave = ""
    private var duracionInformada: Double = 0
    private var ultimoEstadoInformado: Bool?

    private func actualizarInfoPantallaBloqueo(_ cancion: Cancion) {
        // Nueva canción: se olvida la portada y duración anteriores
        if portadaBloqueoClave != cancion.clave {
            portadaBloqueo = nil
            portadaBloqueoClave = cancion.clave
        }
        duracionInformada = 0
        refrescarInfoBloqueo()

        if cancion.urlPortada.hasPrefix(PortadaColor.prefijo) {
            let clave = cancion.urlPortada
            Task { @MainActor [weak self] in
                guard let self,
                      self.cancionActual?.clave == cancion.clave,
                      let imagen = PortadaColor.imagen(clave) else { return }
                self.portadaBloqueo = MPMediaItemArtwork(boundsSize: imagen.size) { _ in imagen }
                self.refrescarInfoBloqueo()
            }
            return
        }

        let urlPortada = cancion.urlPortada
        Task { @MainActor [weak self] in
            // Usa la portada guardada (funciona sin internet)
            guard let imagen = await ImagenesCache.compartido.imagen(urlPortada),
                  let self,
                  self.cancionActual?.clave == cancion.clave else { return }
            self.portadaBloqueo = MPMediaItemArtwork(boundsSize: imagen.size) { _ in imagen }
            self.refrescarInfoBloqueo()
        }
    }

    /// Manda a iOS (pantalla de bloqueo, Isla Dinámica, Control Center, CarPlay)
    /// el título, artista, portada, DURACIÓN y TIEMPO ACTUAL de la canción.
    private func refrescarInfoBloqueo() {
        guard let cancion = cancionActual else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: cancion.titulo,
            MPMediaItemPropertyArtist: cancion.artista,
            MPMediaItemPropertyAlbumTitle: cancion.album,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPNowPlayingInfoPropertyPlaybackRate: reproduciendo ? Double(velocidadEfectiva) : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: Double(velocidadEfectiva)
        ]

        if let player {
            let actual = CMTimeGetSeconds(player.currentTime())
            if actual.isFinite {
                info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = max(actual, 0)
            }
            if let dur = player.currentItem?.duration.seconds, dur.isFinite, dur > 0 {
                info[MPMediaItemPropertyPlaybackDuration] = dur
            }
        }

        if let portadaBloqueo {
            info[MPMediaItemPropertyArtwork] = portadaBloqueo
        }

        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func actualizarEstadoBloqueo() {
        refrescarInfoBloqueo()
    }

    // MARK: - CONTROLES REMOTOS

    private func configurarControlesRemotos() {
        let centro = MPRemoteCommandCenter.shared()

        // Adelantar / regresar arrastrando la barra en la pantalla de bloqueo
        centro.changePlaybackPositionCommand.isEnabled = true
        centro.changePlaybackPositionCommand.addTarget { [weak self] evento in
            guard let self,
                  let e = evento as? MPChangePlaybackPositionCommandEvent,
                  self.duracion > 0 else { return .commandFailed }
            self.cambiarProgreso(a: e.positionTime / self.duracion)
            return .success
        }

        centro.playCommand.addTarget { [weak self] _ in
            self?.reanudar()
            return .success
        }

        centro.pauseCommand.addTarget { [weak self] _ in
            self?.pausar()
            return .success
        }

        centro.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.alternarPlayPausa()
            return .success
        }

        centro.nextTrackCommand.addTarget { [weak self] _ in
            self?.siguiente()
            return .success
        }

        centro.previousTrackCommand.addTarget { [weak self] _ in
            self?.anterior()
            return .success
        }
    }
}
