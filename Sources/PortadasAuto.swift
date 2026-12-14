import Foundation

// MARK: - PORTADAS AUTOMÁTICAS
// Si una canción no tiene foto, la app busca la portada oficial en Deezer
// (gratis, sin cuenta) y la guarda en el iPhone para no buscarla otra vez.

enum PortadasAuto {
    private static let clave = "streamify_portadas_auto"
    private static let sinResultado = "-"
    private static var buscando = false

    private static var cache: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: clave) as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: clave) }
    }

    private static func llave(_ c: Cancion) -> String {
        "\(c.titulo.lowercased())|\(c.artista.lowercased())"
    }

    /// Pone las portadas que ya se encontraron antes (al instante, sin internet)
    static func aplicar(_ canciones: [Cancion]) -> [Cancion] {
        let guardadas = cache
        return canciones.map { c in
            guard c.urlPortada.hasPrefix(PortadaColor.prefijo),
                  let url = guardadas[llave(c)], url != sinResultado else { return c }
            var nueva = c
            nueva.urlPortada = url
            return nueva
        }
    }

    /// Lista de portadas que ya buscó el servidor (una sola descarga, muy rápida)
    private static let urlServidor = "https://hypenmedia.duckdns.org/f/fotos/portadas-auto.json"

    private static func descargarDelServidor() async -> Int {
        guard let url = URL(string: "\(urlServidor)?t=\(Int(Date().timeIntervalSince1970 / 600))"),
              let respuesta = try? await URLSession.shared.data(from: url),
              let lista = try? JSONDecoder().decode([String: String].self, from: respuesta.0) else { return 0 }
        return await MainActor.run {
            var nuevo = cache
            var agregadas = 0
            for (k, v) in lista where nuevo[k] != v {
                nuevo[k] = v
                agregadas += 1
            }
            if agregadas > 0 { cache = nuevo }
            return agregadas
        }
    }

    /// Busca las que faltan: primero en el servidor, luego en Deezer (4 a la vez).
    static func buscarFaltantes(
        _ canciones: [Cancion],
        alActualizar: @escaping ([Cancion]) -> Void
    ) {
        guard !buscando else { return }
        buscando = true

        Task.detached(priority: .utility) {
            // 1) Todas las del servidor de un jalón
            if await descargarDelServidor() > 0 {
                await MainActor.run { alActualizar(aplicar(canciones)) }
            }

            // 2) Las que todavía faltan, directo en Deezer
            let guardadas = await MainActor.run { cache }
            let faltan = canciones.filter {
                $0.urlPortada.hasPrefix(PortadaColor.prefijo)
                    && guardadas[llave($0)] == nil
                    && !$0.artista.trimmingCharacters(in: .whitespaces).isEmpty
            }

            var encontradas = 0
            var inicio = 0
            while inicio < faltan.count {
                let grupo = Array(faltan[inicio..<min(inicio + 4, faltan.count)])
                inicio += grupo.count

                let resultados = await withTaskGroup(of: (String, String?).self) { g in
                    for c in grupo {
                        g.addTask { (llave(c), await buscarPortada(titulo: c.titulo, artista: c.artista)) }
                    }
                    var r: [(String, String?)] = []
                    for await x in g { r.append(x) }
                    return r
                }

                await MainActor.run {
                    var nuevo = cache
                    for (k, url) in resultados { nuevo[k] = url ?? sinResultado }
                    cache = nuevo
                }
                let antes = encontradas
                encontradas += resultados.filter { $0.1 != nil }.count

                // Se van mostrando cada 12 encontradas
                if encontradas / 12 > antes / 12 {
                    await MainActor.run { alActualizar(aplicar(canciones)) }
                }
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
            await MainActor.run {
                buscando = false
                if encontradas > 0 { alActualizar(aplicar(canciones)) }
            }
        }
    }

    // MARK: Búsqueda en Deezer

    private struct RespuestaDeezer: Decodable {
        struct Pista: Decodable {
            struct Artista: Decodable { let name: String }
            struct Album: Decodable { let cover_xl: String?; let cover_big: String? }
            let title: String
            let artist: Artista
            let album: Album
        }
        let data: [Pista]?
    }

    private static func normal(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
            .filter { $0.isLetter || $0.isNumber || $0 == " " }
    }

    private static func buscarPortada(titulo: String, artista: String) async -> String? {
        let artistas = artista
            .components(separatedBy: " X ")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let principal = artistas.first ?? ""

        // Quita cosas como "(Slowed)" o "(En Vivo)" para encontrarla mejor
        let tituloLimpio = titulo
            .replacingOccurrences(of: #"\s*[\(\[].*?[\)\]]"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)

        var componentes = URLComponents(string: "https://api.deezer.com/search")!
        componentes.queryItems = [
            URLQueryItem(name: "q", value: "\(tituloLimpio) \(principal)"),
            URLQueryItem(name: "limit", value: "10")
        ]
        guard let url = componentes.url,
              let respuesta = try? await URLSession.shared.data(from: url),
              let r = try? JSONDecoder().decode(RespuestaDeezer.self, from: respuesta.0),
              let pistas = r.data, !pistas.isEmpty else { return nil }

        let tituloN = normal(tituloLimpio)
        let artistasN = artistas.map(normal)

        // Solo acepta si coincide el artista (para no poner una portada equivocada)
        let coincide = pistas.first { p in
            let a = normal(p.artist.name)
            let artistaOk = artistasN.contains { !$0.isEmpty && (a.contains($0) || $0.contains(a)) }
            let t = normal(p.title)
            let tituloOk = t.contains(tituloN) || tituloN.contains(t)
            return artistaOk && tituloOk
        }

        return coincide?.album.cover_big ?? coincide?.album.cover_xl
    }
}
