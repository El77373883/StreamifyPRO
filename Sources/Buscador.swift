
import Foundation
import SwiftUI

class Buscador: ObservableObject {

    @Published var resultados: [Cancion] = []
    @Published var artistas: [Artista] = []
    @Published var recomendaciones: [Cancion] = []

    /// Canciones que se agregaron desde la última vez que abriste la app
    @Published var nuevas: [Cancion] = []
    @Published var relacionadas: [Cancion] = []

    /// Top Streamify: lo más escuchado por todos (últimos 7 días)
    @Published var top: [(cancion: Cancion, veces: Int)] = []

    @Published var cancionesArtista: [Cancion] = []
    @Published var albumesArtista: [AlbumArtista] = []

    @Published var artistaSeleccionado: Artista?
    @Published var buscando = false
    @Published var cargandoArtista = false
    @Published var errorBusqueda = ""

    private var tareaBusqueda: DispatchWorkItem?
    private var numeroBusqueda = 0

    // MARK: - CATÁLOGO DE CANCIONES

    private var cancionesCatalogo: [Cancion] = []

    /// Se llama cada vez que llega el catálogo nuevo (para actualizar descargas, etc.)
    var alCargarCatalogo: (([Cancion]) -> Void)?
    private var catalogoCargado = false
    private var cargandoCatalogo = false
    private var esperasCatalogo: [([Cancion]) -> Void] = []

    private let urlCatalogo =
    "https://raw.githubusercontent.com/El77373883/StreamifyPRO/main/Sources/canciones.json"

    private struct RespuestaCatalogo: Decodable {
        let canciones: [CancionCatalogo]
    }

    private struct CancionCatalogo: Decodable {
        let id: String
        let titulo: String
        let artista: String
        let album: String
        let urlPortada: String
        let urlAudio: String
        let urlVideo: String?
        let desfaseLetra: Double?
        let genero: String?

        var cancion: Cancion {
            Cancion(
                id: UUID(uuidString: id) ?? UUID(),
                titulo: titulo,
                artista: artista,
                album: album,
                urlPortada: PortadaColor.para(url: urlPortada, titulo: titulo, artista: artista),
                urlAudio: urlAudio,
                urlVideo: urlVideo,
                desfaseLetra: desfaseLetra,
                genero: genero
            )
        }
    }

    // MARK: - CATÁLOGO DE ARTISTAS

    private let urlArtistas =
    "https://raw.githubusercontent.com/El77373883/StreamifyPRO/main/Sources/artistas.json"

    private struct RespuestaArtistas: Decodable {
        let artistas: [ArtistaCatalogo]
    }

    private struct ArtistaCatalogo: Decodable {
        let nombre: String
        let imagen: String
    }

    private var imagenesArtistas: [String: String] = [:]
    private var artistasCatalogoCargado = false
    private var cargandoArtistasCatalogo = false
    private var esperasArtistas: [() -> Void] = []

    private func cargarImagenesArtistas(
        completion: @escaping () -> Void
    ) {

        if artistasCatalogoCargado {
            completion()
            return
        }

        esperasArtistas.append(completion)

        guard !cargandoArtistasCatalogo else {
            return
        }

        guard let url = URL(string: urlArtistas) else {
            finalizarCargaArtistas()
            return
        }

        cargandoArtistasCatalogo = true

        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 20

        URLSession.shared.dataTask(with: request) {
            [weak self] data, response, error in

            guard let self = self else { return }

            if error == nil,
               let data = data,
               let http = response as? HTTPURLResponse,
               http.statusCode == 200 {

                do {
                    let respuesta = try JSONDecoder().decode(
                        RespuestaArtistas.self,
                        from: data
                    )

                    var nuevasImagenes: [String: String] = [:]

                    for artista in respuesta.artistas {
                        let nombre = artista.nombre
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                            .lowercased()

                        let imagen = artista.imagen
                            .trimmingCharacters(in: .whitespacesAndNewlines)

                        if !nombre.isEmpty && !imagen.isEmpty {
                            nuevasImagenes[nombre] = imagen
                        }
                    }

                    DispatchQueue.main.async {
                        self.imagenesArtistas = nuevasImagenes
                        self.finalizarCargaArtistas()
                    }

                } catch {
                    print("Error leyendo artistas.json:", error)

                    DispatchQueue.main.async {
                        self.finalizarCargaArtistas()
                    }
                }

            } else {
                DispatchQueue.main.async {
                    self.finalizarCargaArtistas()
                }
            }

        }.resume()
    }

