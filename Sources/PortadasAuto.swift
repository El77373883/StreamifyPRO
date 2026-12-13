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

    /// Busca en internet las que faltan. Llama `alActualizar` cada vez que encuentra varias.
    static func buscarFaltantes(
        _ canciones: [Cancion],
        alActualizar: @escaping ([Cancion]) -> Void
    ) {
        guard !buscando else { return }
        let guardadas = cache
        let faltan = canciones.filter {
            $0.urlPortada.hasPrefix(PortadaColor.prefijo) && guardadas[llave($0)] == nil
        }
        guard !faltan.isEmpty else { return }
        buscando = true

        Task.detached(priority: .utility) {
            var encontradas = 0
            for c in faltan {
                let url = await buscarPortada(titulo: c.titulo, artista: c.artista)
                await MainActor.run {
                    var nuevo = cache
                    nuevo[llave(c)] = url ?? sinResultado
                    cache = nuevo
                }
                if url != nil { encontradas += 1 }

                // Se actualiza poco (cada 40) para no trabar la app
                if url != nil && encontradas % 40 == 0 {
                    await MainActor.run { alActualizar(aplicar(canciones)) }
                }
                try? await Task.sleep(nanoseconds: 150_000_000)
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
