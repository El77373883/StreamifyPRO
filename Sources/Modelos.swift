import Foundation

struct Cancion: Identifiable, Codable, Equatable {
    var id: UUID
    var titulo: String
    var artista: String
    var album: String
    var urlPortada: String
    var urlAudio: String
    var urlVideo: String?
    var desfaseLetra: Double?
    var genero: String?

    init(
        id: UUID = UUID(),
        titulo: String,
        artista: String,
        album: String = "Sencillo",
        urlPortada: String,
        urlAudio: String,
        urlVideo: String? = nil,
        desfaseLetra: Double? = nil,
        genero: String? = nil
    ) {
        self.id = id
        self.titulo = titulo
        self.artista = artista
        self.album = album
        self.urlPortada = urlPortada
        self.urlAudio = urlAudio
        self.urlVideo = urlVideo
        self.desfaseLetra = desfaseLetra
        self.genero = genero
    }

    var clave: String {
        "\(titulo.lowercased())|\(artista.lowercased())"
    }
}

// MARK: - PLAYLISTS

struct Playlist: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var nombre: String
    var canciones: [Cancion] = []
}

// MARK: - ESTADÍSTICAS (cuántas veces escuchas cada canción)

struct ConteoCancion: Identifiable, Codable, Equatable {
    var cancion: Cancion
    var veces: Int
    var ultimaVez: Date

    var id: String { cancion.clave }
}

// MARK: - ARTISTAS

struct Artista: Identifiable, Codable, Equatable {
    let id: Int
    let name: String
    let picture_medium: String?
    let picture_big: String?
    let nb_fan: Int?
    let nb_album: Int?

    var fotografia: String {
        picture_big ?? picture_medium ?? ""
    }

    var fansTexto: String {
        guard let fans = nb_fan else { return "Fans no disponibles" }
        return "\(fans.formatted()) fans"
    }
}

// MARK: - ÁLBUMES

struct AlbumArtista: Codable, Identifiable {
    let id: Int
    let title: String
    let cover_medium: String?
    let release_date: String?

    var portada: String {
        cover_medium ?? ""
    }
}