    private func finalizarCargaArtistas() {

        artistasCatalogoCargado = true
        cargandoArtistasCatalogo = false

        let callbacks = esperasArtistas
        esperasArtistas.removeAll()

        callbacks.forEach { $0() }
    }

    private func imagenDelArtista(
        _ nombre: String,
        imagenPredeterminada: String
    ) -> String {

        return imagenesArtistas[nombre.lowercased()]
            ?? imagenPredeterminada
    }

    // MARK: - SEPARAR COLABORACIONES

    private func nombresArtistas(_ texto: String) -> [String] {

        texto.components(separatedBy: " X ")
            .map {
                $0.trimmingCharacters(
                    in: .whitespacesAndNewlines
                )
            }
            .filter { !$0.isEmpty }
    }

    private func participa(
        _ cancion: Cancion,
        artista: String
    ) -> Bool {

        nombresArtistas(cancion.artista).contains {
            $0.localizedCaseInsensitiveCompare(artista)
                == .orderedSame
        }
    }

    // MARK: - CARGA INICIAL

    func cargarInicio() {

        cargarCancionesRemotas { [weak self] canciones in

            guard let self = self else { return }

            self.cargarImagenesArtistas {
                // Usa el catálogo más nuevo (con las portadas que ya llegaron)
                let actuales = self.cancionesCatalogo.isEmpty ? canciones : self.cancionesCatalogo
                self.recomendaciones = actuales
                self.artistas = self.artistasDesde(actuales)
            }
        }
    }

    // MARK: - CARGAR CATÁLOGO REMOTO

    func cargarCancionesRemotas(
        completion: (([Cancion]) -> Void)? = nil
    ) {

        if catalogoCargado {
            completion?(cancionesCatalogo)
            return
        }

        if let completion = completion {
            esperasCatalogo.append(completion)
        }

        guard !cargandoCatalogo else { return }

        // ?t= evita que GitHub entregue una copia vieja (caché de ~5 min)
        let urlSinCache = urlCatalogo + "?t=\(Int(Date().timeIntervalSince1970))"

        guard let url = URL(string: urlSinCache) else {
            finalizarCargaCatalogo([])
            return
        }

        cargandoCatalogo = true

        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 20

        URLSession.shared.dataTask(with: request) {
            [weak self] data, response, error in

            guard let self = self else { return }

            guard error == nil,
                  let data = data,
                  let http = response as? HTTPURLResponse,
                  http.statusCode == 200 else {

                DispatchQueue.main.async {
                    self.finalizarCargaCatalogo(
                        self.cancionesCatalogo
                    )
                }
                return
            }

            do {
                let respuesta = try JSONDecoder().decode(
                    RespuestaCatalogo.self,
                    from: data
                )

                let canciones = respuesta.canciones.map {
                    $0.cancion
                }

                DispatchQueue.main.async {
                    self.finalizarCargaCatalogo(canciones)
                }

            } catch {
                print("Error leyendo canciones.json:", error)

                DispatchQueue.main.async {
                    self.finalizarCargaCatalogo(
                        self.cancionesCatalogo
                    )
                }
            }

        }.resume()
    }

    // MARK: - TOP STREAMIFY

    private var ultimoTop = Date.distantPast

