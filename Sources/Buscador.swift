
import Foundation
import SwiftUI

class Buscador: ObservableObject {

    @Published var resultados: [Cancion] = []
    @Published var artistas: [Artista] = []
    @Published var recomendaciones: [Cancion] = []

    @Published var cancionesArtista: [Cancion] = []
    @Published var albumesArtista: [AlbumArtista] = []

    @Published var artistaSeleccionado: Artista?
    @Published var buscando = false
    @Published var cargandoArtista = false
    @Published var errorBusqueda = ""

    private var tareaBusqueda: DispatchWorkItem?
    private var numeroBusqueda = 0

    // MARK: - CATÁLOGO STREAMIFY

    private var cancionesCatalogo: [Cancion] = []
    private var catalogoCargado = false
    private var cargandoCatalogo = false
    private var esperasCatalogo: [([Cancion]) -> Void] = []

    private let urlCatalogo =
    "https://raw.githubusercontent.com/El77373883/StreamifyPRO/main/Sources/canciones.json"

    private let artistasIniciales = [
        "Chuyin",
        "Calle 24",
        "Jorsshh",
        "Peso Pluma",
        "Junior H",
        "Natanael Cano"
    ]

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

        var cancion: Cancion {
            Cancion(
                id: UUID(uuidString: id) ?? UUID(),
                titulo: titulo,
                artista: artista,
                album: album,
                urlPortada: urlPortada,
                urlAudio: urlAudio
            )
        }
    }

    // MARK: - CARGA INICIAL

    func cargarInicio() {

        cargarCancionesRemotas { [weak self] canciones in
            guard let self = self else { return }

            self.recomendaciones = self.combinar(
                canciones,
                self.recomendaciones
            )
        }

        cargarArtistasPopulares()
        buscarCancionesIniciales()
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

        guard let url = URL(string: urlCatalogo) else {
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

    private func finalizarCargaCatalogo(
        _ canciones: [Cancion]
    ) {

        cancionesCatalogo = canciones
        catalogoCargado = true
        cargandoCatalogo = false

        let callbacks = esperasCatalogo
        esperasCatalogo.removeAll()

        recomendaciones = combinar(
            cancionesCatalogo,
            recomendaciones
        )

        callbacks.forEach { $0(canciones) }
    }

    // MARK: - ACTUALIZAR CATÁLOGO MANUALMENTE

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

    // MARK: - ARTISTAS POPULARES

    private func cargarArtistasPopulares() {

        let grupo = DispatchGroup()
        let lock = NSLock()

        var encontrados: [Artista] = []

        for nombre in artistasIniciales {

            grupo.enter()

            consultarArtistas(nombre) { artistas in

                if let artista = artistas.first {
                    lock.lock()
                    encontrados.append(artista)
                    lock.unlock()
                }

                grupo.leave()
            }
        }

        grupo.notify(queue: .main) {
            self.artistas = encontrados
        }
    }

    // MARK: - CANCIONES INICIALES

    private func buscarCancionesIniciales() {

        let consultas = [
            "Chuyin",
            "Música mexicana popular",
            "Peso Pluma"
        ]

        let grupo = DispatchGroup()
        let lock = NSLock()

        var canciones: [Cancion] = []

        for consulta in consultas {

            grupo.enter()

            consultarCanciones(consulta) { resultado in

                lock.lock()
                canciones.append(contentsOf: resultado)
                lock.unlock()

                grupo.leave()
            }
        }

        grupo.notify(queue: .main) {

            self.recomendaciones = self.combinar(
                self.cancionesCatalogo,
                canciones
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
            errorBusqueda = ""
            buscando = false

            cargarInicio()
            return
        }

        buscando = true
        errorBusqueda = ""

        let tarea = DispatchWorkItem { [weak self] in

            guard let self = self else { return }

            let grupo = DispatchGroup()
            let lock = NSLock()

            var cancionesEncontradas: [Cancion] = []
            var artistasEncontrados: [Artista] = []
            var cancionesRemotas: [Cancion] = []

            // Catálogo propio

            grupo.enter()

            self.cargarCancionesRemotas { canciones in

                let filtradas = canciones.filter { cancion in

                    cancion.titulo.localizedCaseInsensitiveContains(texto) ||
                    cancion.artista.localizedCaseInsensitiveContains(texto) ||
                    cancion.album.localizedCaseInsensitiveContains(texto)
                }

                lock.lock()
                cancionesRemotas = filtradas
                lock.unlock()

                grupo.leave()
            }

            // Deezer

            grupo.enter()

            self.consultarCanciones(texto) { canciones in

                lock.lock()
                cancionesEncontradas = canciones
                lock.unlock()

                grupo.leave()
            }

            // Artistas

            grupo.enter()

            self.consultarArtistas(texto) { artistas in

                lock.lock()
                artistasEncontrados = artistas
                lock.unlock()

                grupo.leave()
            }

            grupo.notify(queue: .main) {

                guard identificador == self.numeroBusqueda else {
                    return
                }

                self.resultados = self.combinar(
                    cancionesRemotas,
                    cancionesEncontradas
                )

                self.artistas = artistasEncontrados
                self.buscando = false

                if self.resultados.isEmpty &&
                    artistasEncontrados.isEmpty {

                    self.errorBusqueda =
                    "No encontramos resultados."
                }
            }
        }

        tareaBusqueda = tarea

        DispatchQueue.main.asyncAfter(
            deadline: .now() + 0.4,
            execute: tarea
        )
    }

    // MARK: - DEEZER: CANCIONES

    private func consultarCanciones(
        _ termino: String,
        completion: @escaping ([Cancion]) -> Void
    ) {

        var componentes = URLComponents(
            string: "https://api.deezer.com/search"
        )

        componentes?.queryItems = [
            URLQueryItem(name: "q", value: termino),
            URLQueryItem(name: "limit", value: "30")
        ]

        guard let url = componentes?.url else {
            completion([])
            return
        }

        URLSession.shared.dataTask(with: url) {
            data, _, error in

            guard error == nil,
                  let data = data,
                  let respuesta = try? JSONDecoder().decode(
                    DeezerResponse.self,
                    from: data
                  ) else {

                completion([])
                return
            }

            let canciones = respuesta.data.map { item in

                Cancion(
                    titulo: item.title,
                    artista: item.artist.name,
                    album: item.album.title,
                    urlPortada: item.album.cover_medium,
                    urlAudio: item.preview
                )
            }

            completion(canciones)

        }.resume()
    }

    // MARK: - DEEZER: ARTISTAS

    private func consultarArtistas(
        _ termino: String,
        completion: @escaping ([Artista]) -> Void
    ) {

        var componentes = URLComponents(
            string: "https://api.deezer.com/search/artist"
        )

        componentes?.queryItems = [
            URLQueryItem(name: "q", value: termino),
            URLQueryItem(name: "limit", value: "15")
        ]

        guard let url = componentes?.url else {
            completion([])
            return
        }

        URLSession.shared.dataTask(with: url) {
            data, _, error in

            guard error == nil,
                  let data = data,
                  let respuesta = try? JSONDecoder().decode(
                    RespuestaArtistas.self,
                    from: data
                  ) else {

                completion([])
                return
            }

            completion(respuesta.data)

        }.resume()
    }

    // MARK: - ABRIR PERFIL

    func abrirArtista(_ artista: Artista) {

        artistaSeleccionado = artista
        cargarPerfil(artista)
    }

    func cargarPerfil(_ artista: Artista) {

        cargandoArtista = true
        cancionesArtista = []
        albumesArtista = []

        let grupo = DispatchGroup()

        grupo.enter()

        consultarCancionesArtista(artista.id) { canciones in

            DispatchQueue.main.async {
                self.cancionesArtista = self.combinar(
                    self.cancionesCatalogo.filter {
                        $0.artista.localizedCaseInsensitiveCompare(
                            artista.name
                        ) == .orderedSame
                    },
                    canciones
                )
            }

            grupo.leave()
        }

        grupo.enter()

        consultarAlbumesArtista(artista.id) { albumes in

            DispatchQueue.main.async {
                self.albumesArtista = albumes
            }

            grupo.leave()
        }

        grupo.notify(queue: .main) {
            self.cargandoArtista = false
        }
    }

    // MARK: - TOP CANCIONES DEL ARTISTA

    private func consultarCancionesArtista(
        _ id: Int,
        completion: @escaping ([Cancion]) -> Void
    ) {

        let urlString =
        "https://api.deezer.com/artist/\(id)/top?limit=50"

        guard let url = URL(string: urlString) else {
            completion([])
            return
        }

        URLSession.shared.dataTask(with: url) {
            data, _, error in

            guard error == nil,
                  let data = data,
                  let respuesta = try? JSONDecoder().decode(
                    DeezerResponse.self,
                    from: data
                  ) else {

                completion([])
                return
            }

            let canciones = respuesta.data.map { item in

                Cancion(
                    titulo: item.title,
                    artista: item.artist.name,
                    album: item.album.title,
                    urlPortada: item.album.cover_medium,
                    urlAudio: item.preview
                )
            }

            completion(canciones)

        }.resume()
    }

    // MARK: - ÁLBUMES DEL ARTISTA

    private func consultarAlbumesArtista(
        _ id: Int,
        completion: @escaping ([AlbumArtista]) -> Void
    ) {

        let urlString =
        "https://api.deezer.com/artist/\(id)/albums?limit=50"

        guard let url = URL(string: urlString) else {
            completion([])
            return
        }

        URLSession.shared.dataTask(with: url) {
            data, _, error in

            guard error == nil,
                  let data = data,
                  let respuesta = try? JSONDecoder().decode(
                    RespuestaAlbumes.self,
                    from: data
                  ) else {

                completion([])
                return
            }

            completion(respuesta.data)

        }.resume()
    }
}