    func cargarTop() {
        guard Date().timeIntervalSince(ultimoTop) > 120,
              let url = URL(string: "https://hypenmedia.duckdns.org/api/top?dias=7") else { return }
        ultimoTop = Date()

        struct Fila: Decodable { let titulo: String; let artista: String; let veces: Int }
        struct Respuesta: Decodable { let top: [Fila] }

        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data = data, let r = try? JSONDecoder().decode(Respuesta.self, from: data) else { return }
            DispatchQueue.main.async {
                guard let self = self else { return }
                var porClave: [String: Cancion] = [:]
                for c in self.cancionesCatalogo { porClave[c.clave] = c }
                var lista: [(cancion: Cancion, veces: Int)] = []
                for f in r.top {
                    let k = "\(f.titulo.lowercased())|\(f.artista.lowercased())"
                    if let c = porClave[k], lista.count < 30 {
                        lista.append((cancion: c, veces: f.veces))
                    }
                }
                self.top = lista
            }
        }.resume()
    }

    private func finalizarCargaCatalogo(
        _ cancionesOriginales: [Cancion]
    ) {
        // Portadas automáticas para las canciones sin foto
        let canciones = PortadasAuto.aplicar(cancionesOriginales)
        PortadasAuto.buscarFaltantes(canciones) { [weak self] conPortadas in
            self?.finalizarCargaCatalogo(conPortadas)
        }

        cancionesCatalogo = canciones
        let recienAgregadas = AvisosNuevas.marcarVistas(cancionesOriginales)
        if !recienAgregadas.isEmpty {
            let claves = Set(recienAgregadas.map { $0.clave })
            nuevas = canciones.filter { claves.contains($0.clave) }
        }

        // Cuando llegan portadas nuevas, refresca las listas que ya se estaban mostrando
        var porClave: [String: Cancion] = [:]
        for c in canciones { porClave[c.clave] = c }
        if !nuevas.isEmpty {
            nuevas = nuevas.map { porClave[$0.clave] ?? $0 }
        }
        if !top.isEmpty {
            top = top.map { (cancion: porClave[$0.cancion.clave] ?? $0.cancion, veces: $0.veces) }
        }
        if !relacionadas.isEmpty {
            relacionadas = relacionadas.map { porClave[$0.clave] ?? $0 }
        }
        if !resultados.isEmpty {
            resultados = resultados.map { porClave[$0.clave] ?? $0 }
        }
        catalogoCargado = true
        cargandoCatalogo = false

        let callbacks = esperasCatalogo
        esperasCatalogo.removeAll()

        recomendaciones = combinar(
            cancionesCatalogo,
            recomendaciones
        )

        callbacks.forEach { $0(canciones) }
        alCargarCatalogo?(canciones)
        cargarTop()
    }

    // MARK: - ACTUALIZAR CATÁLOGO

    func actualizarCatalogo(
        completion: (([Cancion]) -> Void)? = nil
    ) {

        catalogoCargado = false
        cargarCancionesRemotas(completion: completion)
    }

    // MARK: - EVITAR DUPLICADOS

    private func combinar(
        _ primera: [Cancion],
        _ segunda: [Cancion]
    ) -> [Cancion] {

        var resultado: [Cancion] = []
        var claves = Set<String>()

        for cancion in primera + segunda {

            let clave = cancion.clave

            if claves.insert(clave).inserted {
                resultado.append(cancion)
            }
        }

        return resultado
    }

    // MARK: - ID ESTABLE

    private func idEstable(_ texto: String) -> Int {

        texto.lowercased().unicodeScalars.reduce(7) {
            ($0 &* 31 &+ Int($1.value)) & 0x7FFFFFFF
        }
    }

    // MARK: - ARTISTAS DESDE EL CATÁLOGO

    private func artistasDesde(
        _ canciones: [Cancion]
    ) -> [Artista] {

        // Una sola pasada por todas las canciones (rápido aunque haya miles)
        var orden: [String] = []
        var nombreBonito: [String: String] = [:]
        var albumes: [String: Set<String>] = [:]
        var fotoCancion: [String: String] = [:]

        for cancion in canciones {
            for nombre in nombresArtistas(cancion.artista) {
                let clave = nombre.lowercased()
                if nombreBonito[clave] == nil {
                    nombreBonito[clave] = nombre
                    orden.append(clave)
                }
                albumes[clave, default: []].insert(cancion.album)
                if fotoCancion[clave] == nil,
                   !cancion.urlPortada.hasPrefix(PortadaColor.prefijo) {
                    fotoCancion[clave] = cancion.urlPortada
                }
            }
        }

        return orden.compactMap { clave in
            guard let nombre = nombreBonito[clave] else { return nil }
            let imagen = imagenDelArtista(
                nombre,
                imagenPredeterminada: fotoCancion[clave]
                    ?? "https://archive.org/download/img-2782_202612/IMG_2782.jpeg"
            )
            return Artista(
                id: idEstable(nombre),
                name: nombre,
                picture_medium: imagen,
                picture_big: imagen,
                nb_fan: nil,
                nb_album: albumes[clave]?.count ?? 0
            )
        }
    }
    // MARK: - BÚSQUEDA

    func buscar(_ termino: String) {

        tareaBusqueda?.cancel()
        numeroBusqueda += 1

        let identificador = numeroBusqueda

        let texto = termino.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !texto.isEmpty else {

            resultados = []
            artistas = []
            relacionadas = []
            errorBusqueda = ""
            buscando = false

            cargarInicio()
            return
        }

        buscando = true
        errorBusqueda = ""

        let tarea = DispatchWorkItem { [weak self] in

            guard let self = self else { return }

            self.cargarCancionesRemotas { canciones in

                self.cargarImagenesArtistas {

                    DispatchQueue.main.async {

                        guard identificador == self.numeroBusqueda else {
                            return
                        }

                        let filtradas = canciones.filter { cancion in

                            cancion.titulo.localizedCaseInsensitiveContains(texto) ||
                            self.nombresArtistas(cancion.artista).contains {
                                $0.localizedCaseInsensitiveContains(texto)
                            } ||
                            cancion.album.localizedCaseInsensitiveContains(texto)
                        }

                        let artistasEncontrados = self
                            .artistasDesde(canciones)
                            .filter {
                                $0.name.localizedCaseInsensitiveContains(texto)
                            }

                        self.resultados = filtradas
                        self.artistas = artistasEncontrados
                        self.relacionadas = self.relacionadasCon(
                            filtradas,
                            artistas: artistasEncontrados,
                            catalogo: canciones
                        )
                        self.buscando = false

                        if !filtradas.isEmpty || !artistasEncontrados.isEmpty {
                            self.registrarBusqueda(texto)
                        }

                        if filtradas.isEmpty &&
                            artistasEncontrados.isEmpty {

                            self.errorBusqueda =
                            "No encontramos resultados."
                        }
                    }
                }
            }
        }

        tareaBusqueda = tarea

        DispatchQueue.main.asyncAfter(
            deadline: .now() + 0.4,
            execute: tarea
        )
    }

    // MARK: - RELACIONADAS (al buscar)

    /// Otras canciones de los mismos artistas que salieron en la búsqueda
    private func relacionadasCon(
        _ encontradas: [Cancion],
        artistas: [Artista],
        catalogo: [Cancion]
    ) -> [Cancion] {

        var nombres = Set<String>()
        for c in encontradas {
            for n in nombresArtistas(c.artista) { nombres.insert(n.lowercased()) }
        }
        for a in artistas { nombres.insert(a.name.lowercased()) }
        guard !nombres.isEmpty else { return [] }

        let yaMostradas = Set(encontradas.map { $0.clave })

        return catalogo.filter { c in
            !yaMostradas.contains(c.clave) &&
            nombresArtistas(c.artista).contains { nombres.contains($0.lowercased()) }
        }
        .prefix(15)
        .map { $0 }
    }

    // MARK: - HISTORIAL DE BÚSQUEDAS

    private let busquedasKey = "StreamifyBusquedas"

    var busquedasRecientes: [String] {
        UserDefaults.standard.stringArray(forKey: busquedasKey) ?? []
    }

    private func registrarBusqueda(_ texto: String) {
        let t = texto.lowercased()
        guard t.count >= 2 else { return }
        var lista = busquedasRecientes
        // "la patru" -> "la patrulla": se reemplaza la búsqueda a medias
        if let ultima = lista.first, t.hasPrefix(ultima) || ultima.hasPrefix(t) {
            lista.removeFirst()
        }
        lista.removeAll { $0 == t }
        lista.insert(t, at: 0)
        UserDefaults.standard.set(Array(lista.prefix(20)), forKey: busquedasKey)
    }

    // MARK: - SUGERENCIAS PARA TI

    /// Canciones del catálogo según lo que escuchas, te gusta y buscas.
    /// No repite las que ya escuchaste hace poco ni tus me gusta.
    func sugerencias(
        recientes: [Cancion],
        favoritos: [Cancion],
        limite: Int = 20
    ) -> [Cancion] {

        let catalogo = cancionesCatalogo.isEmpty ? recomendaciones : cancionesCatalogo
        guard !catalogo.isEmpty else { return [] }

        var peso: [String: Int] = [:]
        for c in favoritos {
            for n in nombresArtistas(c.artista) { peso[n.lowercased(), default: 0] += 3 }
        }
        for c in recientes.prefix(15) {
            for n in nombresArtistas(c.artista) { peso[n.lowercased(), default: 0] += 2 }
        }
        let busquedas = busquedasRecientes.prefix(10)

        let excluir = Set(recientes.prefix(8).map { $0.clave } + favoritos.map { $0.clave })

        // Cambia el orden cada día para que no sea siempre lo mismo
        let dia = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0

        let puntuadas: [(Cancion, Int, Int)] = catalogo
            .filter { !excluir.contains($0.clave) }
            .map { c in
                var p = 0
                for n in nombresArtistas(c.artista) { p += peso[n.lowercased()] ?? 0 }
                for b in busquedas where
                    c.titulo.localizedCaseInsensitiveContains(b) ||
                    c.artista.localizedCaseInsensitiveContains(b) {
                    p += 2
                }
                let azar = idEstable(c.clave + "\(dia)")
                return (c, p, azar)
            }

        return puntuadas
            .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.2 < $1.2 }
            .prefix(limite)
            .map { $0.0 }
    }

    // MARK: - ABRIR PERFIL

    func abrirArtista(_ artista: Artista) {

        artistaSeleccionado = artista
        cargarPerfil(artista)
    }

    // MARK: - CARGAR PERFIL

    func cargarPerfil(_ artista: Artista) {

        cargandoArtista = true
        cancionesArtista = []
        albumesArtista = []

        cargarCancionesRemotas { [weak self] canciones in

            DispatchQueue.main.async {

                guard let self = self else { return }

                let deEste = canciones.filter {
                    self.participa($0, artista: artista.name)
                }

                self.cancionesArtista = deEste

                var vistos = Set<String>()
                var albumes: [AlbumArtista] = []

                for cancion in deEste {

                    if vistos.insert(cancion.album.lowercased()).inserted {

                        albumes.append(
                            AlbumArtista(
                                id: self.idEstable(cancion.album),
                                title: cancion.album,
                                cover_medium: cancion.urlPortada,
                                release_date: nil
                            )
                        )
                    }
                }

                self.albumesArtista = albumes
                self.cargandoArtista = false
            }
        }
    }
}
